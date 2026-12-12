# Contributing to Sentinel

Welcome. A corrected Persian phrase, a reproducible installation issue or a clearer recovery step can help someone keep access to a server. You can contribute without writing Bash.

- **Translation** — Open a translation issue with the screen, source label, suggested wording and locale. Include terminal dimensions and whether text is reversed, clipped or separated. A cropped, redacted screenshot helps. Until catalog support lands, maintainers can integrate the wording for you.
- **Documentation** — Check the relevant version of the vendor manual. Add a link beside the step, distinguish project defaults and record what you actually tested. See the [evidence guide](docs/evidence.md).
- **Bug** — Give the version, architecture, expected behavior, safe reproduction and recovery outcome. Route sensitive reports through [SECURITY.md](SECURITY.md).
- **Feature** — Describe one user problem, the least privileged solution, costs and how a user cancels or recovers. Discuss new external connections, elevated privileges or automatic changes before implementation.

## Prepare a pull request

1. Fork the repository, create a branch from current main and keep changes focused. Verify the origin before running code. Use a disposable environment for unfamiliar contributions.
2. Edit the modules in `src/`. Keep CLI identifiers and configuration keys stable. Never execute strings supplied by a user, configuration file or translation. Keep privileges restricted to reviewed operations and preserve remote access.
3. For code changes run `bash scripts/build.sh` and commit the regenerated script and checksum together. Include a regression test for new behavior and a negative or cancellation case. Document changes in the changelog.
4. Run `bash tests/check.sh` on a disposable Ubuntu or Debian environment with Bash, ShellCheck, Whiptail, Python 3 and pexpect. Run `bash scripts/check-workflows.sh` on Linux x86-64 to check workflow changes. This downloads two checksum-pinned development tools. Never run the integration scripts on a live server.
5. Open a PR into main. Link the relevant issue and include the operating record and test scope. Wait for checks on the latest revision and respond to review. A maintainer can help interpret failures.

Keep generated file changes reproducible. Workflow edits require particular scrutiny, including job permissions, triggers and new third-party dependencies. Only run untrusted tests in isolated environments without deployment secrets.

## Community standards

Follow the [code of conduct](CODE_OF_CONDUCT.md). Respect the [Apache 2.0 license](LICENSE), identify borrowed work and preserve credits. Only contribute material you have the right to share.
