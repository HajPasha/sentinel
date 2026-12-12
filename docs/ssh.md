# SSH access trials

[Back to Sentinel](../README.md) · Preview for standard Ubuntu and Debian systemd hosts

**Keep the original login and a working provider console open. Do not reboot during a trial.** The systemd timer is independent of the terminal but transient. A power loss can interrupt recovery. Accounts, installed keys, packages and authenticator enrollment are separate actions and survive rollback.

## Prepare the account

1. Run `bash sentinel.sh --ssh` and inspect **Current policy**. This shows daemon defaults. Account-specific rules can differ.
2. Select **New sudo account** if needed. Set a strong local password in the distribution's adduser prompt. An existing account must already be a local, non-root member of the sudo group with UID 1000 or higher.
3. Choose **Add public key**. Paste one public key, select a local account's plain public key, or enter a GitHub username. Sentinel skips restricted entries when copying keys. Check the **full** SHA256 fingerprint against your own public key before granting access. Never enter private keys.
4. Sign in as the new administrator using the key. Run `sudo -v`. Keep the old login open. Verify other admins and automation have usable keys before changing global policy.

## Start a trial

Choose **SSH trial**, the administrator, authentication method and desired port. The least disruptive first test keeps the current port. If you change ports, open the destination in any provider firewall first. You can leave UFW unchanged or allow the new TCP port globally when UFW is active. Existing UFW rules are retained. Review the old port's firewall rules after success. Reapply [the Fail2Ban SSH jail](security.md) to pick up the new port. Finish any pending firewall trial first.

**Key + TOTP + PAM** additionally requires a synchronized clock, a working local PAM password and an authenticator app. Enrollment runs as the selected user. Record recovery codes offline on a private terminal. Do not record the enrollment screen. Existing enrollment is reused. The trial adds an account-specific OTP check to the SSH PAM stack and keeps normal PAM authentication. Other users do not enroll. This preview will not remove or transfer managed MFA.

Once the trial starts, the chosen administrator must use the selected method. The old listener stays available while a port change is pending. Other users retain their original login policy until confirmation on a first trial. The trial is global to this server, with one trial allowed at a time.

## Confirm within five minutes

From your client, open a **new direct connection** to the requested port. Replace the three placeholders below. For OTP, allow keyboard-interactive prompts.

```bash
ssh -o ControlMaster=no -o ControlPath=none -p PORT ADMIN@SERVER
```

In that new SSH shell, run this exact command directly as the chosen administrator. Avoid tmux, screen, an existing root shell or a shared SSH connection.

```bash
sudo /bin/bash /var/backups/sentinel/ssh-pending/confirm
```

The helper checks the invoking sudo user, SSH process ancestry, connection age and local port. An invalid confirmation leaves the timer armed. After successful confirmation, test one more fresh login before closing the original session.

**Confirmed policy** disables root SSH, password-only SSH, X11 forwarding and agent forwarding for everyone. It sets four authentication attempts per connection and verbose SSH logging. The selected TOTP user must also complete PAM. The previous SSH listener is retired on a successful port change.

## Recover

If the login fails, leave the original session open. Wait for the timer or select **Restore pending**. From the original administrator shell or provider console, you can also run the rollback helper directly.

```bash
sudo /bin/bash /var/backups/sentinel/ssh-pending/rollback
```

The recovery helper restores the saved configuration, reloads the listener and attempts to remove the tagged UFW allowance created for this trial. It cannot change your provider firewall. If automatic recovery fails, use the console to inspect the numbered originals and manifest under `/var/backups/sentinel/ssh.*`. Confirm that `sudo sshd -t` succeeds and verify the actual listening port before disconnecting.

## Limits

Use a disposable VM first. Multiple ports, custom authentication rules, Match blocks, nonstandard service units, third-party PAM stacks and restricted bindings may require manual setup. A socket-activated port change can restart both ssh.socket and ssh.service. The loopback test uses a separate daemon and private configuration. It does not validate every distribution's socket generator, provider firewall, PAM enrollment or live UFW behavior.
