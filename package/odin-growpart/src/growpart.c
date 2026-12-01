// SPDX-License-Identifier: Apache-2.0
//
// odin-growpart: grow a partition to the end of its disk, and the mounted
// ext4 filesystem on it to the size of the partition.
//
//   odin-growpart part <disk> <number>     e.g. /dev/mmcblk0 9
//   odin-growpart fs <mount point>         e.g. /data
//
// Both do nothing when there is nothing to grow, so they can run at every
// boot. The partition must be the last one on the disk.
//
// The partition table is rewritten by libfdisk. On a GPT disk it moves the
// backup table to the end of the disk, and it leaves the MBR of a hybrid
// table alone, which the boot ROM of the CV180x reads. The filesystem is
// grown by the kernel (EXT4_IOC_RESIZE_FS), which works while mounted.

#include <errno.h>
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/ioctl.h>
#include <sys/stat.h>
#include <sys/statvfs.h>
#include <sys/sysmacros.h>
#include <linux/fs.h>

#include <libfdisk/libfdisk.h>

#ifndef EXT4_IOC_RESIZE_FS
#define EXT4_IOC_RESIZE_FS _IOW('f', 16, uint64_t)
#endif

// Less free space than this after the partition is not worth a rewrite.
#define MIN_GAIN_SECTORS 2048

static int grow_part(const char *disk, const char *number)
{
	size_t n = strtoul(number, NULL, 10);
	struct fdisk_context *cxt = fdisk_new_context();
	struct fdisk_partition *pa = NULL, *grown = NULL;
	struct fdisk_table *before = NULL;
	int rc = 1;

	if (!cxt || n == 0)
		goto out;
	fdisk_disable_dialogs(cxt, 1);
	if (fdisk_assign_device(cxt, disk, 0) != 0) {
		fprintf(stderr, "%s: cannot open: %s\n", disk, strerror(errno));
		goto out;
	}
	if (!fdisk_has_label(cxt) || fdisk_get_partition(cxt, n - 1, &pa) != 0 ||
	    !fdisk_partition_has_start(pa) || !fdisk_partition_has_size(pa)) {
		fprintf(stderr, "%s: no partition %zu\n", disk, n);
		goto out;
	}

	uint64_t end = fdisk_partition_get_start(pa) + fdisk_partition_get_size(pa) - 1;
	uint64_t last = fdisk_get_last_lba(cxt);
	if (last < end + MIN_GAIN_SECTORS) {
		rc = 0;
		goto out;
	}
	if (fdisk_get_partitions(cxt, &before) != 0)
		goto out;

	// A partition description with only the size set: the start and
	// everything else stay, the end moves to the last usable sector.
	uint64_t start = fdisk_partition_get_start(pa);
	grown = fdisk_new_partition();
	if (!grown || fdisk_partition_set_size(grown, last - start + 1) != 0 ||
	    fdisk_partition_size_explicit(grown, 1) != 0 ||
	    fdisk_set_partition(cxt, n - 1, grown) != 0) {
		fprintf(stderr, "%s: cannot resize partition %zu (is it the last one?)\n", disk, n);
		goto out;
	}
	if (fdisk_write_disklabel(cxt) != 0) {
		fprintf(stderr, "%s: cannot write the partition table\n", disk);
		goto out;
	}
	// Tell the kernel about the one changed partition; the others are in use.
	if (fdisk_reread_changes(cxt, before) != 0)
		fprintf(stderr, "%s: the kernel did not take the new size; it applies after a restart\n", disk);

	printf("%s: partition %zu grown by %llu sectors\n", disk, n,
	       (unsigned long long)(last - end));
	rc = 0;
out:
	fdisk_unref_table(before);
	fdisk_unref_partition(grown);
	fdisk_unref_partition(pa);
	if (cxt) {
		fdisk_deassign_device(cxt, 0);
		fdisk_unref_context(cxt);
	}
	return rc;
}

static int grow_fs(const char *mountpoint)
{
	struct stat st;
	struct statvfs vfs;
	char path[64];
	uint64_t bytes;

	if (stat(mountpoint, &st) != 0 || statvfs(mountpoint, &vfs) != 0) {
		fprintf(stderr, "%s: %s\n", mountpoint, strerror(errno));
		return 1;
	}
	// Size of the block device the filesystem is on.
	snprintf(path, sizeof(path), "/dev/block/%u:%u", major(st.st_dev), minor(st.st_dev));
	int dev = open(path, O_RDONLY);
	if (dev < 0) {
		snprintf(path, sizeof(path), "/sys/dev/block/%u:%u/size", major(st.st_dev), minor(st.st_dev));
		FILE *f = fopen(path, "r");
		unsigned long long sectors = 0;
		if (!f || fscanf(f, "%llu", &sectors) != 1) {
			fprintf(stderr, "%s: cannot find the size of its device\n", mountpoint);
			return 1;
		}
		fclose(f);
		bytes = sectors * 512;
	} else {
		if (ioctl(dev, BLKGETSIZE64, &bytes) != 0) {
			close(dev);
			return 1;
		}
		close(dev);
	}

	uint64_t want = bytes / vfs.f_frsize;
	// The filesystem reports fewer blocks than it occupies (its own
	// tables), so compare with a margin of 5 %.
	if ((uint64_t)vfs.f_blocks >= want - want / 20)
		return 0;

	int fd = open(mountpoint, O_RDONLY);
	if (fd < 0 || ioctl(fd, EXT4_IOC_RESIZE_FS, &want) != 0) {
		fprintf(stderr, "%s: cannot grow the filesystem: %s\n", mountpoint, strerror(errno));
		if (fd >= 0)
			close(fd);
		return 1;
	}
	close(fd);
	printf("%s: filesystem grown to %llu blocks\n", mountpoint, (unsigned long long)want);
	return 0;
}

int main(int argc, char **argv)
{
	if (argc == 4 && strcmp(argv[1], "part") == 0)
		return grow_part(argv[2], argv[3]);
	if (argc == 3 && strcmp(argv[1], "fs") == 0)
		return grow_fs(argv[2]);
	fprintf(stderr, "Usage: %s part <disk> <number>\n       %s fs <mount point>\n", argv[0], argv[0]);
	return 2;
}
