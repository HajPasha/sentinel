# Sentinel Pulse — security and system intelligence

**Status:** proposed feature, not implemented.  
**Target:** v0.7.0 (subject to maintainer review); do not delay the stable release for optional integrations.

[Architecture and roadmap](../architecture.md)

## Purpose

Give administrators useful, host-specific security and maintenance information when they log in over SSH, without adding network delays to login or requiring a central Sentinel service. Combine distro security advisories, locally observed maintenance activity and optional project announcements.

## Example login (fictional data)

```text
 SENTINEL PULSE | Server intelligence
 ------------------------------------
 SECURITY  1 applicable high-priority advisory
           Kernel update available; review details
 SYSTEM    8 pending upgrades | Reboot required
 7 DAYS    128 package upgrade events
           342 Fail2Ban ban events
 NEWS      Sentinel update available
 CACHE     Security data refreshed 18 minutes ago

 Run sentinel --pulse for details.
```

Show only verified information. These example counts and alerts are not live data. Use plain text on narrow terminals and without color support; color must never be the only indication of severity.

## MVP

- Opt-in installation of a compact, noninteractive MOTD hook where PAM/MOTD support is verified; preserve distro messages. Offer a manual report where the hook is unsupported.
- Local health: uptime, memory and disk usage, pending updates from existing APT metadata, reboot indication, failed services where available.
- Rolling seven-day maintenance summary from APT/dpkg logs (including rotated logs where available), deduplicated upgrade events, optional Fail2Ban ban-event counts. Do not equate bans with unique attackers. Report incomplete log coverage and distinguish zero from unavailable.
- Vendor advisory matching for installed Ubuntu/Debian packages, with CVE ID, vendor severity/status, affected package, fixed version when known, and an official advisory link in the detailed report.
- Optional Sentinel release announcements from the official repository, separate from security findings.
- Manual refresh, configurable timer, source freshness and last-success timestamps, opt-out and clean uninstall.

## Sources and matching

| Source | Purpose |
| --- | --- |
| [Ubuntu Security Notices](https://ubuntu.com/security/notices) | Ubuntu-specific notices and machine-readable vendor data |
| [Debian Security Tracker](https://security-tracker.debian.org/tracker/) | Debian package status and fixes |
| [CISA Known Exploited Vulnerabilities](https://www.cisa.gov/known-exploited-vulnerabilities-catalog) | Optional exploitation-priority enrichment, not proof of host exposure |
| [Sentinel releases](https://github.com/HajPasha/sentinel/releases) | Optional project announcements |
| Local dpkg/APT logs, journal and service state | Host maintenance statistics |

Select and validate the actual machine-readable endpoints, schemas, licensing and release coverage during implementation. Do not scrape news headlines to infer affected hosts.

Match distribution ID, release/codename, package architecture where relevant, source/binary package mapping and installed version against vendor data. Use Debian version comparison semantics (dpkg --compare-versions) rather than generic semantic version comparison; account for vendor backports and version epochs. Distinguish installed kernel packages from the running kernel and flag a required reboot when supported by evidence. Do not claim a host is exploitable merely because a CVE exists or is listed in KEV. Distinguish confirmed applicable, possibly applicable/unknown, fixed and unsupported states. For unverified third-party packages, ESM coverage or unsupported distributions, show uncertainty. Do not assume a security patch is available from the configured repositories without checking local package availability.

## Architecture

```text
 Vendor feeds / optional Sentinel news    Local package & service data
                  |                                 |
                  +-----------+---------------------+
                              |
                 Scheduled/manual refresh
                 validate, match, redact, cache
                              |
                  /var/cache/sentinel/pulse/
                     |                  |
              Compact login MOTD    Detailed CLI/menu
```

Proposed modules (names may be adapted to existing architecture):

```text
src/modules/intelligence.sh
src/modules/motd.sh
src/modules/news.sh
src/core/cache.sh
tests/pulse/
docs/pulse.md
```

The proposed persistent installation uses a root-owned systemd oneshot service and timer for privileged collection when required, with an unprivileged fetch/parser boundary where feasible. Default refresh every six hours with randomized delay and persistent scheduling; allow configuration and manual refresh. Apply bounded network timeouts, response size limits, retry/backoff and overlap prevention. Keep APT updates separate: Pulse must not install patches or refresh package indexes silently.

Cache normalized results atomically, maintain a separate minimal public login summary and restrict detailed reports/raw data to administrators. Protect paths and file ownership, reject symlinks in privileged write locations, and retain last-known-good data after transient failures. Mark each source stale independently (proposed threshold 24 hours), show unknown when no valid cache exists, and never describe stale or incomplete data as a clean security bill.

The MOTD hook reads only pre-rendered or locally cached sanitized text: no DNS, HTTP, APT, sudo, expensive log scans or blocking locks in the SSH login path. It must exit quickly on missing or broken cache and not interfere with noninteractive SSH, SCP/SFTP, or automation. Do not replace PAM or SSH access settings. Do not reveal CVE IDs, package versions, addresses, user names or detailed security posture to non-administrators; if the host cannot safely restrict login output, show only a generic administrator-report hint or disable the hook.

## Proposed interface

Menu: **Sentinel Pulse**, grouped with audit and monitoring.

| Command | Behavior |
| --- | --- |
| `sentinel --pulse` | Read cached summary and freshness |
| `sentinel --security-news` | Administrator advisory report, official links and patch status |
| `sentinel --weekly-report` | Local seven-day maintenance report |
| `sentinel --news` | Optional project announcements |
| `sentinel --motd` | Review, enable, disable or configure the login integration |
| `sentinel --pulse-refresh` | Explicit refresh with appropriate permissions |

Use the same plan/review/confirmation and backup conventions as other Sentinel modules for installation or configuration changes. Reporting commands remain read-only by default and work without a TTY. Configuration and privilege boundaries must be documented. Localization should use Sentinel's locale system; English first, Persian later when terminal rendering support is validated.

## Security and privacy requirements

- No telemetry, mandatory account, API key or Sentinel-operated server. Fetch public feeds without uploading package inventories, host identifiers, credentials or logs.
- Use HTTPS with certificate validation, trusted vendor endpoints and signature verification where supported. Treat all remote content as untrusted data; strict schema and length validation; no shell evaluation, remote commands, arbitrary URL fetching or terminal control sequences.
- No automatic patching, reboots or configuration changes triggered by news. Show official remediation guidance, never executable instructions pulled directly from a feed.
- Optional network sources must be individually configurable and disableable, with offline/local-only operation for restricted networks.
- Redact sensitive details from logs and reports; no external push alerts enabled by default.
- Installation/removal must be idempotent and preserve unrelated MOTD entries, systemd units and settings.

## Implementation stages and acceptance checklist

- [ ] P1 — Local reporting and cached, opt-in MOTD. Verify real SSH login on Ubuntu and Debian, narrow terminals, no-network login, missing cache, noninteractive SSH/SCP and clean uninstall. Target less than 200 ms additional MOTD execution on an idle test VM with existing cache; measure and document results.
- [ ] P2 — Vendor advisory ingestion and version matching. Fixture tests for patched, vulnerable, backported, unknown and unsupported packages, running versus installed kernels, stale/empty/malformed feeds, oversized responses and timeouts.
- [ ] P3 — Scheduled refresh and optional project release news. Test concurrent refreshes, power/interruption recovery, atomic cache publication, permissions, malicious ANSI/control characters, symlink handling and failed fetches; verify no host inventory is transmitted.
- [ ] P4 — Document configuration and limitations; add regression tests to Sentinel CI, build the standalone artifact and perform disposable-VM tests across the supported platform matrix.

Prioritize P1 and P2; defer P3 project news if needed. Do not mark the feature complete until the relevant test evidence exists. No new milestone is counted as delivered by this proposal.

## Later extensions (not MVP)

Optional outbound alerts through Rocket.Chat, Telegram, SMTP, Discord, ntfy or Gotify; severity thresholds and deduplication; certificate expiration; SMART health; backup status integrations; localized reports. Store credentials securely, redact notification payloads and require explicit opt-in. Avoid sending detailed host security data to external services without informed configuration.
