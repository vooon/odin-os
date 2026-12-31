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
# It lists the boards it is for: the first "compatible" string of every
# device tree in the kernel image (one per board revision the image
# supports). The updater on the board compares the list with its own name.
compatible=
for dtb in $(sed -n 's|.*/incbin/("\./\(.*\.dtb\)").*|\1|p' kernel.its); do
	name=$("$HOST_DIR/bin/fdtget" -t s "$dtb" / compatible | cut -d' ' -f1)
	[ -n "$name" ] || { echo "no compatible string in $dtb" >&2; exit 1; }
	compatible="$compatible${compatible:+, }\"$name\""
done
[ -n "$compatible" ] || { echo "no device tree in kernel.its" >&2; exit 1; }

# The small core's firmware, for the boards that have one. It must be built
# for a board of this image. Without it nothing may name the file: a copy
# left from an earlier build could be lying here.
if grep -q '^BR2_PACKAGE_ODIN_FC=y' "$BR2_CONFIG"; then
	firmware=firmware.itb
	name=$("$HOST_DIR/bin/fdtget" -t s firmware.itb /configurations/odin compatible)
	case "$compatible" in
	*"\"$name\""*) ;;
	*) echo "firmware.itb is for $name, the image for $compatible" >&2; exit 1 ;;
	esac
	in_description='s/@FIRMWARE@//'
	in_card=
else
	firmware=
	in_description='/@FIRMWARE@/d'
	in_card='/^[^#]*firmware\.itb/d'
fi
sed -e "$in_card" "$COMMON_DIR/genimage.cfg" > genimage.cfg

version=$(git -C "$BR2_EXTERNAL_ODIN_PATH" describe --always --dirty 2>/dev/null || echo unknown)
sed -e "s/@VERSION@/$version/" -e "s/@BOARD@/$2/" -e "s/@COMPATIBLE@/$compatible/" -e "$in_description" "$COMMON_DIR/swupdate/sw-description.in" > sw-description
# shellcheck disable=SC2086 # the firmware's name or nothing
printf '%s\n' sw-description kernel.itb $firmware rootfs.erofs | cpio -o -H crc --quiet > "odin-os-$2.swu"

"$BR2_EXTERNAL_ODIN_PATH/buildroot/support/scripts/genimage.sh" -c genimage.cfg

# Check on the real image that the data partition can be grown the way the
# first boot does it.
"$COMMON_DIR/test-growpart.sh" sdcard.img
