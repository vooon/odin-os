# SPDX-License-Identifier: GPL-2.0-or-later
################################################################################
#
# procd
#
################################################################################

PROCD_VERSION = 04943f8bd60000d98bb109647fa26d3d2dd990a4
PROCD_SITE = $(call github,openwrt,procd,$(PROCD_VERSION))
PROCD_LICENSE = GPL-2.0
PROCD_LICENSE_FILES = COPYING
PROCD_DEPENDENCIES = json-c libubox ubus udebug \
	$(if $(BR2_PACKAGE_BUSYBOX),busybox)

PROCD_CONF_OPTS = \
	-DEARLY_PATH="/usr/sbin:/usr/bin:/sbin:/bin" \
	-DSHOW_BOOT_ON_CONSOLE=1

# procd starts /sbin/procd and /sbin/ubusd by their full paths.
#
# init is the first program the kernel runs: it mounts /proc, /sys, /dev
# and /tmp, runs /etc/preinit and then becomes /sbin/procd. "upgraded" is
# what procd turns into during an OpenWrt sysupgrade; updates here are A/B
# slots written by SWUpdate, so it is not installed.
#
# About files/inittab: procd does not run the /etc/init.d/rcS named there,
# and no such file exists. For "sysinit" and "shutdown" it only takes the
# two words after it and runs /etc/rc.d/<first>* with <second> as argument.
define PROCD_INSTALL_SBIN
	for f in init procd askfirst udevtrigger; do \
		rm -f $(TARGET_DIR)/sbin/$$f; \
		mv $(TARGET_DIR)/usr/sbin/$$f $(TARGET_DIR)/sbin/$$f || exit 1; \
	done
	rm -f $(TARGET_DIR)/usr/sbin/upgraded $(TARGET_DIR)/sbin/upgraded
	ln -sf ../usr/sbin/ubusd $(TARGET_DIR)/sbin/ubusd
	$(INSTALL) -D -m 0644 $(PROCD_PKGDIR)/files/hotplug.json \
		$(TARGET_DIR)/etc/hotplug.json
	$(INSTALL) -D -m 0644 $(PROCD_PKGDIR)/files/inittab \
		$(TARGET_DIR)/etc/inittab
	$(INSTALL) -D -m 0755 $(PROCD_PKGDIR)/files/preinit \
		$(TARGET_DIR)/etc/preinit
	$(INSTALL) -D -m 0644 $(PROCD_PKGDIR)/files/rc.uc \
		$(TARGET_DIR)/usr/share/ucode/odin/rc.uc
	mkdir -p $(TARGET_DIR)/etc/rc.d $(TARGET_DIR)/etc/init.d
endef
PROCD_POST_INSTALL_TARGET_HOOKS += PROCD_INSTALL_SBIN

$(eval $(cmake-package))
