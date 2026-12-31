#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
#
# Build Odin OS in the build container.
#
#   ./build.sh                          full build of the default board
#   ./build.sh <board>                  full build of another board
#   ./build.sh milkv_duo linux-rebuild  any Buildroot target for a board
#   ./build.sh shell [board]            shell in the container
#   ./build.sh container                build the container image locally
#   ./build.sh list                     list the board configurations
#
# Output goes to output/<board>/, the images to output/<board>/images/.
#
# To build a component from a local clone, put e.g.
#   UBOOT_OVERRIDE_SRCDIR = /src/odin-u-boot
# into output/<board>/local.mk; sibling clones of our forks (../odin-linux,
# ../odin-u-boot, ../odin-fsbl, ../odin-freertos) and ../odin-fc are mounted
# at /src/.
#
# Environment:
#   ODIN_BUILDER   container image (default: a local "odin-os-builder" if
#                  there is one, else ghcr.io/vooon/odin-os-builder:latest)
#   ODIN_RUNTIME   podman or docker (default: whichever is installed)

set -eu

cd "$(dirname "$0")"
DEFAULT_BOARD=milkv_duo
LOCAL_IMAGE=odin-os-builder
PUBLISHED_IMAGE=ghcr.io/vooon/odin-os-builder:latest

if [ -z "${ODIN_RUNTIME:-}" ]; then
	if command -v podman > /dev/null 2>&1; then
		ODIN_RUNTIME=podman
	elif command -v docker > /dev/null 2>&1; then
		ODIN_RUNTIME=docker
	else
		echo "build.sh: neither podman nor docker found" >&2
		exit 1
	fi
fi

boards() {
	for f in configs/*_defconfig; do
		basename "$f" _defconfig
	done
}

is_board() {
	[ -f "configs/$1_defconfig" ]
}

in_container() {
	if [ -z "${ODIN_BUILDER:-}" ]; then
		if "$ODIN_RUNTIME" image inspect "$LOCAL_IMAGE" > /dev/null 2>&1; then
			ODIN_BUILDER=$LOCAL_IMAGE
		else
			ODIN_BUILDER=$PUBLISHED_IMAGE
		fi
	fi
	tty=
	[ -t 0 ] && [ -t 1 ] && tty=-it
	if [ "$ODIN_RUNTIME" = podman ]; then
		user="--userns=keep-id --security-opt label=disable"
	else
		user="-u $(id -u):$(id -g)"
	fi
	# Clones of our forks next to this repository are visible as /src/<name>,
	# for use with <PKG>_OVERRIDE_SRCDIR in output/<board>/local.mk.
	src=
	for d in ../odin-linux ../odin-u-boot ../odin-fsbl ../odin-freertos ../odin-fc; do
		[ -d "$d" ] && src="$src -v $(cd "$d" && pwd):/src/$(basename "$d"):ro"
	done
	# shellcheck disable=SC2086 # the options are meant to be split
	"$ODIN_RUNTIME" run --rm $tty $user $src -e HOME=/tmp -v "$PWD":/work -w /work \
		"$ODIN_BUILDER" "$@"
}

if [ ! -f buildroot/Makefile ]; then
	echo "build.sh: buildroot/ is empty; run: git submodule update --init" >&2
	exit 1
fi

case "${1:-}" in
-h | --help | help)
	sed -n '4,24p' "$0" | sed 's/^# \{0,1\}//'
	exit 0
	;;
list)
	boards
	exit 0
	;;
container)
	exec "$ODIN_RUNTIME" build -t "$LOCAL_IMAGE" -f container/Containerfile container
	;;
shell)
	board=${2:-$DEFAULT_BOARD}
	in_container env ODIN_BOARD="$board" sh
	exit $?
	;;
esac

board=$DEFAULT_BOARD
if [ $# -gt 0 ] && is_board "$1"; then
	board=$1
	shift
elif [ $# -gt 0 ] && [ "${1#-}" = "$1" ] && [ "${1%_defconfig}" != "$1" ]; then
	echo "build.sh: no such board; known boards:" >&2
	boards >&2
	exit 1
fi

out=/work/output/$board
# The board configuration is applied on every run, so that an edited
# defconfig takes effect; Buildroot rebuilds only what changed.
in_container make -C buildroot BR2_EXTERNAL=/work O="$out" "${board}_defconfig"
in_container make -C buildroot O="$out" "$@"
