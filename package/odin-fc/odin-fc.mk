# SPDX-License-Identifier: GPL-2.0-or-later
################################################################################
#
# odin-fc
#
################################################################################

ODIN_FC_VERSION = 2a272b30a06109520e34188ff2783a9894b8d23c
# Not a GitHub archive: those leave out the submodules (FreeRTOS, Eigen).
ODIN_FC_SITE = https://github.com/vooon/odin-fc.git
ODIN_FC_SITE_METHOD = git
ODIN_FC_GIT_SUBMODULES = YES
# FreeRTOS is linked in; Eigen is not used by the firmware yet.
ODIN_FC_LICENSE = Apache-2.0, MIT (FreeRTOS)
ODIN_FC_LICENSE_FILES = LICENSE third_party/freertos-kernel/LICENSE.md
ODIN_FC_DEPENDENCIES = host-uboot-tools
ODIN_FC_INSTALL_TARGET = NO
ODIN_FC_INSTALL_IMAGES = YES
# What builds made by hand in a local clone leave behind.
ODIN_FC_OVERRIDE_SRCDIR_RSYNC_EXCLUSIONS = \
	--exclude /build --exclude /firmware/dshot-core/build

ODIN_FC_BOARD = $(call qstrip,$(BR2_PACKAGE_ODIN_FC_BOARD))

# The build identity goes into the firmware and its FIT. There is no git
# directory here: the version is the pinned commit, and every file of the
# downloaded archive has the time of that commit. The branch is not known.
define ODIN_FC_BUILD_CMDS
	cd $(@D) && $(HOST_MAKE_ENV) \
		ODIN_VERSION=$(ODIN_FC_VERSION) \
		ODIN_COMMIT=$(ODIN_FC_VERSION) \
		ODIN_BRANCH=unknown \
		ODIN_COMMIT_TIME=$$(stat -c %Y README.md) \
		ODIN_MODIFIED=$(if $(ODIN_FC_OVERRIDE_SRCDIR),-m) \
		./build.sh --inside $(ODIN_FC_BOARD)
endef

define ODIN_FC_INSTALL_IMAGES_CMDS
	$(INSTALL) -D -m 0644 $(@D)/build/$(ODIN_FC_BOARD)/firmware.itb \
		$(BINARIES_DIR)/firmware.itb
endef

ifeq ($(BR2_PACKAGE_ODIN_FC)$(BR_BUILDING),yy)
ifeq ($(ODIN_FC_BOARD),)
$(error BR2_PACKAGE_ODIN_FC_BOARD is empty)
endif
endif

$(eval $(generic-package))
