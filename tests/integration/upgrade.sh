#!/usr/bin/env bash
# Private user install, replacement and file-level rollback. No system changes.
set -euo pipefail
[[ $EUID != 0 ]]
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
(
    cd previous/dist
    echo 'c23707545c24afe997fa7604f48be08e33212d277763b5d1d5550254dee4d615  sentinel.sh' | sha256sum -c -
)
(cd dist && sha256sum -c SHA256SUMS)
install -m 700 previous/dist/sentinel.sh "$tmp/sentinel"
"$tmp/sentinel" --version | grep -Fx 'Sentinel 0.9.0'
"$tmp/sentinel" --config-example > "$tmp/setup.ini"
"$tmp/sentinel" --config "$tmp/setup.ini" --dry-run | grep -Fx 'No changes needed.'
cp -p "$tmp/sentinel" "$tmp/saved"
install -m 700 dist/sentinel.sh "$tmp/staged"
mv -T "$tmp/staged" "$tmp/sentinel"
"$tmp/sentinel" --version | grep -Fx "Sentinel $(cat VERSION)"
"$tmp/sentinel" --self-test
"$tmp/sentinel" --config "$tmp/setup.ini" --dry-run | grep -Fx 'No changes needed.'
mv -T "$tmp/saved" "$tmp/sentinel"
cmp previous/dist/sentinel.sh "$tmp/sentinel"
"$tmp/sentinel" --config "$tmp/setup.ini" --dry-run | grep -Fx 'No changes needed.'
