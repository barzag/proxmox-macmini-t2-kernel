#!/usr/bin/env bash
# Discover the latest APT-published Proxmox kernel in the source series
# supported by the current pve-kernel/master integration (7.0).
# Do not choose an unrelated higher kernel series (such as 7.3).
set -Eeuo pipefail

PVE_KERNEL_SERIES="${PVE_KERNEL_SERIES:-7.0}"
if [[ ! "$PVE_KERNEL_SERIES" =~ ^[0-9]+\.[0-9]+$ ]]; then
  echo "ERROR: invalid PVE_KERNEL_SERIES: $PVE_KERNEL_SERIES" >&2
  exit 1
fi

RESULT="$(
  docker run --rm -e PVE_KERNEL_SERIES="$PVE_KERNEL_SERIES" debian:trixie bash -c '
    set -Eeuo pipefail
    export DEBIAN_FRONTEND=noninteractive

    apt-get update -qq
    apt-get install -y -qq ca-certificates curl >/dev/null

    curl --fail --location --silent --show-error \
      https://enterprise.proxmox.com/debian/proxmox-archive-keyring-trixie.gpg \
      -o /usr/share/keyrings/proxmox-archive-keyring.gpg

    cat > /etc/apt/sources.list.d/proxmox.sources <<EOF_SOURCES
Types: deb
URIs: http://download.proxmox.com/debian/pve
Suites: trixie
Components: pve-no-subscription
Signed-By: /usr/share/keyrings/proxmox-archive-keyring.gpg
EOF_SOURCES

    apt-get update -qq

    # The major.minor series is deliberately tied to the source repository.
    # Iterate candidate package names; never select an unresolvable APT name.
    series_re="${PVE_KERNEL_SERIES//./\\.}"
    best_package=""
    best_kernel=""
    best_version=""

    while IFS= read -r package; do
      [[ "$package" =~ ^proxmox-kernel-${series_re}\.[0-9]+-[0-9]+-pve$ ]] || continue
      kernel="${package#proxmox-kernel-}"
      kernel="${kernel%-pve}"
      version="$(apt-cache policy "$package" | awk "/Candidate:/ {print \$2; exit}")"
      [[ -n "$version" && "$version" != "(none)" ]] || continue

      # An unexpected revision or mismatch is not safe to build automatically.
      [[ "$version" == "$kernel" ]] || continue
      if [[ -z "$best_version" ]] || dpkg --compare-versions "$version" gt "$best_version"; then
        best_package="$package"
        best_kernel="$kernel"
        best_version="$version"
      fi
    done < <(apt-cache pkgnames)

    if [[ -z "$best_package" ]]; then
      echo "ERROR: no eligible published kernel found for source series ${PVE_KERNEL_SERIES}" >&2
      exit 1
    fi

    printf "%s|%s|%s\n" "$best_package" "$best_kernel" "$best_version"
  '
)"

IFS='|' read -r PACKAGE KERNEL VERSION <<< "$RESULT"
if [[ -z "$PACKAGE" || -z "$KERNEL" || -z "$VERSION" ]] ||
   [[ "$PACKAGE" != "proxmox-kernel-${KERNEL}-pve" ]] ||
   [[ "$KERNEL" != "$VERSION" ]] ||
   [[ "$KERNEL" != "$PVE_KERNEL_SERIES".* ]]; then
  echo "ERROR: inconsistent Proxmox kernel discovery result" >&2
  exit 1
fi

printf 'Source kernel series: %s\n' "$PVE_KERNEL_SERIES"
printf 'Published package: %s\n' "$PACKAGE"
printf 'Published kernel:  %s\n' "$KERNEL"
printf 'Package version:   %s\n' "$VERSION"

if [[ -n "${GITHUB_OUTPUT:-}" ]]; then
  {
    echo "package=$PACKAGE"
    echo "kernel=$KERNEL"
    echo "version=$VERSION"
  } >> "$GITHUB_OUTPUT"
fi
