#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=/dev/null
source <(python3 scripts/catalog.py)
# shellcheck source=/dev/null
source src/core/messages.sh
# shellcheck source=/dev/null
source src/modules/users.sh
# shellcheck source=/dev/null
source src/core/ssh-guard.sh
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
reject() {
    if "$@"; then echo "Unexpected acceptance" >&2; exit 1; fi
}
valid_ssh_port 65535
valid_admin_name admin-user
for name in root 'hello world' '-option' 'name/../../root'; do reject valid_admin_name "$name"; done
for port in 0 65536 -1 '22;false' 022; do reject valid_ssh_port "$port"; done
ssh-keygen -q -t ed25519 -N '' -f "$tmp/key"
key=$(cat "$tmp/key.pub")
reject plain_key "restrict $key"
reject plain_key "ssh-ed25519 bogus"
reject plain_key "$key"$'\n'"$key"
read -r fp type data < <(plain_key "$key")
[[ $fp == "$(ssh-keygen -lf "$tmp/key.pub" | awk '{print $2}')" ]]
[[ $(append_public_key "$tmp" "$type" "$data" "$fp") == installed ]]
[[ $(append_public_key "$tmp" "$type" "$data" "$fp") == duplicate ]]
[[ $(stat -c '%a' "$tmp/.ssh/authorized_keys") == 600 ]]
mv "$tmp/.ssh/authorized_keys" "$tmp/original"
ln -s "$tmp/original" "$tmp/.ssh/authorized_keys"
reject append_public_key "$tmp" "$type" "$data" "$fp"

export admin=tester old_port=22 port=2201 managed=no
for factor in key totp; do
    export factor
    ssh_settings trial > "$tmp/trial"
    grep -Fxq 'Port 22' "$tmp/trial"
    grep -Fxq 'Port 2201' "$tmp/trial"
    reject grep -q '^PermitRootLogin no' "$tmp/trial"
    ssh_settings final > "$tmp/final"
    reject grep -q '^Port 22$' "$tmp/final"
    grep -Fxq 'PermitRootLogin no' "$tmp/final"
    grep -Fxq 'PasswordAuthentication no' "$tmp/final"
    if [[ -x /usr/sbin/sshd ]]; then
        for phase in trial final; do
            printf 'Include %s/%s\nHostKey %s/key\nUsePAM yes\n' "$tmp" "$phase" "$tmp" > "$tmp/config"
            actual=$(/usr/sbin/sshd -T -f "$tmp/config" -C user=tester,host=localhost,addr=127.0.0.1,lport=2201)
            expected=publickey
            if [[ $factor == totp ]]; then expected=publickey,keyboard-interactive:pam; fi
            grep -Fxq "authenticationmethods $expected" <<< "$actual"
        done
    fi
done
echo 'SSH policy and key checks passed'
