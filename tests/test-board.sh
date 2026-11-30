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
# The Orange Pi 5 keeps the U-Boot that ships in the kernel package.
[[ -z $OPI5_UBOOT_SOURCE ]]
[[ -z $OPI5_KERNEL_REQUIRED_SYMBOLS && -z $OPI5_USB_GADGET ]]
opi5_write_boot_config "$TEST_ROOT"
grep -qx 'boot_device=nvme' "$TEST_ROOT/config.txt"
grep -qx 'fdtfile=rk3588s-orangepi-5.dtb' "$TEST_ROOT/config.txt"
grep -qx 'fdtoverlay=android-sdcard.dtbo' "$TEST_ROOT/config.txt"

OPI5_BOARD=opi5-plus OPI5_TARGET=
unset OPI5_IMAGE_SIZE_MIB
opi5_resolve_board "$ROOT"
[[ $OPI5_DTB == rk3588-orangepi-5-plus.dtb ]]
[[ $OPI5_TARGET == emmc && $OPI5_BOOT_DEVICE == mmc && $OPI5_BOOT_DEVNUM == 1 ]]
[[ $OPI5_PRODUCT_SUFFIX == _plus && $OPI5_IMAGE_PREFIX == OrangePi_5_Plus ]]
[[ $OPI5_IMAGE_SIZE_MIB == 6144 ]]
[[ $OPI5_KERNEL_FRAGMENT == "$ROOT/config/kernel/opi5-plus.fragment" ]]
[[ $OPI5_KERNEL_PATCH == "$ROOT/config/kernel/opi5-plus-opp-24ghz.patch $ROOT/config/kernel/opi5-plus-debug-uart.patch $ROOT/config/kernel/opi5-plus-supply-nodes.patch $ROOT/config/kernel/opi5-plus-ir-pullup.patch $ROOT/config/kernel/opi5-plus-ir-keymap.patch" ]]
for patch in $OPI5_KERNEL_PATCH; do [[ -f $patch ]]; done
[[ $OPI5_UBOOT_FRAGMENT == "$ROOT/config/uboot/opi5-plus.fragment" ]]
# Mainline U-Boot has no rk3588 display driver yet, so the Plus uses the
# vendor tree to build its boot loader.
[[ $OPI5_UBOOT_SOURCE == vendor ]]
[[ $OPI5_DEVICE_TARGET == device/opi/opi5_plus ]]
[[ $OPI5_KERNEL_REQUIRED_SYMBOLS == 'CONFIG_R8169 CONFIG_USB_ROLE_SWITCH CONFIG_TYPEC CONFIG_TYPEC_FUSB302' ]]
[[ $OPI5_USB_GADGET == 1 ]]
opi5_write_boot_config "$TEST_ROOT"
grep -qx 'boot_device=mmc' "$TEST_ROOT/config.txt"
grep -qx 'boot_devnum=1' "$TEST_ROOT/config.txt"
grep -qx 'fdtfile=rk3588-orangepi-5-plus.dtb' "$TEST_ROOT/config.txt"
! grep -q fdtoverlay "$TEST_ROOT/config.txt"

OPI5_TARGET=sdcard
opi5_resolve_board "$ROOT"
[[ $OPI5_BOOT_DEVICE == mmc && $OPI5_BOOT_DEVNUM == 0 ]]
OPI5_TARGET=nvme
opi5_resolve_board "$ROOT"
[[ $OPI5_BOOT_DEVICE == nvme ]]
OPI5_TARGET=usb
opi5_resolve_board "$ROOT"
[[ $OPI5_BOOT_DEVICE == usb && $OPI5_BOOT_DEVNUM == 0 ]]

# The Orange Pi 5 U-Boot numbers the media the other way round.
OPI5_BOARD=opi5
unset OPI5_IMAGE_SIZE_MIB
OPI5_TARGET=emmc
opi5_resolve_board "$ROOT"
[[ $OPI5_BOOT_DEVICE == mmc && $OPI5_BOOT_DEVNUM == 1 ]]
OPI5_TARGET=sdcard
opi5_resolve_board "$ROOT"
[[ $OPI5_BOOT_DEVICE == mmc && $OPI5_BOOT_DEVNUM == 0 ]]
OPI5_TARGET=usb
opi5_resolve_board "$ROOT"
[[ $OPI5_BOOT_DEVICE == usb && $OPI5_BOOT_DEVNUM == 0 ]]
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

# The Plus runs adbd over a USB gadget: the product replaces the shared
# Ethernet-only script, keeps adbd root and opens no TCP listener. The override
# must be inherited before the board product because build/make/core/Makefile
# installs the first copy entry for a destination and ignores later ones.
grep -qx 'CONFIG_USB_ROLE_SWITCH=y' "$ROOT/config/kernel/opi5-plus.fragment"
usb_rc="$ROOT/device/opi5_plus/init.opi5.usb.rc"
grep -qF 'mount functionfs adb /dev/usb-ffs/adb uid=2000,gid=2000' "$usb_rc"
grep -qF 'setprop sys.usb.controller fc000000.usb' "$usb_rc"
grep -qF 'setprop sys.usb.configfs 1' "$usb_rc"
grep -qF 'mkdir /config/usb_gadget/g1/functions/midi.gs5' "$usb_rc"
# set -e ignores a negated command, so the failure must be raised explicitly.
if grep -qE '^[[:space:]]*setprop[[:space:]]+service\.adb\.tcp\.port([[:space:]]|$)' "$usb_rc"; then
  echo "USB gadget script enables TCP adb" >&2; exit 1
fi
grep -q '^    service\.adb\.root=1' "$ROOT/device/opi5_plus/device_plus.mk"
grep -q '^    persist\.sys\.usb\.config=adb' "$ROOT/device/opi5_plus/device_plus.mk"
grep -qF 'device/opi/opi5_plus/init.opi5.usb.rc:$(TARGET_COPY_OUT_VENDOR)/etc/init/hw/init.opi5.usb.rc' \
  "$ROOT/device/opi5_plus/device_plus.mk"

# The gadget contract is only enforced when the board asks for it, and the
# symbol guard must fail the build when the fragment loses a required option.
grep -qF -- '--usb-gadget "${OPI5_USB_GADGET:-}"' "$ROOT/build.sh"
grep -qF 'for symbol in $OPI5_KERNEL_REQUIRED_SYMBOLS' "$ROOT/build.sh"
grep -qF 'grep -qx "$symbol=y"' "$ROOT/build.sh"
for product_mk in aosp_opi5_tv_oss_plus.mk aosp_opi5_tv_custom_plus.mk; do
  parent_line=$(grep -n 'inherit-product, device/opi/opi5_pro/' \
    "$ROOT/device/opi5_plus/$product_mk" | cut -d: -f1)
  usb_line=$(grep -n 'inherit-product, device/opi/opi5_plus/device_plus.mk' \
    "$ROOT/device/opi5_plus/$product_mk" | cut -d: -f1)
  [[ $usb_line -lt $parent_line ]]
done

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
