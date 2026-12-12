# Reporting a security issue

Sentinel is pre-release. Security fixes target the current development branch. Deployments should verify the exact version, preserve console access and test changes in a disposable VM first.

Use [Report a vulnerability](https://github.com/HajPasha/sentinel/security/advisories/new) when available. If GitHub does not offer a private reporting form, ask @HajPasha to enable private reporting in a public issue containing only that request. Keep the report private until a confidential channel is available.

Include the version or commit, operating system, affected feature, prerequisites, impact and a minimal safe reproduction on an isolated fixture. Remove credentials, key material, OTP data, routable addresses, customer data and raw backups. Avoid testing against other people's systems.

The maintainer should reproduce the issue privately, assess affected releases, prepare a fix and regression test, coordinate disclosure with the reporter and publish recovery guidance. Do not attach full server logs to public issues. Release verification requirements are tracked in the [stable review](docs/release-review.md).
