# Repository safeguards and release boundaries

[Release review](release-review.md) · [Contributing](../CONTRIBUTING.md) · [Private reporting](../SECURITY.md)

Reviewed 2026-12-13. These are configuration instructions. Committing JSON does not enable GitHub settings. The [review log](evidence.md#roadmap-review-log) records the verified main and release tag rules. Recheck after changes.

## Test and review

1. The test jobs in the [check workflow](../.github/workflows/test.yml) use disposable hosted machines and read-only repository access. Pull requests, pushes to main, manual runs and weekly runs exercise the same matrix. Keep environment secrets, signing identities and release access out of these jobs. Review new contributor workflows before approving execution. See [GitHub secure use](https://docs.github.com/en/actions/reference/security/secure-use).
2. Checkout is pinned to a full commit and credential persistence is off. Dependabot proposes action updates weekly. Verify the upstream tag, release notes and commit before merging. [The workflow check](../scripts/check-workflows.sh) checks downloaded [actionlint](https://github.com/rhysd/actionlint/releases/tag/v1.7.12) and [zizmor](https://github.com/zizmorcore/zizmor/releases/tag/v1.33.1) binaries against recorded SHA-256 values before running them. Review these tool versions and digests manually during release preparation. Two newer hosted runner labels are declared for the linter only.
3. The acceptance job requires every job group to succeed. Its dependency list and expected count must change together. Failed, skipped and cancelled groups cannot satisfy its assertion. Inspect the merge revision and rerun after changes.

## Protect the repository

With repository administration access, inspect existing rules before adding [branch](../.github/rulesets/branch.json) and [tag](../.github/rulesets/tag.json) rules via **Settings → Rules → Rulesets**. Use GitHub’s [available rules](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/available-rules-for-rulesets) and [REST schema](https://docs.github.com/en/rest/repos/rules) to check the effective configuration.

- Require a current PR, resolved conversations, GitHub Actions checks named `check` and `acceptance`, and prevent deletion and force pushes to main. The solo-maintainer policy uses zero required independent approvals. Add independent review when another maintainer joins.
- Restrict updates and deletion of existing `v*` tags. Tag creation remains a separate release permission. Never treat a tag alone as authorization to publish.
- Check private vulnerability reporting, secret scanning and push protection in repository settings. Confirm access with a contributor account before advertising these controls as active.
- Inspect effective rules on main and the release tag pattern after applying them. Verify a new PR requires the intended checks. If a required job is renamed, update the rules in coordination with the workflow. Preserve previous settings for recovery. Never weaken a rule just to merge a failing change.

## Release rehearsal

Use an isolated, reviewed workflow for the exact approved revision. Grant only the signing job the token and attestation permissions required by [GitHub build provenance](https://docs.github.com/en/actions/how-tos/secure-your-work/use-artifact-attestations/use-artifact-attestations). Keep publication separate. Verify artifact identity and digest before any privileged execution. A modified copy must fail verification.

Prepare all assets and release notes before approval. [Immutable releases](https://docs.github.com/en/code-security/concepts/supply-chain-security/immutable-releases) protect published assets and tags. Follow [GitHub release verification](https://docs.github.com/en/code-security/how-tos/secure-your-supply-chain/secure-your-dependencies/verify-release-integrity) on an independent download. If a published asset is wrong, withdraw the recommendation, explain the impact and prepare a corrected version with fresh evidence.

## Check the live rules

Use an authenticated maintainer session to view **Settings → Rules → Rulesets**. The repository JSON files are proposals until GitHub reports the matching active rules. For a read-only check, use [GitHub’s ruleset endpoints](https://docs.github.com/en/rest/repos/rules) with the GitHub CLI.

~~~bash
gh api repos/HajPasha/sentinel/rules/branches/main
gh api --paginate repos/HajPasha/sentinel/rulesets
~~~

If a rule already exists, compare its target, exceptions, checks and enforcement before editing it. With an administrator session, use **New ruleset → Import a ruleset** on the branch and tag files separately. Verify there are no unintended bypasses. Test the next PR before considering enforcement complete. Keep the existing rules intact while reviewing overlaps.

The [candidate rehearsal](release-draft.md) runs only for an accepted main push with changed candidate script bytes. The two candidate jobs skip PRs, scheduled checks and manual tests. All seven acceptance groups still have to pass. The signing job checks out committed bytes with credential persistence disabled. The verification job runs on a separate runner without signing permission. Neither can publish a GitHub Release or create a tag.
