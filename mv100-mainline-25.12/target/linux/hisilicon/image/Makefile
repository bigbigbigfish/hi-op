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
  # No pad-to: make_ext4fs already sizes root.ext4 to ROOTFS_PARTSIZE
  # (6144MiB). pad-to is `dd bs=$(ROOTFS_PARTSIZE) conv=sync`; with a
  # 6GiB bs, dd reads in ~2GiB chunks (kernel read limit) and conv=sync
  # pads every short read to a full 6GiB block, inflating the image to
  # 24GiB with data blocks displaced after 2GiB.
  IMAGE/rootfs.img.gz := append-rootfs | gzip
endef

define Device/hi3798mv100-bigfish
  DEVICE_VENDOR := HiSilicon
  DEVICE_MODEL := Hi3798MV100 Bigfish
  DEVICE_PACKAGES := kmod-rtl8188fu rtl8188fu-firmware
endef
TARGET_DEVICES += hi3798mv100-bigfish

$(eval $(call BuildImage))
