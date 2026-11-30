#
# SPDX-License-Identifier: Apache-2.0
#

# The shared Orange Pi 5 device tree keeps adbd on authenticated Ethernet/TCP
# because that board's dual-role port shares a controller with a USB-A socket.
# The Plus owns a dedicated USB-C port, so it ships a gadget-based USB script
# instead.  build/make/core/Makefile installs the first PRODUCT_COPY_FILES entry
# for a destination and ignores later ones, so the product makefiles inherit
# this file before device.mk and the copy below replaces the shared script.
PRODUCT_COPY_FILES += \
    device/opi/opi5_plus/init.opi5.usb.rc:$(TARGET_COPY_OUT_VENDOR)/etc/init/hw/init.opi5.usb.rc

# The M.2 slot carries an Intel AX200 (PCIe Wi-Fi plus USB Bluetooth) and the
# on-board RTL8125 PHYs load an MCU image, so the Plus needs firmware the
# shared USB-Wi-Fi bundle does not carry.
$(call inherit-product, device/opi/opi5_plus/firmware/pcie_wifi/pcie_wifi_firmware.mk)

# Generic.kl has no entry for DPAD_CENTER, TV, TV_INPUT, VOD or SETUP, so the IR
# receiver gets its own layout.  It is named after the input device, which is
# how InputReader picks it.
PRODUCT_COPY_FILES += \
    device/opi/opi5_plus/keylayout/gpio_ir_recv.kl:$(TARGET_COPY_OUT_VENDOR)/usr/keylayout/gpio_ir_recv.kl

PRODUCT_PACKAGES += Opi5Keys

# Both properties are system properties because a vendor rc script runs as
# vendor_init, which SELinux denies for them.
#
# adbd reads service.adb.root once at startup.  A build.prop value makes it keep
# root without a manual "adb root"; user builds are unaffected because
# ro.debuggable=0 still forces the privilege drop.
#
# persist.sys.usb.config is the only boot-time source of sys.usb.config, which
# init.usb.configfs.rc needs to bind the gadget, and AdbService derives the USB
# ADB setting from it.  build/make/tools/post_process_props.py adds it by
# itself only when ro.debuggable=1, so user builds would otherwise ship no USB
# ADB at all.  Setting it here is idempotent: the post-processing step leaves a
# value that already contains "adb" alone.
PRODUCT_SYSTEM_PROPERTIES += \
    service.adb.root=1 \
    persist.sys.usb.config=adb
