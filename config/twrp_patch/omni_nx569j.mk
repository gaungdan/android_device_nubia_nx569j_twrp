#
# TWRP product config for Nubia Z17 mini (NX569J / NX569H, msm8976)
#
# 启用 TWRP (BoardConfig.mk 里的 twrp.mk 由该开关控制)
WITH_TWRP := true

$(call inherit-product, $(SRC_TARGET_DIR)/product/core_64_bit.mk)
$(call inherit-product, $(SRC_TARGET_DIR)/product/embedded.mk)
$(call inherit-product-if-exists, vendor/omni/config/common.mk)
$(call inherit-product-if-exists, vendor/twrp/config/common.mk)

PRODUCT_NAME := omni_nx569j
PRODUCT_DEVICE := nx569j
PRODUCT_BRAND := Nubia
PRODUCT_MODEL := NX569J
PRODUCT_MANUFACTURER := Nubia
