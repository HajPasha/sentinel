# Swap files and swappiness

[Roadmap](../architecture.md#release-roadmap) · [Test procedure](testing.md) · [Recovery](audit.md)

Reviewed 2026-12-13 against the [v0.9.0 swap module](https://github.com/HajPasha/sentinel/blob/59e71b65b3ebc2a6a2b374e95a4d8a93a7cbfd23/src/modules/swap.sh) and [transaction worker](https://github.com/HajPasha/sentinel/blob/59e71b65b3ebc2a6a2b374e95a4d8a93a7cbfd23/src/core/changes.sh). This is an operating record for the current implementation.

## Before changing anything

Inspect the server as an ordinary user. These commands read local state.

```bash
free -h
swapon --show
sysctl vm.swappiness
findmnt -no FSTYPE /
df -h /
```

Record the active files, swappiness and available memory. Preserve a console and a recoverable snapshot before changing a remote server. Swap can hold sensitive memory contents. A private file mode limits access but provides no disk encryption.

An existing active 2 GiB file named `/swapfile` is separate from Sentinel. If its capacity meets your needs, stop here. Creating another file **adds** swap. The 2 GiB allocation and swappiness of 20 in our VM are test inputs chosen for that scenario. Select values based on the workload and available storage.

## Procedure and technical basis

Open **5 · Swap management** or run `bash sentinel.sh --swap` from a verified copy. The interactive launcher may install Whiptail via APT if missing. The swap transaction itself needs local administrative access and makes no network requests. Inspect the proposed change and confirm each operation separately.

| Step | Sentinel behavior | Technical basis |
| --- | --- | --- |
| 1. Check ownership | Recognize at most one managed path, `/sentinel.swap` or `/sentinel-alt.swap`. Require a matching marked fstab line, root ownership, mode 0600, one hard link and a regular file without a symlink. Stop on ambiguous state. | Sentinel policy to preserve unrelated files |
| 2. Check resources | Require a systemd host or VM and an ext4 or XFS root for file operations. Accept 256–65536 MiB. Keep at least 1024 MiB free after allocating the new file. During resize, reserve room for both files. | Sentinel limits. The filesystem caveats are described under “Files with holes” in [Ubuntu swapon(8)](https://manpages.ubuntu.com/manpages/noble/man8/swapon.8.html) |
| 3. Lock and back up | Acquire the shared change lock. Save the original `/etc/fstab` and manifest in a private transaction directory under `/var/backups/sentinel/`. | [Transaction implementation](../src/core/changes.sh) |
| 4. Allocate | Create a fresh file with a restrictive umask and write zeroes across its length with `dd`. Avoid sparse allocation because the kernel needs usable backing blocks. | See the five release manuals below |
| 5. Activate | Initialize only the new file with `mkswap`, then activate it using `swapon`. | Ubuntu [mkswap(8), Description](https://manpages.ubuntu.com/manpages/noble/man8/mkswap.8.html) and [swapon(8), Description](https://manpages.ubuntu.com/manpages/noble/man8/swapon.8.html) |
| 6. Persist | Stage the managed entry with `sw,nofail`, run `findmnt --verify --tab-file`, replace fstab and reload systemd. The boot configuration still needs a reboot test. | [fstab(5)](https://manpages.ubuntu.com/manpages/noble/man5/fstab.5.html), [findmnt(8), Verify](https://man7.org/linux/man-pages/man8/findmnt.8.html), [systemd.swap(5), fstab](https://manpages.ubuntu.com/manpages/noble/man5/systemd.swap.5.html) and [systemctl(1), daemon-reload](https://man7.org/linux/man-pages/man1/systemctl.1.html) |
| 7. Retire a managed file | Resize activates the replacement first. Removal creates no replacement. For both operations the old file must be active and available RAM must exceed its used swap by more than 256 MiB at the precheck. Deactivate the old file before deleting it. | The margin is Sentinel policy. [Ubuntu swapoff exit status](https://manpages.ubuntu.com/manpages/noble/man8/swapon.8.html) documents memory-related failure. Memory can change during the operation |
| 8. Tune separately | If requested, save the old live value and previous drop-in, write `/etc/sysctl.d/99-zz-sentinel-swap.conf`, apply `vm.swappiness` and check its live value. | [Linux kernel VM documentation, swappiness](https://docs.kernel.org/admin-guide/sysctl/vm.html#swappiness) explains the relative I/O cost range of 0–200. [Ubuntu sysctl.d(5)](https://manpages.ubuntu.com/manpages/noble/man5/sysctl.d.5.html) covers boot configuration |

### Allocation references by distribution

The “Files with holes” section of each packaged `swapon(8)` manual describes the portability of writing zeroes with `dd`. These references support the allocation method. They do not establish that a specific host has enough memory or disk space.

[Ubuntu 22.04](https://manpages.ubuntu.com/manpages/jammy/man8/swapon.8.html) · [Ubuntu 24.04](https://manpages.ubuntu.com/manpages/noble/man8/swapon.8.html) · [Ubuntu 26.04](https://manpages.ubuntu.com/manpages/resolute/man8/swapon.8.html) · [Debian 12](https://manpages.debian.org/bookworm/mount/swapon.8.en.html) · [Debian 13](https://manpages.debian.org/trixie/mount/swapon.8.en.html)

## Existing swappiness files

As of development build 1.0.0-rc.1.1, the worker checks `/etc/sysctl.d/99-zz-sentinel-swap.conf` under the transaction lock before saving or writing. An absent path is eligible for creation. For an update, require a regular file owned by the worker account, one hard link and exactly two newline-terminated lines, the Sentinel ownership comment and a single canonical swappiness assignment. Reject links, unmarked files, extra settings and malformed content. The [byte comparison](https://manpages.debian.org/trixie/diffutils/cmp.1.en.html) is a project safeguard. The kernel range and Ubuntu configuration references appear above.

Early versions wrote an unmarked line. Leave those files untouched. Inspect the existing file and its original transaction via **Audit + recovery** before deciding whether to restore the previous setting. Never add a marker just to bypass the check. Separate files such as `99-swappiness.conf` stay untouched and can affect boot precedence. Keep the signed RC.1 sample to read-only checks.

## Verify and recover

Repeat the local checks. Compare the active files with the original list. Inspect the managed entry using `grep -F '# sentinel' /etc/fstab`. Confirm the owner and permissions on the actual managed path with `stat`. Check again after a planned reboot. A `nofail` entry allows boot to continue if swap activation fails, so a successful boot alone is insufficient evidence.

- To undo a creation, select **Remove managed** only after confirming enough free RAM. To reverse a resize, request the previous size after checking space. Deleted swap contents cannot be restored.
- To undo swappiness, use **Audit + recovery → Restore setting** and review the matching transaction. Check the live value again after boot. Other sysctl configuration may take precedence.
- On failure, stop and compare active swap, fstab and the transaction backup. The worker attempts cleanup before committing the change. Power loss, failed cleanup or a failure after deactivation can leave partial state. Never delete an active file. Use the provider console and snapshot if the state cannot be reconciled safely.

## Evidence and limits

The [2 GiB Ubuntu 24.04 AMD64 VM job](https://github.com/HajPasha/sentinel/actions/runs/49005997698/job/150733604751) checked 2048 MiB creation, persistence through a new boot ID, resize to 512 MiB, removal, the original fstab and active swap list, and restoration of swappiness. It used the bundled transaction functions. See the [earlier timeout and repeat runs](compatibility.md#reboot-test-repeatability). Other distribution and architecture combinations still need this reboot scenario. Repeat it when changing allocation, fstab handling or recovery.
