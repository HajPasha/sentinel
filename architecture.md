# Sentinel architecture and roadmap

[Project overview](README.md) · Design and review criteria · Target release **v1.0.0**

This document records the intended behavior and review criteria. The tree below describes the planned repository. Mark a milestone complete only when its implementation and test evidence are available.

## Implementation status

**v0.9.0 is the original compatibility baseline.** The first nine milestones are preserved below. The revised path to stable includes six development milestones, a release rehearsal and a dedicated UI redesign candidate. See the [release checklist](docs/release-review.md) for evidence and outstanding work. A roadmap entry alone makes no support guarantee.

The [guided setup and INI paths](docs/automation.md) share a planner for APT actions, tool groups and timezone decisions. Profiles default to preview. A change requires explicit unattended mode or interactive approval. A second check compares the plan inside the shared lock. The installer sends validated values to a fixed worker as positional arguments. SSH and firewall trials remain interactive.

Tests compare all 15 package and tool choices, simulate APT and verification failures and check dry runs without Whiptail. The [platform report](docs/compatibility.md) records real profile application and repeat runs on six Ubuntu VMs, with separate container coverage for Debian. The [testing guide](docs/testing.md) includes the pinned download, SHA-256 verification and a read-only self-test.

The eighth menu entry handles [SSH accounts, keys and timed trials](docs/ssh.md). The SSH guard uses a separate lock and root-only recovery helpers. It checks the sudo identity, the age of a root-owned OpenSSH session process and the local TCP port before committing a policy. The recovery test uses a separate localhost daemon and shortens the timer to 15 seconds on Ubuntu CI. Live TOTP enrollment and SSH socket activation still require VM coverage.

Entries 9 and 10 cover [firewall trials and host security](docs/security.md). SSH and firewall changes share an access lock and check for outstanding trials. The firewall timer is independent of the original terminal. Kernel, unattended-upgrade and Fail2Ban settings use the shared configuration backup mechanism.

Ubuntu CI applies UFW rules to a private network namespace, tests restore helpers, exercises an isolated Fail2Ban process and checks the APT configuration parser. Firewall-specific scheduling and SSH confirmation are simulated in this test. The loopback SSH job separately exercises the real login and timer mechanisms. Kernel writes and APT timer activation are simulated. Test the combined workflow and reboot persistence on disposable targets before production use.

Entry 11 handles [network defaults and bounded tests](docs/network.md). The direct report is local and unprivileged. TCP and queue transactions share the kernel rollback path. Fixtures cover module approval, changed state, verification failure, resource limits and unavailable controls. The Ubuntu integration job exercises a separate network namespace when CUBIC is registered. BBR module loading, real queue changes and reboot persistence still need VM tests.

Entry 12 covers [local Pulse and Lynis reports, private transaction history and scoped recovery](docs/audit.md). On-demand Pulse reads local state and dpkg history. Scheduled reports, login integration and advisory feeds remain proposals. Recovery checks the manifest, pre-change copies, live values and post-change checksums for single-file sysctl changes. Ubuntu CI exercises a TCP change and restore in a private network namespace. Offline fixtures cover drift, recovery after failed writes and redacted report output.

The [shared dialog layer](docs/translation.md) supports operational Persian menus and per-account language selection. The [Persian display preview](docs/persian.md) exercises static labels only. The current English UI uses Whiptail. Persian uses native logical-order Unicode. The [UI redesign](docs/ui-redesign.md) will remove this language-dependent layout split. The terminal client controls fonts. Native mode was confirmed on one Android SSH client. The preview has no task dispatch or package installation.

Guided setup handles packages and timezone. Swap, DNS and mirror changes run independently. The larger menu below remains the target. Shared lock, file backup and error recovery code for these three maintenance modules lives in `src/core/changes.sh`. Tests use real terminal dialogs and simulated system changes. Additional VM validation and recovery support for other configuration types remain pending.

[Portable profiles](docs/automation.md) can save setup selections and a separately confirmed swappiness choice. The [module manifest](src/modules.json) drives a fixed dispatcher. Read the [module guide](docs/modules.md) before registering a contribution.

## User experience

The opening screen shows the operating system, architecture, virtualization, memory, swap, storage and timezone. Give users separate choices for fresh setup and maintenance. Both workflows inspect existing state. A fresh setup never authorizes wiping server data.

Pending design approval, use the [same screen model](docs/ui-redesign.md) across terminal sizes and languages. Select layout by available space and terminal capabilities. Include text labels for every status. Adapt to narrow SSH terminals, handle Back, Skip and Cancel, and explain how to install missing prerequisites before requesting any changes. Keep prompts attached to the controlling terminal even when the script is downloaded with curl.

| Menu | Entry |
| --- | --- |
| 01–02 | Guided setup · Custom installation |
| 03–05 | System information · Updates and packages · Region and timezone |
| 06–08 | Users and SSH · Firewall and intrusion prevention · Basic hardening |
| 09–11 | DNS and mirrors · Swap and memory · Network optimization |
| 12–14 | Logging and monitoring · Benchmarks and diagnostics · Security audit |
| 15–16 | Backup and restore · Sentinel settings and updates |
| 00 | Exit |

## Proposed repository layout

```text
sentinel/
├── .github/
│   ├── workflows/
│   │   ├── lint.yml
│   │   ├── test.yml
│   │   └── release.yml
│   └── ISSUE_TEMPLATE/
├── src/
│   ├── main.sh
│   ├── core/
│   │   ├── ui.sh
│   │   ├── config.sh
│   │   ├── changes.sh
│   │   ├── recovery.sh
│   │   ├── protection.sh
│   │   ├── ssh-guard.sh
│   │   ├── self-test.sh
│   │   ├── detection.sh
│   │   ├── validation.sh
│   │   ├── logging.sh
│   │   ├── backup.sh
│   │   └── rollback.sh
│   ├── modules/
│   │   ├── system.sh
│   │   ├── packages.sh
│   │   ├── timezone.sh
│   │   ├── users.sh
│   │   ├── ssh.sh
│   │   ├── firewall.sh
│   │   ├── fail2ban.sh
│   │   ├── security.sh
│   │   ├── mirrors.sh
│   │   ├── dns.sh
│   │   ├── swap.sh
│   │   ├── network.sh
│   │   ├── diagnostics.sh
│   │   └── audit.sh
│   └── locales/
│       ├── en.sh
│       └── fa.sh
├── config/
│   └── example.ini
├── scripts/
│   └── build.sh
├── tests/
├── docs/
├── dist/
│   ├── SHA256SUMS
│   └── sentinel.sh
├── architecture.md
├── README.md
├── CHANGELOG.md
├── CONTRIBUTING.md
├── SECURITY.md
├── LICENSE
└── VERSION
```

## Execution model

1. **Inspect.** Detect capabilities and read current settings. Report unsupported environments before making changes.
2. **Plan.** Convert either interactive choices or validated INI values into the same list of operations. Reject unknown keys, invalid values and unsafe combinations. Never source the INI file or pass its contents to `eval`.
3. **Review.** Show current and proposed values, prerequisites, resource costs and recovery limits. Dry runs stop here. Unattended mode must stop if required input is missing.
4. **Apply.** Prevent overlapping runs. Store affected configurations and a manifest in a root-only directory under `/var/backups/sentinel/`. Preserve file ownership and permissions. Skip already satisfied operations.
5. **Verify.** Check effective settings and service health. Restore supported changes on failure and clearly identify anything requiring manual recovery. A configuration backup cannot reverse a package upgrade.
6. **Report.** Record changes, warnings, failures and pending reboots. Exclude credentials, enrollment secrets and recovery codes. Ask before permanent installation or reboot.

## Decisions that protect remote access

- Compare proposed SSH settings with the effective configuration, including drop-ins, cloud-init and socket activation. Preserve the old access path during testing.
- Show imported public key fingerprints for approval. Verify the alternate administrator has sudo access. Never request private keys.
- Make TOTP enrollment optional. Require a verified second login with the intended authentication method before retiring existing access.
- Arm a five-minute rollback independent of the current shell before changing SSH or firewall access. Refuse the change if the rollback cannot be scheduled. Validate SSH syntax before reload.
- Confirm from a new session using the intended account and port. On timeout, restore the saved SSH and firewall configuration and verify recovery. Explain that provider firewall changes are outside Sentinel’s control.
- Defer access changes that require human confirmation in unattended mode. Never assume a successful reload proves remote login works.

## Regional settings and diagnostics

Ask for the region. Avoid automatic IP geolocation and telemetry. Offer interactive timezone selection with `dpkg-reconfigure tzdata`, a manual zone, UTC, Asia/Tehran or the existing setting. Report time synchronization separately.

For every configured mirror candidate, check availability and measure speed with bounded downloads. Show failures and skipped measurements. Check release, architecture, metadata freshness and APT signature verification before recommending a mirror. Keep security repositories intact and preserve the original source files for recovery. Let the user decide whether to switch.

Keep CPU, RAM, disk, bandwidth, latency and DNS benchmarks opt-in. Show expected resource use and destinations before testing. Restrict performance tuning to supported kernel features. Exclude third-party kernels and GRUB tuning from the basic release.

## Distribution and CLI

Maintain the modules under `src/`. Generate a single standalone Bash script from them with `scripts/build.sh`. Publish versioned artifacts with checksums and signatures. Document download and verification before privileged execution. Offer permanent installation as an explicit choice.

The CLI groups below include both available and proposed options. Use `--help` to see the commands in the current build.

| Purpose | Proposed options |
| --- | --- |
| Navigation | `--help`, `--version`, `--self-test`, `--info`, `--setup`, `--maintain` |
| Specific tasks | `--audit`, `--swap`, `--ssh`, `--mirrors`, `--benchmark` |
| Maintenance | `--backup`, `--restore`, `--update` |
| Automation | `--config-example`, `--config FILE`, `--dry-run`, `--unattended` |

## Release roadmap

### Delivered through v0.9.0

See the [changelog](CHANGELOG.md) for delivered scope and the [compatibility report](docs/compatibility.md) for test boundaries.

| Target | Deliverable | Review checkpoint |
| --- | --- | --- |
| v0.1.0 | Core, detection, Whiptail and build | Standalone menu works in a narrow terminal and exits cleanly |
| v0.2.0 | Packages, system preparation and timezone | A repeat run preserves the selected settings |
| v0.3.0 | Swap, DNS and regional mirrors | Existing swap survives and invalid mirrors are rejected |
| v0.4.0 | Users, SSH, TOTP and rollback | Verify successful confirmation and forced timeout over real SSH |
| v0.5.0 | Firewall, Fail2Ban and basic hardening | Existing rules survive and SSH remains reachable |
| v0.6.0 | Network tuning and diagnostics | Unsupported options are skipped and tests respect limits |
| v0.7.0 | Audit, logging and recovery | Restore configuration from a manifest and check log redaction |
| v0.8.0 | CLI and unattended operation | Interactive and INI plans agree, dry runs leave settings unchanged |
| v0.9.0 | Release candidate | Publish platform test results and outstanding limitations |

### Path to stable

These are development targets. Record the change, primary sources, tests, recovery instructions and limitations for each step using the [evidence standard](docs/evidence.md). Keep the standalone installer usable without a source checkout.

| Target | Deliverable | Review checkpoint |
| --- | --- | --- |
| v0.10.0 | Repository security and contribution process | Enforce critical checks, isolate untrusted builds from release credentials, pin actions, document private reporting and provide issue, PR and translation guidance |
| v0.11.0 | Shared UI and internationalization | Use stable action IDs, data-only catalogs, English fallback, shared navigation and saved preferences. Compare structured plans independently of displayed text |
| v0.12.0 | Persian workflows and community translation | Verify operational dialogs, warnings, confirmations and recovery in Persian and English. Validate placeholders, RTL, wide glyphs and mobile navigation. Provide a Korean starter catalog and contributor walkthrough |
| v0.13.0 | Profiles and recovery | Save, load, compare and preview versioned choices. Preserve legacy profiles. Exclude secrets, keep access changes interactive and separate machine-specific restore data from portable preferences |
| v0.14.0 | Module framework | Register reviewed modules at build time. Test a contributor example through discovery, planning, validation, execution, verification, status and applicable rollback. Keep external code loading out of the privileged path |
| v0.15.0 | Compatibility and recovery | Repeat the platform matrix, test interrupted and failed changes, remote access recovery, swap through reboot and profile replay. Publish the exact scope, failures and unsupported configurations |
| v1.0.0-rc.1 | Release rehearsal | Rebuild from a clean checkout, verify candidate signatures, attestations and checksums, test a documented install and recovery on disposable VMs, and record unresolved issues |
| v1.0.0-rc.1.1 | Swappiness correction | [Protect unmarked files](docs/swap.md#existing-swappiness-files) and verify recovery. Development snapshot only |
| **v1.0.0-rc.2** | **[UI redesign](docs/ui-redesign.md)** | Approve the [storyboard](docs/ui-storyboard.html) first. Extend Guided setup beyond three questions, unify navigation and state across locales, test resize and plain mode, and verify Persian on Bitvise and Android. Complete the terminal matrix before resuming the final review |
| v1.0.0 | Stable release | Review the [release evidence](docs/release-review.md), obtain explicit maintainer approval, verify the final versioned bytes and provenance, then publish and check the download |

### After stable

| Target | Scope |
| --- | --- |
| v1.1.0 | Extend [Pulse](https://github.com/HajPasha/sentinel/pull/1) with opt-in cached login summaries, scheduled refresh and vendor advisory matching. Preserve offline operation and keep network requests out of login |
| v1.2.0 | Sentinel Doctor, explainable local checks and configuration drift reports with user-approved corrections |
| Future proposals | Offline bundles, optional regional sources, Docker, applications, advanced profiles and isolated extensions. Review each separately before enabling it |

Use local processing by default. Document external contacts and obtain consent before optional downloads or diagnostics. Keep telemetry off. Preserve attribution for contributors, translators and upstream projects.

## Test and review policy

Run Bash syntax checks, ShellCheck and regression tests on source modules and the generated script. Exercise malformed configuration, interrupted execution, low disk space, missing dependencies and repeat runs. Test changes to SSH, networking, swap and boot persistence on disposable virtual machines with console access.

Track Ubuntu 22.04, 24.04 and 26.04 LTS and Debian 12 and 13 separately on AMD64 and ARM64. Record untested combinations explicitly. Update this document alongside changes to the design, default behavior or release scope.
