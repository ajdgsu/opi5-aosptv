#!/usr/bin/env bash

# Board descriptors for the Orange Pi 5 family. The Android product and the
# legacy source paths stay named opi5_pro; only the board DTB, boot medium and
# presentation differ.

opi5_resolve_board() {
  local root=$1
  OPI5_BOARD=${OPI5_BOARD:-opi5}
  case "$OPI5_BOARD" in
    opi5)
      OPI5_PRODUCT_LABEL="Orange Pi 5"
      OPI5_PRODUCT_SUFFIX=
      OPI5_IMAGE_PREFIX=OrangePi_5
      OPI5_DTB=rk3588s-orangepi-5.dtb
      OPI5_KERNEL_PACKAGE_SUFFIX=
      OPI5_KERNEL_FRAGMENT=
      OPI5_KERNEL_REQUIRED_SYMBOLS=
      OPI5_KERNEL_PATCH=
      OPI5_UBOOT_FRAGMENT=
      OPI5_UBOOT_SOURCE=
      OPI5_DEVICE_TARGET=
      OPI5_USB_GADGET=
      OPI5_DEFAULT_TARGET=nvme
      OPI5_DEFAULT_IMAGE_SIZE_MIB=19456
      OPI5_BOOT_CONFIG_OVERLAY=android-sdcard.dtbo
      # U-Boot for the Orange Pi 5 numbers SD as mmc0 and eMMC as mmc1.
      OPI5_EMMC_DEVNUM=1
      OPI5_SDCARD_DEVNUM=0
      ;;
    opi5-plus)
      OPI5_PRODUCT_LABEL="Orange Pi 5 Plus"
      OPI5_PRODUCT_SUFFIX=_plus
      OPI5_IMAGE_PREFIX=OrangePi_5_Plus
      OPI5_DTB=rk3588-orangepi-5-plus.dtb
      OPI5_KERNEL_PACKAGE_SUFFIX=-plus
      OPI5_KERNEL_FRAGMENT="$root/config/kernel/opi5-plus.fragment"
      OPI5_KERNEL_REQUIRED_SYMBOLS="CONFIG_R8169 CONFIG_USB_ROLE_SWITCH CONFIG_TYPEC CONFIG_TYPEC_FUSB302"
      # The debug UART is disabled in the SoC tree and muxed to m1 there; the
      # board's three-pin header is m0, so the console would be dead without it.
      OPI5_KERNEL_PATCH="$root/config/kernel/opi5-plus-opp-24ghz.patch $root/config/kernel/opi5-plus-debug-uart.patch $root/config/kernel/opi5-plus-supply-nodes.patch $root/config/kernel/opi5-plus-ir-pullup.patch $root/config/kernel/opi5-plus-ir-keymap.patch"
      OPI5_UBOOT_FRAGMENT="$root/config/uboot/opi5-plus.fragment"
      # The vendor tree builds and boots this board from SPI; `reference` pulls
      # the same U-Boot out of the Ubuntu-Rockchip image instead.
      OPI5_UBOOT_SOURCE=vendor
      OPI5_DEVICE_TARGET=device/opi/opi5_plus
      OPI5_USB_GADGET=1
      OPI5_DEFAULT_TARGET=emmc
      OPI5_DEFAULT_IMAGE_SIZE_MIB=6144
      OPI5_BOOT_CONFIG_OVERLAY=
      # The vendor U-Boot enumerates the SD slot as mmc 0 (sdmmc) and the
      # eMMC as mmc 1 (sdhci); boot.cmd probes both anyway.
      OPI5_EMMC_DEVNUM=1
      OPI5_SDCARD_DEVNUM=0
      ;;
    *)
      echo "Board must be opi5 or opi5-plus" >&2
      return 2
      ;;
  esac

  OPI5_TARGET=${OPI5_TARGET:-$OPI5_DEFAULT_TARGET}
  case "$OPI5_TARGET" in
    emmc) OPI5_BOOT_DEVICE=mmc; OPI5_BOOT_DEVNUM=$OPI5_EMMC_DEVNUM ;;
    sdcard) OPI5_BOOT_DEVICE=mmc; OPI5_BOOT_DEVNUM=$OPI5_SDCARD_DEVNUM ;;
    nvme) OPI5_BOOT_DEVICE=nvme; OPI5_BOOT_DEVNUM=0 ;;
    usb) OPI5_BOOT_DEVICE=usb; OPI5_BOOT_DEVNUM=0 ;;
    *) echo "Target must be emmc, sdcard, nvme or usb" >&2; return 2 ;;
  esac
  OPI5_IMAGE_SIZE_MIB=${OPI5_IMAGE_SIZE_MIB:-$OPI5_DEFAULT_IMAGE_SIZE_MIB}
  [[ $OPI5_IMAGE_SIZE_MIB =~ ^[1-9][0-9]*$ ]] || {
    echo "OPI5_IMAGE_SIZE_MIB must be a positive integer" >&2; return 2;
  }
  export OPI5_BOARD OPI5_TARGET OPI5_BOOT_DEVICE OPI5_BOOT_DEVNUM OPI5_IMAGE_SIZE_MIB
  export OPI5_PRODUCT_LABEL OPI5_PRODUCT_SUFFIX OPI5_IMAGE_PREFIX OPI5_DTB
  export OPI5_KERNEL_PACKAGE_SUFFIX OPI5_KERNEL_FRAGMENT OPI5_KERNEL_PATCH OPI5_UBOOT_FRAGMENT
  export OPI5_UBOOT_SOURCE
  export OPI5_KERNEL_REQUIRED_SYMBOLS
  export OPI5_DEVICE_TARGET OPI5_BOOT_CONFIG_OVERLAY OPI5_USB_GADGET
}

# The U-Boot script reads this file from the boot partition before loading the
# kernel, so it must match the board and the medium the image is written to.
opi5_write_boot_config() {
  local directory=$1
  {
    printf 'boot_device=%s\n' "$OPI5_BOOT_DEVICE"
    printf 'boot_devnum=%s\n' "$OPI5_BOOT_DEVNUM"
    printf 'boot_partnum=1\n'
    printf 'root_partnum=2\n'
    printf 'fdtfile=%s\n' "$OPI5_DTB"
    [[ -z $OPI5_BOOT_CONFIG_OVERLAY ]] || printf 'fdtoverlay=%s\n' "$OPI5_BOOT_CONFIG_OVERLAY"
    printf 'recovery=false\n'
  } > "$directory/config.txt"
}
