#!/usr/bin/env bash
# Usage: make-config.sh <source-tree> <device> <packages.txt>
# Starts from upstream's mt7986-ax6000 defconfig, narrows the multi-device build
# to one device, adds every package from packages.txt and fails if kconfig drops
# anything the router depends on.
set -euo pipefail

src=$1
device=$2
packages=$(realpath "$3")
device_symbol="CONFIG_TARGET_DEVICE_mediatek_mt7986_DEVICE_${device}"

cd "$src"
cp defconfig/mt7986-ax6000.config .config

grep -q "^${device_symbol}=y" .config || {
  echo "::error::upstream defconfig no longer lists ${device}" >&2
  exit 1
}
sed -i -E '/^CONFIG_TARGET_DEVICE(_PACKAGES)?_mediatek_mt7986_DEVICE_/d' .config
echo "${device_symbol}=y" >> .config

grep -vE '^\s*(#|$)' "$packages" | sed -E 's/^(.*)$/CONFIG_PACKAGE_\1=y/' >> .config

make defconfig >/dev/null

required=(
  "${device_symbol}=y"
  "CONFIG_MTK_MT_WIFI_DRIVER_VERSION_7673=y"
  "CONFIG_PACKAGE_kmod-mt_wifi=y"
  "CONFIG_PACKAGE_mtwifi-cfg=y"
  "CONFIG_PACKAGE_kmod-warp=y"
  "CONFIG_PACKAGE_kmod-mediatek_hnat=y"
)
missing=0
for line in "${required[@]}"; do
  if ! grep -qx "$line" .config; then
    echo "::error::.config lost ${line}" >&2
    missing=1
  fi
done

other_devices=$(grep -E '^CONFIG_TARGET_DEVICE_mediatek_mt7986_DEVICE_[^=]+=y' .config | grep -vx "${device_symbol}=y" || true)
if [ -n "$other_devices" ]; then
  echo "::error::other devices are still selected:" >&2
  echo "$other_devices" >&2
  missing=1
fi

exit "$missing"
