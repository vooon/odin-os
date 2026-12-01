# SPDX-License-Identifier: GPL-2.0-or-later
################################################################################
#
# sophgo-osdrv
#
################################################################################

# Branch sg200x-dev, "weekly rls 2026.10.28", the same drop as the kernel.
SOPHGO_OSDRV_VERSION = e3622ff59a71faf2c43c390921fb5544303111d1
SOPHGO_OSDRV_SITE = $(call github,sophgo,osdrv,$(SOPHGO_OSDRV_VERSION))
SOPHGO_OSDRV_LICENSE = GPL-2.0 (as declared by the modules)
SOPHGO_OSDRV_DEPENDENCIES = linux

SOPHGO_OSDRV_CHIP = $(call qstrip,$(BR2_PACKAGE_SOPHGO_OSDRV_CHIP))

# In dependency order: each module takes the exported symbols of the ones
# before it from their Module.symvers. This is also the order to load them.
SOPHGO_OSDRV_MODULES = sys base cif snsr_i2c vi vpss dwa rgn tpu vcodec jpeg cvi_vc_drv

# The Makefiles find their neighbours through $(PWD), so it is passed.
SOPHGO_OSDRV_MAKE_OPTS = \
	$(LINUX_MAKE_FLAGS) \
	KERNEL_DIR=$(LINUX_DIR) \
	CVIARCH=$(call UPPERCASE,$(SOPHGO_OSDRV_CHIP)) \
	CVIARCH_L=$(SOPHGO_OSDRV_CHIP) \
	CHIP_ARCH=$(call UPPERCASE,$(SOPHGO_OSDRV_CHIP)) \
	CHIP_ARCH_L=$(SOPHGO_OSDRV_CHIP) \
	INTRERDRV_FLAGS=

define SOPHGO_OSDRV_BUILD_CMDS
	$(foreach m,$(SOPHGO_OSDRV_MODULES),\
		$(LINUX_MAKE_ENV) $(MAKE) -C $(@D)/interdrv/$(m) PWD=$(@D)/interdrv/$(m) \
			$(SOPHGO_OSDRV_MAKE_OPTS) all
	)
endef

define SOPHGO_OSDRV_INSTALL_TARGET_CMDS
	$(foreach m,$(SOPHGO_OSDRV_MODULES),\
		$(LINUX_MAKE_ENV) $(MAKE) -C $(LINUX_DIR) $(SOPHGO_OSDRV_MAKE_OPTS) \
			M=$(@D)/interdrv/$(m) PWD=$(@D)/interdrv/$(m) \
			INSTALL_MOD_PATH=$(TARGET_DIR) INSTALL_MOD_DIR=video modules_install
	)
endef

$(eval $(generic-package))
