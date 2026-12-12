# Firewall and host protection

[Project overview](../README.md) · [SSH trials](ssh.md) · Preview for Ubuntu and Debian

## Start with the report

Run `bash sentinel.sh --security` and choose **Status + AppArmor**. This reads the detected SSH port, UFW status, Fail2Ban SSH jail, AppArmor kernel flag and profile counts, selected kernel values, APT timer state and Docker port publications. Some checks require sudo. AppArmor verification only reports the current state.

Before changing a remote server, open the provider console and keep the original SSH shell connected. Save a snapshot, check provider firewall settings and inventory all required service ports. UFW activation can interrupt existing connections. A new default deny policy can block public applications whose rules are missing.

## Firewall trials

Use `bash sentinel.sh --firewall` or menu **9**. The first two views show UFW rules and Docker publications. A change requires one detected SSH port from the effective OpenSSH configuration and a matching listener.

| Action | Effect |
| --- | --- |
| Enable + SSH | For inactive UFW, add the selected SSH allowance first, set incoming traffic to deny by default, select low logging and activate UFW. Existing rules remain. |
| Allow traffic / Deny traffic | Prepend a TCP or UDP rule for an IPv4 or IPv6 host, a CIDR network or any address. First-match ordering matters. A direct deny on the SSH listener is rejected. |
| Remove rule | Select a numbered Sentinel firewall rule. The current text must match the reviewed entry. Deleting the SSH allowance through this menu is blocked. Each address family has its own numbered rule. |
| Restore trial | Immediately restore the previous UFW files and activation state while a trial is pending. |

To use a trusted network, enter its network address, for example `192.0.2.0/24` or `2001:db8::/48`. These examples are documentation ranges. Use the actual public source seen by the VPS. For dynamic addresses, plan for changes before relying on an IP restriction. Adding a narrow allow rule **does not remove an existing broad allowance**. Review all rules and the provider firewall. If IPv6 is available but UFW IPv6 management is off, Sentinel stops for review.

After reviewing the change, **open a new direct SSH connection within five minutes**. In the new session, run the following command as an administrator.

```bash
sudo /bin/bash /var/backups/sentinel/firewall-pending/confirm
```

Connection sharing and old shells cannot confirm. If the new path fails, wait for the recovery timer or use the provider console to run the rollback helper.

```bash
sudo /bin/bash /var/backups/sentinel/firewall-pending/rollback
```

The transient systemd timer does not survive a reboot. Do not reboot or edit UFW during a trial. Sentinel blocks overlapping SSH and firewall trials. The numbered backups and manifest under `/var/backups/sentinel/firewall.*` cover UFW defaults, activation settings and user rules. Recovery does not undo package installations, provider changes, Docker forwarding or unrelated kernel settings. Check the original access path after recovery.

Docker can route published ports around UFW. Inspect the default local engine via **Docker ports**. Sentinel does not modify container networks or Docker firewall chains. Rootless engines and remote contexts need separate inspection.

## Fail2Ban SSH jail

Open **Security → Fail2Ban SSH** or `bash sentinel.sh --fail2ban`. The defaults are five failures in ten minutes and a one-hour ban. Adjust all three values in the wizard. An optional trusted IP or CIDR is exempt from bans. Exempt only addresses you control. The jail uses the systemd journal and preserves inherited exclusions.

Sentinel writes `/etc/fail2ban/jail.d/99-sentinel.local`, runs the configuration checker, reloads the service and checks the live jail. Other configured jails may start too. Exclusions accumulate when you choose **Add IP or CIDR**. Reapply the jail after moving SSH to a different port. The report flags mismatches with the Sentinel jail file. Fail2Ban configuration has immediate error recovery, separate from the timed firewall trial.

## Kernel and updates

**Kernel baseline** presents current and proposed values before applying them. The settings limit kernel address and log exposure, protect filesystem links and FIFOs and enable basic TCP and broadcast ICMP protections where available. Sentinel keeps higher existing values, writes `/etc/sysctl.d/99-zz-sentinel-security.conf`, checks each live value and attempts to restore prior values on failure. IP forwarding, reverse-path filtering, IPv6 availability and module loading remain unchanged. Other sysctl files may override settings at boot.

**Daily updates** keeps the configured unattended-upgrade origins. Review the displayed sources, including any non-security origins. The wizard checks for a security origin, sets the daily APT intervals in `/etc/apt/apt.conf.d/99zz-sentinel-security`, disables automatic reboots for unattended upgrades and starts both APT timers. Updates may run immediately. **Update dry run** invokes the distribution's unattended-upgrade simulation. The simulation requires the package to be installed.

File backups cannot undo an installed package or an upgrade. Test these changes on a disposable VM before using a production server.

## References

- [Ubuntu firewall documentation](https://ubuntu.com/server/docs/firewalls/)
- [Docker packet filtering and UFW](https://docs.docker.com/engine/network/packet-filtering-firewalls/)
- [Fail2Ban jail configuration](https://manpages.debian.org/bookworm/fail2ban/jail.conf.5.en.html)
- [Ubuntu AppArmor documentation](https://ubuntu.com/server/docs/how-to/security/apparmor/)
- [Ubuntu automatic updates](https://ubuntu.com/server/docs/how-to/software/automatic-updates/)
