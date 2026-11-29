#!/usr/bin/env bash
set -euo pipefail

# Build the Orange Pi 5 Plus U-Boot with the upstream board port and the
# Armbian RK3588 cold-boot fixes. The recipe mirrors Armbian's
# config/boards/orangepi5-plus.conf: mainline tag, BL31 and DDR blobs from
# rkbin, binman output written at sector 64.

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

UBOOT_URL=$(opi5_github_url https://github.com/u-boot/u-boot)
# v2026.01 still ships a SWIG wrapper that breaks on Python 3.14; v2026.10
# carries the fixed wrapper and the same board support.
UBOOT_REV=a58e2b7af42c179ace2c6210de0a219fa3f3cf3c
RKBIN_URL=$(opi5_github_url https://github.com/armbian/rkbin)
RKBIN_REV=98f106532c684c1741c10d027566bfd3662a4698
BL31=rk35/rk3588_bl31_v1.48.elf
DDR_BLOB=rk35/rk3588_ddr_lp4_2112MHz_lp5_2400MHz_v1.20_20250926.bin

UBOOT_SRC="$ROOT/remotes/uboot"
RKBIN="$ROOT/remotes/rkbin"
BUILD_OUT="$ROOT/out/opi5/uboot"
FRAGMENT="$ROOT/config/uboot/opi5-plus.fragment"
PATCH_DIR="$ROOT/config/uboot/patches"
# U-Boot has no LLVM=1 support, so the cross GCC is used for the target.
CROSS_COMPILE=aarch64-linux-gnu-
OPI5_JOBS=${OPI5_JOBS:-26}

for tool in "${CROSS_COMPILE}gcc" cc; do
  command -v "$tool" >/dev/null || { echo "Missing host tool: $tool" >&2; exit 2; }
done
[[ -f $FRAGMENT ]] || { echo "Missing U-Boot fragment: $FRAGMENT" >&2; exit 2; }

# U-Boot's host tools still use the OpenSSL ENGINE API, which OpenSSL 4 removed.
# Link them against the 3.x compatibility library when the default one lacks it.
OPENSSL_LDFLAGS=()
mkdir -p "$ROOT/.state"
probe=$(mktemp -d "$ROOT/.state/openssl-probe.XXXXXX")
printf '#include <openssl/engine.h>\nint main(void){ENGINE *e=0; ENGINE_finish(e); return 0;}\n' > "$probe/p.c"
if ! cc "$probe/p.c" -o "$probe/p" -lcrypto 2>/dev/null; then
  if [[ -e /usr/lib/libcrypto.so.3 && -e /usr/lib/libssl.so.3 ]]; then
    shim="$ROOT/out/opi5/host-tools/openssl3"
    mkdir -p "$shim"
    ln -sf /usr/lib/libcrypto.so.3 "$shim/libcrypto.so"
    ln -sf /usr/lib/libssl.so.3 "$shim/libssl.so"
    OPENSSL_LDFLAGS=("HOSTLDFLAGS=-L$shim")
  else
    rm -rf -- "$probe"
    echo "Host OpenSSL lacks the ENGINE API and libcrypto.so.3 is unavailable" >&2
    exit 2
  fi
fi
rm -rf -- "$probe"

opi5_clone_pinned "$UBOOT_URL" "$UBOOT_SRC" "$UBOOT_REV"
opi5_clone_pinned "$RKBIN_URL" "$RKBIN" "$RKBIN_REV"
for blob in "$RKBIN/$BL31" "$RKBIN/$DDR_BLOB"; do
  [[ -f $blob ]] || { echo "Missing rkbin blob: $blob" >&2; exit 2; }
done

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

mkdir -p "$BUILD_OUT"
make -C "$UBOOT_SRC" O="$BUILD_OUT" orangepi-5-plus-rk3588_defconfig
"$UBOOT_SRC/scripts/kconfig/merge_config.sh" -O "$BUILD_OUT" \
  "$BUILD_OUT/.config" "$FRAGMENT"
make -C "$UBOOT_SRC" O="$BUILD_OUT" olddefconfig
for symbol in CONFIG_BOOTSTD_FULL CONFIG_BOOTSTD_DEFAULTS CONFIG_CMD_FAT CONFIG_CMD_PART; do
  grep -qx "$symbol=y" "$BUILD_OUT/.config" || {
    echo "U-Boot fragment did not enable $symbol" >&2; exit 2;
  }
done

make -C "$UBOOT_SRC" O="$BUILD_OUT" CROSS_COMPILE="$CROSS_COMPILE" -j"$OPI5_JOBS" "${OPENSSL_LDFLAGS[@]}" \
  BL31="$RKBIN/$BL31" ROCKCHIP_TPL="$RKBIN/$DDR_BLOB"

BUILT="$BUILD_OUT/u-boot-rockchip.bin"
[[ -f $BUILT ]] || { echo "U-Boot build produced no u-boot-rockchip.bin" >&2; exit 2; }
python3 "$ROOT/tools/verify-uboot.py" "$BUILT"
install -m 0644 "$BUILT" "$OUTPUT"
printf 'Built U-Boot for Orange Pi 5 Plus: %s\n' "$OUTPUT"
