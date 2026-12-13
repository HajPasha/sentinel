# Stable release review

[Roadmap](../architecture.md#release-roadmap) · [How to record evidence](evidence.md) · [Current compatibility results](compatibility.md)

**Step 3 is paused.** Agree on the [RC.2 UI redesign](ui-redesign.md) during step 2 before resuming final review. Keep v1.0.0 and its tag on hold. See the [draft notes, candidate checksum and verification procedure](release-draft.md). Use the [review log](evidence.md#roadmap-review-log) for the revision and CI record. The earlier trials below refer to the exact builds named in that log.

| Area | Evidence and remaining work |
| --- | --- |
| Repository | [Workflow and rules](repository-security.md) are versioned. Verified active [main](https://github.com/HajPasha/sentinel/rules/29411113) and [tag](https://github.com/HajPasha/sentinel/rules/29411118) rules on 2026-12-13. See the [review log](evidence.md#roadmap-review-log). |
| Interface | [Renderer and translation tests](translation.md) check both layouts, cancellation, fallback, inert input and serialized helper messages. The older phone test covered the display preview. Review the expanded dialogs on real terminals before claiming full coverage. |
| Profiles | [Portable choices](automation.md) are compared to an identical fixture across six runners. [Tests](../tests/profiles.py) exclude secrets and access policy and reject malformed schemas. |
| Contributions | [Module registration](modules.md) and [fixture](../tests/modules.py) cover registration, unsupported inputs, cancellation, status and rollback. Every bundled module still requires code review. |
| Recovery | [0.15 matrix](compatibility.md#0150-verification) and [fixture boundaries](testing.md#access-and-interruption-checks-for-015) document real guest, loopback and simulated failures. |
| Candidate | The [main run 49085641816](https://github.com/HajPasha/sentinel/actions/runs/49085641816) passed both provenance jobs. See the [candidate matrix](compatibility.md) and [draft](release-draft.md). The stable revision requires its own build and approval. |

## Requirements for a release draft

Leave a box open while any required evidence is missing. For each completed item, add links to the implementation, operating guide, reviewed sources and test results. A failed or skipped required check blocks stable release.

- [x] **v0.10.0** — Verify the repository rules and required PR checks in effect. Test the contribution process without release credentials. Review workflow permissions, dependency pins, update policy, security reporting and contributor documentation.
- [x] **v0.11.0** — Test shared rendering, selection retention, cancellation, safe defaults, language fallback and plan equality across locales. Verify malformed or executable translation data is rejected or treated as inert text.
- [ ] **v0.12.0** — Validate English and Persian coverage, including recovery warnings and mixed-direction values. Exercise small and large terminals, and walk through a Korean catalog contribution without Bash edits. Identify unlocalized external tool output.
- [x] **v0.13.0** — Demonstrate export, preview, comparison and repeat application on a second disposable VM. Check old profiles, secret exclusion, unsupported keys, private permissions and recovery limits.
- [x] **v0.14.0** — Document the supported module interface. Test a contributor module, duplicate IDs, missing metadata, unsupported capabilities and failure recovery. Ensure the build includes only reviewed code.
- [x] **v0.15.0** — Publish per-platform evidence for Ubuntu 22.04, 24.04 and 26.04, Debian 12 and 13, AMD64 and ARM64. Mark every scenario by actual environment. Repeat reboot and access recovery, test combined SSH and firewall trials, interrupted operations, failed writes and insufficient resources. Publish gaps and withhold unverified support claims.
- [ ] **v1.0.0-rc.1** — Freeze the candidate revision. Reproduce the build and compare bytes. Verify the SHA-256, signing identity, repository, workflow, source revision and build provenance. Reject a modified artifact. Rehearse installation, upgrade and documented recovery on disposable machines. Review all source references and remaining risks.
- [ ] **v1.0.0-rc.2 · UI redesign** — Record the chosen layout, implement the expanded guided workflow, test shared and persistent navigation, verify the [terminal matrix](ui-redesign.md#acceptance-matrix) and repeat release checks on the exact new build. Browser previews alone cannot pass this gate.
- [ ] **Draft review** — Present the exact proposed stable revision, release notes, artifact digests, verification commands, compatibility table, limitations and outstanding blockers to the maintainer. Record the approval decision separately.

## Publication boundary

Keep the stable tag and public release pending until the maintainer explicitly approves the draft. A candidate signature applies only to its own bytes. Rebuild and verify the exact final artifact if any bytes or version metadata change. Before publication verify the final assets and release permissions. After publication download the versioned artifact independently, recheck its digest and provenance and link the results here. Stop distribution and document recovery if verification fails.

## Source review

Start with the [operator’s guide and source map](operations.md) and [swap record](swap.md). Check each supported package version during final review. Keep per-platform gaps explicit in the compatibility results.
