/* SPDX-License-Identifier: GPL-2.0-or-later */
/*
 * Storage layout and boot logic for Odin OS on an SD card.
 * Replaces the header the vendor SDK generates with mkcvipart.py.
 *
 * Partition numbers must match board/common/genimage.cfg:
 *   3, 4  kernel A, B (raw FIT image)
 *   7, 8  root filesystem A, B
 * The environment is stored twice inside partition 2 ("env").
 */

#ifndef CVIPART_H
#define CVIPART_H

/* The vendor header undefines these before including this file, so they
 * are repeated here; keep them equal to the values in the defconfig. */
#define CONFIG_ENV_IS_IN_MMC
#define CONFIG_ENV_SIZE 0x20000
#define CONFIG_ENV_OFFSET 0x1100000
#define CONFIG_ENV_OFFSET_REDUND 0x1120000

#define PART_LAYOUT ""
#define ROOTFS_DEV "/dev/mmcblk0p7"
#define SPL_BOOT_PART_OFFSET 0x0

/*
 * Slot selection in the form RAUC's U-Boot backend expects:
 * BOOT_ORDER lists the slots to try, BOOT_x_LEFT counts the attempts a
 * slot has left. Each boot takes one attempt from the slot it starts;
 * the running system gives it back when it marks the slot good.
 */
#define ODIN_TRY_SLOT(slot, kpart, rpart) \
	"if test ${BOOT_" slot "_LEFT} -gt 0; then " \
		"setexpr BOOT_" slot "_LEFT ${BOOT_" slot "_LEFT} - 1; " \
		"setenv odin_slot " slot "; " \
		"setenv odin_kpart " kpart "; " \
		"setenv odin_rpart " rpart "; " \
	"fi; "

#define PARTS_OFFSET \
	"BOOT_ORDER=A B\0" \
	"BOOT_A_LEFT=3\0" \
	"BOOT_B_LEFT=3\0" \
	"odin_kblocks=0x3000\0" \
	"odin_select=setenv odin_slot; " \
		"for s in ${BOOT_ORDER}; do " \
			"if test x${odin_slot} != x; then true; " \
			"elif test x${s} = xA; then " ODIN_TRY_SLOT("A", "3", "7") \
			"elif test x${s} = xB; then " ODIN_TRY_SLOT("B", "4", "8") \
			"fi; " \
		"done\0" \
	"odin_boot=run odin_select; " \
		"if test x${odin_slot} = x; then " \
			"echo No slot has attempts left, starting over; " \
			"setenv BOOT_A_LEFT 3; setenv BOOT_B_LEFT 3; " \
			"saveenv; reset; " \
		"fi; " \
		"saveenv; " \
		"echo Booting slot ${odin_slot}; " \
		"setenv bootargs ${reserved_mem} root=/dev/mmcblk0p${odin_rpart} " \
			"rootfstype=squashfs rootwait ro " \
			"console=$consoledev,$baudrate ${othbootargs} " \
			"rauc.slot=${odin_slot}; " \
		"mmc dev 0 && part start mmc 0 ${odin_kpart} odin_kstart && " \
		"mmc read ${uImage_addr} ${odin_kstart} ${odin_kblocks} && " \
		"bootm ${uImage_addr}#config-" FDT_NO "; " \
		"echo Slot ${odin_slot} did not start; reset\0"

#define CVI_BOARD_BOOTCOMMAND "run odin_boot"

#endif
