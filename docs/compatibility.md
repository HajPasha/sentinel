# Sentinel compatibility results

## 0.15.0 verification

[Commit](https://github.com/HajPasha/sentinel/commit/3daa7eb9122b0bd711b74787536dba2ab983a749) · [Workflow run](https://github.com/HajPasha/sentinel/actions/runs/49033791946)

| Distribution | AMD64 | ARM64 | Scenario |
| --- | --- | --- | --- |
| Ubuntu 22.04 | [Pass](https://github.com/HajPasha/sentinel/actions/runs/49033791946/job/150823727901) | [Pass](https://github.com/HajPasha/sentinel/actions/runs/49033791946/job/150823727896) | Disposable VM, export, preview, install, timezone, repeat |
| Ubuntu 24.04 | [Pass](https://github.com/HajPasha/sentinel/actions/runs/49033791946/job/150823727892) | [Pass](https://github.com/HajPasha/sentinel/actions/runs/49033791946/job/150823727758) | Disposable VM, export, preview, install, timezone, repeat |
| Ubuntu 26.04 | [Pass](https://github.com/HajPasha/sentinel/actions/runs/49033791946/job/150823728055) | [Pass](https://github.com/HajPasha/sentinel/actions/runs/49033791946/job/150823728149) | Disposable VM, export, preview, install, timezone, repeat |
| Debian 12 | [Pass](https://github.com/HajPasha/sentinel/actions/runs/49033791946/job/150823727860) | [Pass](https://github.com/HajPasha/sentinel/actions/runs/49033791946/job/150823728032) | Unprivileged tests inside a slim container |
| Debian 13 | [Pass](https://github.com/HajPasha/sentinel/actions/runs/49033791946/job/150823727784) | [Pass](https://github.com/HajPasha/sentinel/actions/runs/49033791946/job/150823727799) | Unprivileged tests inside a slim container |

| Additional checks | Result |
| --- | --- |
| ShellCheck, rebuild and regression suite | [Pass](https://github.com/HajPasha/sentinel/actions/runs/49033791946/job/150823727851) |
| actionlint and zizmor | [Pass](https://github.com/HajPasha/sentinel/actions/runs/49033791946/job/150823727873) |
| Separate sshd, fresh login, listener migration and rollback | [Pass](https://github.com/HajPasha/sentinel/actions/runs/49033791946/job/150823727489) |
| Isolated UFW, Fail2Ban, TCP setting, fresh SSH login and timer | [Pass](https://github.com/HajPasha/sentinel/actions/runs/49033791946/job/150823728046) |
| Offline 2 GiB Ubuntu 24.04 AMD64 VM, reboot and recovery | [Pass](https://github.com/HajPasha/sentinel/actions/runs/49033791946/job/150823728106) |
| All seven groups | [Pass](https://github.com/HajPasha/sentinel/actions/runs/49033791946/job/150825675517) |

This PR run includes both the [combined access trial](testing.md#access-and-interruption-checks-for-015) and the separate listener migration scenario. The combined test uses private namespaces and a shortened timer. Identical profile bytes were checked against the shared fixture across all six Ubuntu jobs. Debian host changes, live provider firewalls, interactive OTP and full device coverage remain open. See below for earlier results and limits.

## Historical 0.9.0 reference


[Testing guide](testing.md) · [Roadmap](../architecture.md#release-roadmap) · [Candidate run](https://github.com/HajPasha/sentinel/actions/runs/49003499439)

The [tested build](https://github.com/HajPasha/sentinel/commit/61365c3923723a3e65e3af79523779a36c2a1db0) ran on 12 December 2026. Each link below opens the relevant job. A pass applies only to the scenario described.

| Distribution | AMD64 | ARM64 | Environment |
| --- | --- | --- | --- |
| Ubuntu 22.04.5 LTS | [Pass](https://github.com/HajPasha/sentinel/actions/runs/49003499439/job/150725531520) | [Pass](https://github.com/HajPasha/sentinel/actions/runs/49003499439/job/150725531542) | Setup on disposable VMs |
| Ubuntu 24.04.5 LTS | [Pass](https://github.com/HajPasha/sentinel/actions/runs/49003499439/job/150725531576) | [Pass](https://github.com/HajPasha/sentinel/actions/runs/49003499439/job/150725531624) | Setup on disposable VMs |
| Ubuntu 26.04.1 LTS | [Pass](https://github.com/HajPasha/sentinel/actions/runs/49003499439/job/150725531550) | [Pass](https://github.com/HajPasha/sentinel/actions/runs/49003499439/job/150725531486) | Setup on disposable VMs |
| Debian 12.15 | [Pass](https://github.com/HajPasha/sentinel/actions/runs/49003499439/job/150725531527) | [Pass](https://github.com/HajPasha/sentinel/actions/runs/49003499439/job/150725531455) | Unprivileged tests in slim containers |
| Debian 13.8 | [Pass](https://github.com/HajPasha/sentinel/actions/runs/49003499439/job/150725531518) | [Pass](https://github.com/HajPasha/sentinel/actions/runs/49003499439/job/150725531534) | Unprivileged tests in slim containers |

All ten jobs verified the standalone checksum and ran the local self-test. On Ubuntu, each dry run preserved the timezone link, dpkg status digest and timezone backup list. Applying the admin profile installed the missing tool `ncdu`, verified all four tools, saved the previous localtime and selected `Asia/Tehran`. A second application reported `No changes needed.` and preserved the same three observations.

On Debian, the tests ran the CLI, configuration validation, menu navigation, maintenance and audit fixtures as an unprivileged user. The containers shared an Ubuntu kernel. Full Debian boot, package changes through Sentinel and systemd recovery remain untested.

## Additional tests

The reboot, SSH and host protection scenarios used Ubuntu 24.04 AMD64. The regression suite used the GitHub-hosted Ubuntu default runner.

- [2 GiB reboot test](https://github.com/HajPasha/sentinel/actions/runs/49003499439/job/150725531454) — A separate QEMU guest used an Ubuntu cloud image after verification of its signature and checksum with no network adapter. The test exercised the bundled transaction functions. It activated a root-owned 2048 MiB swap file with mode 0600 and set swappiness to 20. After a boot ID change, both persisted. Resizing to 512 MiB and removing the file restored the original fstab bytes and active swap list. The recovery transaction restored the previous swappiness.
- [SSH recovery](https://github.com/HajPasha/sentinel/actions/runs/49003499439/job/150725531545) — A separate loopback daemon exercised a fresh login, rejection of a stale session, port migration and rollback with a shortened 15-second systemd timer.
- [Host protection](https://github.com/HajPasha/sentinel/actions/runs/49003499439/job/150725531540) — Private namespaces isolated UFW changes and recovery, a Fail2Ban jail and a TCP default change and restore. The test parsed APT settings. Firewall-specific scheduling and SSH confirmation were simulated.
- [Regression suite](https://github.com/HajPasha/sentinel/actions/runs/49003499439/job/150725531164) — Build reproducibility, ShellCheck, CLI and keyboard tests, wizard and profile agreement, backup validation and simulated failure cases.

### Reboot test repeatability

A [repeat run](https://github.com/HajPasha/sentinel/actions/runs/49004205578/job/150727802010) confirmed persistence but timed out after starting removal. The original log did not establish the cause. The [instrumented repeat](https://github.com/HajPasha/sentinel/actions/runs/49005319548/job/150731414162) used a dedicated serial port, captured recovery candidates synchronously and passed all five checkpoints with the same installer bytes. Keep monitoring repeated boots. Treat a missing checkpoint as a failed run.

## Limits before stable release

Swap across reboot has coverage only on the Ubuntu 24.04 AMD64 guest. Additional work includes live DNS and mirror changes, BBR and queue persistence, SSH socket activation, TOTP enrollment and remote access through a provider firewall. A local pass cannot guarantee that you will retain remote access. Use a disposable clone, console and snapshot for those scenarios. Artifact signing and stable release verification remain open.
