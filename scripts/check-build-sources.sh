#!/usr/bin/env bash
# Run inside the disposable builder, from the pinned Proxmox checkout.
set -Eeuo pipefail
root=$(pwd -P)
[[ "$(git rev-parse HEAD)" == "${PVE_SHA:?missing PVE_SHA}" ]] || {
  echo "Unexpected Proxmox revision" >&2
  exit 1
}
for path in submodules/ubuntu-kernel submodules/zfsonlinux; do
  [[ "$(git ls-tree HEAD -- "$path")" == "160000 commit "* ]] || exit 1
  [[ "$(realpath -e "$path")" == "$root/$path" ]] || exit 1
  # The runner owns the validated checkout. Git in Docker runs as root.
  git config --global --add safe.directory "$root/$path"
  expected=$(git rev-parse "HEAD:$path")
  actual=$(git -C "$path" rev-parse HEAD)
  if [[ "$actual" != "$expected" || "$(git -C "$path" rev-parse --show-toplevel)" != "$root/$path" ]]; then
    echo "Unexpected submodule checkout: $path ($actual, expected $expected)" >&2
    exit 1
  fi
  git -C "$path" diff --quiet HEAD -- || {
    echo "Modified submodule: $path" >&2
    exit 1
  }
  echo "Verified $path @ $actual"
done
status=$(git submodule status --recursive)
if grep -q "^[^ ]" <<< "$status"; then
  echo "$status" >&2
  exit 1
fi
git -C submodules/ubuntu-kernel archive HEAD README | tar -tf - >/dev/null
