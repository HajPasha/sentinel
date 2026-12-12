# Network defaults and diagnostics

[Project overview](../README.md) · [Roadmap](../architecture.md#release-roadmap)

## Inspect first

Run `bash sentinel.sh --network-info` to see the current TCP default, registered algorithms, default queue, links, default routes and active queues. This works without Whiptail or sudo. The report uses local commands only. Redact network details before sharing it.

Use menu **11** or `bash sentinel.sh --network` to choose one action. Missing or restricted settings are skipped. The default choice keeps the existing value.

| Choice | Effect |
| --- | --- |
| TCP / BBR | Choose BBR or CUBIC for new connections where supported. Existing sockets may retain earlier settings. |
| Default queue | Choose fq or fq_codel for newly created queues. Existing queues remain in place. Some virtual devices ignore the default. |
| Diagnostics | Review one small test before deciding whether to run it. |

Sentinel looks for registered algorithms, queue information and installed modules. Selecting a module that needs loading adds a module load to the review. Module availability cannot guarantee permission to apply a sysctl. Restricted containers and read-only sysctls may prevent changes. No third-party kernel, GRUB edits, link resets or replacements of active queues are involved.

## Verify and recover

Record the current values before tuning. Test on a disposable VM first. A setting that helps one workload may slow another. Compare the same workload before and after each change.

After confirmation Sentinel rechecks the current default and module state, backs up the affected file and verifies the live value before saving it in `/etc/sysctl.d/99-zz-sentinel-tcp.conf` or `/etc/sysctl.d/99-zz-sentinel-queue.conf`. It refuses unmanaged files. On failure it attempts to restore the previous file and value. Loaded modules remain in memory.

Use the menu to switch back to a supported prior default. For exact restoration, inspect the matching `/var/backups/sentinel/*-network.*/` directory. Check its timestamp, `status`, `manifest` and `revert`. With administrator privileges, restore the numbered copy to the path in the manifest, or remove only the unchanged Sentinel file if the original was absent. Review the saved key and value in `revert` before applying that individual setting with `sysctl -w`. Check with `--network-info` now and after the next planned reboot. Other configuration files and module availability can affect boot behavior.

## Small performance samples

Open `bash sentinel.sh --benchmark`. Each run requires a separate confirmation that defaults to No. Only the interactive interface may bootstrap Whiptail. Probes run as the invoking user, require `timeout` and use system Python 3 or `ping`. Each test has a ten-second timeout with one extra second before forced termination. Avoid testing during peak load.

| Test | Work or destination |
| --- | --- |
| CPU | Hash a 1 MiB block 64 times on one thread. |
| RAM | Copy 8 MiB 16 times using two buffers. |
| Disk | Write and sync 16 MiB in a temporary file under `/var/tmp` with at least 128 MiB free. |
| Latency | Send at most four ICMP echo requests to 1.1.1.1. Lost replies can reflect filtering. |
| DNS | Time a system lookup of example.org. Cached answers may be included. |
| HTTPS | Request a 1 MiB sample once from [Cloudflare](https://speed.cloudflare.com/). TLS and DNS setup count toward elapsed time. Redirects fail the test. |

Network destinations can see the source address. Protocol overhead adds traffic beyond the body. Samples include cache, virtualization and scheduling effects. Use them for a quick comparison. They cannot establish sustained bandwidth, storage durability or network quality by themselves.

## References

- [Linux TCP congestion control](https://docs.kernel.org/networking/ip-sysctl.html)
- [Linux queue defaults](https://docs.kernel.org/admin-guide/sysctl/net.html)
