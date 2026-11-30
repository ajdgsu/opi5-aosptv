# Orange Pi 5 Plus product target

This directory adds the product identities plus the device-side USB gadget
script and property fragment. It deliberately sets no
`PRODUCT_DEVICE`: the inherited makefiles keep `PRODUCT_DEVICE := opi5_pro`, so
Android resolves `device/opi/opi5_pro/BoardConfig.mk` and writes both boards
into the same `out/<variant>/target/product/opi5_pro` tree. Compiled
intermediates, `system.img` and `vendor.img` are therefore reused between the
Orange Pi 5 and Orange Pi 5 Plus.

The controller stages this directory into the source tree as a local Git
project (`tools/stage-device-target.sh`); it is not part of the pinned public
manifest.

Board differences. The DTB, config.txt, kernel fragment and U-Boot are
controller-side; only the USB gadget script and its properties live here:

- `rk3588-orangepi-5-plus.dtb` instead of `rk3588s-orangepi-5.dtb`
- `config.txt` with `boot_device=mmc`, `boot_devnum=0` (eMMC) and the Plus DTB
- a kernel fragment enabling `CONFIG_R8169` for the two RTL8125 ports, plus
  `CONFIG_USB_ROLE_SWITCH` with the fusb302 Type-C controller so the port
  follows the negotiated role and publishes a UDC
- a U-Boot built for the Plus
- `init.opi5.usb.rc`, copied over the shared Ethernet-only script through
  `device_plus.mk`: adbd runs over a USB gadget on the USB-C port and no TCP
  listener is opened; `service.adb.root=1` keeps adbd root from boot on
  `userdebug` (`user` still drops to `shell`)

Only the adb and midi gadget functions are created. This kernel carries no MTP,
PTP, accessory or audio_source gadget functions, so selecting one of those USB
modes binds a configuration without interfaces.

Using the USB-C port in host mode (a stick or hub) unbinds the gadget, and
nothing rebinds it when the port returns to device mode. After that, or after
booting with a USB-C device attached, replug and reboot to get adb back.

Peripheral configuration (audio routing, CEC, Bluetooth) is still inherited
from the Orange Pi 5 Pro product and is not yet retargeted.
