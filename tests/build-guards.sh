#!/usr/bin/env bash
set -Eeuo pipefail
export LC_ALL=C
scripts=$(realpath "$(dirname "$0")/../scripts")
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cd "$tmp"
export HOME="$tmp" GIT_CONFIG_GLOBAL="$tmp/gitconfig"
git config --global user.name test
git config --global user.email test@example.invalid
reject() {
  if "$@" > "$tmp/rejected" 2>&1; then
    echo "Unexpected acceptance: $*" >&2
    exit 1
  fi
}
git init -q upstream
echo fixture > upstream/README
git -C upstream add README
git -C upstream commit -qm fixture
git init -q pve
cd pve
for name in ubuntu-kernel zfsonlinux; do
  git -c protocol.file.allow=always submodule add -q "$tmp/upstream" "submodules/$name"
done
git commit -qm fixture
PVE_SHA=$(git rev-parse HEAD)
export PVE_SHA
(
  export GIT_TEST_ASSUME_DIFFERENT_OWNER=1
  git config --global --add safe.directory "$PWD"
  reject git -C submodules/ubuntu-kernel archive HEAD README
  grep -q 'dubious ownership' "$tmp/rejected"
  # Nested ZFS repositories are created by the container itself in production.
  bash "$scripts/check-build-sources.sh"
  reject git -C "$tmp/upstream" status
)
echo dirty >> submodules/ubuntu-kernel/README
reject bash "$scripts/check-build-sources.sh"
git -C submodules/ubuntu-kernel commit -qam changed
reject bash "$scripts/check-build-sources.sh"

export PVE_DIR="$PWD" KERNEL_VERSION=7.0.14-34
release=$KERNEL_VERSION-pve-t2
mkdir -p kernel/boot kernel/usr/lib/modules/"$release"/{kernel,zfs} headers/usr/src/linux-headers-"$release"
echo fixture > headers/usr/src/linux-headers-"$release"/Module.symvers
echo fixture > kernel/usr/lib/modules/"$release"/kernel/applesmc.ko
echo fixture > kernel/usr/lib/modules/"$release"/zfs/zfs.ko
echo CONFIG_SENSORS_APPLESMC=m > kernel/boot/config-"$release"
python3 - "$release" <<'PY'
import sys
data=bytearray(4096)
data[0x202:0x206]=b'HdrS'
data[0x20e:0x210]=(256).to_bytes(2,'little')
data[0x300:]=sys.argv[1].encode()+b' (fixture)\0'
open('kernel/boot/vmlinuz-'+sys.argv[1],'wb').write(data)
PY
build() {
  local name="proxmox-$1-$release"
  mkdir -p "$1/DEBIAN"
  cat > "$1/DEBIAN/control" <<CONTROL
Package: $name
Version: $KERNEL_VERSION
Architecture: ${2:-amd64}
Maintainer: Test <test@example.invalid>
Description: fixture
CONTROL
  dpkg-deb --root-owner-group --build "$1" "${name}_${KERNEL_VERSION}_amd64.deb" >/dev/null
}
validate="$scripts/validate-packages.sh"
build kernel
build headers
bash "$validate"
sha256sum --strict -c SHA256SUMS
build headers arm64
reject bash "$validate"
build headers
cp proxmox-headers*.deb proxmox-headers-other-pve-t2_extra.deb
reject bash "$validate"
rm proxmox-headers-other-pve-t2_extra.deb
mv kernel/usr/lib/modules/"$release"/kernel/applesmc.ko .
build kernel
reject bash "$validate"
mv applesmc.ko kernel/usr/lib/modules/"$release"/kernel/
sed -i 's/7.0.14-34/7.0.14-33/' kernel/boot/vmlinuz-"$release"
build kernel
reject bash "$validate"
truncate -s 256 proxmox-kernel*.deb
reject bash "$validate"
echo "Build guard tests passed"
