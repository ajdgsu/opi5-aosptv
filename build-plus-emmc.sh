#!/usr/bin/env bash
set -euo pipefail

# Build an Orange Pi 5 Plus image for the on-board eMMC and offer the guarded
# maskrom write command. Everything else is handled by build.sh.

ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
FLASH=false
ARGS=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --flash) FLASH=true; shift ;;
    *) ARGS+=("$1"); shift ;;
  esac
done

LOADER="$ROOT/remotes/rkbin/rk35/rk3588_spl_loader_v1.16.113.bin"
mkdir -p "$ROOT/.state"
LOG=$(mktemp "$ROOT/.state/plus-build.XXXXXX")
if ! "$ROOT/build.sh" --board opi5-plus --target emmc "${ARGS[@]}" | tee "$LOG"; then
  printf 'Build failed; log kept at %s\n' "$LOG" >&2
  exit 2
fi
IMAGE=$(sed -n 's/^Image: //p' "$LOG" | tail -n1)
SPI=$(sed -n 's/^SpiLoader: //p' "$LOG" | tail -n1)
rm -f "$LOG"
[[ -n $IMAGE && -f $IMAGE ]] || { echo "Build reported no image" >&2; exit 2; }
[[ -f $LOADER ]] || { echo "Missing maskrom loader: $LOADER" >&2; exit 2; }
TOOL=$("$ROOT/tools/build-rkdeveloptool.sh" | tail -n1)
[[ -x $TOOL ]] || { echo "rkdeveloptool build failed" >&2; exit 2; }

command=(pkexec "$ROOT/tools/emmc-maskrom.sh"
  --image "$IMAGE" --loader "$LOADER" --tool "$TOOL")
# The board boots from SPI NOR; without this the eMMC is written but the old
# boot loader stays in place.
[[ -n $SPI && -f $SPI ]] && command+=(--spi-loader "$SPI")
if [[ $FLASH == true ]]; then
  "${command[@]}"
else
  printf '\nWrite the boot loader to SPI and the image to the eMMC in maskrom mode with:\n'
  printf '%q ' "${command[@]}"
  printf '\n'
fi
