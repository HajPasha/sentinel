# Recording changes and technical sources

[Roadmap](../architecture.md#release-roadmap) · [Release review](release-review.md) · [Worked example for swap](swap.md)

Every change to Sentinel needs a short, reproducible record. Keep the operating procedure beside the feature documentation, link it from the pull request and summarize user-visible changes in the changelog. For each milestone, update the release review with the tested revision, run links, failures and limitations.

## Which source governs a decision?

1. Check the current official manual for the exact target distribution and release. Record its release or package version and the date checked. For Ubuntu, start with [Ubuntu Server](https://documentation.ubuntu.com/server/) and [Ubuntu manpages](https://manpages.ubuntu.com/). For Debian, use the [Debian manuals](https://manpages.debian.org/) for the target suite.
2. Use upstream references for component semantics, including the [Linux kernel](https://docs.kernel.org/), [systemd](https://www.freedesktop.org/software/systemd/man/latest/) and [OpenSSH](https://www.openssh.com/manual.html). Verify availability against the packaged version. For repository behavior consult [GitHub Docs](https://docs.github.com/).
3. Cite the page and relevant section next to the step. If distributions disagree, describe each supported path and test it separately. Record unresolved differences before extending support.
4. Identify project choices explicitly. Cite the reason, trade-offs and limits of each policy. An example configuration or benchmark cannot establish a vendor recommendation.
5. Link a reproducible test on the relevant platform. Distinguish fixtures, containers, private namespaces, full VMs and physical devices. Keep failed attempts alongside successful reruns. Remove secrets and identifying data.

Recheck sources when a supported release, dependency or workflow changes and during release review. Replace broken references or record the gap. If a change only affects project wording, identify the project document or decision that governs it.

## Record for a change

| Field | What to write |
| --- | --- |
| Scope | Version, module, target distributions, architectures and user-visible behavior |
| Source | Publisher, page, section, version, URL and review date |
| Decision | Required behavior, Sentinel-specific choices, alternatives considered and limits |
| Before | Prerequisites, affected files, access, privileges, external contacts, resources and backups |
| Steps | Ordered actions, confirmation points, side effects and conditions that stop execution |
| Verify | Read-only checks, expected result, tested commit, test environment and CI job |
| Recover | Failure behavior, rollback steps, irreversible actions and when console access is needed |
| Follow-up | Known gaps, owner or milestone and conditions for rechecking |

## Roadmap review log

- **2026-12-13** — Retained the nine delivered milestones and split the remaining work into reviewable targets. Added a stable-release checklist and traced the v0.9.0 swap implementation to Ubuntu and upstream documentation. The [existing compatibility results](compatibility.md) remain scoped to the tested build. No new runtime coverage is claimed by this documentation change.
- **2026-12-13** — [Repository controls](../docs/repository-security.md) landed in [#3](https://github.com/HajPasha/sentinel/pull/3) after [16 jobs](https://github.com/HajPasha/sentinel/actions/runs/49031255818). Check GitHub settings separately.
- **2026-12-13** — [UI and catalogs](translation.md) landed in [#5](https://github.com/HajPasha/sentinel/pull/5) after [16 jobs](https://github.com/HajPasha/sentinel/actions/runs/49032187676). The automated tests use pseudo-terminals. The prior Android preview predates the full workflow.
- **2026-12-13** — [Profiles](automation.md) and [module registration](modules.md) in [#6](https://github.com/HajPasha/sentinel/pull/6). The [initial run](https://github.com/HajPasha/sentinel/actions/runs/49032916566) caught a missing administrator PATH in a profile preview. The [replacement](https://github.com/HajPasha/sentinel/actions/runs/49033036047) uses the read-only procfs value.
- **2026-12-13** — Added an [operating record](operations.md), a [combined access trial](testing.md#access-and-interruption-checks-for-015), interruption cleanup and low-space checks. Validate CI before crediting recovery coverage.
- **2026-12-13** — [Combined trial](https://github.com/HajPasha/sentinel/actions/runs/49033791946/job/150823728046) verified fresh login through a separate loopback daemon, UFW confirmation, expiry and reconnection. Added persistent [localized helper output](translation.md#messages-during-administrative-work), a wide-character review and [module lifecycle fixture](modules.md).
- **2026-12-13** — [#8](https://github.com/HajPasha/sentinel/pull/8) passed [16 PR jobs](https://github.com/HajPasha/sentinel/actions/runs/49034479699). The [main run](https://github.com/HajPasha/sentinel/actions/runs/49077338185) includes [#4](https://github.com/HajPasha/sentinel/pull/4) and checkout 7.0.1. The candidate workflow retains the full upstream commit pin. English and Persian recovery bundles were exercised separately.
- **2026-12-13** — Prepared the [review draft](release-draft.md) and added an [upgrade rehearsal](../tests/integration/upgrade.sh) against the digest-pinned 0.9.0 baseline. Signing and artifact verification run only after acceptance on the main push. Leave the stable decision open.
- **2026-12-13** — [#9](https://github.com/HajPasha/sentinel/pull/9) passed [PR acceptance](https://github.com/HajPasha/sentinel/actions/runs/49085036868). Candidate [`3275e398ac2c191073232221c837df9d4e916b22`](https://github.com/HajPasha/sentinel/commit/3275e398ac2c191073232221c837df9d4e916b22) passed 18 jobs in the [main run 49085641816](https://github.com/HajPasha/sentinel/actions/runs/49085641816). The [matrix](compatibility.md) links each job. The separate verification runner downloaded the artifact, verified provenance, rejected changed bytes and ran the private install. See the [review draft](release-draft.md) for the checksum, signed workflow identity, download and recovery. No stable tag was created.
- **2026-12-13** — [Public attestation](https://github.com/HajPasha/sentinel/attestations/80508909) and [verification job](https://github.com/HajPasha/sentinel/actions/runs/49085641816/job/150992083208). A separate download from the pinned raw URL matched the committed bytes. The local self-test and default dry run passed in an unprivileged Debian 13 environment. In another clean copy, copying the Korean template to ko.json and rebuilding exposed the Korean labels and preserved the no-change setup preview at 36×14 and 80×24. These were pseudo-terminals. Human review of the expanded Persian workflows remains outstanding.
- **2026-12-13** — Reproduced the RC.1 swappiness replacement in an isolated filesystem. The new [regression cases](../tests/maintenance.py) failed on RC.1 and passed after the [guard](../src/modules/swap.sh) was added. Checked both invocation forms, preservation of existing settings, a second managed write and byte-for-byte recovery. See [behavior and migration](swap.md#existing-swappiness-files). This corrective snapshot has no release tag or signature.
- **2026-12-13** — Verified active GitHub rules for [main](https://github.com/HajPasha/sentinel/rules/29411113) and [v* tags](https://github.com/HajPasha/sentinel/rules/29411118). Main requires a current PR, resolved conversations and GitHub Actions checks `check` and `acceptance`. Force pushes and deletions are blocked. Existing release tags cannot be changed or deleted. See [policy and independent settings checks](repository-security.md). Private reporting and scanning settings are outside this ruleset verification.
- **2026-12-13** — [#11](https://github.com/HajPasha/sentinel/pull/11) merged as [41d42d2](https://github.com/HajPasha/sentinel/commit/41d42d205ef4d8653d27705603c95f56f0ff6b96) after [16 successful PR checks](https://github.com/HajPasha/sentinel/actions/runs/49110146090), including the [2 GiB Ubuntu 24.04 swap reboot and recovery job](https://github.com/HajPasha/sentinel/actions/runs/49110146090/job/151067780041). Both candidate-only jobs skipped on the PR. The historical RC.1 artifact remains read-only.
- **2026-12-13** — Added the [RC.2 storyboard and review procedure](ui-redesign.md). Chromium 131 browser checks covered 19 frames × 3 layouts × 4 size presets in paired English and Persian views at 320, 390 and 1440 CSS pixels. Narrow-screen overflow in chapter labels and long options was corrected and the sweep repeated. Checked shared selection, plan navigation, Skip, Back, inspection and reset. No remote requests observed. This tests the design file only. The reported Bitvise issue, full guided workflow and real terminal matrix stay open. Final review is paused.
