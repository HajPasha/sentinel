#!/usr/bin/env bash
# Boot a verified Ubuntu cloud image without a network adapter or shared folders.
set -euo pipefail
[[ $EUID != 0 && ${RUNNER_ENVIRONMENT:-} == github-hosted && ${GITHUB_ACTIONS:-} == true ]]
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
cp dist/sentinel.sh tests/integration/guest.sh "$work/"
cd "$work"
base=https://cloud-images.ubuntu.com/releases/noble/release
image=ubuntu-24.04-server-cloudimg-amd64.img
fingerprint=D2EB44626FDDC30B513D5BB71A5D6C4C7DB87C81
fetch() { curl --fail --silent --show-error --location --retry 3 --max-time 180 --proto '=https' "$1" -o "$2"; }
for asset in SHA256SUMS SHA256SUMS.gpg "$image"; do fetch "$base/$asset" "$asset"; done
export GNUPGHOME="$work/gnupg"
mkdir -m 700 "$GNUPGHOME"
if [[ -f /usr/share/keyrings/ubuntu-cloudimage-keyring.gpg ]]; then
    gpg --batch --import /usr/share/keyrings/ubuntu-cloudimage-keyring.gpg
else
    fetch "https://keyserver.ubuntu.com/pks/lookup?op=get&search=0x$fingerprint" cloud.asc
    gpg --batch --import cloud.asc
fi
gpg --batch --export "$fingerprint" > trusted.gpg
gpgv --keyring "$work/trusted.gpg" SHA256SUMS.gpg SHA256SUMS
awk -v img="$image" '$2==img || $2=="*"img {print $1"  "img}' SHA256SUMS > chosen.sha256
sha256sum --check chosen.sha256
qemu-img resize -f qcow2 "$image" 10G
printf 'instance-id: sentinel-guest\nlocal-hostname: sentinel-guest\n' > meta-data
cat > user-data <<YAML
#cloud-config
write_files:
  - path: /root/sentinel.sh
    permissions: '0700'
    encoding: b64
    content: $(base64 -w0 sentinel.sh)
  - path: /var/lib/cloud/scripts/per-boot/90-sentinel
    permissions: '0700'
    encoding: b64
    content: $(base64 -w0 guest.sh)
YAML
# Explicitly configure no interfaces on this offline image.
printf 'version: 2\nethernets: {}\n' > network-config
cloud-localds --network-config=network-config seed.img user-data meta-data
accelerator=tcg
if [[ -c /dev/kvm ]]; then
    sudo setfacl -m "u:$(id -un):rw" /dev/kvm
    accelerator=kvm
fi
echo "QEMU 2 GiB with $accelerator"
rc=0
timeout -k 10 540 qemu-system-x86_64 -accel "$accelerator" -smp 2 -m 2048 \
    -smbios type=1,product=SentinelDisposable -display none -monitor none -nic none \
    -serial file:boot.log -serial file:result.log -drive "file=$image,format=qcow2,if=virtio" \
    -drive file=seed.img,format=raw,if=virtio,readonly=on || rc=$?
cat result.log
for milestone in CREATED PERSISTED RESIZED REMOVED PASS; do
    grep -q "^GUEST-$milestone " result.log || rc=1
done
if (( rc != 0 )) || grep -Eq '^GUEST-(FAIL|ERROR)' result.log; then
    tail -40 boot.log
    exit 1
fi
