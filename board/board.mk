# SPDX-License-Identifier: GPL-2.0-or-later
#
# The vendor sources carry no board support of their own: the vendor build
# copies board files into each source tree before building. These hooks do
# the same from the board directory selected by BR2_ODIN_BOARD_DIR, so the
# forks stay board-neutral.

ifneq ($(ODIN_BOARD_DIR),)

define ODIN_UBOOT_COPY_BOARD_FILES
	cp $(ODIN_CHIP_DIR)/dts/*.dtsi $(ODIN_BOARD_DIR)/dts/*.dts* \
		$(@D)/arch/riscv/dts/
	cp $(ODIN_BOARD_DIR)/u-boot/cvitek.h $(@D)/include/cvitek/
	cp $(ODIN_BOARD_DIR)/u-boot/cvi_board_init.c $(@D)/board/cvitek/
	cp $(ODIN_BOARD_DIR)/u-boot/cvipart.h $(ODIN_BOARD_DIR)/u-boot/imgs.h \
		$(ODIN_BOARD_DIR)/cvi_board_memmap.h $(@D)/include/
endef
UBOOT_POST_PATCH_HOOKS += ODIN_UBOOT_COPY_BOARD_FILES
# With <PKG>_OVERRIDE_SRCDIR there is no patch step; copy after the rsync.
UBOOT_POST_RSYNC_HOOKS += ODIN_UBOOT_COPY_BOARD_FILES

endif

# The kernel takes the same device tree sources and memory map.
define ODIN_LINUX_COPY_BOARD_FILES
	cp $(ODIN_CHIP_DIR)/dts/*.dtsi $(ODIN_BOARD_DIR)/dts/*.dts* $(@D)/arch/riscv/boot/dts/cvitek/
	cp $(ODIN_BOARD_DIR)/cvi_board_memmap.h $(@D)/scripts/dtc/include-prefixes/
endef
LINUX_POST_PATCH_HOOKS += ODIN_LINUX_COPY_BOARD_FILES
LINUX_POST_RSYNC_HOOKS += ODIN_LINUX_COPY_BOARD_FILES
