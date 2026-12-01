# SPDX-License-Identifier: GPL-2.0-or-later
################################################################################
#
# odin-fsbl
#
################################################################################

ODIN_FSBL_VERSION = 4fb0700c70939c8d05a71d54c61e702419216a4f
ODIN_FSBL_SITE = $(call github,vooon,odin-fsbl,$(ODIN_FSBL_VERSION))
ODIN_FSBL_LICENSE = GPL-2.0
ODIN_FSBL_LICENSE_FILES = LICENSE
ODIN_FSBL_INSTALL_TARGET = NO
ODIN_FSBL_INSTALL_IMAGES = YES
# fiptool.py runs with the python3 first in PATH, which is Buildroot's own
# as soon as any package has built it; that one needs its lzma module.
ODIN_FSBL_DEPENDENCIES = uboot opensbi host-python3

ODIN_FSBL_CHIP_ARCH = $(call qstrip,$(BR2_PACKAGE_ODIN_FSBL_CHIP_ARCH))

# BLCP_2ND_PATH is left empty on purpose: fip.bin carries no small-core image.
ODIN_FSBL_MAKE_OPTS = \
	ARCH=riscv \
	BOOT_CPU=riscv \
	CROSS_COMPILE="$(TARGET_CROSS)" \
	CHIP_ARCH=$(ODIN_FSBL_CHIP_ARCH) \
	DDR_CFG=$(call qstrip,$(BR2_PACKAGE_ODIN_FSBL_DDR_CFG)) \
	O=$(@D)/out \
	V=0 \
	BLCP_2ND_PATH= \
	MONITOR_PATH=$(BINARIES_DIR)/fw_dynamic.bin \
	LOADER_2ND_PATH=$(BINARIES_DIR)/u-boot.bin

define ODIN_FSBL_COPY_MEMMAP
	mkdir -p $(@D)/build
	cp $(ODIN_BOARD_DIR)/cvi_board_memmap.h $(@D)/build/
endef
ODIN_FSBL_POST_PATCH_HOOKS += ODIN_FSBL_COPY_MEMMAP
# With ODIN_FSBL_OVERRIDE_SRCDIR there is no patch step.
ODIN_FSBL_POST_RSYNC_HOOKS += ODIN_FSBL_COPY_MEMMAP

define ODIN_FSBL_BUILD_CMDS
	$(TARGET_MAKE_ENV) $(MAKE) -C $(@D) $(ODIN_FSBL_MAKE_OPTS)
endef

define ODIN_FSBL_INSTALL_IMAGES_CMDS
	$(INSTALL) -D -m 0644 $(@D)/out/fip.bin $(BINARIES_DIR)/fip.bin
endef

$(eval $(generic-package))
