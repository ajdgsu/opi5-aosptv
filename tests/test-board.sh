#!/usr/bin/env bash
set -euo pipefail
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
source "$ROOT/lib/board.sh"

mkdir -p "$ROOT/.state"
TEST_ROOT=$(mktemp -d "$ROOT/.state/board-test.XXXXXX")
trap 'rm -rf -- "$TEST_ROOT"' EXIT

OPI5_BOARD=opi5 OPI5_TARGET=
opi5_resolve_board "$ROOT"
[[ $OPI5_BOARD == opi5 ]]
[[ $OPI5_DTB == rk3588s-orangepi-5.dtb ]]
[[ $OPI5_TARGET == nvme && $OPI5_BOOT_DEVICE == nvme && $OPI5_BOOT_DEVNUM == 0 ]]
[[ $OPI5_PRODUCT_SUFFIX == '' && $OPI5_IMAGE_PREFIX == OrangePi_5 ]]
[[ $OPI5_IMAGE_SIZE_MIB == 19456 ]]
[[ -z $OPI5_KERNEL_FRAGMENT && -z $OPI5_UBOOT_FRAGMENT && -z $OPI5_DEVICE_TARGET ]]
opi5_write_boot_config "$TEST_ROOT"
grep -qx 'boot_device=nvme' "$TEST_ROOT/config.txt"
grep -qx 'fdtfile=rk3588s-orangepi-5.dtb' "$TEST_ROOT/config.txt"
grep -qx 'fdtoverlay=android-sdcard.dtbo' "$TEST_ROOT/config.txt"

OPI5_BOARD=opi5-plus OPI5_TARGET=
unset OPI5_IMAGE_SIZE_MIB
opi5_resolve_board "$ROOT"
[[ $OPI5_DTB == rk3588-orangepi-5-plus.dtb ]]
[[ $OPI5_TARGET == emmc && $OPI5_BOOT_DEVICE == mmc && $OPI5_BOOT_DEVNUM == 0 ]]
[[ $OPI5_PRODUCT_SUFFIX == _plus && $OPI5_IMAGE_PREFIX == OrangePi_5_Plus ]]
[[ $OPI5_IMAGE_SIZE_MIB == 6144 ]]
[[ $OPI5_KERNEL_FRAGMENT == "$ROOT/config/kernel/opi5-plus.fragment" ]]
[[ $OPI5_KERNEL_PATCH == "$ROOT/config/kernel/opi5-plus-opp-24ghz.patch" ]]
[[ -f $OPI5_KERNEL_PATCH ]]
[[ $OPI5_UBOOT_FRAGMENT == "$ROOT/config/uboot/opi5-plus.fragment" ]]
[[ $OPI5_DEVICE_TARGET == device/opi/opi5_plus ]]
opi5_write_boot_config "$TEST_ROOT"
grep -qx 'boot_device=mmc' "$TEST_ROOT/config.txt"
grep -qx 'boot_devnum=0' "$TEST_ROOT/config.txt"
grep -qx 'fdtfile=rk3588-orangepi-5-plus.dtb' "$TEST_ROOT/config.txt"
! grep -q fdtoverlay "$TEST_ROOT/config.txt"

OPI5_TARGET=sdcard
opi5_resolve_board "$ROOT"
[[ $OPI5_BOOT_DEVICE == mmc && $OPI5_BOOT_DEVNUM == 1 ]]
OPI5_TARGET=nvme
opi5_resolve_board "$ROOT"
[[ $OPI5_BOOT_DEVICE == nvme ]]

# The Orange Pi 5 U-Boot numbers the media the other way round.
OPI5_BOARD=opi5
unset OPI5_IMAGE_SIZE_MIB
OPI5_TARGET=emmc
opi5_resolve_board "$ROOT"
[[ $OPI5_BOOT_DEVICE == mmc && $OPI5_BOOT_DEVNUM == 1 ]]
OPI5_TARGET=sdcard
opi5_resolve_board "$ROOT"
[[ $OPI5_BOOT_DEVICE == mmc && $OPI5_BOOT_DEVNUM == 0 ]]
OPI5_TARGET=floppy
if opi5_resolve_board "$ROOT" 2>/dev/null; then
  echo "Invalid target was accepted" >&2; exit 1
fi
OPI5_TARGET= OPI5_BOARD=opi9
if opi5_resolve_board "$ROOT" 2>/dev/null; then
  echo "Invalid board was accepted" >&2; exit 1
fi
OPI5_BOARD=opi5-plus OPI5_IMAGE_SIZE_MIB=0
if opi5_resolve_board "$ROOT" 2>/dev/null; then
  echo "Invalid image size was accepted" >&2; exit 1
fi

# The lunch targets must be registered and the product must not take over
# PRODUCT_DEVICE, so both boards keep sharing one output tree.
grep -q 'aosp_opi5_tv_oss_plus-cp2a-userdebug' "$ROOT/device/opi5_plus/AndroidProducts.mk"
grep -q 'aosp_opi5_tv_custom_plus-cp2a-user' "$ROOT/device/opi5_plus/AndroidProducts.mk"
! grep -q 'PRODUCT_DEVICE' "$ROOT/device/opi5_plus/aosp_opi5_tv_oss_plus.mk"
grep -q 'inherit-product, device/opi/opi5_pro/aosp_opi5_tv_oss.mk' \
  "$ROOT/device/opi5_plus/aosp_opi5_tv_oss_plus.mk"

# The 2.4 GHz point must be enabled on both A76 clusters at the regulator
# ceiling, and the patch must apply to the pinned board tree.
patch="$ROOT/config/kernel/opi5-plus-opp-24ghz.patch"
grep -q '^+++ b/arch/arm64/boot/dts/rockchip/rk3588-orangepi-5-plus.dts$' "$patch"
[[ $(grep -c '^+&cluster[12]_opp_table {' "$patch") -eq 2 ]]
[[ $(grep -c $'^+\t\topp-microvolt = <1050000 1050000 1050000>;' "$patch") -eq 2 ]]
[[ $(grep -c $'^+\t\topp-supported-hw = <0xff 0xffff>;' "$patch") -eq 2 ]]
if command -v patch >/dev/null; then
  fixture="$TEST_ROOT/kernel/arch/arm64/boot/dts/rockchip"
  mkdir -p "$fixture"
  printf '&vp1 {\n\tvp1_out_hdmi1: endpoint@ROCKCHIP_VOP2_EP_HDMI1 {\n\t\treg = <ROCKCHIP_VOP2_EP_HDMI1>;\n\t\tremote-endpoint = <&hdmi1_in_vp1>;\n\t};\n};\n' \
    > "$fixture/rk3588-orangepi-5-plus.dts"
  (cd "$TEST_ROOT/kernel" && patch -s -p1 < "$patch")
  grep -q 'opp-2400000000' "$fixture/rk3588-orangepi-5-plus.dts"
fi

echo "board tests passed"
