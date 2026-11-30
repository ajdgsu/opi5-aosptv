#
# SPDX-License-Identifier: Apache-2.0
#

# Before device.mk, so its USB script copy wins; see device_plus.mk.
$(call inherit-product, device/opi/opi5_plus/device_plus.mk)
$(call inherit-product, device/opi/opi5_pro/aosp_opi5_tv_custom.mk)

OPI5_PRODUCT_DISPLAY_NAME := Orange Pi 5 Plus
PRODUCT_MODEL := Orange Pi 5 Plus
PRODUCT_NAME := aosp_opi5_tv_custom_plus
