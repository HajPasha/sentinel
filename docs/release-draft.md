# Sentinel 1.0.0 · Maintainer review draft

**Decision pending. Hold the stable tag and publication.** This is a proposed release description. The script under review identifies itself as `1.0.0-rc.1`. The stable build will have different bytes. This record and its Actions artifacts do not create a GitHub Release.

[Checklist](release-review.md) · [Platform evidence](compatibility.md) · [Operations and sources](operations.md) · [Changelog](../CHANGELOG.md)

**Historical RC.1 evidence.** Restrict this artifact to read-only checks due to the [swappiness issue](swap.md#existing-swappiness-files). Installation steps below document the completed rehearsal. Defer deployment until a corrected candidate is verified.

## Proposed notes

Sentinel guides Ubuntu and Debian administrators through one reviewed change at a time. Start with a local self-test and a dry run. The English and Persian menus support package preparation, timezone selection, swap management, resolver and archive checks, account preparation, SSH and firewall trials, security settings and local diagnostics.

- Save reusable, versioned setup choices in a private file. Review the plan again on each machine. Access policy, keys and credentials stay outside the profile.
- Inspect local change history and restore eligible system settings. Access trials have separate recovery timers. Keep an existing session and a working provider console available.
- Contribute a [translation](translation.md), [module](modules.md) or a reproducible [test](testing.md). The Korean catalog is a template for contributors. Report security issues through the [private reporting guidance](../SECURITY.md).

## Candidate identity and verification

| Field | Candidate |
| --- | --- |
| Version | `1.0.0-rc.1` |
| SHA-256 of `sentinel.sh` | `28d57ac33b48a9170b7f55553d9978194144025c64d1c4cd4849e8e3674fe832` |
| Source | [`3275e398ac2c191073232221c837df9d4e916b22`](https://github.com/HajPasha/sentinel/commit/3275e398ac2c191073232221c837df9d4e916b22) · [main run 49085641816](https://github.com/HajPasha/sentinel/actions/runs/49085641816) · [draft artifact](https://github.com/HajPasha/sentinel/actions/runs/49085641816/artifacts/16664711290) |
| Signing workflow | `HajPasha/sentinel/.github/workflows/test.yml` |
| Public evidence | [Attestation](https://github.com/HajPasha/sentinel/attestations/80508909) · [Verification job](https://github.com/HajPasha/sentinel/actions/runs/49085641816/job/150992083208) |
| Assets in the rehearsal | `sentinel.sh`, `SHA256SUMS` and `sentinel.sh.sigstore.json` |
| Stable revision, digest and approval | Pending a separate review of the final versioned bytes |

Use a current [GitHub CLI](https://cli.github.com/manual/gh_attestation_verify) with read access to public Actions artifacts. Match the successful **push** run to the commit in the [evidence log](evidence.md). The commands pin that exact run and commit. Treat an absent run, missing bundle, expired artifact or verification failure as a stop condition.

~~~bash
(
  set -eu
  repo=HajPasha/sentinel
  run=49085641816
  sha=3275e398ac2c191073232221c837df9d4e916b22
  [[ $run =~ ^[0-9]+$ && $sha =~ ^[a-f0-9]{40}$ ]]
  dir=$(mktemp -d)
  cd "$dir"
  gh run download "$run" -R "$repo" -n "sentinel-draft-$sha"
  echo '28d57ac33b48a9170b7f55553d9978194144025c64d1c4cd4849e8e3674fe832  sentinel.sh' | sha256sum --check -
  gh attestation verify sentinel.sh --repo "$repo" \
    --signer-workflow "$repo/.github/workflows/test.yml" \
    --source-digest "$sha" --source-ref refs/heads/main \
    --deny-self-hosted-runners --bundle sentinel.sh.sigstore.json
  gh attestation verify sentinel.sh --repo "$repo" \
    --signer-workflow "$repo/.github/workflows/test.yml" \
    --source-digest "$sha" --source-ref refs/heads/main --deny-self-hosted-runners
  bash sentinel.sh --self-test
  printf 'Checked directory: %s\n' "$dir"
)
~~~

The first signature check uses the downloaded bundle. The second asks GitHub about the current repository. Inspect the script before installation. The workflow retains draft artifacts for 30 days. The [GitHub provenance guide](https://docs.github.com/en/actions/how-tos/secure-your-work/use-artifact-attestations/use-artifact-attestations) explains the signing identity. The [workflow](../.github/workflows/test.yml) limits signing to the main push that changes candidate bytes after acceptance. A separate runner checks the download and requires verification to reject modified bytes. No job has repository contents write permission.

## Optional user installation and rollback

From the checked private directory, use an ordinary account. Confirm that `~/.local/bin` belongs to you. Choose another filename if `sentinel` already names an unrelated command. For upgrades first verify and save your old trusted copy. Run each step in order and stop if a check fails.

~~~bash
(
  set -eu
  bin="$HOME/.local/bin"
  mkdir -p "$bin"
  dest="$bin/sentinel"
  [[ -O $bin && ! -L $bin && ! -L $dest ]]
  stage=$(mktemp -d "$bin/.sentinel.XXXXXXXX")
  if [[ -e $dest ]]; then
    [[ -f $dest && -O $dest ]]
    cp -p "$dest" "$stage/previous"
  fi
  printf 'Keep this recovery directory: %s\n' "$stage"
  install -m 700 sentinel.sh "$stage/new"
  cmp sentinel.sh "$stage/new"
  mv -T "$stage/new" "$dest"
  "$dest" --version
  "$dest" --self-test
)
~~~

If you upgraded and need to revert, inspect the printed directory and use `mv -T /path/to/recovery/previous "$HOME/.local/bin/sentinel"` with your actual path. For a first installation remove only the copy you just installed. Replacing the script leaves host configuration untouched. Follow [configuration recovery](audit.md) or the separate [SSH](ssh.md) and [firewall](security.md) recovery procedures. Keep a VM snapshot before package work. The [upgrade fixture](../tests/integration/upgrade.sh) uses a private directory and checks a 0.9.0 profile before and after replacement and rollback.

## Before signing off

Check the effective repository rules, human language review, recovery coverage and documented gaps. Only the exact tested scenarios in the compatibility table carry a pass. Review the final stable revision, checksum, signing procedure and release notes together. Keep the stable release on hold until the maintainer explicitly approves it.
