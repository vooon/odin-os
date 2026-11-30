# SPDX-License-Identifier: GPL-2.0-or-later
################################################################################
#
# odin-agent
#
################################################################################

ODIN_AGENT_VERSION = 0.1
ODIN_AGENT_SITE = $(BR2_EXTERNAL_ODIN_PATH)/package/odin-agent/src
ODIN_AGENT_SITE_METHOD = local
ODIN_AGENT_LICENSE = Apache-2.0
ODIN_AGENT_DEPENDENCIES = cpp-httplib swupdate

define ODIN_AGENT_INSTALL_INIT_SYSV
	$(INSTALL) -D -m 0755 $(ODIN_AGENT_PKGDIR)/S81odin-agent \
		$(TARGET_DIR)/etc/init.d/S81odin-agent
endef

$(eval $(cmake-package))
