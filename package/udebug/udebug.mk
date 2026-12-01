# SPDX-License-Identifier: GPL-2.0-or-later
################################################################################
#
# udebug
#
################################################################################

UDEBUG_VERSION = 6726e98ad69402e79b6d0b305012ace857ca0786
UDEBUG_SITE = $(call github,openwrt,udebug,$(UDEBUG_VERSION))
UDEBUG_LICENSE = GPL-2.0
UDEBUG_INSTALL_STAGING = YES
UDEBUG_DEPENDENCIES = libubox ubus ucode

$(eval $(cmake-package))
