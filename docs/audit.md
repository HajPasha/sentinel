# Local reports and recovery

[Project overview](../README.md) · [SSH recovery](ssh.md) · [Firewall recovery](security.md)

## Read the server state

Menu **12 · Audit + recovery** groups these reports and the restore wizard. Run the first three commands from an ordinary shell. They do not install packages, fetch feeds, run Lynis, or change login behavior.

| Command | What it reads |
| --- | --- |
| `bash sentinel.sh --pulse` | Available RAM, root space, reboot marker, failed service count and package activity |
| `bash sentinel.sh --weekly-report` | Observed dpkg upgrade events during the last 168 hours |
| `bash sentinel.sh --audit` | Pulse plus SSH service and socket, UFW package status, selected services, the AppArmor flag and a saved Lynis summary |
| `bash sentinel.sh --logs` | Up to 50 recent shared transactions. Requires administrator access and may prompt for sudo. |
| `bash sentinel.sh --restore` | Interactive review and restoration of one eligible settings backup |

**Pulse** currently runs on demand. No MOTD hook, scheduled collection, vendor advisory matching or external notifications are installed. Those ideas remain under review in [the Pulse proposal](https://github.com/HajPasha/sentinel/pull/1).

The weekly count uses local timestamps in `/var/log/dpkg.log`, `.1` and numbered gzip rotations through `.12.gz`. Identical records count once. An upgrade event does not guarantee completion. A single package can have several events. Missing history, rotation gaps, clock changes and timezone changes can affect this estimate. Input is bounded to 32 MiB of decoded data, 50,000 unique events and an eight-second timeout. Partial or unreadable history is flagged when detectable. Python 3 and GNU timeout are required for counting.

The audit reads the existing `/var/log/lynis-report.dat` when accessible. It shows the recorded scan date, hardening index where present, counts and up to ten warning IDs. A report can be incomplete or out of date. Rerun the report as an administrator if the file requires it. Package presence does not establish firewall enforcement. Check actual rules under **9 · Firewall**.

## Change history

The private directory `/var/backups/sentinel/` contains timestamped transaction records. The history view prints only UTC transaction identifiers and a fixed status. It never echoes arbitrary log lines, package names, credentials, addresses, configuration values or enrollment data.

- **verified** means the transaction completed its verification steps.
- **failed** means a failure was recorded. Check the actual state before retrying.
- **incomplete** means a known terminal status could not be read. An operation may still be running.

History covers changes through the common transaction system. Separate SSH, UFW, account, package and timezone operations have their own procedures. Treat raw backups as sensitive. Retain them only while required for recovery. This history depends on locally stored records and has no automatic rotation.

## Restore one transaction

Use the wizard for **swappiness, kernel baseline, TCP default or default queue** changes made with version 0.7.0 or later. A restore can relax security or change network performance. Start on a disposable VM and keep a provider console available.

1. Open `--logs` and identify the UTC timestamp of the change.
2. Open `--restore` and select the matching record. For repeated changes, work backwards from the most recent matching setting.
3. Review the exact file action and old and new live values. If the file was originally absent, the wizard removes the file it created. Otherwise it restores the prior copy.
4. Confirm only if the plan matches the intended change. The default answer is No.
5. Check the result using the relevant status menu and again after the next planned reboot. Other configuration files can affect boot behavior.

The wizard checks the private directory, allowlisted destination, manifest, recorded checksums and affected live values. A stale selection, missing backup, changed file or inconsistent value stops restoration. Existing files are replaced atomically. Live writes are verified individually. If a write fails, Sentinel attempts to return to the state immediately before the restore. A successful restore records a new transaction and marks the original as used. Checksums detect accidental changes and cannot protect a host controlled by a malicious administrator.

Earlier backups, disk swap allocation, DNS, repositories, package changes, service configuration, firewall and SSH access require their own recovery procedures. This wizard leaves loaded kernel modules in place. It cannot reverse upgrades or recover from a power loss during a write.
