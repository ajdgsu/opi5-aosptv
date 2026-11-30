# Firmware for the M.2 module of the Plus.  The slot carries an Intel AX200,
# which is two functions: a PCIe Wi-Fi half driven by iwlwifi and a USB
# Bluetooth half driven by btusb.  Both load firmware at probe time, so without
# these files the radio enumerates and then stays dead.
#
# rtl_nic is the same story for the two on-board RTL8125 PHYs: r8169 runs
# without the MCU image but probes it on every link up.
OPI5_PCIE_WIFI_FIRMWARE_FILES := \
    iwlwifi-cc-a0-77.ucode \
    intel/ibt-20-1-3.ddc \
    intel/ibt-20-1-3.sfi \
    rtl_nic/rtl8125b-2.fw

PRODUCT_COPY_FILES += $(foreach file,$(OPI5_PCIE_WIFI_FIRMWARE_FILES),\
    device/opi/opi5_plus/firmware/pcie_wifi/files/$(file):$(TARGET_COPY_OUT_VENDOR)/firmware/$(file))

OPI5_PCIE_WIFI_FIRMWARE_LICENSES := \
    LICENCE.ibt_firmware \
    LICENCE.iwlwifi_firmware \
    LICENCE.rtlwifi_firmware.txt

PRODUCT_COPY_FILES += $(foreach file,$(OPI5_PCIE_WIFI_FIRMWARE_LICENSES),\
    device/opi/opi5_plus/firmware/pcie_wifi/licenses/$(file):$(TARGET_COPY_OUT_VENDOR)/etc/firmware/pcie_wifi/licenses/$(file))
