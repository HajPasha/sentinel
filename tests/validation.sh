#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=/dev/null
source src/modules/mirrors.sh
# shellcheck source=/dev/null
source src/modules/dns.sh
# shellcheck source=/dev/null
source src/modules/swap.sh

reject() {
    if "$@"; then echo "Unexpected success: $*" >&2; exit 1; fi
}
check_space 2048 3072
reject check_space 2048 3071
reject check_space 00 9999
reject check_space 99999 999999
valid_ip 10.1.1.254
for ip in 1.2.3.4.5 01.2.3.4 1.2.3.256 '-h' '1.2.3.4;echo'; do reject valid_ip "$ip"; done
dig() {
    if [[ $2 == @1.1.1.1 ]]; then
        printf 'example.org. 10 IN A 192.0.2.1\n;; Query time: 4 msec\n'
    else printf ';; Query time: 2 msec\n'; fi
}
[[ $(dns_probe 1.1.1.1) == '3/3, 4 ms' ]]
reject dns_probe 192.0.2.1

tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
cat > "$tmp/meta" <<EOF
Origin: Debian
Codename: trixie-updates
Date: $(date -Ru)
Architectures: amd64 arm64
 test 133 main/binary-amd64/Packages.xz
EOF
release_matches "$tmp/meta" debian trixie-updates amd64
reject release_matches "$tmp/meta" debian trixie-updates arm64
reject release_matches "$tmp/meta" debian bookworm-updates amd64
echo "Valid-Until: $(date -Ru -d yesterday)" >> "$tmp/meta"
reject release_matches "$tmp/meta" debian trixie-updates amd64
sed -i "/Valid-Until/d;s/^Date:.*/Date: $(date -Ru -d '9 days ago')/" "$tmp/meta"
reject release_matches "$tmp/meta" debian trixie-updates amd64
reject verify_release "$tmp/fake-key" "$tmp/meta" "$tmp/clear"
[[ $(known_mirrors debian iran | wc -l) == 4 ]]
[[ $(known_mirrors ubuntu global | wc -l) == 2 ]]
echo 'Address, DNS, disk space and archive checks passed'
