# SPDX-License-Identifier: GPL-2.0-or-later
################################################################################
#
# ucode
#
################################################################################

UCODE_VERSION = dcfb42fce160eba72cb351875cf3380d6c00270e
UCODE_SITE = $(call github,jow-,ucode,$(UCODE_VERSION))
UCODE_LICENSE = ISC
UCODE_LICENSE_FILES = LICENSE
UCODE_INSTALL_STAGING = YES
UCODE_DEPENDENCIES = json-c libubox ubus

# Modules are plugins; only those the start-up scripts and tools can use.
UCODE_CONF_OPTS = \
	-DUBUS_SUPPORT=ON \
	-DULOOP_SUPPORT=ON \
	-DFS_SUPPORT=ON \
	-DIO_SUPPORT=ON \
	-DMATH_SUPPORT=ON \
	-DSTRUCT_SUPPORT=ON \
	-DLOG_SUPPORT=ON \
	-DSOCKET_SUPPORT=ON \
	-DUCI_SUPPORT=OFF \
	-DFFI_SUPPORT=OFF \
	-DDEBUG_SUPPORT=OFF \
	-DNETADDR_SUPPORT=OFF \
	-DRESOLV_SUPPORT=OFF \
	-DSERIAL_SUPPORT=OFF \
	-DZLIB_SUPPORT=OFF \
	-DDIGEST_SUPPORT=OFF

# The netlink modules (Wi-Fi and network configuration from scripts; wpad's
# own scripts use them) are written against libnl-tiny.
ifeq ($(BR2_PACKAGE_LIBNL_TINY),y)
UCODE_DEPENDENCIES += libnl-tiny
UCODE_CONF_OPTS += -DRTNL_SUPPORT=ON -DNL80211_SUPPORT=ON
else
UCODE_CONF_OPTS += -DRTNL_SUPPORT=OFF -DNL80211_SUPPORT=OFF
endif

# Module search path. System directories first, so that nothing on the
# data partition can replace a module the start-up scripts use; then
# /data/opt for modules added on a running board; then the current
# directory, as upstream.
UCODE_CONF_OPTS += \
	-DLIB_SEARCH_PATH="/usr/lib/ucode/*.so:/usr/share/ucode/*.uc:/data/opt/share/ucode/*.uc:./*.so:./*.uc"

$(eval $(cmake-package))
