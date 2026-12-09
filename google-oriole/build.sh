#!/bin/bash
set -xe

[ -d build ] || git clone -b "${BUILD_TOOLS_BRANCH:-personal/notkit/build-kleaf-modules}" \
    https://gitlab.com/ubports/porting/community-ports/halium-generic-adaptation-build-tools.git build

# The build tools copy overlay/ with `cp -a`, so working-tree modes (0600/0700
# from umask 077, scp or editors) end up in the rootfs and can lock the phablet
# user out of system dirs such as /usr/lib/aarch64-linux-gnu. Normalise first:
# dirs 0755, files 0644, executables 0755 (build tools still set prop.halium 0600).
# Fingerprint: files from the UBports MR builds (biometryd MR 54, lomiri MR 338,
# lomiri-settings-components MR 48) for /usr/libexec/local-patches. Versions and
# SHA-256 are in tools/local-patches-payload.sh; the binaries only end up in the
# (unversioned) overlay subdirectory usr/lib/local-patches/<set>/.
./tools/local-patches-payload.sh workdir/downloads/local-patches-debs overlay/system
# Bluetooth headsets: ofonod with HFP AG even without a SIM (patches/ofono), built
# with Docker against an arm64 sysroot; also ends up under usr/lib/local-patches/.
./tools/ofono-hfp-payload.sh workdir/downloads overlay/system

chmod -R u+rwX,go+rX,go-w overlay ramdisk-overlay ramdisk-recovery-overlay 2>/dev/null || true

./build/build.sh "$@"
