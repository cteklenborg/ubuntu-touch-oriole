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
# Corresponding source: this repository at the release tag plus the exact
# commits of every repository the build downloaded (kernel, modules, tools).
{
    echo "Source code for the $VER images"
    echo
    echo "Device repository: https://github.com/cteklenborg/ubuntu-touch-oriole (tag $VER, commit $(git rev-parse "$VER^{commit}" 2>/dev/null || git rev-parse HEAD))"
    echo "Build: google-oriole/build.sh -b workdir, see google-oriole/README.md."
    echo
    echo "Repositories downloaded by the build (path | URL | branch | commit):"
    find workdir/downloads -maxdepth 4 -name .git -type d | sed 's|/.git$||' | sort | while read -r d; do
        echo "${d#workdir/downloads/} | $(git -C "$d" remote get-url origin) | $(git -C "$d" rev-parse --abbrev-ref HEAD) | $(git -C "$d" rev-parse HEAD)"
    done
    echo
    echo "Local changes on top of these (applied by build.sh): the DHD_COMPILED"
    echo "string in private/google-modules/wlan/bcm4389/Kbuild;"
    echo "oFono: patches/ofono/ on the ofono-sailfish package above."
    echo "Lomiri, biometryd, lomiri-settings-components: UBports MR builds, see"
    echo "tools/local-patches-payload.sh (versions and SHA-256); patches/lomiri/."
    echo "Root file system: UBports Ubuntu Touch 24.04-2.x, sources at"
    echo "https://gitlab.com/ubports and https://launchpad.net/ubuntu."
} > "$DST/SOURCES.txt"
( cd "$DST" && sha256sum boot.img vendor_boot.img dtbo.img rootfs.img.xz flash.sh SOURCES.txt > SHA256SUMS )
ls -la "$DST"
echo "Upload everything in $DST as release assets (GitHub limit: 2 GiB per file)."
