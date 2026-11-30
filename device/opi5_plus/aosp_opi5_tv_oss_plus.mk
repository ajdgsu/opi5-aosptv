#
# SPDX-License-Identifier: Apache-2.0
#

# Before device.mk, so its USB script copy wins; see device_plus.mk.
$(call inherit-product, device/opi/opi5_plus/device_plus.mk)
$(call inherit-product, device/opi/opi5_pro/aosp_opi5_tv_oss.mk)

# The common makefile expands PRODUCT_MODEL immediately, so both the display
# name and the model must be reassigned after the inherit.
OPI5_PRODUCT_DISPLAY_NAME := Orange Pi 5 Plus
PRODUCT_MODEL := Orange Pi 5 Plus
PRODUCT_NAME := aosp_opi5_tv_oss_plus

# The remote's TV and VOD buttons are global keys handled by Opi5Keys.  The key
# map ships as a static RRO (Opi5KeyOverlay) because the ATV framework overlay
# also carries one and would otherwise win.
PRODUCT_PACKAGES += Opi5KeyOverlay
