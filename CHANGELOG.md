# Changelog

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
