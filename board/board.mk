# SPDX-License-Identifier: GPL-2.0-or-later
#
# The vendor kernel carries no board support of its own: the vendor build
# copies board files into the source tree before building. These hooks do
# the same from the board directory selected by BR2_ODIN_BOARD_DIR.
#
# A board on the mainline kernel has its device tree in the kernel fork
# and no dts directory here; nothing is copied for it.

# Device tree sources and the memory map header.
ifneq ($(wildcard $(ODIN_BOARD_DIR)/dts),)
define ODIN_LINUX_COPY_BOARD_FILES
	cp $(ODIN_CHIP_DIR)/dts/*.dtsi $(ODIN_BOARD_DIR)/dts/*.dts* $(@D)/arch/$(KERNEL_ARCH)/boot/dts/cvitek/
	cp $(ODIN_BOARD_DIR)/cvi_board_memmap.h $(@D)/scripts/dtc/include-prefixes/
endef
endif
# Before every build, so that an edited device tree is picked up by
# "linux-rebuild".
LINUX_PRE_BUILD_HOOKS += ODIN_LINUX_COPY_BOARD_FILES
