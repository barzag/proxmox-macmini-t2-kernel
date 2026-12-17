#!/usr/bin/env bash
set -Eeuo pipefail
export LC_ALL=C
cd "${PVE_DIR:-proxmox-pve-kernel}"
[[ "${KERNEL_VERSION:?}" =~ ^[0-9]+\.[0-9]+\.[0-9]+-[0-9]+$ ]] || exit 1
release="$KERNEL_VERSION-pve-t2"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
shopt -s nullglob
debs=(proxmox-{kernel,headers}-*-pve-t2_*.deb)
fail() { echo "ERROR: $*" >&2; exit 1; }
[[ ${#debs[@]} == 2 ]] || fail "Expected exactly two T2 packages"
for kind in kernel headers; do
  package="proxmox-$kind-$release"
  file="${package}_${KERNEL_VERSION}_amd64.deb"
  [[ -f "$file" && ! -L "$file" ]] || fail "Missing $file"
  [[ "$(dpkg-deb -f "$file" Package)" == "$package" &&
     "$(dpkg-deb -f "$file" Version)" == "$KERNEL_VERSION" &&
     "$(dpkg-deb -f "$file" Architecture)" == amd64 ]] || fail "Metadata mismatch in $file"
  # Read the complete payload, extracting only the files needed for checks.
  dpkg-deb --fsys-tarfile "$file" | tar -tf - > "$tmp/$kind.list"
done

kernel=${debs[0]}
headers=${debs[1]}
image="./boot/vmlinuz-$release"
config="./boot/config-$release"
symbols="./usr/src/linux-headers-$release/Module.symvers"
for path in "$image" "$config"; do
  dpkg-deb --fsys-tarfile "$kernel" | tar -xOf - "$path" > "$tmp/${path##*/}"
done
dpkg-deb --fsys-tarfile "$headers" | tar -xOf - "$symbols" > "$tmp/symbols"
[[ -s "$tmp/symbols" && -s "$tmp/vmlinuz-$release" ]] || fail "Empty kernel or headers"
grep -Fxq 'CONFIG_SENSORS_APPLESMC=m' "$tmp/config-$release" || fail "Missing AppleSMC config"
for module in applesmc zfs; do
  grep -E '^\./(usr/)?lib/modules/' "$tmp/kernel.list" |
    grep -F "/modules/$release/" |
    grep -E "/$module\.ko(\.(xz|gz|zst))?$" >/dev/null || fail "Missing $module for $release"
done
# Linux x86 boot protocol: HdrS and the kernel_version pointer.
python3 - "$tmp/vmlinuz-$release" "$release" <<'PY'
import sys
with open(sys.argv[1], 'rb') as f:
    data = f.read()
offset = 0x200 + int.from_bytes(data[0x20e:0x210], 'little')
if (data[0x202:0x206] != b'HdrS' or offset <= 0x200 or
        not data[offset:].startswith(sys.argv[2].encode() + b' ')):
    sys.exit('Kernel boot header or embedded release mismatch')
PY
sha256sum "$kernel" "$headers" > "$tmp/SHA256SUMS"
sha256sum --strict -c "$tmp/SHA256SUMS"
mv "$tmp/SHA256SUMS" SHA256SUMS
echo "Validated packages for $release (hardware untested)"
