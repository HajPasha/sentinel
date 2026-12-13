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
