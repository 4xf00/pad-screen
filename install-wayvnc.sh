#!/usr/bin/env bash
# install-wayvnc.sh - unpack wayvnc and its non-system dependencies into a user
# prefix, so a Wayland second screen works without root (no `pacman -S`).
#
# Usage: ./install-wayvnc.sh [DEST]        (default: ~/.local/opt/wayvnc)
# Env:   MIRROR=<arch mirror base>         (default: Tsinghua)
#
# Only wayvnc, neatvnc and aml are unpacked: every other shared library wayvnc
# needs is already present on an Arch/Omarchy system. The check at the end runs
# ldd and fails loudly if that assumption does not hold.
set -euo pipefail

MIRROR=${MIRROR:-https://mirrors.tuna.tsinghua.edu.cn/archlinux}
DEST=${1:-${DEST:-$HOME/.local/opt/wayvnc}}
PKGS=(wayvnc neatvnc aml)

for bin in bsdtar curl python3; do
  command -v "$bin" >/dev/null || { echo "$bin is required" >&2; exit 1; }
done

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

for p in "${PKGS[@]}"; do
  loc=$(curl -fsS --max-time 30 "https://archlinux.org/packages/search/json/?name=$p" |
        python3 -c 'import json,sys; r=json.load(sys.stdin)["results"][0]; print(r["repo"]+"/os/x86_64/"+r["filename"])')
  echo "fetching $p -> $loc"
  curl -fsS --max-time 300 -o "$tmp/$p.pkg.tar.zst" "$MIRROR/$loc"
done

mkdir -p "$DEST"
for p in "${PKGS[@]}"; do
  bsdtar -xf "$tmp/$p.pkg.tar.zst" -C "$DEST"
done

echo
if LD_LIBRARY_PATH="$DEST/usr/lib" ldd "$DEST/usr/bin/wayvnc" | grep -qi 'not found'; then
  echo "wayvnc still needs shared libraries that are not on this system:" >&2
  LD_LIBRARY_PATH="$DEST/usr/lib" ldd "$DEST/usr/bin/wayvnc" | grep -i 'not found' >&2
  echo "install those with pacman and re-run" >&2
  exit 1
fi

echo "installed into $DEST"
LD_LIBRARY_PATH="$DEST/usr/lib" "$DEST/usr/bin/wayvnc" --version
