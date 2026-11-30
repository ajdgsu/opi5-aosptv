#!/usr/bin/env bash
set -euo pipefail

# Write a whole-disk image to the on-board eMMC through Rockchip maskrom.
# The image is deliberately small; userdata is grown to the real flash capacity
# afterwards and left unformatted so Android recreates it on first boot.

ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
source "$ROOT/lib/disk-layout.sh"

IMAGE= LOADER= TOOL= SPI_LOADER=
while [[ $# -gt 0 ]]; do
  case "$1" in
    --image) IMAGE=${2:-}; shift 2 ;;
    --loader) LOADER=${2:-}; shift 2 ;;
    --spi-loader) SPI_LOADER=${2:-}; shift 2 ;;
    --tool) TOOL=${2:-}; shift 2 ;;
    --help|-h)
      echo "Usage: $0 --image PATH --loader PATH [--spi-loader PATH] --tool PATH"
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
[[ -z $SPI_LOADER || -f $SPI_LOADER ]] || die "Missing --spi-loader file"
for tool in dd sfdisk truncate cmp jq awk stat; do
  command -v "$tool" >/dev/null || die "Missing host tool: $tool"
done

mkdir -p "$ROOT/.state"
WORK=$(mktemp -d "$ROOT/.state/maskrom.XXXXXX")
trap 'rm -rf -- "$WORK"' EXIT

devices=$("$TOOL" ld | grep -c '^DevNo=' || true)
[[ $devices == 1 ]] || die "Expected exactly one maskrom device, found $devices"
if [[ -n $SPI_LOADER ]]; then
  # The blob holds a "RKNS" idblock at sector 64; the SPL takes the payload
  # from the fixed sector 0x4000, so the whole file goes to the SPI NOR as is.
  [[ $(head -c 4 "$SPI_LOADER") == RKNS ]] ||
    die "SPI loader has no RKNS idblock"
  (( $(stat -c %s "$SPI_LOADER") % OPI5_SECTOR_SIZE == 0 )) ||
    die "SPI loader is not sector aligned"
  confirm MASKROM "This overwrites the SPI boot flash with $(basename "$SPI_LOADER") and erases the eMMC."
else
  confirm MASKROM "This writes $(basename "$IMAGE") to the board eMMC and erases it."
fi

# The maskrom ROM answers only a subset of the protocol; chip and flash info
# both need the loader running. The chip query fails until then, so it also
# tells whether a loader from an interrupted run is still up: re-downloading
# over a live loader hangs, so only download when the query does not answer.
read_chip() {
  "$TOOL" rci | sed -n 's/^Chip Info: *//p' | tr -d '\r'
}
if ! chip=$(read_chip) || [[ -z $chip ]]; then
  "$TOOL" db "$LOADER"
  chip=$(read_chip) || die "Unable to read chip info"
fi
# rci prints the chip id as raw bytes with the most significant byte last, so
# RK3588 arrives as "38 38 35 33". Some builds print a plain hex word instead;
# accept both shapes.
[[ $chip == '38 38 35 33'* || $chip == *3588* ]] ||
  die "Device reports chip '${chip:-unknown}', expected RK3588"
printf 'Maskrom device: RK3588 (%s)\n' "$chip"

if [[ -n $SPI_LOADER ]]; then
  "$TOOL" cs 9
  spi_info=$("$TOOL" rfi) || die "Unable to read SPI flash info"
  spi_capacity=$(sed -n 's/.*Flash Size: *\([0-9][0-9]*\) Sectors.*/\1/p' <<<"$spi_info" | head -n1)
  [[ $spi_capacity =~ ^[1-9][0-9]*$ ]] || die "Unable to read SPI flash capacity"
  spi_sectors=$(( $(stat -c %s "$SPI_LOADER") / OPI5_SECTOR_SIZE ))
  (( spi_capacity >= 64 + spi_sectors )) || die "SPI loader does not fit the SPI flash"
  "$TOOL" wl 64 "$SPI_LOADER"
  "$TOOL" rl 64 "$spi_sectors" "$WORK/spi-readback.bin"
  # The loader stamps its own storage tag ("SNOR" and a descriptor) over the
  # zeroed idblock padding at 0x30, so compare around it rather than the whole
  # file: the header before it and everything from 0x60 on must match.
  cmp -n 48 "$SPI_LOADER" "$WORK/spi-readback.bin"
  cmp -i 96 "$SPI_LOADER" "$WORK/spi-readback.bin"
  printf 'SPI boot flash written and verified: sectors 64-%s\n' "$(( 63 + spi_sectors ))"
fi
"$TOOL" cs 1
info=$("$TOOL" rfi) || die "Unable to read flash info"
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
