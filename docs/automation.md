# Preview and repeat a setup

[Project overview](../README.md) · [Example INI](../config/example.ini) · [Recovery](audit.md)

A profile controls the same three decisions as **4 · Guided setup**. Start with a preview on each target server. The first run can require repository access and package changes. Use a disposable VM to check a profile before scheduling it on a production host.

## Preview without making changes

For a keyboard-driven preview, run `bash sentinel.sh --setup --dry-run` in a terminal with Whiptail installed. This path skips dependency installation and ends at the review screen. For an ordinary text report without a terminal, use a config file.

After downloading and reviewing the standalone script, choose a new file name in a directory you control. The template is embedded in the script and requests no changes.

```bash
(umask 077; set -C; bash sentinel.sh --config-example > sentinel.ini)
bash sentinel.sh --config sentinel.ini --dry-run
```

The default template prints **No changes needed**. To install missing administration tools and use Tehran time, edit the file to contain the following.

```ini
[setup]
apt = keep
tools = admin
timezone = Asia/Tehran
```

Review this profile using `bash sentinel.sh --config sentinel.ini`. This is also a dry run. The report lists the effective APT action, missing tools and timezone decision. A matching timezone is kept. On the [Ubuntu 24.04 integration run](https://github.com/HajPasha/sentinel/actions/runs/49001986095) the only missing tool was ncdu. The preview began with these lines.

```text
APT: refresh
Install: ncdu
Zone: Etc/UTC -> Asia/Tehran
```

After applying the same profile the next run reported `No changes needed.`

The planner reads local state. It does not refresh indexes, calculate download sizes, resolve future dependency versions or guarantee that repositories and timedated will be available during application.

## Profile reference

Use a single lowercase `[setup]` section. Include each key exactly once. Spaces around the equals sign, blank lines, full-line comments starting with `#` or `;`, and LF or CRLF line endings are supported. Values are case sensitive. Quotes, substitutions, shell commands, includes, duplicate settings and unknown keys are rejected.

| Key | Choices | Effect |
| --- | --- | --- |
| `apt` | `keep`, `refresh`, `upgrade` | Skip routine maintenance, refresh indexes, or refresh and run a conservative upgrade. Missing requested tools always trigger an index refresh. |
| `tools` | `skip`, `base`, `admin`, `net`, `all` | Select one package group or all three. Already installed tools are skipped. |
| `timezone` | `keep`, `UTC`, installed IANA name | Preserve local time settings or choose a concrete zone. The interactive tzdata selector is available only in the wizard. |

| Group | Package names |
| --- | --- |
| `base` | ca-certificates, curl, git, unzip |
| `admin` | htop, tmux, ncdu, jq |
| `net` | dnsutils, mtr-tiny, iputils-ping |

Use a readable regular file of at most 16 KiB, with no symlink or NUL bytes. Keep profiles and scripts in a trusted directory. Use a root-owned profile for scheduled jobs. With sudo, the invoking user may own the file. Group and other write permissions are rejected for application. A simple permission setting is `chmod 600 sentinel.ini`.

## Apply the reviewed file

Only the explicit `--unattended` option applies a configuration file. Use root or sudo for changes. For an already provisioned automation account, `sudo -n` fails if authentication would require a prompt.

```bash
sudo -n bash sentinel.sh --config sentinel.ini --unattended
```

The application command reads the file again. Keep both the profile and script unchanged between review and execution. Each invocation plans against current state. Within an application run, Sentinel checks the plan again under the shared change lock and stops if it differs.

- The installer does not read answers from stdin or launch Whiptail. It uses noninteractive debconf, asks APT to assume yes and refuse removals, and requests that dpkg keep locally modified configuration files in a conflict.
- Package changes can restart services. APT hooks and third-party maintainer scripts may have their own behavior. Use a maintenance window and an external job timeout appropriate to the host. A package upgrade cannot be automatically undone.
- Before a timezone change, Sentinel checks timedated and saves the previous timezone files under `/var/backups/sentinel-time.*`. It verifies the effective timezone afterward. On failure check the completed steps and backup path before retrying.
- Repeating `apt = keep` with satisfied tools and timezone skips the change lock and writes. Explicit `refresh` and `upgrade` are recurring actions. Neither mode requests a reboot.
- SSH, firewall, users, TOTP, swap, networking, DNS, mirrors and recovery have no INI keys in this preview. Use their interactive flows. The profile contains no passwords, keys or tokens.

## Exit status

| Code | Meaning |
| --- | --- |
| 0 | Preview completed, no change needed, or requested setup completed |
| 1 | Environment, permission, lock, changed plan or execution failure |
| 2 | Invalid arguments, unreadable or unsafe profile, or invalid setting |

A successful preview says nothing about a later application result. Capture the exit status of the apply command separately. Combining `--dry-run` and `--unattended` is an error.

## Verification

The local suite compares all 15 APT and package group combinations across the wizard and profile paths. It checks refusal of unsafe inputs, unexpected privilege or installer calls, lock contention, changed plans, failed installation verification and repeated setup. The Ubuntu integration job checks a disposable runner's timezone, package state and timezone backups before and after preview, then applies the administration profile and repeats it. These tests do not cover every release, architecture or third-party package.

## Portable profiles in development builds from 0.13

Use **Profiles** (item 14, or `--profiles`) to save choices, compare a file with local state or review and apply it. Choose the APT action, tool group, timezone and optionally swappiness. An explicit timezone or `keep` is portable. The interactive tzdata selector must be resolved to a concrete choice before export.

Convert a legacy file in a trusted directory and inspect it on another server.

~~~bash
bash sentinel.sh --config sentinel.ini --export-profile portable.ini
bash sentinel.sh --config portable.ini --dry-run
~~~

Compare against [the version 1 example](../config/admin-v1.ini). The optional `version = 1` extends the existing setup keys with `swappiness = keep` or 0–200. Older three-key files remain valid. A numeric swappiness setting always requires the interactive wizard. Unattended mode rejects such profiles before any package operation. A user can approve package changes and decline the later memory prompt. The earlier steps remain in effect. Use [the restore wizard](audit.md) to review a prior swappiness change.

The exported file contains only validated choices. It omits comments, passwords, user accounts, addresses, SSH keys, firewall rules, machine backups and swap file allocation. The preference for interface language stays with the account. A profile stores desired actions, so a requested refresh or upgrade can run again. Review on every destination. Existing paths are never overwritten.

Reviewed 2026-12-13. [Profile code](../src/modules/profiles.sh) uses a private temporary file and a same-directory hard link to publish a new name. The destination filesystem must support hard links. See GNU Coreutils [mktemp](https://manpages.ubuntu.com/manpages/noble/man1/mktemp.1.html) and [ln](https://manpages.ubuntu.com/manpages/noble/man1/ln.1.html). File permissions, schema and the exclusion of access policy are Sentinel choices. The [offline tests](../tests/profiles.py) cover export and rejection. [VM checks](../tests/integration/setup.sh) compare the export byte-for-byte with the same portable file on each target, apply it and repeat from that common file. To discard a profile, remove the exported file from the trusted directory. Applied settings require their own recovery procedures.
