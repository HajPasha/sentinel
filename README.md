# Sentinel

**Guided setup and maintenance for Ubuntu and Debian servers.**

Sentinel is a Bash toolkit in development for people who administer Linux servers over SSH. It will walk you through each change, show what will happen before you approve it, and help you keep a working way back into your server.

> **v0.2.1 · Preview** — Inspection remains read-only. Guided setup can now modify packages and the system timezone after confirmation. Test on a disposable VM before production use. SSH, firewall and mirror management are still planned.

## Try the preview

Download the standalone script, inspect it and run the plain-text report as your regular user. The link tracks the development branch.

```bash
curl -fsSL https://raw.githubusercontent.com/HajPasha/sentinel/main/dist/sentinel.sh -o sentinel.sh
less sentinel.sh
bash sentinel.sh --info
```

For the interactive menu, run `bash sentinel.sh` in a terminal. On Debian and Ubuntu the first interactive run automatically refreshes APT and installs Whiptail if missing. It uses sudo when needed. The plain text options never install anything. Use the arrow keys to select a page, Enter to open it and Tab to move to Back or Exit. The minimum terminal size is 36 columns by 14 rows. Small screens show the summary across three pages.

| View | What it shows |
| --- | --- |
| System overview | Hostname, OS, kernel, CPU, virtualization and timezone |
| Memory and disk | Total and available RAM, swap and root filesystem space |
| Setup checks | Platform target, reboot marker, SSH service and socket, UFW package and Docker client |

An installed package does not establish that its service is active. The checks do not determine public reachability. In containers, some metrics may describe the host.

## Guided setup in v0.2.0

Select **4 · Guided setup** or run `bash sentinel.sh --setup`. Start as your regular user. Sentinel uses sudo for approved administrative commands when needed.

1. Keep packages unchanged, refresh APT indexes, or refresh and run a conservative upgrade. No automatic removals or reboots.
2. Skip optional tools or choose essential, administration or networking tools. Missing tools trigger an index refresh. Review the exact package names before approval.
3. Keep the current timezone, choose UTC or Asia/Tehran, enter an IANA zone, or open the distribution’s `dpkg-reconfigure tzdata` wizard after approval. Changes require a working systemd time service.
4. Read the plan and press Tab to reach Next. The final confirmation defaults to **No**. Skipping everything requires no privileges.

Timezone changes save the previous localtime and optional timezone file under a private `/var/backups/sentinel-time.*` directory. To revert a zone, select the previous zone in setup. Package operations can restart services and cannot be undone by this preview. On failure, review completed steps before retrying. No automatic rollback is provided in v0.2.0.

Local tests cover real Whiptail navigation and cancellation on Debian 13, with administrative actions simulated. Live upgrades, timezone changes and other target platforms still need VM testing.

## Future guided session

Imagine setting up a 2 GB VPS over SSH from your phone. You want local time, a responsive package mirror, swap space and a separate administrator account.

1. **Inspect the server.** Check the distribution, architecture, disk space, active swap, SSH settings and firewall rules.
2. **Choose a workflow.** Start fresh or select an individual maintenance task. Keep existing settings or review proposed changes one at a time.
3. **Choose your region.** Select a timezone with `dpkg-reconfigure tzdata`. Optionally compare package mirrors, including candidates for servers in Iran.
4. **Review the plan.** See which files will change, which actions require network access, and which actions cannot be undone.
5. **Apply and verify.** Back up affected settings, apply approved changes and check the result. For SSH changes, confirm access from a new session within five minutes or let Sentinel restore the previous access settings.
6. **Keep the report.** Review completed, skipped and failed tasks. Choose whether to install the permanent `sentinel` command.

## Planned capabilities

| Area | Scope for the first stable release |
| --- | --- |
| Access | Administrator accounts, SSH key import by paste, local selection or GitHub username, optional TOTP and timed rollback |
| Protection | Basic hardening, UFW, Fail2Ban, security updates, logging and Lynis review |
| Regional settings | Timezone, clock synchronization, DNS tests and per-mirror availability and throughput measurements |
| Resources | Swap management, memory settings, standard BBR and queue selection where supported |
| Diagnostics | Optional CPU, RAM, disk, bandwidth, latency and DNS tests with resource warnings |
| Automation | Dry runs and unattended operation from a validated INI file |

The interface uses keyboard-driven Whiptail dialogs with a dark background and cyan and green accents. English is the first interface language.

## Target platforms

Ubuntu 22.04, 24.04 and 26.04 LTS, plus Debian 12 and 13, on AMD64 and ARM64. These are testing targets. Compatibility will be recorded per release.

## Development

The [architecture and roadmap](architecture.md) describe the source layout, release milestones, safety checks and test plan. The first milestone covers system detection, the menu and the build process. Docker and application installation are deferred until after v1.0.

Edit the modules under `src/`, then run `bash scripts/build.sh` to regenerate the standalone script. Run `bash tests/check.sh` with ShellCheck, Whiptail, Python 3 and pexpect installed. Tests verify the build, CLI and real keyboard navigation on two terminal sizes.

Feedback on the design is welcome. When sharing a terminal transcript, remove credentials, recovery codes, addresses and host identifiers. Report security issues privately to the maintainer.

## Credits

Created and maintained by **[Pasha](https://github.com/HajPasha)**.

Thanks to the authors and contributors of [OPIran VPS-Optimizer](https://github.com/opiran-club/VPS-Optimizer) for inspiring the guided workflow and individual maintenance menus. Thanks also to the Debian and Ubuntu communities and the maintainers of Whiptail, OpenSSH, UFW, Fail2Ban and Lynis.

OpenAI’s ChatGPT (Codex) assisted with design, documentation, implementation and testing.

## License

[Apache License 2.0](https://www.apache.org/licenses/LICENSE-2.0).
