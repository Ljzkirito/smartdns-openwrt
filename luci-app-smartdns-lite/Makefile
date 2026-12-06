#
# Copyright 2018-2025 Nick Peng <pymumu@gmail.com>
# Licensed to the public under the GPL V3 License.

include $(TOPDIR)/rules.mk

PKG_NAME:=luci-app-smartdns-lite
PKG_VERSION:=2026.48.5
PKG_RELEASE:=2

PKG_LICENSE:=GPL-3.0-or-later
PKG_MAINTAINER:=Nick Peng <pymumu@gmail.com>
LUCI_PKGARCH:=all

LUCI_TITLE:=LuCI for smartdns-lite
LUCI_DESCRIPTION:=Provides a lite LuCI configuration for smartdns
LUCI_DEPENDS:=+luci-base +smartdns-lite \
	+PACKAGE_$(PKG_NAME)_INCLUDE_WebUI:smartdns-ui

include $(INCLUDE_DIR)/package.mk

define Package/$(PKG_NAME)/config
config PACKAGE_$(PKG_NAME)_INCLUDE_WebUI
	bool "Include WebUI support"
	default n
endef

include $(TOPDIR)/feeds/luci/luci.mk

# call BuildPackage - OpenWrt buildroot signature
