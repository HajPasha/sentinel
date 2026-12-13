# Saffron guided setup

[Roadmap](../architecture.md#release-roadmap) · [Terminal acceptance matrix](ui-redesign.md#acceptance-matrix) · [Translation guide](translation.md)

The maintainer approved the Saffron design on 2026-12-13. Live comparisons are available in development build `1.0.0-rc.1.3`. RC.2 acceptance, final review, tagging and release are pending. The older RC.1 download has a different interface and checksum.

## Try it safely

In a reviewed checkout, as an ordinary user on Ubuntu 22.04, 24.04 or 26.04 LTS or Debian 12 or 13 on amd64 or arm64, run either preview.

```bash
(cd dist && sha256sum -c SHA256SUMS)
bash dist/sentinel.sh --setup --dry-run
bash dist/sentinel.sh --lang fa --setup --dry-run
```

The preview skips installation and cannot dispatch changes. Choose **Keep current** at DNS and Mirrors to stay offline. Selecting **Run tests** explicitly contacts the displayed services, including in the preview. Mirror checks create temporary files. Use a disposable VM with a current snapshot and console access for live trials.

Saffron uses the system `/usr/bin/python3`, its standard library, `dpkg` and a UTF-8 controlling terminal. The distribution script embeds the renderer. There is no pip installation. Minimal hosts without Python use the earlier three-question setup. A **live** English launch can still install missing Whiptail and refresh indexes before the wizard to support maintenance dialogs. The preview skips this bootstrap.

At 80 × 24 and above Navigator shows the step list. Smaller terminals use Focus down to 36 × 14. Use the arrow keys or **j/k** and **Enter**. Enter pages longer text. **Esc** returns, **Q** leaves a menu, **L** switches language, **P** toggles monochrome and **R** toggles optional FriBidi visual ordering when `libfribidi.so.0` is available. Inside text fields use Esc to cancel. Resizing below the minimum pauses choices. The terminal controls fonts. Use logical order when the client already shapes Persian.

## Eight decisions and checks

1. **Inspection** shows system, memory, swap, storage, terminal size, language and mixed-script text together. Inspect the sample before reading any warnings.
2. **Timezone** keeps the current value, sets Tehran or UTC, or stages `dpkg-reconfigure tzdata` for the apply phase. The system picker can still ask questions. Check `timedatectl` afterward. The previous timezone files go under `/var/backups/sentinel-time.*`. Select the previous zone to revert.
3. **DNS** shows upstream, saved override, local resolver and configured nameservers when available. Choose an IPv4 pair manually, enter addresses or compare eight profiles. A change requires an active systemd-resolved stub, writes `/etc/systemd/resolved.conf.d/90-sentinel.conf`, restarts the resolver and checks a public lookup. Private and VPN names may be affected. Inspect `resolvectl status` and verify your private names. Use `--dns` to remove the override or recover the prior configuration from the transaction backup.
4. **Mirrors** can keep the archive, test the current host over HTTPS or compare international, Iranian or custom HTTPS candidates. Only recognized simple main archive entries are eligible. Review every listed file. Security, mixed and third-party entries stay unchanged. A change triggers an APT refresh. Check `apt-cache policy`. Subsequent runs preserve unknown custom sources, so retain the original files for manual restoration.
5. **Updates** asks **Start system package updates?** The highlighted **Yes (recommended)** plans `apt-get update` and `apt-get --no-remove upgrade`. **No, skip** omits the general upgrade. A changed mirror or missing tools can still require an index refresh. No automated reboot. Plan for service restarts and check `/run/reboot-required` afterward.
6. **Optional tools** starts empty. Choose individual packages or toggle a group. Essentials contains `ca-certificates`, `curl`, `git` and `unzip`. Administration contains `htop`, `tmux`, `ncdu` and `jq`. Network utilities contains `dnsutils`, `mtr-tiny` and `iputils-ping`. Installed packages are marked. APT can install or update required dependencies. Check package state with `dpkg-query -W`.
7. **Swap** opens on detected swap. Keep existing external swap, including `/swapfile`. Only Sentinel-managed files offer resizing. With no active swap, eligible systemd hosts can create a managed file on ext4 or XFS, leaving 1 GiB free. Review swappiness separately for active swap. Verify `swapon --show` and `sysctl vm.swappiness`. See the [swap procedure and recovery limits](swap.md).
8. **Review** allows editing decisions. A preview ends here. A live plan with changes defaults to **Cancel**. Only **Confirm changes** followed by typing `YES` sends the plan to Bash. The workers recheck inputs. DNS and mirror changes run first, followed by packages and timezone, then swap or swappiness. A failure stops subsequent work. Earlier transactions may remain applied. See [recovery scope](audit.md) and check `/var/backups/sentinel/`. APT operations have no automatic undo.

Troubleshooting contains diagnostics and speed tests. SSH, firewall and protection actions are absent from this flow and the home menu. The explicit maintenance commands remain available. [INI profiles](automation.md) still represent package maintenance, tool groups, timezone and optional interactive swappiness.

## Follow a live test

[See the terminal screens with simulated data](live-comparison.png). The examples use fictional results and include a deliberate TCP failure. Read the failure details on your own machine to identify what failed there.

1. Choose **Test DNS providers** and a filtering policy, or choose **International**, **Iranian**, **Custom HTTPS mirror** or **Test current mirror**. Review all destinations before selecting **Run tests**. Tests also contact these destinations during dry runs.
2. Watch completed queries or mirrors and elapsed seconds. Use the arrow keys to inspect rows, **Esc** to stop and return, or **Q** to quit. DNS starts up to four profiles at once. Mirrors run one at a time to avoid competing for bandwidth. During a transfer, sample count and throughput update after each successful download.
3. When results are ready, the star marks the best qualified row. Highlighting a row only moves the cursor. **Enter** opens details. **T** returns to the test consent screen. **F** cycles DNS filtering policies using existing measurements. **Esc** returns to the menu, where you can keep current settings or choose another group.
4. For DNS, read the number passed out of the number attempted, median and 95th percentile in milliseconds. Review failed checks separately for each address. For example, 38/40 means two checks failed. It does not identify their cause. A profile with some successful checks is available as an explicit manual choice after reviewing the warning. Only 40/40 in the chosen policy can earn a recommendation. With no valid replies the results screen only shows details. The separate manual DNS catalog remains available.
5. For mirrors, compare the APT result, samples, first byte in milliseconds and median MiB/s. Use **Enter** to inspect the full URL, rejected stage, release and available measurements. Compact tables move some columns to details. A failed stage blocks selection. The baseline uses HTTPS for testing. Keeping it preserves the actual configured URL, including HTTP.
6. Move off **Back** and select the action to add your choice. **Added to plan** confirms what Sentinel recorded. When you revisit a step, **Continue with plan** retains your choice. **Keep current** removes the proposed change. Step 8 shows the DNS name and addresses and the proposed archive. A preview never applies or saves the plan across runs.

## How comparisons work

**DNS** requires `dig`. After opt-in Sentinel sends 20 test lookups per endpoint across two IPv4 endpoints and eight profiles. A and AAAA responses, TCP, NXDOMAIN, the DNSSEC AD flag and a deliberately invalid signed name contribute to the 40 checks per profile. Timing includes process startup. A recommendation needs 40 successes and the selected filtering policy. Lowest p95 wins, then median. Missing checks exclude a recommendation. Resolver responses alone cannot prove authenticity, privacy or local DNSSEC validation. Manual choices remain a trust decision.

**Archives** require curl, APT, the distribution archive keyring and gpgv or sqv. Sentinel checks signed InRelease data, origin, suite or codename, architecture, clock, expiry, an updates age limit of seven days and the main package index path. It checks release, updates and detected backports. An isolated APT run checks the base suite. Three 1 MiB range requests sample its Packages.xz. Ranking uses median throughput, then median time to first byte. Range or HTTPS incompatibility can exclude an otherwise usable archive. This is a shortlist for this host and time. No provider is guaranteed available. A successful comparison never switches a mirror by itself.

## Authority and verification

Reviewed 2026-12-13. Ubuntu’s [Subiquity mirror selection](https://canonical-subiquity.readthedocs-hosted.com/en/latest/reference/autoinstall-reference.html#mirror-selection) and [APT implementation](https://github.com/canonical/subiquity/blob/main/subiquity/server/apt.py) inform the isolated check. Sentinel adds its own sampling, ranking, eligibility and age limits. Read [Ubuntu 24.04 apt-secure](https://manpages.ubuntu.com/manpages/noble/man8/apt-secure.8.html), [Debian 13 apt-secure](https://manpages.debian.org/trixie/apt/apt-secure.8.en.html), [APT configuration](https://manpages.debian.org/testing/apt/apt.conf.5.en.html) and [apt-get operations](https://manpages.debian.org/unstable/apt/apt-get.8.en.html). Recheck package behavior on each target before release.

Transfer measurements use the curl [write-out variables](https://curl.se/docs/manpage.html#-w), including `time_starttransfer` and `speed_download`. Resolver semantics follow [systemd 255 resolvectl](https://www.freedesktop.org/software/systemd/man/255/resolvectl.html) and [BIND 9 dig](https://bind9.readthedocs.io/en/latest/manpages.html#dig-dns-lookup-utility). Provider address references include [Cloudflare](https://developers.cloudflare.com/1.1.1.1/ip-addresses/), [Google](https://developers.google.com/speed/public-dns/docs/using/), [Quad9](https://docs.quad9.net/services/), [AdGuard](https://adguard-dns.io/en/public-dns.html), [DNS.SB](https://dns.sb/servers/) and [CleanBrowsing](https://cleanbrowsing.org/support/troubleshooting/firewall-dns-requirements).

Run `bash tests/check.sh` in a clean checkout. [Comparison tests](../tests/comparison.py) use simulated replies and archives with the bundled renderer. [Renderer and planner tests](../tests/guide.py) use pseudo-terminals, fixtures and mocked change boundaries. They cover both update answers, both languages, mobile and desktop dimensions, resize, cancellation and stale plan rejection. Live provider checks from Iran and other regions, a complete live combined run on disposable guests and physical client rendering still need independent verification before release.
