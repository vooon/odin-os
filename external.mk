# SPDX-License-Identifier: GPL-2.0-or-later

ODIN_BOARD_DIR = $(call qstrip,$(BR2_ODIN_BOARD_DIR))
ODIN_CHIP_DIR = $(call qstrip,$(BR2_ODIN_CHIP_DIR))

include $(BR2_EXTERNAL_ODIN_PATH)/board/board.mk
include $(sort $(wildcard $(BR2_EXTERNAL_ODIN_PATH)/package/*/*.mk))
