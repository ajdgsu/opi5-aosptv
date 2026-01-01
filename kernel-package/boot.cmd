# This board has no U-Boot console, so the LED reports progress: two blinks
# mean the script ran, one more after config.txt is imported, one more after
# the kernel and device tree loaded. A board without the LED just skips it.
led blue_led on; sleep 1; led blue_led off; sleep 1
led blue_led on; sleep 1; led blue_led off; sleep 1

setenv load_addr "0x9000000"
setenv boot_device "mmc"
setenv boot_devnum ""
setenv boot_partnum "1"
setenv root_partnum "2"
setenv prefix "/"

# U-Boot versions number the SD slot and the eMMC differently (the vendor tree
# has the eMMC as 1, the Ubuntu-Rockchip one as 0), so probe instead of trusting
# the number in config.txt. The card is tried first, which is the usual order.
# This hush has no `break`, so the first hit is latched in a separate variable.
setenv boot_devnum_found ""
for boot_devnum_probe in 0 1; do
    if test -z "${boot_devnum_found}"; then
        if load ${boot_device} ${boot_devnum_probe}:${boot_partnum} ${load_addr} ${prefix}config.txt; then
            setenv boot_devnum_found ${boot_devnum_probe}
        fi
    fi
done
if test -z "${boot_devnum_found}"; then
    echo "No boot partition on mmc 0 or 1"
    exit
fi
env import -t ${load_addr} ${filesize}
# config.txt carries its own boot_devnum; the probed one is authoritative.
setenv boot_devnum ${boot_devnum_found}
led blue_led on; sleep 1; led blue_led off; sleep 1

load ${boot_device} ${boot_devnum}:${boot_partnum} ${kernel_addr_r} ${prefix}Image
load ${boot_device} ${boot_devnum}:${boot_partnum} ${fdt_addr_r} ${prefix}${fdtfile}
led blue_led on; sleep 1; led blue_led off; sleep 1

if test "${recovery}" = "true"; then
    echo "Booting into Recovery...."
    load ${boot_device} ${boot_devnum}:${boot_partnum} ${ramdisk_addr_r} /uRecovery
    setenv recovery_bootargs "androidboot.boot_device=${boot_device}"
else
    echo "Booting into normal Android...."
    load ${boot_device} ${boot_devnum}:${boot_partnum} ${ramdisk_addr_r} /uRamdisk
    setenv recovery_bootargs ""
fi;


part uuid ${boot_device} ${boot_devnum}:${root_partnum} partuuid

setenv bootargs "loglevel=8 earlycon=uart8250,mmio32,0xfeb50000 console=ttyS2,1500000 no_console_suspend dyndbg=\"file drivers/base/power/main.c +p\" root=/dev/ram0 rootwait pcie_aspm=off nvme_core.default_ps_max_latency_us=0 firmware_class.path=/vendor/firmware androidboot.boot_part_uuid=${partuuid} ${recovery_bootargs} androidboot.hardware=opi5 androidboot.selinux=permissive"

booti ${kernel_addr_r} ${ramdisk_addr_r} ${fdt_addr_r}
