#!/usr/bin/env bash
set -euo pipefail

# Write a whole-disk image to the on-board eMMC through Rockchip maskrom.
# The image is deliberately small; userdata is grown to the real flash capacity
# afterwards and left unformatted so Android recreates it on first boot.

ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
source "$ROOT/lib/disk-layout.sh"

IMAGE= LOADER= TOOL=
while [[ $# -gt 0 ]]; do
  case "$1" in
    --image) IMAGE=${2:-}; shift 2 ;;
    --loader) LOADER=${2:-}; shift 2 ;;
    --tool) TOOL=${2:-}; shift 2 ;;
    --help|-h)
      echo "Usage: $0 --image PATH --loader PATH --tool PATH"
      exit 0
      ;;
    *) echo "Unknown option: $1" >&2; exit 2 ;;
  esac
done

die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
confirm() {
  local token=$1 prompt=$2 reply
  [[ ${OPI5_MASKROM_ASSUME_YES:-false} == true ]] && return 0
  [[ -r /dev/tty ]] || die "Confirmation requires an interactive terminal"
  printf '%s\nType %s to continue: ' "$prompt" "$token" >/dev/tty
  IFS= read -r reply </dev/tty || die "Unable to read confirmation"
  [[ $reply == "$token" ]] || die "Confirmation declined"
}

[[ $(id -u) -eq 0 || ${OPI5_MASKROM_ALLOW_NONROOT:-false} == true ]] ||
  die "This script must run as root through pkexec"
[[ -n $IMAGE && -f $IMAGE ]] || die "Missing --image"
[[ -n $LOADER && -f $LOADER ]] || die "Missing --loader"
[[ -n $TOOL && -x $TOOL ]] || die "Missing --tool"
for tool in dd sfdisk truncate cmp jq awk stat; do
  command -v "$tool" >/dev/null || die "Missing host tool: $tool"
done

mkdir -p "$ROOT/.state"
WORK=$(mktemp -d "$ROOT/.state/maskrom.XXXXXX")
trap 'rm -rf -- "$WORK"' EXIT

devices=$("$TOOL" ld | grep -c '^DevNo=' || true)
[[ $devices == 1 ]] || die "Expected exactly one maskrom device, found $devices"
# rci reports the raw Rockchip chip id, e.g. "35880000" for RK3588.
chip=$("$TOOL" rci | sed -n 's/^Chip Info: *//p' | tr -d '\r')
[[ $chip == *3588* ]] || die "Device reports chip '${chip:-unknown}', expected RK3588"
printf 'Maskrom device: %s\n' "$chip"
confirm MASKROM "This writes $(basename "$IMAGE") to the board eMMC and erases it."

"$TOOL" db "$LOADER"
info=$("$TOOL" rfi)
capacity=$(sed -n 's/.*Flash Size: *\([0-9][0-9]*\) Sectors.*/\1/p' <<<"$info" | head -n1)
[[ $capacity =~ ^[1-9][0-9]*$ ]] || die "Unable to read flash capacity"
minimum=$(( OPI5_USERDATA_START + OPI5_ALIGNMENT_SECTORS ))
(( capacity >= minimum )) || die "Flash capacity $capacity sectors is too small"
image_sectors=$(( $(stat -c %s "$IMAGE") / OPI5_SECTOR_SIZE ))
(( capacity >= image_sectors )) || die "Image is larger than the flash"
printf 'Flash capacity: %s sectors\n' "$capacity"

"$TOOL" wl 0 "$IMAGE"

# Rebuild the partition table for the real capacity so userdata fills the disk.
truncate -s "$(( capacity * OPI5_SECTOR_SIZE ))" "$WORK/full.img"
opi5_emit_sfdisk_layout "$WORK/full.img" | sfdisk --quiet "$WORK/full.img"
userdata_start=$(sfdisk --json "$WORK/full.img" |
  jq -er '.partitiontable.partitions[] | select(.name == "userdata") | .start')
[[ -n $userdata_start ]] || die "Generated partition table has no userdata partition"
dd if="$WORK/full.img" of="$WORK/gpt.bin" bs="$OPI5_SECTOR_SIZE" count=34 status=none
# The backup table must move to the real end of the flash as well, otherwise
# the disk carries a stale one from the image.
backup_start=$(( capacity - 33 ))
dd if="$WORK/full.img" of="$WORK/gpt-backup.bin" bs="$OPI5_SECTOR_SIZE" \
  skip="$backup_start" count=33 status=none
"$TOOL" wl 0 "$WORK/gpt.bin"
"$TOOL" wl "$backup_start" "$WORK/gpt-backup.bin"

# Drop the image's userdata superblock so Android formats the grown partition.
dd if=/dev/zero of="$WORK/zeros.bin" bs=1M count=1 status=none
"$TOOL" wl "$userdata_start" "$WORK/zeros.bin"

"$TOOL" rl 0 34 "$WORK/readback.bin"
cmp "$WORK/gpt.bin" "$WORK/readback.bin"
"$TOOL" rl "$backup_start" 33 "$WORK/readback-backup.bin"
cmp "$WORK/gpt-backup.bin" "$WORK/readback-backup.bin"
"$TOOL" rd
printf 'eMMC written; userdata spans sectors %s-%s and is unformatted.\n' \
  "$userdata_start" "$(( capacity - 1 ))"
