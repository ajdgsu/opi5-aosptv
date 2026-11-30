#!/usr/bin/env bash
set -euo pipefail

# Fetch the Orange Pi 5 Plus boot blob from a known-good vendor image.
#
# The vendor U-Boot built from orangepi-xunlong/u-boot-orangepi hangs before
# the console comes up on this board, while the blob shipped by Ubuntu-Rockchip
# boots it. Until the own build is fixed (see the board's U-Boot issue), take
# the loader and uboot.img straight out of that image: the raw image keeps the
# loader at byte 0x4000 and uboot.img at sector 0x4000, so extracting sectors
# 64 onwards yields the same shape the board expects at sector 64.

ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
source "$ROOT/lib/mirrors.sh"
source "$ROOT/lib/download-guard.sh"

IMAGE_URL=https://github.com/Joshua-Riek/ubuntu-rockchip/releases/download/v2.4.0/ubuntu-24.04-preinstalled-server-arm64-orangepi-5-plus.img.xz
# Sectors from the start of the image, and the length of the boot blob.
SKIP_SECTORS=64
BLOB_SECTORS=24576

OUTPUT=
while [[ $# -gt 0 ]]; do
  case "$1" in
    --output) OUTPUT=${2:-}; shift 2 ;;
    *) echo "Usage: $0 --output PATH" >&2; exit 2 ;;
  esac
done
[[ -n $OUTPUT ]] || { echo "Missing --output" >&2; exit 2; }

for tool in xz dd curl; do
  command -v "$tool" >/dev/null || { echo "Missing host tool: $tool" >&2; exit 2; }
done

mkdir -p "$ROOT/.state"
work=$(mktemp "$ROOT/.state/uboot-ref.XXXXXX")
trap 'rm -f -- "$work"' EXIT

# xz cannot seek, so stream and stop after the blob is complete.
curl -sL --max-time 600 "$IMAGE_URL" |
  xz -dc 2>/dev/null |
  dd of="$work" bs=512 skip="$SKIP_SECTORS" count="$BLOB_SECTORS" status=none ||
  true

[[ $(stat -c %s "$work") -eq $(( BLOB_SECTORS * 512 )) ]] || {
  echo "Short read from $IMAGE_URL" >&2; exit 2;
}
[[ $(head -c 4 "$work") == RKNS ]] || { echo "No RKNS idblock in the image" >&2; exit 2; }
[[ $(dd if="$work" bs=512 skip=$(( 0x4000 - SKIP_SECTORS )) count=1 status=none | head -c 4) == $'\xd0\x0d\xfe\xed' ]] || {
  echo "No FIT at the payload sector" >&2; exit 2;
}
python3 "$ROOT/tools/verify-uboot.py" "$work"
install -m 0644 "$work" "$OUTPUT"
printf 'Fetched reference U-Boot for Orange Pi 5 Plus: %s\n' "$OUTPUT"
