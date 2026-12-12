# Sentinel

**Guided setup and maintenance for Ubuntu and Debian servers.**

Sentinel is a Bash toolkit in development for people who administer Linux servers over SSH. It will walk you through each change, show what will happen before you approve it, and help you keep a working way back into your server.

> **Project status — Design approved.** The first milestone is v0.1.0. There is no runnable release yet. Installation instructions will appear here once a standalone build has been tested.

## What a guided session will look like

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

The interface will use keyboard-driven Whiptail dialogs with a dark background and cyan and green accents. English comes first, with messages kept separate for future translations.

## Target platforms

Ubuntu 22.04, 24.04 and 26.04 LTS, plus Debian 12 and 13, on AMD64 and ARM64. These are testing targets. Compatibility will be recorded per release.

## Development

The [architecture and roadmap](ARCHITECTURE.md) describe the source layout, release milestones, safety checks and test plan. The first milestone covers system detection, the menu and the build process. Docker and application installation are deferred until after v1.0.

Feedback on the design is welcome. When sharing a terminal transcript, remove credentials, recovery codes, addresses and host identifiers. Report security issues privately to the maintainer.

## Credits

Created and maintained by **[Pasha](https://github.com/HajPasha)**.

Thanks to the authors and contributors of [OPIran VPS-Optimizer](https://github.com/opiran-club/VPS-Optimizer) for inspiring the guided workflow and individual maintenance menus. Thanks also to the Debian and Ubuntu communities and the maintainers of Whiptail, OpenSSH, UFW, Fail2Ban and Lynis.

OpenAI’s ChatGPT (Codex) assisted with the project design and documentation.

## License

[Apache License 2.0](https://www.apache.org/licenses/LICENSE-2.0).
