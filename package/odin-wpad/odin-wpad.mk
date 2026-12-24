# SPDX-License-Identifier: GPL-2.0-or-later
################################################################################
#
# odin-wpad
#
################################################################################

ODIN_WPAD_VERSION = d42b662617ac2aae4e7d85fd86aac7676b07ca93
ODIN_WPAD_SITE = $(call github,vooon,odin-wpad,$(ODIN_WPAD_VERSION))
ODIN_WPAD_LICENSE = BSD-3-Clause (hostap), GPL-2.0 (OpenWrt's additions, see README.md)
ODIN_WPAD_LICENSE_FILES = COPYING openwrt/COPYING.GPL-2.0
ODIN_WPAD_DEPENDENCIES = json-c libubox ubus ucode udebug libnl-tiny mbedtls

# OpenWrt's "basic" configuration: WPA2 and WPA3 personal, access point and
# client, no enterprise authentication server. The recipe is the source
# tree's own odin-build.sh.
define ODIN_WPAD_BUILD_CMDS
	$(TARGET_MAKE_ENV) \
	CC="$(TARGET_CC)" AR="$(TARGET_CROSS)gcc-ar" \
	CFLAGS="$(TARGET_CFLAGS) -I$(STAGING_DIR)/usr/include/libnl-tiny" \
	LDFLAGS="$(TARGET_LDFLAGS)" \
	WPAD_VARIANT=basic JOBS=$(PARALLEL_JOBS) \
	$(@D)/odin-build.sh
endef

# One program under three names, as on OpenWrt. The ucode scripts are what
# hostapd and wpa_supplicant load at start to offer their ubus interface;
# common.uc is the module both import.
define ODIN_WPAD_INSTALL_TARGET_CMDS
	$(INSTALL) -D -m 0755 $(@D)/wpad $(TARGET_DIR)/usr/sbin/wpad
	ln -sf wpad $(TARGET_DIR)/usr/sbin/hostapd
	ln -sf wpad $(TARGET_DIR)/usr/sbin/wpa_supplicant
	$(INSTALL) -D -m 0755 $(@D)/hostapd/hostapd_cli $(TARGET_DIR)/usr/sbin/hostapd_cli
	$(INSTALL) -D -m 0755 $(@D)/wpa_supplicant/wpa_cli $(TARGET_DIR)/usr/sbin/wpa_cli
	$(INSTALL) -D -m 0644 $(@D)/openwrt/files/hostapd.uc $(TARGET_DIR)/usr/share/hostap/hostapd.uc
	$(INSTALL) -D -m 0644 $(@D)/openwrt/files/wpa_supplicant.uc $(TARGET_DIR)/usr/share/hostap/wpa_supplicant.uc
	$(INSTALL) -D -m 0644 $(@D)/openwrt/wifi-scripts/common.uc $(TARGET_DIR)/usr/share/hostap/common.uc
	$(INSTALL) -D -m 0755 $(ODIN_WPAD_PKGDIR)/wpad.init $(TARGET_DIR)/etc/init.d/wpad
endef

$(eval $(generic-package))
