# Sentinel

**Guided setup and maintenance for Ubuntu and Debian servers.**

Sentinel is a Bash toolkit in development for people who administer Linux servers over SSH. It will walk you through each change, show what will happen before you approve it, and help you keep a working way back into your server.

> **[1.0.0-rc.1 review draft](docs/release-draft.md)** · [Platform results and limitations](docs/compatibility.md) · [Testing guide](docs/testing.md)
>
> The [revised roadmap](architecture.md#release-roadmap) tracks the work remaining before v1.0.0. See the [release checklist](docs/release-review.md) and [documentation standard](docs/evidence.md). Use disposable VMs for changes until you have tested your configuration and recovery path.

[Operator’s guide and official references](docs/operations.md) · [Contribute](CONTRIBUTING.md) · [Report a security issue](SECURITY.md) · [Repository safeguards](docs/repository-security.md)

**Swappiness correction in 1.0.0-rc.1.1.** The signed RC.1 download below predates a guard against replacing locally edited settings. Use it for read-only tests only. See [the corrected behavior and older files](docs/swap.md#existing-swappiness-files). The correction is a development build. Keep stable publication on hold.

**Next candidate · [UI redesign](docs/ui-redesign.md)** — Compare [adaptive layouts](docs/ui-layouts.png) and [six palettes](docs/ui-palettes.png), or download the [offline storyboard](docs/ui-storyboard.html) and try resizing a terminal in your browser. The current guided wizard still asks about APT, optional tools and timezone. The expanded walkthrough is a proposal. Final review is paused while we choose the interface.

## Test your server

For the historical build, see [candidate verification](docs/release-draft.md). Check the linked run and read the [known limitations](docs/release-review.md) first. No stable release has been approved.

As a regular user, download the pinned 1.0.0-rc.1 script to a new directory and check its SHA-256 before running the local self-test. This quick check covers the digest. The draft also explains how to verify the signer and source. See [the testing guide](docs/testing.md#on-an-existing-server) for expected results and setup previews.

```bash
(
  set -eu
  work=$(mktemp -d)
  cd "$work"
  printf 'Private test directory: %s\n' "$work"
  curl -fsSL https://raw.githubusercontent.com/HajPasha/sentinel/3275e398ac2c191073232221c837df9d4e916b22/dist/sentinel.sh -o sentinel.sh
  echo '28d57ac33b48a9170b7f55553d9978194144025c64d1c4cd4849e8e3674fe832  sentinel.sh' | sha256sum -c -
  bash sentinel.sh --self-test
)
```

The self-test checks the platform, local tools, memory, swap, free disk space and the setup planner. Read any notes even when the checks pass. For a fuller inventory including the hostname, open the printed directory and run `bash sentinel.sh --info`. To run the full integration suite without a spare VPS, use [Actions → Check Sentinel → Run workflow](https://github.com/HajPasha/sentinel/actions/workflows/test.yml) on this repository with write access.

For the interactive menu, run `bash sentinel.sh` in a terminal. On Debian and Ubuntu the first English interactive run automatically refreshes APT and installs Whiptail if missing. It uses sudo when needed. Read-only reports and dry runs skip package installation. Use the arrow keys to select a page, Enter to open it and Tab to move to Back or Exit. The minimum terminal size is 36 columns by 14 rows. Small screens show the summary across three pages.

| View | What it shows |
| --- | --- |
| System overview | Hostname, OS, kernel, CPU, virtualization and timezone |
| Memory and disk | Total and available RAM, swap and root filesystem space |
| Setup checks | Platform target, reboot marker, SSH service and socket, UFW package and Docker client |

An installed package does not establish that its service is active. The checks do not determine public reachability. In containers, some metrics may describe the host.

## Development features

The candidate includes these features. To test a newer change, review the checkout, verify the [build](#development) and run the generated script from `dist/`.

- **Profiles** (item 14, `--profiles`) can save and compare portable setup choices. See [the profile guide](docs/automation.md#portable-profiles-in-development-builds-from-013).
- **Modules** are registered at build time. List them with `--modules`. Try `--module pulse` or [build a sample contribution](docs/modules.md).
- **Language** (item 13) saves an account preference. Use `--lang fa` before an interactive command to try Persian for one session.

## Preview or automate setup

Use `bash sentinel.sh --setup --dry-run` to walk through setup without applying changes. Whiptail must already be installed for this preview.

For a text preview, start in a trusted directory with a new filename. The embedded template keeps current settings.

```bash
(umask 077; set -C; bash sentinel.sh --config-example > sentinel.ini)
bash sentinel.sh --config sentinel.ini --dry-run
```

Edit `sentinel.ini` to choose APT maintenance, a tool group and a timezone. Review the plan again before applying it with `sudo bash sentinel.sh --config sentinel.ini --unattended`. Without `--unattended`, a config file only displays the plan. SSH and firewall changes remain interactive.

[Automation guide and exit codes](docs/automation.md) · [Example INI](config/example.ini)

## Network and diagnostics

Use **11 · Network** to review TCP and queue defaults, including BBR where available. Start with `bash sentinel.sh --network-info` for a local report without sudo. Use `bash sentinel.sh --benchmark` for individual CPU, RAM, disk, latency, DNS or download samples. Each test shows its cost and destination before approval.

[Network controls, limits and recovery](docs/network.md)

## Audit and recovery

Open **12 · Audit + recovery** or use `bash sentinel.sh --pulse` for local health and weekly package activity. Run `bash sentinel.sh --audit` to include readable Lynis results. The reports run on demand. No login hook or advisory feeds are enabled.

Use `--logs` to inspect private transaction history. The `--restore` wizard supports verified v0.7+ changes to swappiness, kernel hardening, TCP and default queues. Review the [scope and recovery limits](docs/audit.md) before restoring.

## Languages and Persian support

Try `bash sentinel.sh --persian-preview` to check Persian text in your terminal without making changes or installing packages. This mode lets your SSH client render right-to-left text. If your client needs pre-shaped letters, try `--persian-whiptail`. For the working Persian interface use `bash sentinel.sh --lang fa`. Menu 13 saves your language. Try `bash sentinel.sh --lang fa --setup --dry-run` for a read-only walkthrough. See [the translation guide and Korean starter catalog](docs/translation.md).

[راهنمای نمایش فارسی و انتخاب قلم](docs/persian.md)

## Guided setup

Select **4 · Guided setup** or run `bash sentinel.sh --setup`. Start as your regular user. Sentinel uses sudo for approved administrative commands when needed.

1. Keep packages unchanged, refresh APT indexes, or refresh and run a conservative upgrade. No automatic removals or reboots.
2. Skip optional tools or choose essential, administration or networking tools. Missing tools trigger an index refresh. Review the exact package names before approval.
3. Keep the current timezone, choose UTC or Asia/Tehran, enter an IANA zone, or open the distribution’s `dpkg-reconfigure tzdata` wizard after approval. Changes require a working systemd time service.
4. Read the plan and press Tab to reach Next. The final confirmation defaults to **No**. Skipping everything requires no privileges.

Timezone changes save the previous localtime and optional timezone file under a private `/var/backups/sentinel-time.*` directory. To revert a zone, select the previous zone in setup. Package operations can restart services. Sentinel cannot undo a package upgrade. On failure, review completed steps before retrying. The package and timezone wizard does not roll back automatically.

## SSH access

Select **8 · SSH access** or run `bash sentinel.sh --ssh`. Prepare a non-root administrator, import one verified SSH public key from a paste, a local account or GitHub, and review the SSH trial. Account and key changes are independent of trial rollback.

**Keep your existing connection and provider console available.** The trial requires a fresh direct SSH login and sudo confirmation within five minutes. Confirmation disables root SSH and password-only logins server-wide. Optional TOTP adds a second prompt alongside the normal PAM password for the chosen key holder. The rollback timer does not survive a reboot.

[Read the complete SSH trial and recovery guide before applying changes](docs/ssh.md).

## Firewall and host protection

| Menu | Command | Start here |
| --- | --- | --- |
| 9 · Firewall | `bash sentinel.sh --firewall` | Inspect UFW and Docker publications before changing any rules. |
| 10 · Security | `bash sentinel.sh --security` | Read the status report and AppArmor counts. Review individual kernel and APT settings. |
| Security → Fail2Ban SSH | `bash sentinel.sh --fail2ban` | Configure retry and ban limits, the detected SSH port and trusted IP exclusions. |

**Keep your existing session and provider console available.** UFW activation can interrupt connections and block services. Every firewall change needs confirmation from a new SSH session within five minutes. The rollback timer does not survive a reboot. Adding a trusted source does not remove existing broader rules. Published container ports can bypass UFW.

[Read the firewall, Fail2Ban and recovery guide](docs/security.md)

## Maintenance tools

These run individually from the menu or via the following flags. They are separate from the package and timezone wizard.

| Menu | Command | Scope |
| --- | --- | --- |
| 5 | `bash sentinel.sh --swap` | View swap, create or resize a managed file, remove it or set swappiness |
| 6 | `bash sentinel.sh --dns` | Compare DNS response times, test a custom IPv4 resolver or remove the Sentinel override |
| 7 | `bash sentinel.sh --mirrors` | Compare signed archive metadata for international mirrors, optionally including Iran |

### Swap

[How Sentinel manages swap, with Ubuntu references and reboot evidence](docs/swap.md)

On a systemd host or VM with ext4 or XFS, choose 256–65536 MiB. Keep at least 1 GiB of disk space free after allocation. If you already have enough swap, use **Show all swap** and leave it alone. Creating a file adds to existing capacity.

Sentinel only resizes or removes files it manages with a marked fstab line at `/sentinel.swap` or `/sentinel-alt.swap`. It allocates the replacement before retiring the old file. A resize temporarily needs space for both. Swappiness is a separate system-wide setting. Disk swap may contain sensitive data.

### DNS

The opt-in test asks 1.1.1.1, 8.8.8.8 and 9.9.9.9 or a custom IPv4 server for the A record of example.org three times. It reports successful replies and mean latency and can install dnsutils. A quick reply alone does not establish trust.

Changes require the active systemd-resolved stub. Sentinel writes `/etc/systemd/resolved.conf.d/90-sentinel.conf`, requests global DNS routing with `~.`, restarts resolved and checks resolution. Keep existing settings for VPNs and private domains unless you understand the routing impact. Use **Reset Sentinel** to remove the override. Other resolver setups get benchmarking only.

### APT mirrors

Choose **International** for the distribution archive and kernel.org, or **Include Iran** to also test ArvanCloud and IranServer. No IP geolocation. The test fetches the base and updates InRelease files over HTTPS, with a 1 MiB limit per file. It checks signatures against the distribution keyring, release, architecture, expiry and updates freshness. The ranking uses the base metadata transfer rate. This small sample is sensitive to latency and cache effects.

Switching is optional. Only simple, recognized main archive entries for the installed codename, updates and backports are eligible. Security suites, mixed security stanzas, symlinks and third-party repositories stay in place. A switch runs an APT refresh, which can download considerably more data than the test. Cloud provisioning tools may overwrite source changes at boot.

### Recovery

The maintenance tools show a review and default to **No** before configuration changes. Each change uses a lock and a private directory under `/var/backups/sentinel/`. The manifest maps numbered copies to their original paths. A missing numbered copy means the file did not exist previously. Recoverable errors trigger a restore attempt. Check the terminal and the transaction status file if anything fails.

Backups cover configuration, not swap contents, downloaded indexes or installed packages. Keep a working provider console and a snapshot before changing a remote host. Power loss and forced termination can interrupt recovery.

## Example guided session

Imagine setting up a 2 GB VPS over SSH from your phone. You want local time, a responsive package mirror, swap space and a separate administrator account.

1. **Inspect the server.** Check the distribution, architecture, disk space, active swap, SSH settings and firewall rules.
2. **Choose a workflow.** Start fresh or select an individual maintenance task. Keep existing settings or review proposed changes one at a time.
3. **Choose your region.** Select a timezone with `dpkg-reconfigure tzdata`. Optionally compare package mirrors, including candidates for servers in Iran.
4. **Review the plan.** See which files will change, which actions require network access, and which actions cannot be undone.
5. **Apply and verify.** Back up affected settings, apply approved changes and check the result. For SSH changes, confirm access from a new session within five minutes or let Sentinel restore the previous access settings.
6. **Keep the report.** Review completed, skipped and failed tasks. Use the [optional private install](docs/release-draft.md#optional-user-installation-and-rollback) to keep a local `sentinel` command.

## Candidate scope

| Area | Scope for the first stable release |
| --- | --- |
| Access | Administrator accounts, SSH key import by paste, local selection or GitHub username, optional TOTP and timed rollback |
| Protection | Basic hardening, UFW, Fail2Ban, security updates, logging and Lynis review |
| Regional settings | Timezone, clock synchronization check before OTP enrollment, DNS tests and per-mirror availability and throughput measurements |
| Resources | Swap management, memory settings, standard BBR and queue selection where supported |
| Diagnostics | Optional CPU, RAM, disk, bandwidth, latency and DNS tests with resource warnings |
| Automation | Dry runs and unattended operation from a validated INI file |

English uses Whiptail. Persian uses native UTF-8 dialogs. The compatibility preview was confirmed on one Android SSH client. The expanded workflows still need human review on more terminals.

## Target platforms

Ubuntu 22.04, 24.04 and 26.04 LTS passed the setup scenario on AMD64 and ARM64 VMs. Debian 12 and 13 passed user-space checks in containers on both architectures. See the [compatibility matrix](docs/compatibility.md) for what each test covers and where VM coverage is still missing.

## Development

The [architecture and roadmap](architecture.md) describe the source layout, release milestones, safety checks and test plan. The first milestone covers system detection, the menu and the build process. Docker and application installation are deferred until after v1.0.

Edit the modules under `src/`, then run `bash scripts/build.sh` to regenerate the standalone script. Run `bash tests/check.sh` with ShellCheck, Whiptail, Python 3 and pexpect installed. Tests verify the build, CLI, wizard and INI parity, and real keyboard navigation on two terminal sizes. See the [testing guide](docs/testing.md) for disposable VM tests and recovery checks.

Feedback on the design is welcome. When sharing a terminal transcript, remove credentials, recovery codes, addresses and host identifiers. Report security issues privately to the maintainer.

## Credits

Created and maintained by **[Pasha](https://github.com/HajPasha)**.

Thanks to the authors and contributors of [OPIran VPS-Optimizer](https://github.com/opiran-club/VPS-Optimizer) for inspiring the guided workflow and individual maintenance menus. Thanks also to the Debian and Ubuntu communities and the maintainers of Whiptail, OpenSSH, UFW, Fail2Ban and Lynis.

OpenAI’s ChatGPT (Codex) assisted with design, documentation, implementation and testing.

## License

[Apache License 2.0](https://www.apache.org/licenses/LICENSE-2.0).
