# SPDX-License-Identifier: GPL-2.0-or-later
################################################################################
#
# odin-wifi
#
################################################################################

ODIN_WIFI_VERSION = 0.1
ODIN_WIFI_SITE = $(BR2_EXTERNAL_ODIN_PATH)/package/odin-wifi
ODIN_WIFI_SITE_METHOD = local
ODIN_WIFI_LICENSE = Apache-2.0
# odin-param for the definition tool; wpad and ucode are needed at run time.
ODIN_WIFI_DEPENDENCIES = odin-param

define ODIN_WIFI_INSTALL_TARGET_CMDS
	$(INSTALL) -D -m 0755 $(@D)/odin-wifi $(TARGET_DIR)/usr/sbin/odin-wifi
	$(INSTALL) -D -m 0755 $(@D)/wifi.init $(TARGET_DIR)/etc/init.d/wifi
	$(call odin-param-definitions,$(@D)/wifi.yaml,wifi)
endef

$(eval $(generic-package))
