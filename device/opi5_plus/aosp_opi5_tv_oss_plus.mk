#
# SPDX-License-Identifier: Apache-2.0
#

$(call inherit-product, device/opi/opi5_pro/aosp_opi5_tv_oss.mk)

# The common makefile expands PRODUCT_MODEL immediately, so both the display
# name and the model must be reassigned after the inherit.
OPI5_PRODUCT_DISPLAY_NAME := Orange Pi 5 Plus
PRODUCT_MODEL := Orange Pi 5 Plus
PRODUCT_NAME := aosp_opi5_tv_oss_plus
