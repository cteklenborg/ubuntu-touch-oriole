#!/bin/bash
set -xe

[ -d build ] || git clone -b "${BUILD_TOOLS_BRANCH:-personal/notkit/build-kleaf-modules}" \
    https://gitlab.com/ubports/porting/community-ports/halium-generic-adaptation-build-tools.git build

# The build tools copy overlay/ with `cp -a`, so working-tree modes (0600/0700
# from umask 077, scp or editors) end up in the rootfs and can lock the phablet
# user out of system dirs such as /usr/lib/aarch64-linux-gnu. Normalise first:
# dirs 0755, files 0644, executables 0755 (build tools still set prop.halium 0600).
# Fingerabdruck: Dateien aus den UBports-MR-Builds (biometryd MR 54, lomiri MR 338,
# lomiri-settings-components MR 48) für /usr/libexec/local-patches. Versionen und
# SHA-256 stehen in tools/local-patches-payload.sh; die Binärdateien landen nur im
# (nicht versionierten) Overlay-Unterordner usr/lib/local-patches/<set>/.
./tools/local-patches-payload.sh workdir/downloads/local-patches-debs overlay/system
# Bluetooth-Headsets: ofonod mit HFP AG auch ohne SIM (patches/ofono), per Docker
# gegen einen arm64-Sysroot gebaut; landet ebenfalls unter usr/lib/local-patches/.
./tools/ofono-hfp-payload.sh workdir/downloads overlay/system

chmod -R u+rwX,go+rX,go-w overlay ramdisk-overlay ramdisk-recovery-overlay 2>/dev/null || true

./build/build.sh "$@"
