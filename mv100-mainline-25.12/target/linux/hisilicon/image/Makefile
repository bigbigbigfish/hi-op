# SPDX-License-Identifier: GPL-2.0-only
include $(TOPDIR)/rules.mk
include $(INCLUDE_DIR)/image.mk

KERNEL_LOADADDR := 0x02000000

define Device/Default
  PROFILES := Default
  FILESYSTEMS := ext4
  DEVICE_DTS_DIR := $(DTS_DIR)/hisilicon
  DEVICE_DTS := hi3798mv100-bigfish
  KERNEL_NAME := zImage
  KERNEL := kernel-bin | append-dtb | uImage none
  KERNEL_SUFFIX := -uImage
  KERNEL_INSTALL := 1
  IMAGES := rootfs.img.gz
  IMAGE/rootfs.img.gz := append-rootfs | pad-to $$(ROOTFS_PARTSIZE) | gzip
endef

define Device/hi3798mv100-bigfish
  DEVICE_VENDOR := HiSilicon
  DEVICE_MODEL := Hi3798MV100 Bigfish
  DEVICE_PACKAGES := kmod-rtl8188fu rtl8188fu-firmware
endef
TARGET_DEVICES += hi3798mv100-bigfish

$(eval $(call BuildImage))
