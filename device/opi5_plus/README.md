# Orange Pi 5 Plus product target

This directory only adds product identities. It deliberately sets no
`PRODUCT_DEVICE`: the inherited makefiles keep `PRODUCT_DEVICE := opi5_pro`, so
Android resolves `device/opi/opi5_pro/BoardConfig.mk` and writes both boards
into the same `out/<variant>/target/product/opi5_pro` tree. Compiled
intermediates, `system.img` and `vendor.img` are therefore reused between the
Orange Pi 5 and Orange Pi 5 Plus.

The controller stages this directory into the source tree as a local Git
project (`tools/stage-device-target.sh`); it is not part of the pinned public
manifest.

Board differences live in the controller, not here:

- `rk3588-orangepi-5-plus.dtb` instead of `rk3588s-orangepi-5.dtb`
- `config.txt` with `boot_device=mmc`, `boot_devnum=0` (eMMC) and the Plus DTB
- a kernel fragment enabling `CONFIG_R8169` for the two RTL8125 ports
- a U-Boot built for the Plus

Peripheral configuration (audio routing, CEC, Bluetooth) is still inherited
from the Orange Pi 5 Pro product and is not yet retargeted.
