# SPDX-License-Identifier: GPL-3.0-or-later
#
# Copyright (c) 2018-2025 Ruilin Peng (Nick) <pymumu@gmail.com>
# Copyright (C) 2021 ImmortalWrt.org
# Modified for prebuilt tar.gz on OpenWrt 21.02

include $(TOPDIR)/rules.mk

PKG_NAME:=smartdns
PKG_VERSION:=48.5.7
PKG_RELEASE:=6

ifeq ($(ARCH),aarch64)
  PKG_ARCH:=aarch64
  PKG_HASH:=9cf4d7ded9d2f5b0d1bc9901014e22cb50d9e6b0be5db94ecd2cf012f9fe1548
else ifeq ($(ARCH),x86_64)
  PKG_ARCH:=x86_64
  PKG_HASH:=92c48e97c00101542e1be78fd89fe24f3ce683789dec17902ac80c4101b1569b
else ifeq ($(ARCH),arm)
  PKG_ARCH:=armv7
  PKG_HASH:=fa4c5500383328f4d3913d16deee733f9ed08b996a247857045e239182742781
# Set the default value to make OpenWrt Package Checker happy
else
  PKG_SOURCE:=dummy
  PKG_HASH:=dummy
endif

PKG_SOURCE:=smartdns_with_ui.1.2026.v$(PKG_VERSION).$(PKG_ARCH).tar.gz
PKG_SOURCE_URL:=https://github.com/PikuZheng/smartdns/releases/download/1.2026.v$(PKG_VERSION)_with_ui/

PKG_MAINTAINER:=Nick Peng <pymumu@gmail.com>
PKG_LICENSE:=GPL-3.0-or-later
PKG_LICENSE_FILES:=LICENSE

include $(INCLUDE_DIR)/package.mk

# Target OpenWrt 24.10, 25.12 and main (firewall4 only).
# The prebuilt binary imports OPENSSL_3.2.0 / OPENSSL_3.3.0 versioned symbols,
# so the system OpenSSL must be at least 3.5 to satisfy them. Older systems
# (including 23.05 and 24.10 with OpenSSL 3.0) keep the bundled runtime.
SMARTDNS_SYSTEM_OPENSSL:=$(shell sed -n 's/^PKG_VERSION:=\([0-9][0-9.]*\).*/\1/p' $(TOPDIR)/package/libs/openssl/Makefile 2>/dev/null | head -n1)
SMARTDNS_OPENSSL_MAJOR:=$(word 1,$(subst ., ,$(SMARTDNS_SYSTEM_OPENSSL)))
SMARTDNS_OPENSSL_MINOR:=$(word 2,$(subst ., ,$(SMARTDNS_SYSTEM_OPENSSL)))
SMARTDNS_USE_SYSTEM_OPENSSL:=$(shell { [ "$(SMARTDNS_OPENSSL_MAJOR)" -gt 3 ] || { [ "$(SMARTDNS_OPENSSL_MAJOR)" = 3 ] && [ "$(SMARTDNS_OPENSSL_MINOR)" -ge 5 ]; }; } 2>/dev/null && echo 1)
ifeq ($(SMARTDNS_USE_SYSTEM_OPENSSL),1)
  SMARTDNS_OPENSSL_DEP:=+libopenssl
else
  SMARTDNS_OPENSSL_DEP:=+smartdns-openssl3
endif

define Package/smartdns-lite
  SECTION:=net
  CATEGORY:=Network
  SUBMENU:=IP Addresses and Names
  URL:=https://www.github.com/pymumu/smartdns/
  TITLE:=smartdns lite server
  DEPENDS:=@(aarch64||arm||x86_64) +libc +libpthread +zlib +firewall4 $(SMARTDNS_OPENSSL_DEP)
endef

define Package/smartdns-lite/description
The smartdns binary, standalone init script, UCI configuration and custom.conf
for the lite setup. Install luci-app-smartdns-lite for the LuCI page.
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
  URL:=https://www.github.com/pymumu/smartdns/
  TITLE:=Bundled OpenSSL 3 runtime for smartdns
  DEPENDS:=@(aarch64||arm||x86_64)
  HIDDEN:=1
endef

define Package/smartdns-openssl3/description
Bundled libssl/libcrypto of OpenSSL 3 for the prebuilt smartdns binary.
Installed when the system OpenSSL is older than 3.5.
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
	$(INSTALL_CONF) $(CURDIR)/files/smartdns-lite/custom.conf $(1)/etc/smartdns-lite/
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
