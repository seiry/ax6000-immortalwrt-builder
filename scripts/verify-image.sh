#!/usr/bin/env bash
# Usage: verify-image.sh <sysupgrade.bin> <device> <packages.txt>
# Unpacks the image we would flash and checks it, not the build tree:
#   - sysupgrade accepts it on this board (no -F needed)
#   - every package the router runs today is inside
#   - mt_wifi.ko carries the SAEnguine fixes (upstream 07a9d29)
set -euo pipefail

image=$1
device=$2
packages=$3
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
failed=0
fail() { echo "::error::$*" >&2; failed=1; }

tar -xf "$image" -C "$work"
board_dir="$work/sysupgrade-${device}"
[ -f "$board_dir/root" ] || {
  echo "::error::image has no sysupgrade-${device}/root, sysupgrade would reject it" >&2
  ls -R "$work" >&2
  exit 1
}

# Only what is checked: a full unpack needs root for /dev nodes.
unsquashfs -no-xattrs -quiet -d "$work/rootfs" "$board_dir/root" \
  usr/lib/opkg/status etc/openwrt_release 'lib/modules/*/mt_wifi.ko' >/dev/null
rootfs="$work/rootfs"

installed=$(sed -n 's/^Package: //p' "$rootfs/usr/lib/opkg/status" | sort -u)
missing=$(grep -vE '^\s*(#|$)' "$packages" | sort -u | comm -23 - <(echo "$installed"))
if [ -n "$missing" ]; then
  fail "packages missing from the image: $(tr '\n' ' ' <<<"$missing")"
fi

module=$(find "$rootfs/lib/modules" -name mt_wifi.ko | head -n1)
module_strings=""
if [ -z "$module" ]; then
  fail "mt_wifi.ko is not in the image"
else
  module_strings=$(strings -a "$module")
  # The unpatched 7.6.7.3 module has neither string; both come from 022-fix-saenguine.patch.
  grep -qx 'get_random_bytes' <<<"$module_strings" \
    || fail "mt_wifi.ko does not call get_random_bytes: the RNG fix is missing"
  grep -q 'AP drop EAPOL-Key with KeyAck=1' <<<"$module_strings" \
    || fail "mt_wifi.ko lacks the EAPOL KeyAck check: the handshake fix is missing"
fi

{
  echo "image: $(basename "$image")"
  echo "revision: $(sed -n "s/^DISTRIB_REVISION='\(.*\)'/\1/p" "$rootfs/etc/openwrt_release")"
  echo "packages in image: $(echo "$installed" | wc -l)"
  echo "mt_wifi.ko: $(grep -m1 -E '^7\.6\.7\.[0-9]$' <<<"$module_strings" || echo unknown)"
}

exit "$failed"
