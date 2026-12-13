#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
app=dist/sentinel.sh
(cd dist && sha256sum -c SHA256SUMS)
before=$(sha256sum "$app")
bash scripts/build.sh
(cd dist && sha256sum -c SHA256SUMS)
"$app" --self-test
[[ $(sha256sum "$app") == "$before" ]]
for file in src/*.sh src/*/*.sh scripts/*.sh tests/*.sh tests/integration/*.sh "$app"; do
    bash -n "$file"
done
shellcheck scripts/*.sh tests/*.sh tests/integration/*.sh "$app"
[[ $("$app" --version) == "Sentinel $(cat VERSION)" ]]
"$app" --help | grep -q -- '--info'
info=$(bash <(cat "$app") --info)
for label in 'OS:' 'RAM total:' 'Swap total:' 'Timezone:' 'Root free:' 'SSH service:'; do
    grep -q "^$label" <<<"$info"
done
for args in '--invalid' '--info --version'; do
    read -ra flags <<< "$args"
    status=0
    "$app" "${flags[@]}" 2>/dev/null || status=$?
    [[ $status == 2 ]]
done
bash tests/setup.sh
python3 tests/config.py
python3 tests/profiles.py
python3 tests/modules.py
python3 tests/docs.py
bash tests/ssh-policy.sh
bash tests/validation.sh
bash tests/protection.sh
bash tests/network.sh
python3 tests/maintenance.py
python3 tests/audit.py
python3 tests/menu.py
python3 tests/guide.py
python3 tests/comparison.py
python3 tests/languages.py
python3 tests/bootstrap.py
echo 'Checks passed'
