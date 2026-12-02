#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-or-later
# Runs on the target tree before the root filesystem image is made.
set -eu

# The data partition is the only writable one.
grep -q '[[:space:]]/data[[:space:]]' "$TARGET_DIR/etc/fstab" ||
	echo '/dev/mmcblk0p9	/data		ext4	defaults,noatime	0	2' >> "$TARGET_DIR/etc/fstab"

# SSH host keys must survive reboots, and the root filesystem is read-only.
# The "boot" start-up script creates the directory the link points to.
ln -sfn /data/etc/dropbear "$TARGET_DIR/etc/dropbear"

# The toolchain comes with Fortran; nothing here is written in it.
rm -f "$TARGET_DIR"/usr/lib/libgfortran.so*

# procd keeps run-time state in /tmp/run, and ubus has its socket in
# /var/run/ubus. Without an init system Buildroot's skeleton has no
# /var, so both point into /tmp as on OpenWrt.
rm -rf "$TARGET_DIR/run" "$TARGET_DIR/var"
ln -s tmp/run "$TARGET_DIR/run"
ln -s tmp "$TARGET_DIR/var"

# The root filesystem is read-only, so the start order is fixed here:
# every script in /etc/init.d names its place in a "// rc:" line.
rm -rf "$TARGET_DIR/etc/rc.d"
mkdir -p "$TARGET_DIR/etc/rc.d"
for script in "$TARGET_DIR"/etc/init.d/*; do
	name=${script##*/}
	start=$(sed -n 's|^// rc:.*start=\([0-9][0-9]\).*|\1|p' "$script")
	stop=$(sed -n 's|^// rc:.*stop=\([0-9][0-9]\).*|\1|p' "$script")
	[ -z "$start" ] || ln -s "../init.d/$name" "$TARGET_DIR/etc/rc.d/S$start$name"
	[ -z "$stop" ] || ln -s "../init.d/$name" "$TARGET_DIR/etc/rc.d/K$stop$name"
done
