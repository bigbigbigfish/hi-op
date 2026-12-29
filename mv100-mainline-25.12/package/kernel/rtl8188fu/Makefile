include $(TOPDIR)/rules.mk

PKG_NAME:=rtl8188fu
PKG_RELEASE:=1
PKG_LICENSE:=GPL-2.0
PKG_SOURCE_PROTO:=git
PKG_SOURCE_URL:=https://github.com/kelebek333/rtl8188fu.git
PKG_SOURCE_DATE:=2026-11-12
PKG_SOURCE_VERSION:=cefa9185df3e56d7208a8c147d0cf57b2440908f
PKG_MIRROR_HASH:=skip
PKG_BUILD_PARALLEL:=1

STAMP_CONFIGURED_DEPENDS := $(STAGING_DIR)/usr/include/mac80211-backport/backport/autoconf.h

include $(INCLUDE_DIR)/kernel.mk
include $(INCLUDE_DIR)/package.mk

define KernelPackage/rtl8188fu
  SUBMENU:=Wireless Drivers
  TITLE:=Realtek RTL8188FU/FTV USB WiFi (vendor fullmac, AP)
  DEPENDS:=+kmod-cfg80211 +kmod-usb-core +@DRIVER_11N_SUPPORT
  FILES:=$(PKG_BUILD_DIR)/rtl8188fu.ko
  AUTOLOAD:=$(call AutoLoad,60,rtl8188fu,1)
  MODPARAMS:=rtw_power_mgnt=0 rtw_ips_mode=0 rtw_enusbss=0
endef

define KernelPackage/rtl8188fu/description
  Vendor driver for RTL8188FTV (0bda:f179), STA + SoftAP via cfg80211/nl80211.
  Fullmac, does not use mac80211; netifd mac80211.sh is not compatible.
endef

NOSTDINC_FLAGS := \
	$(KERNEL_NOSTDINC_FLAGS) \
	-I$(STAGING_DIR)/usr/include/mac80211-backport \
	-I$(STAGING_DIR)/usr/include/mac80211-backport/uapi \
	-include backport/backport.h \
	-DCONFIG_IOCTL_CFG80211 -DRTW_USE_CFG80211_STA_EVENT

define Build/Compile
	+$(MAKE) $(PKG_JOBS) -C "$(LINUX_DIR)" \
		$(KERNEL_MAKE_FLAGS) \
		M="$(PKG_BUILD_DIR)" \
		NOSTDINC_FLAGS="$(NOSTDINC_FLAGS)" \
		CONFIG_RTL8188FU=m \
		CONFIG_POWER_SAVING=n \
		CONFIG_BR_EXT=n \
		CONFIG_LOAD_PHY_PARA_FROM_FILE=n \
		KCFLAGS="-Wno-error" \
		modules
endef

define Package/rtl8188fu-firmware
  SECTION:=firmware
  CATEGORY:=Firmware
  TITLE:=RTL8188FU firmware
  DEPENDS:=+kmod-rtl8188fu
endef

define Package/rtl8188fu-firmware/install
	$(INSTALL_DIR) $(1)/lib/firmware/rtlwifi
	$(INSTALL_DATA) $(PKG_BUILD_DIR)/firmware/rtl8188fufw.bin $(1)/lib/firmware/rtlwifi/
endef

$(eval $(call KernelPackage,rtl8188fu))
$(eval $(call BuildPackage,rtl8188fu-firmware))
