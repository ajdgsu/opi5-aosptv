#!/usr/bin/env bash
set -euo pipefail

# Build the vendor U-Boot for the Orange Pi 5 Plus and pack the boot blob.
#
# Mainline U-Boot v2026.10 carries no rk3588 display driver and the board hung
# before USB came up, so the board uses the vendor tree instead. Its SPL looks
# for the payload by partition name "uboot" and, failing that, at the fixed
# sector CONFIG_SYS_MMCSD_RAW_MODE_U_BOOT_SECTOR (0x4000). The image keeps no
# uboot partition, so the payload is placed at that sector inside the blob:
# loader at offset 0, uboot.img at 8 MiB, written at sector 64 as one file.

ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
source "$ROOT/lib/mirrors.sh"
source "$ROOT/lib/download-guard.sh"

OUTPUT=
while [[ $# -gt 0 ]]; do
  case "$1" in
    --output) OUTPUT=${2:-}; shift 2 ;;
    *) echo "Usage: $0 --output PATH" >&2; exit 2 ;;
  esac
done
[[ -n $OUTPUT ]] || { echo "Missing --output" >&2; exit 2; }

UBOOT_URL=$(opi5_github_url https://github.com/orangepi-xunlong/u-boot-orangepi)
UBOOT_REV=5e34a2115e1dd9128892b828d869f74677361a78
RKBIN_URL=$(opi5_github_url https://github.com/rockchip-linux/rkbin)
RKBIN_REV=3e288fe814e059dd06833495f845cab04ac20a5c
# The board's DRAM trains with the v1.16 blob (the vendor images ship it);
# v1.24 drops the TPL into a soft reset here.
DDR_URL=$(opi5_github_url https://github.com/armbian/rkbin)
DDR_REV=98f106532c684c1741c10d027566bfd3662a4698
DDR_BLOB=rk35/rk3588_ddr_lp4_2112MHz_lp5_2400MHz_v1.16.bin
DDR_INI_NAME=rk3588_ddr_lp4_2112MHz_lp5_2400MHz_v1.24.bin

BUILD="$ROOT/out/opi5/uboot-vendor"
UBOOT_SRC="$ROOT/remotes/uboot-vendor"
RKBIN="$ROOT/remotes/rkbin-vendor"
DDR_SRC="$ROOT/remotes/rkbin-ddr"
PATCH_DIR="$ROOT/config/uboot-vendor/patches"
FRAGMENT="$ROOT/config/uboot-vendor/opi5-plus.fragment"
CROSS_COMPILE=aarch64-linux-gnu-
OPI5_JOBS=${OPI5_JOBS:-26}
# The SPL falls back to the absolute sector CONFIG_SYS_MMCSD_RAW_MODE_U_BOOT_SECTOR
# (0x4000). The blob itself starts at sector 64, so the payload sits at that
# sector minus 0x40 inside the blob.
PAYLOAD_OFFSET=$(( (0x4000 - 0x40) * 512 ))

for tool in "${CROSS_COMPILE}gcc" dtc python3; do
  command -v "$tool" >/dev/null || { echo "Missing host tool: $tool" >&2; exit 2; }
done
python3 -c 'import elftools' 2>/dev/null || {
  echo "Missing host module: python3 elftools (pyelftools)" >&2; exit 2;
}

opi5_clone_pinned "$UBOOT_URL" "$UBOOT_SRC" "$UBOOT_REV"
opi5_clone_pinned "$RKBIN_URL" "$RKBIN" "$RKBIN_REV"
[[ -d $RKBIN/RKBOOT ]] || { echo "rkbin lacks RKBOOT" >&2; exit 2; }
opi5_clone_pinned "$DDR_URL" "$DDR_SRC" "$DDR_REV"
[[ -f $DDR_SRC/$DDR_BLOB ]] || { echo "Missing DDR blob: $DDR_BLOB" >&2; exit 2; }
# make.sh packs whatever the ini names; put the board's blob in that slot.
cp "$DDR_SRC/$DDR_BLOB" "$RKBIN/bin/rk35/$DDR_INI_NAME"
[[ -f $FRAGMENT ]] || { echo "Missing U-Boot fragment: $FRAGMENT" >&2; exit 2; }

# make.sh resolves rkbin as ../rkbin and runs in-tree, so build through a
# directory that holds both names.
mkdir -p "$BUILD"
ln -sfn "$RKBIN" "$BUILD/rkbin"
ln -sfn "$UBOOT_SRC" "$BUILD/u-boot"

for patch in "$PATCH_DIR"/*.patch; do
  if git -C "$UBOOT_SRC" apply --check "$patch" 2>/dev/null; then
    git -C "$UBOOT_SRC" apply "$patch"
  elif git -C "$UBOOT_SRC" apply --check --reverse "$patch" 2>/dev/null; then
    :
  else
    echo "Patch does not apply: $patch" >&2
    exit 2
  fi
done

# make.sh insists on python2, and the FIT generator it calls is py2-only; the
# patch above ports it, so a shim is enough.
SHIM="$ROOT/out/opi5/host-tools/bin"
if ! command -v python2 >/dev/null; then
  mkdir -p "$SHIM"
  ln -sfn "$(command -v python3)" "$SHIM/python2"
fi

# GCC 16 trips -Werror in this 2017.09 tree.
(
  cd "$BUILD/u-boot"
  rm -f rk3588_loader_*.bin uboot.img
  # Configure here rather than through make.sh so the fragment can be merged;
  # a bare ./make.sh then builds the existing .config.
  make orangepi_5_plus_defconfig
  scripts/kconfig/merge_config.sh -O . .config "$FRAGMENT"
  make olddefconfig
  grep -qx 'CONFIG_CMD_LED=y' .config || {
    echo "Fragment did not keep the LED command" >&2; exit 2;
  }
  grep -qx 'CONFIG_CMD_MISC=y' .config || {
    echo "Fragment did not keep the sleep command" >&2; exit 2;
  }
  # A header define, so it never reaches .config.
  grep -q 'define CONFIG_IMAGE_FORMAT_LEGACY' include/configs/rk3588_common.h || {
    echo "Legacy image format is not enabled" >&2; exit 2;
  }
  # make.sh derives its own job count from /proc/cpuinfo.
  PATH="$SHIM:$PATH" KCFLAGS=-Wno-error ./make.sh \
    CROSS_COMPILE="$CROSS_COMPILE"
)

mapfile -t loaders < <(find "$UBOOT_SRC" -maxdepth 1 -name 'rk3588_loader_*.bin')
(( ${#loaders[@]} == 1 )) || {
  echo "Expected one packed loader, found ${#loaders[@]}" >&2; exit 2;
}
[[ -f $UBOOT_SRC/uboot.img ]] || { echo "No uboot.img was produced" >&2; exit 2; }
# The FIT only carries nodes tagged for the SPL, so an untagged LED node
# silently disappears and the boot script aborts on the first "led".
grep -aq blue_led "$UBOOT_SRC/uboot.img" || {
  echo "The FIT device tree has no blue_led" >&2; exit 2;
}

work=$(mktemp "$BUILD/blob.XXXXXX")
idb="$work.idb"
trap 'rm -f -- "$work" "$idb"' EXIT
# The board boots from SPI NOR, which needs the new idblock form ("RKNS"), not
# the plain "LDR" loader that maskrom downloads.
"$RKBIN/tools/boot_merger" idb -n -l -o "$idb" "${loaders[0]}" >/dev/null
[[ $(head -c 4 "$idb") == RKNS ]] || { echo "idblock has no RKNS header" >&2; exit 2; }
cp --sparse=always "$idb" "$work"
[[ $(stat -c %s "$work") -le $PAYLOAD_OFFSET ]] || {
  echo "Loader overruns the payload sector" >&2; exit 2;
}
truncate -s "$PAYLOAD_OFFSET" "$work"
dd if="$UBOOT_SRC/uboot.img" of="$work" bs=512 seek=$(( PAYLOAD_OFFSET / 512 )) \
  conv=notrunc status=none
python3 "$ROOT/tools/verify-uboot.py" "$work"
install -m 0644 "$work" "$OUTPUT"
printf 'Built vendor U-Boot for Orange Pi 5 Plus: %s\n' "$OUTPUT"
