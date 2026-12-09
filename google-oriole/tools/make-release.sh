#!/bin/bash
# Package the built images for a GitHub release.
# Usage: tools/make-release.sh <version>      e.g. tools/make-release.sh v0.1
# Input:  out/{boot,vendor_boot,dtbo,rootfs}.img (after system-image-from-ota.sh)
# Output: release/<version>/ with the images, rootfs.img.xz, flash.sh, SHA256SUMS
set -euo pipefail
cd "$(dirname "$0")/.."
VER=${1:?usage: $0 <version>}
DST=release/$VER
[ -e "$DST" ] && { echo "$DST already exists"; exit 1; }
mkdir -p "$DST"
cp out/boot.img out/vendor_boot.img out/dtbo.img flash.sh "$DST/"
echo "Compressing rootfs.img (takes a few minutes)..."
xz -T0 -6 -c out/rootfs.img > "$DST/rootfs.img.xz"
( cd "$DST" && sha256sum boot.img vendor_boot.img dtbo.img rootfs.img.xz flash.sh > SHA256SUMS )
ls -la "$DST"
echo "Upload everything in $DST as release assets (GitHub limit: 2 GiB per file)."
