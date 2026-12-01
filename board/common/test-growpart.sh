#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-or-later
#
# Test of odin-growpart on a copy of the SD card image: put the image on a
# larger "card", grow the last partition, and check the result with sfdisk.
# Runs after every build, with the tools Buildroot built for the host.
# The filesystem half of the tool needs a mounted filesystem and is not
# covered here.
set -eu

IMAGE=$1
GROW="$HOST_DIR/sbin/odin-growpart"
SFDISK="$HOST_DIR/sbin/sfdisk"
CARD_SECTORS=8388608	# 4 GiB

fail() { echo "test-growpart: FAIL: $*" >&2; exit 1; }
mbr() { dd if="$1" bs=1 skip=440 count=72 2> /dev/null | od -A n -t x1 | tr -d ' \n'; }
# Prints "<number> <start> <size>" of the last partition.
last_part() { "$SFDISK" -d "$1" 2> /dev/null | sed -n 's/^.*[^0-9]\([0-9]*\) : start= *\([0-9]*\), size= *\([0-9]*\),.*/\1 \2 \3/p' | tail -n 1; }

[ -x "$GROW" ] || fail "$GROW is not built"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
card="$work/card.img"
cp --sparse=always "$IMAGE" "$card"
truncate -s $((CARD_SECTORS * 512)) "$card"

set -- $(last_part "$card"); number=$1; start=$2; size_before=$3
mbr_before=$(mbr "$card")
others_before=$("$SFDISK" -d "$card" 2> /dev/null | grep 'start=' | sed '$d')

"$GROW" part "$card" "$number" > "$work/first.log" || fail "the tool returned an error"
grep -q grown "$work/first.log" || fail "the tool did not report growing anything"

set -- $(last_part "$card"); size_after=$3
[ "$2" = "$start" ] || fail "the partition start moved from $start to $2"
# A GPT keeps 33 sectors at the end of the disk for its backup.
[ $((start + size_after)) -eq $((CARD_SECTORS - 33)) ] ||
	fail "partition ends at $((start + size_after - 1)), expected $((CARD_SECTORS - 34))"
[ "$size_after" -gt "$size_before" ] || fail "the partition did not grow"

[ "$(mbr "$card")" = "$mbr_before" ] || fail "the MBR of the hybrid table changed"
[ "$("$SFDISK" -d "$card" | grep 'start=' | sed '$d')" = "$others_before" ] ||
	fail "another partition changed"
"$SFDISK" --verify "$card" > "$work/verify.log" 2>&1 || { cat "$work/verify.log" >&2; fail "sfdisk --verify"; }
if ! grep -q 'No errors detected' "$work/verify.log" || grep -qi 'backup' "$work/verify.log"; then
	cat "$work/verify.log" >&2; fail "sfdisk --verify reports a problem"
fi

# A second run has nothing to do and must leave the image alone.
sum=$(sha256sum < "$card")
"$GROW" part "$card" "$number" > "$work/second.log" || fail "second run returned an error"
[ ! -s "$work/second.log" ] || fail "second run did something: $(cat "$work/second.log")"
[ "$(sha256sum < "$card")" = "$sum" ] || fail "second run changed the image"

# A partition that is not the last one must be refused, not moved.
if "$GROW" part "$card" 1 > /dev/null 2>&1 && [ "$(sha256sum < "$card")" != "$sum" ]; then
	fail "growing partition 1 changed the image"
fi

echo "test-growpart: OK (partition $number: $size_before -> $size_after sectors)"
