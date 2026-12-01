# SPDX-License-Identifier: GPL-2.0-or-later
################################################################################
#
# odin-growpart
#
################################################################################

ODIN_GROWPART_VERSION = 0.1
ODIN_GROWPART_SITE = $(BR2_EXTERNAL_ODIN_PATH)/package/odin-growpart/src
ODIN_GROWPART_SITE_METHOD = local
ODIN_GROWPART_LICENSE = Apache-2.0
ODIN_GROWPART_DEPENDENCIES = host-pkgconf util-linux host-odin-growpart

# The same program for the build machine: board/common/test-growpart.sh
# runs it on the finished SD card image after every build.
HOST_ODIN_GROWPART_DEPENDENCIES = host-pkgconf host-util-linux

$(eval $(cmake-package))
$(eval $(host-cmake-package))
