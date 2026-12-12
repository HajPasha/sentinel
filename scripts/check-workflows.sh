#!/usr/bin/env bash
# Explicit developer check. Fetch the two verified tools outside the checkout.
set -euo pipefail
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
cd "$(dirname "$0")/.."
fetch_tool() {
    local url=$1 checksum=$2 name=$3
    curl -q --proto '=https' --proto-redir '=https' --retry 2 -fsSL --max-time 90 "$url" -o "$tmp/$name.tgz"
    printf '%s  %s\n' "$checksum" "$tmp/$name.tgz" | sha256sum -c -
    tar -xzf "$tmp/$name.tgz" -C "$tmp" --no-same-owner "$name"
}
fetch_tool https://github.com/rhysd/actionlint/releases/download/v1.7.12/actionlint_1.7.12_linux_amd64.tar.gz \
    8aca8db96f1b94770f1b0d72b6dddcb1ebb8123cb3712530b08cc387b349a3d8 actionlint
fetch_tool https://github.com/zizmorcore/zizmor/releases/download/v1.33.1/zizmor-x86_64-unknown-linux-gnu.tar.gz \
    3e6a301c7a820a2501915f5a9de8c0486da82bdec7965f068477538a98743d43 zizmor
"$tmp/actionlint"
"$tmp/zizmor" --offline --strict-collection .
