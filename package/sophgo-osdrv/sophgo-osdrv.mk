# SPDX-License-Identifier: GPL-2.0-or-later
################################################################################
#
# sophgo-osdrv
#
################################################################################

ifeq ($(BR2_PACKAGE_SOPHGO_OSDRV_MAINLINE),y)
# Our fork, branch odin-7.3: the same drop ported to mainline Linux 7.3,
# with the vendor ION allocator carried along as the module cvi_ion.
SOPHGO_OSDRV_VERSION = d1da15b64b18eeba4f776de044b13f6ca75df362
SOPHGO_OSDRV_SITE = $(call github,vooon,odin-osdrv,$(SOPHGO_OSDRV_VERSION))
SOPHGO_OSDRV_ION = ion
else
# Branch sg200x-dev, "weekly rls 2026.10.28", the same drop as the kernel.
# Patches for it are in patches/sophgo-osdrv/<this version>/.
SOPHGO_OSDRV_VERSION = e3622ff59a71faf2c43c390921fb5544303111d1
SOPHGO_OSDRV_SITE = $(call github,sophgo,osdrv,$(SOPHGO_OSDRV_VERSION))
endif
SOPHGO_OSDRV_LICENSE = GPL-2.0 (as declared by the modules)
SOPHGO_OSDRV_DEPENDENCIES = linux

SOPHGO_OSDRV_CHIP = $(call qstrip,$(BR2_PACKAGE_SOPHGO_OSDRV_CHIP))

# The encoder core's firmware is not in the osdrv repository. One file is
# fetched from Sophgo's ramdisk repository (branch sg200x-dev; the whole
# repository is 760 MB); the copies under every rootfs/common_* directory
# there are identical.
SOPHGO_OSDRV_RAMDISK_VERSION = a95bdf5a40fb6965b8c95241de98395c493dd64d
ifeq ($(BR2_PACKAGE_SOPHGO_OSDRV_VCODEC_FIRMWARE),y)
# coda980.bin: H.264 core. monet.bin: H.265 core.
SOPHGO_OSDRV_FIRMWARE = coda980.bin monet.bin
SOPHGO_OSDRV_EXTRA_DOWNLOADS = $(addprefix \
	https://raw.githubusercontent.com/sophgo/ramdisk/$(SOPHGO_OSDRV_RAMDISK_VERSION)/rootfs/common_musl_riscv64/usr/share/fw_vcodec/,\
	$(SOPHGO_OSDRV_FIRMWARE))
SOPHGO_OSDRV_LICENSE += , proprietary firmware (no licence text)
SOPHGO_OSDRV_REDISTRIBUTE = NO

# The path is fixed in cvi_vc_drv/vcodec/config.h.
define SOPHGO_OSDRV_INSTALL_FIRMWARE
	$(foreach f,$(SOPHGO_OSDRV_FIRMWARE),\
		$(INSTALL) -D -m 0644 $(SOPHGO_OSDRV_DL_DIR)/$(f) \
			$(TARGET_DIR)/usr/share/fw_vcodec/$(f)
	)
endef
SOPHGO_OSDRV_POST_INSTALL_TARGET_HOOKS += SOPHGO_OSDRV_INSTALL_FIRMWARE
endif

# In dependency order: each module takes the exported symbols of the ones
# before it from their Module.symvers. This is also the order to load them.
SOPHGO_OSDRV_MODULES = $(SOPHGO_OSDRV_ION) sys base cif snsr_i2c vi vpss dwa rgn tpu vcodec jpeg cvi_vc_drv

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
