# Changelog

## 1.0.0-rc.1.3 · Live DNS and mirror comparisons

- Follow [live tables](docs/saffron.md#follow-a-live-test), inspect individual failures, stop a test, change filtering policy or retry with fresh consent.
- Distinguish recommendations, manual DNS choices and the active server configuration. Confirm staged selections and retain them on return. Unverified mirrors remain unavailable.
- Use the actual configured archive address for display, including HTTP. Comparisons still use HTTPS.

## 1.0.0-rc.1.2 · Saffron development preview

- Implement [eight-step guided setup](docs/saffron.md) with one bilingual terminal layout, opt-in DNS and archive comparisons, individual tools, swap detection and an editable review.
- Ask **Start system package updates?** with **Yes (recommended)** and **No, skip**. Separate upgrade consent from the index refresh needed for selected work.
- Move diagnostics to Troubleshooting and defer access and protection menus. Keep existing CLI commands and profile fields. RC.2 acceptance and publication are pending.

## 1.0.0-rc.1.1 · Development correction

- Refuse ambiguous swappiness files before changing the file or live value. Preserve marked files with extra lines, linked files and legacy unmarked settings. Test repeat application and restoration. The RC.1 signature applies only to its original bytes.

## 1.0.0-rc.1 · Review candidate

- Added [draft notes](docs/release-draft.md), read-only verification and an optional private installation procedure.
- Check candidate checksums in the documentation, verify repeatable builds, rehearse a 0.9.0 upgrade and prepare a signed provenance bundle on an accepted main push.
- The stable version and release tag need separate maintainer approval.

## 0.15.1 · Recovery language and contributor tests

- Preserved the selected language in administrative messages and generated SSH and firewall recovery helpers. Added wide-glyph review and contributor rollback tests.

## 0.15.0 · Recovery rehearsal

- Added [combined SSH and firewall tests](docs/testing.md#access-and-interruption-checks-for-015) on a disposable Ubuntu runner, with fresh login, timed recovery and reconnection.
- Tested interruption and insufficient storage during swap creation. Production timer settings remain unchanged.

## 0.14.0 · Development

- Added `--modules` and `--module ID`, a reviewed build manifest, a [contributor walkthrough](docs/modules.md) and a disposable sample module test.

## 0.13.0 · Profiles milestone

- Added `--profiles` and `--config FILE --export-profile NEWFILE`. Save package, tool, timezone and swappiness choices without copying sensitive settings. Numeric swappiness requires an additional interactive confirmation.
- Added private file and exclusion checks, a Persian keyboard test and profile export and replay in the Ubuntu matrix. Both milestones ship together in the 0.14 development build.

## 0.12.0 · Development

- Added operational Persian dialogs and translated confirmation text with a native UTF-8 renderer. Terminal commands, external output and unmatched text can still appear in English.
- Added a Korean starter catalog, [translator walkthrough](docs/translation.md) and tests for language selection, input safety, keyboard navigation and a read-only setup run.

## 0.11.0 · Shared interface milestone

- Routed operational dialogs through a common adapter, retained the selected main menu item and added per-account language preferences.
- Introduced data-only message catalogs and separated the privileged setup comparison from translated prose. Both UI milestones ship together in the 0.12 development build.

## 0.10.0 · Development

- Added contributor, translation, reporting and review guidance with a [repository controls guide](docs/repository-security.md).
- Expanded pull request testing to the full matrix and added a weekly run. Pinned checkout, added actionlint and zizmor, and made the acceptance job check all seven job groups.
- Added solo-maintainer ruleset definitions. Effective GitHub settings require separate verification.

## 0.9.0 · Release candidate

- Added `--self-test` for local checks without sudo, a network connection or package installation.
- Published a SHA-256 digest with the standalone script and added [step-by-step checks](docs/testing.md) for live servers and disposable VMs.
- Expanded [compatibility testing](docs/compatibility.md) to Ubuntu 22.04, 24.04 and 26.04 VMs and Debian 12 and 13 containers on AMD64 and ARM64.
- Added a manual GitHub Actions run and an isolated Ubuntu 24.04 reboot test for swap and swappiness.

## 0.8.0 · Preview

- Added `--config-example` and a validated [INI profile](config/example.ini) for packages, tool groups and timezone.
- Added read-only config previews and `--setup --dry-run`. Neither mode bootstraps Whiptail.
- Added explicit `--unattended` application with noninteractive APT, tool verification and a shared lock that guards against changed plans.
- Tested the wizard and profile together, including invalid input, partial setup failures, real timezone changes and repeat runs on Ubuntu 24.04. See the [automation guide](docs/automation.md).
- Recorded successful user testing of the native Persian display on Android.

## 0.7.0 · Preview

- Fixed reversed Persian labels on clients that already reorder text by sending logical UTF-8 directly. Keep `--persian-whiptail` for the older rendering path.
- Added local `--pulse`, `--weekly-report` and `--audit` with bounded package history and a redacted summary of existing Lynis results.
- Added `--logs` and reviewed `--restore` for eligible sysctl transactions with checksums and change detection.
- Tested keyboard navigation, backup integrity, live-value mismatches, failed restore writes and TCP recovery in a private network namespace.

## 0.6.0 · Preview

- Added `--network-info` and `--network` for local inspection, supported TCP defaults and queue choices with verification and error recovery.
- Added `--benchmark` with six opt-in tests, resource limits and prompts for external destinations.
- Added a read-only `--persian-preview` menu with a plain-text fallback and [font guidance](docs/persian.md).
- Added offline diagnostic fixtures, network transaction tests and two terminal sizes for the Persian sample.

## 0.5.0 · Preview

- Added `--firewall` for UFW activation, IP and CIDR rules, Docker publication checks and timed trials with fresh SSH confirmation.
- Added `--fail2ban` for a journal-backed SSH jail with configurable retry limits, ban duration and trusted addresses.
- Added `--security` for AppArmor and service status, a reviewed kernel baseline, daily unattended upgrades and an update simulation.
- Added shared access locking, a warning for SSH jail port mismatches and [recovery instructions](docs/security.md).
- Added private namespace tests for live UFW and Fail2Ban plus a fixture for kernel write failure and recovery.

## 0.4.0 · Preview

- Added `--ssh` and menu entry 8 for local sudo accounts, public key installation and SSH access trials.
- Review SHA256 fingerprints for pasted keys, local authorized keys and GitHub profile keys. Skip restricted entries and duplicates.
- Support optional TOTP alongside the key and PAM password, SSH port migration and an opt-in UFW allowance.
- Require a new SSH session and sudo to confirm. Arm a five-minute systemd recovery timer before changing access.
- Test loopback SSH confirmation, session age, port changes and recovery in isolation. See [SSH limits and recovery](docs/ssh.md).

## 0.3.0 · Preview

- Added `--swap`, `--dns` and `--mirrors` with independent review and confirmation.
- Preserve existing swap, compare DNS replies and validate signed mirror samples before selection.
- Back up affected settings and attempt recovery when a maintenance operation fails.
- Added fixture tests for swap replacement, DNS lookup failure and APT refresh failure.

## 0.2.1 · Preview

- Install missing Whiptail automatically on first interactive launch. Plain-text commands stay read-only.

## 0.2.0 · Preview

- Added guided package and timezone setup via the menu and `--setup`.
- Added opt-in package groups, a plan review and a default-No confirmation.
- Added timezone backups, interactive tzdata selection and validation of named zones.
- Tested skipped steps, declined approval and simulated package failures.

## 0.1.0 · Preview

- Introduced the standalone Bash build, system inspection and narrow-screen Whiptail menu.
- Added syntax, ShellCheck, reproducible build and terminal checks.
