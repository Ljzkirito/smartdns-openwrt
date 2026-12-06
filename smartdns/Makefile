# SPDX-License-Identifier: GPL-3.0-or-later
#
# Copyright (c) 2018-2025 Ruilin Peng (Nick) <pymumu@gmail.com>
# Copyright (C) 2021 ImmortalWrt.org
# Modified for prebuilt tar.gz on OpenWrt 24.10 and later

include $(TOPDIR)/rules.mk

PKG_NAME:=smartdns
PKG_VERSION:=48.5.7
PKG_RELEASE:=10

ifeq ($(ARCH),aarch64)
  PKG_ARCH:=aarch64
  PKG_HASH:=9cf4d7ded9d2f5b0d1bc9901014e22cb50d9e6b0be5db94ecd2cf012f9fe1548
else ifeq ($(ARCH),x86_64)
  PKG_ARCH:=x86_64
  PKG_HASH:=92c48e97c00101542e1be78fd89fe24f3ce683789dec17902ac80c4101b1569b
else ifeq ($(ARCH),arm)
  PKG_ARCH:=armv7
  PKG_HASH:=fa4c5500383328f4d3913d16deee733f9ed08b996a247857045e239182742781
# Keep PKG_HASH defined for every arch so the package checker stays happy.
# PKG_SOURCE is assembled below from PKG_ARCH, so the fallback must set a
# bogus arch name instead of a bogus PKG_SOURCE (which would be overwritten
# and silently disappear).
else
  PKG_ARCH:=unsupported
  PKG_HASH:=dummy
endif

PKG_SOURCE:=smartdns_with_ui.1.2026.v$(PKG_VERSION).$(PKG_ARCH).tar.gz
PKG_SOURCE_URL:=https://github.com/PikuZheng/smartdns/releases/download/1.2026.v$(PKG_VERSION)_with_ui/

PKG_MAINTAINER:=Nick Peng <pymumu@gmail.com>
PKG_LICENSE:=GPL-3.0-or-later
PKG_LICENSE_FILES:=LICENSE

include $(INCLUDE_DIR)/package.mk

TAR_CMD:=$(HOST_TAR) -C $(PKG_BUILD_DIR) $(TAR_OPTIONS)

# The prebuilt binary requires OpenSSL 3.5 or newer. Keep the bundled runtime
# enabled on OpenWrt 24.10 and any tree still shipping OpenSSL 3.0.x; disable
# it when the system already provides OpenSSL >= 3.5 and the package will
# depend on libopenssl instead (see the OpenSSL runtime choice below).

define Package/smartdns-lite
  SECTION:=net
  CATEGORY:=Network
  SUBMENU:=IP Addresses and Names
  URL:=https://www.github.com/pymumu/smartdns/
  TITLE:=smartdns server with the smartdns-lite configuration
  PROVIDES:=smartdns
  DEPENDS:=@(aarch64||arm||x86_64) +libc +libpthread +zlib +firewall4 +kmod-nft-tproxy \
	+PACKAGE_smartdns-lite_OPENSSL3:smartdns-openssl3 \
	+PACKAGE_smartdns-lite_OPENSSL_SYSTEM:libopenssl
endef

define Package/smartdns-lite/config
choice
	prompt "OpenSSL runtime for the prebuilt smartdns binary"
	default PACKAGE_smartdns-lite_OPENSSL3
	help
	  The prebuilt binary needs OpenSSL 3.5 or newer. Pick the bundled
	  runtime on OpenWrt 24.10 and on any tree that still ships OpenSSL
	  3.0.x, or the system OpenSSL when it already provides 3.5 or newer.

	config PACKAGE_smartdns-lite_OPENSSL3
		bool "Bundled OpenSSL 3.5 runtime"
		help
		  Install smartdns-openssl3 and load it from /usr/lib/smartdns
		  before the system libraries. Required when the system OpenSSL is
		  older than 3.5 (OpenWrt 24.10 ships 3.0.x).

	config PACKAGE_smartdns-lite_OPENSSL_SYSTEM
		bool "System OpenSSL (3.5 or newer)"
		help
		  Depend on the system libopenssl instead of shipping the bundled
		  runtime. Only valid when the system OpenSSL is 3.5 or newer.
endchoice
endef

define Package/smartdns-lite/description
smartdns binary, the standalone /etc/init.d/smartdns-lite init script and the
/etc/smartdns-lite configuration used by the luci-app-smartdns-lite page.
The OpenSSL runtime choice selects between the bundled runtime and the
system libopenssl.
endef

define Package/smartdns-lite/conffiles
/etc/config/smartdns-lite
/etc/smartdns-lite/custom.conf
endef

define Package/smartdns-ui
  SECTION:=net
  CATEGORY:=Network
  SUBMENU:=IP Addresses and Names
  URL:=https://www.github.com/pymumu/smartdns/
  TITLE:=smartdns dashboard
  DEPENDS:=@(aarch64||arm||x86_64) +smartdns-lite
endef

define Package/smartdns-ui/description
A dashboard ui for smartdns server.
endef

define Package/smartdns-openssl3
  SECTION:=libs
  CATEGORY:=Libraries
  SUBMENU:=SSL
  URL:=https://www.github.com/pymumu/smartdns/
  TITLE:=Bundled OpenSSL 3.5 runtime for smartdns
  DEPENDS:=@(aarch64||arm||x86_64)
endef

define Package/smartdns-openssl3/description
Bundled libssl/libcrypto of OpenSSL 3.5 for the prebuilt smartdns binary.
Kept in /usr/lib/smartdns so it does not clash with the system OpenSSL.
Selected by default through smartdns-lite; only needed when the system
OpenSSL is older than 3.5.
endef

define Build/Compile
endef

define Package/smartdns-lite/install
	$(INSTALL_DIR) $(1)/usr/sbin
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/tmp/smartdns-openwrt/root/usr/sbin/smartdns $(1)/usr/sbin/
	$(INSTALL_DIR) $(1)/etc/init.d
	$(INSTALL_BIN) $(CURDIR)/files/init.d/smartdns-lite $(1)/etc/init.d/
	$(INSTALL_DIR) $(1)/etc/config
	$(INSTALL_CONF) $(CURDIR)/files/config/smartdns-lite $(1)/etc/config/
	$(INSTALL_DIR) $(1)/etc/smartdns-lite/{domain-set,ip-set}
	$(INSTALL_CONF) $(CURDIR)/files/custom.conf $(1)/etc/smartdns-lite/
endef

define Package/smartdns-openssl3/install
	$(INSTALL_DIR) $(1)/usr/lib/smartdns
	$(INSTALL_DATA) $(PKG_BUILD_DIR)/tmp/smartdns-openwrt/root/usr/lib/smartdns/libcrypto.so.3 $(1)/usr/lib/smartdns/
	$(INSTALL_DATA) $(PKG_BUILD_DIR)/tmp/smartdns-openwrt/root/usr/lib/smartdns/libssl.so.3 $(1)/usr/lib/smartdns/
endef

define Package/smartdns-ui/install
	$(INSTALL_DIR) $(1)/usr/lib
	$(INSTALL_DATA) $(PKG_BUILD_DIR)/tmp/smartdns-openwrt/root/usr/lib/smartdns_ui.so $(1)/usr/lib/
	$(INSTALL_DIR) $(1)/usr/share/smartdns
	$(CP) $(PKG_BUILD_DIR)/tmp/smartdns-openwrt/root/usr/share/smartdns/wwwroot $(1)/usr/share/smartdns/
endef

$(eval $(call BuildPackage,smartdns-lite))
$(eval $(call BuildPackage,smartdns-ui))
$(eval $(call BuildPackage,smartdns-openssl3))
