# SPDX-License-Identifier: GPL-2.0-or-later
################################################################################
#
# ubox
#
################################################################################

UBOX_VERSION = b0635f4227bd12de3445bdfe69653723de300953
UBOX_SITE = $(call github,vooon,ubox,$(UBOX_VERSION))
UBOX_LICENSE = GPL-2.0
UBOX_DEPENDENCIES = json-c libubox ubus udebug \
	$(if $(BR2_PACKAGE_BUSYBOX),busybox)

# procd's init runs /sbin/kmodloader by its full path; logread must win
# over a BusyBox applet of the same name.
define UBOX_FIX_SBIN
	rm -f $(TARGET_DIR)/sbin/logread
	ln -sf ../usr/sbin/kmodloader $(TARGET_DIR)/sbin/kmodloader
endef
UBOX_POST_INSTALL_TARGET_HOOKS += UBOX_FIX_SBIN

$(eval $(cmake-package))
