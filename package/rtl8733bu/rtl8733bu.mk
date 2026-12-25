# SPDX-License-Identifier: GPL-2.0-or-later
################################################################################
#
# rtl8733bu
#
################################################################################

# Our fork of OpenIPC/realtek-wlan, branch odin-dev-rtl8733bu. It starts from
# Wirenboard's branch wb-mainline: Realtek's vendor release v5.15.12-264
# (2025-09-22) with fixes for kernels up to 7.4.
RTL8733BU_VERSION = 8b04d201a150755dff15b08ed68c980433f7072e
RTL8733BU_SITE = $(call github,vooon,odin-realtek-wlan,$(RTL8733BU_VERSION))
RTL8733BU_LICENSE = GPL-2.0 (as declared by the module)

# The Makefile selects its settings by "platform"; none of them is a plain
# cross build, so the PC one is switched off and its defines are given here.
RTL8733BU_MODULE_MAKE_OPTS = \
	CONFIG_PLATFORM_I386_PC=n \
	CONFIG_RTL8733BU=m \
	KVER=$(LINUX_VERSION_PROBED) \
	KSRC=$(LINUX_DIR) \
	USER_EXTRA_CFLAGS="-DCONFIG_LITTLE_ENDIAN -DCONFIG_IOCTL_CFG80211 \
		-DRTW_USE_CFG80211_STA_EVENT"

$(eval $(kernel-module))
$(eval $(generic-package))
