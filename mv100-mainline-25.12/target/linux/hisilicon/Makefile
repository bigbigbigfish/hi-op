# SPDX-License-Identifier: GPL-2.0-only
include $(TOPDIR)/rules.mk

ARCH:=arm
BOARD:=hisilicon
BOARDNAME:=HiSilicon Hi3798MV100
FEATURES:=ext4 targz fpu usb
CPU_TYPE:=cortex-a7
CPU_SUBTYPE:=neon-vfpv4

KERNEL_PATCHVER:=6.12

include $(INCLUDE_DIR)/target.mk

KERNELNAME:=zImage dtbs

DEFAULT_PACKAGES += kmod-usb2 kmod-usb-ohci kmod-usb-storage \
	e2fsprogs mkf2fs blkid

define Target/Description
	Build firmware for HiSilicon Hi3798MV100 (mainline kernel port)
endef

$(eval $(call BuildTarget))
