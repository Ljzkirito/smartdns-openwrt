# SPDX-License-Identifier: GPL-3.0-or-later
#
# Copyright (c) 2018-2025 Ruilin Peng (Nick) <pymumu@gmail.com>
# Copyright (C) 2021 ImmortalWrt.org
# Modified for prebuilt tar.gz on OpenWrt 24.10 and later

include $(TOPDIR)/rules.mk

PKG_NAME:=smartdns
PKG_VERSION:=48.5.7
PKG_RELEASE:=9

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

# The prebuilt binary requires OpenSSL 3.5 or newer. Detect the version the
# build tree ships by reading PKG_VERSION from package/libs/openssl/Makefile:
# below 3.5 the bundled runtime is installed, otherwise the package depends on
# the system libopenssl.
#
# The detection follows the tree, so 24.10 (OpenSSL 3.0.x) gets the bundled
# runtime and a tree with 3.5+ does not. Override manually when needed:
#   make package/smartdns/compile SMARTDNS_OPENSSL=bundled|system
OPENSSL_MAKEFILE:=$(TOPDIR)/package/libs/openssl/Makefile
SYS_OPENSSL_VERSION:=$(strip $(shell sed -n 's/^PKG_VERSION:=//p' \
	$(OPENSSL_MAKEFILE) 2>/dev/null | head -n1))

# Anything unexpected (missing file, unexpanded variable, pre-release suffix)
# is treated as "unknown" and falls back to the bundled runtime.
SMARTDNS_OPENSSL_BUNDLED:=$(shell \
	if [ -z "$(SYS_OPENSSL_VERSION)" ] || \
	   echo "$(SYS_OPENSSL_VERSION)" | grep -q '[^0-9.]'; then \
		echo yes; \
	elif [ "$$(printf '%s\n3.5\n' '$(SYS_OPENSSL_VERSION)' | sort -V | head -n1)" = "3.5" ]; then \
		echo no; \
	else \
		echo yes; \
	fi)

ifeq ($(strip $(SMARTDNS_OPENSSL_BUNDLED)),)
  $(warning smartdns: cannot read the system OpenSSL version from $(OPENSSL_MAKEFILE), installing the bundled runtime (override with SMARTDNS_OPENSSL=system))
endif

SMARTDNS_OPENSSL?=$(if $(filter yes,$(SMARTDNS_OPENSSL_BUNDLED)),bundled,system)

ifeq ($(SMARTDNS_OPENSSL),bundled)
  SMARTDNS_OPENSSL_DEPENDS:=+smartdns-openssl3
else
  SMARTDNS_OPENSSL_DEPENDS:=+libopenssl
endif

define Package/smartdns-lite
  SECTION:=net
  CATEGORY:=Network
  SUBMENU:=IP Addresses and Names
  URL:=https://www.github.com/pymumu/smartdns/
  TITLE:=smartdns server with the smartdns-lite configuration
  DEPENDS:=@(aarch64||arm||x86_64) +libc +libpthread +zlib +firewall4 +kmod-nft-tproxy \
	$(SMARTDNS_OPENSSL_DEPENDS)
endef

define Package/smartdns-lite/description
smartdns binary, the standalone /etc/init.d/smartdns-lite init script and the
/etc/smartdns-lite configuration used by the luci-app-smartdns-lite page.
The bundled OpenSSL 3 runtime is installed when the system OpenSSL is older
than 3.5, otherwise libopenssl is used.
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
Installed as a dependency of smartdns-lite when the system OpenSSL is
older than 3.5 (default on OpenWrt 24.10).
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
