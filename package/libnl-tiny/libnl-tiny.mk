# SPDX-License-Identifier: GPL-2.0-or-later
################################################################################
#
# libnl-tiny
#
################################################################################

# The commit OpenWrt v25.12.7 builds.
LIBNL_TINY_VERSION = 40493a655d8caa2ccf5206dde1e733abe2920432
LIBNL_TINY_SITE = $(call github,openwrt,libnl-tiny,$(LIBNL_TINY_VERSION))
LIBNL_TINY_LICENSE = LGPL-2.1
LIBNL_TINY_INSTALL_STAGING = YES

$(eval $(cmake-package))
