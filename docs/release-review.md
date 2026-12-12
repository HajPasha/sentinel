# Stable release review

[Roadmap](../architecture.md#release-roadmap) · [How to record evidence](evidence.md) · [Current compatibility results](compatibility.md)

**Current decision — hold v1.0.0 for maintainer review.** The current baseline is [v0.9.0 on main at the time of review](https://github.com/HajPasha/sentinel/commit/59e71b65b3ebc2a6a2b374e95a4d8a93a7cbfd23). Its [14-job run](https://github.com/HajPasha/sentinel/actions/runs/49005997698) is historical evidence. Rerun checks on the proposed release commit.

## Requirements for a release draft

Leave a box open while any required evidence is missing. For each completed item, add links to the implementation, operating guide, reviewed sources and test results. A failed or skipped required check blocks stable release.

- [ ] **v0.10.0** — Verify the repository rules and required PR checks in effect. Test the contribution process without release credentials. Review workflow permissions, dependency pins, update policy, security reporting and contributor documentation.
- [ ] **v0.11.0** — Test shared rendering, selection retention, cancellation, safe defaults, language fallback and plan equality across locales. Verify malformed or executable translation data is rejected or treated as inert text.
- [ ] **v0.12.0** — Validate English and Persian coverage, including recovery warnings and mixed-direction values. Exercise small and large terminals, and walk through a Korean catalog contribution without Bash edits. Identify unlocalized external tool output.
- [ ] **v0.13.0** — Demonstrate export, preview, comparison and repeat application on a second disposable VM. Check old profiles, secret exclusion, unsupported keys, private permissions and recovery limits.
- [ ] **v0.14.0** — Document the supported module interface. Test a contributor module, duplicate IDs, missing metadata, unsupported capabilities and failure recovery. Ensure the build includes only reviewed code.
- [ ] **v0.15.0** — Publish per-platform evidence for Ubuntu 22.04, 24.04 and 26.04, Debian 12 and 13, AMD64 and ARM64. Mark every scenario by actual environment. Repeat reboot and access recovery, test combined SSH and firewall trials, interrupted operations, failed writes and insufficient resources. Publish gaps and withhold unverified support claims.
- [ ] **v1.0.0-rc.1** — Freeze the candidate revision. Reproduce the build and compare bytes. Verify the SHA-256, signing identity, repository, workflow, source revision and build provenance. Reject a modified artifact. Rehearse installation, upgrade and documented recovery on disposable machines. Review all source references and remaining risks.
- [ ] **Draft review** — Present the exact proposed stable revision, release notes, artifact digests, verification commands, compatibility table, limitations and outstanding blockers to the maintainer. Record the approval decision separately.

## Publication boundary

Keep the stable tag and public release pending until the maintainer explicitly approves the draft. A candidate signature applies only to its own bytes. Rebuild and verify the exact final artifact if any bytes or version metadata change. Before publication verify the final assets and release permissions. After publication download the versioned artifact independently, recheck its digest and provenance and link the results here. Stop distribution and document recovery if verification fails.

## Evidence still needed from earlier modules

Use the [swap record](swap.md) as the example. Complete source reviews for bootstrap, packages and timezone, DNS, archive mirrors, users and SSH, firewall and Fail2Ban, security baselines, networking, diagnostics, audit and recovery. Include the UI, profile parser, build and release workflows. Each record must explain privileges, state changes, safeguards, verification and recovery where applicable.
