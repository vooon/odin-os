#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-or-later
# Packs the kernel slot image and the initial U-Boot environment, then
# assembles the SD card image.
set -eu

# $1 is the images directory, $2 the board name from BR2_ROOTFS_POST_SCRIPT_ARGS.
BOARD_DIR="$BR2_EXTERNAL_ODIN_PATH/board/$2"
COMMON_DIR="$BR2_EXTERNAL_ODIN_PATH/board/common"

cd "$BINARIES_DIR"

# U-Boot here unpacks only the old "alone" LZMA format.
xz --format=lzma -9 -c Image > Image.lzma
cp "$BOARD_DIR/kernel.its" kernel.its
"$HOST_DIR/bin/mkimage" -f kernel.its kernel.itb

# A complete environment, so that the system can change it from first boot.
"$HOST_DIR/bin/mkenvimage" -r -s 0x20000 -o uboot-env.bin "$TARGET_DIR/etc/u-boot-initial-env"

# Update file for SWUpdate: a cpio archive with the description first.
version=$(git -C "$BR2_EXTERNAL_ODIN_PATH" describe --always --dirty 2>/dev/null || echo unknown)
sed -e "s/@VERSION@/$version/" -e "s/@BOARD@/$2/" "$COMMON_DIR/swupdate/sw-description.in" > sw-description
printf '%s\n' sw-description kernel.itb rootfs.erofs | cpio -o -H crc --quiet > "odin-os-$2.swu"

"$BR2_EXTERNAL_ODIN_PATH/buildroot/support/scripts/genimage.sh" -c "$COMMON_DIR/genimage.cfg"

# Check on the real image that the data partition can be grown the way the
# first boot does it.
"$COMMON_DIR/test-growpart.sh" sdcard.img
