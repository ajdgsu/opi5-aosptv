#
# SPDX-License-Identifier: Apache-2.0
#

# Orange Pi 5 Plus products. They keep PRODUCT_DEVICE=opi5_pro so Android
# resolves BoardConfig.mk from device/opi/opi5_pro and both boards share one
# output tree; only the product identity and the boot configuration differ.

PRODUCT_MAKEFILES := \
    $(LOCAL_DIR)/aosp_opi5_tv_oss_plus.mk \
    $(LOCAL_DIR)/aosp_opi5_tv_custom_plus.mk

COMMON_LUNCH_CHOICES := \
    aosp_opi5_tv_oss_plus-cp2a-userdebug \
    aosp_opi5_tv_oss_plus-cp2a-user \
    aosp_opi5_tv_custom_plus-cp2a-userdebug \
    aosp_opi5_tv_custom_plus-cp2a-user
