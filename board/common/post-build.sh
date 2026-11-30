#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-or-later
# Runs on the target tree before the root filesystem image is made.
set -eu

# The data partition is the only writable one.
grep -q '[[:space:]]/data[[:space:]]' "$TARGET_DIR/etc/fstab" ||
	echo '/dev/mmcblk0p9	/data		ext4	defaults,noatime	0	2' >> "$TARGET_DIR/etc/fstab"

# SSH host keys must survive reboots, and the root filesystem is read-only.
# The dropbear init script creates the directory the link points to.
ln -sfn /data/dropbear "$TARGET_DIR/etc/dropbear"
