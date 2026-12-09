#!/bin/bash
# Build the patched ofonod for /usr/libexec/local-patches: the UBports
# ofono-sailfish 1.29+git12 (packaging cc444e3, the version on 24.04-2.x) with
# patches/ofono/0018-hfp_ag_bluez5-offer-HFP-AG-without-SIM.patch, so headsets
# find the Hands-Free Audio Gateway without a SIM card (otherwise e.g. Pixel
# Buds drop the link a few seconds after connecting on their own).
#
# Cross-compiled in an unprivileged ubuntu:24.04 container against a sysroot
# of unpacked arm64 packages (no arm64 emulation needed). Only ofonod is used;
# its exported symbols match the stock binary, so plugins keep loading.
#
# usage: tools/ofono-hfp-payload.sh <downloads-dir> <system-dir>
# Result: <system-dir>/usr/lib/local-patches/ofono/ofonod, mounted only if the
# rootfs ofonod matches overlay/system/usr/lib/local-patches/ofono.manifest.
set -e
DL=$(realpath -m "$1"); SYS=$(realpath -m "$2")
[ -n "$1" ] && [ -n "$2" ] || { echo "usage: $0 <downloads-dir> <system-dir>" >&2; exit 1; }
HERE=$(dirname "$(realpath "$0")")
VER=1.29+git12
PKG_COMMIT=cc444e31
SRC_SHA=ebb4ad81d1cdebf4d1e0eb4320d91a47509f7b4a4c47e1a5eacffc53e0b738cf
OUT="$SYS/usr/lib/local-patches/ofono"

[ -x "$OUT/ofonod" ] && [ "$OUT/ofonod" -nt "$HERE/../patches/ofono" ] && { echo "$OUT/ofonod up to date"; exit 0; }

mkdir -p "$DL/ofono" && cd "$DL/ofono"
tar=ofono-sailfish_$VER.orig.tar.gz
[ -f "$tar" ] || curl -fL --retry 3 -o "$tar" "https://github.com/sailfishos/ofono/archive/refs/tags/$VER.tar.gz"
echo "$SRC_SHA  $tar" | sha256sum -c --quiet
[ -d pkg ] || git clone -q https://gitlab.com/ubports/development/core/packaging/ofono-sailfish.git pkg
git -C pkg checkout -q "$PKG_COMMIT"
rm -rf src && mkdir src && tar -C src --strip-components=1 -xzf "$tar"
cp -r pkg/debian src/
cp "$HERE"/../patches/ofono/*.patch src/debian/patches/
(cd "$HERE/../patches/ofono" && ls *.patch) >> src/debian/patches/series

cat > build-in-container.sh <<'EOF'
#!/bin/bash
set -e
export DEBIAN_FRONTEND=noninteractive
sed -i 's|^URIs:.*|URIs: http://archive.ubuntu.com/ubuntu/|; /^Components/a Architectures: amd64' /etc/apt/sources.list.d/ubuntu.sources
printf '\nTypes: deb\nURIs: http://ports.ubuntu.com/ubuntu-ports/\nSuites: noble noble-updates noble-security\nComponents: main universe\nArchitectures: arm64\nSigned-By: /usr/share/keyrings/ubuntu-archive-keyring.gpg\n' >> /etc/apt/sources.list.d/ubuntu.sources
cp /w/ubports-archive.gpg /etc/apt/trusted.gpg.d/ubports.gpg
echo "deb [arch=arm64] http://repo.ubports.com/ 24.04-2.x main" > /etc/apt/sources.list.d/ubports.list
dpkg --add-architecture arm64
apt-get update -qq
apt-get install -y -qq --no-install-recommends ca-certificates build-essential gcc-aarch64-linux-gnu libc6-dev-arm64-cross autoconf automake libtool pkgconf quilt >/dev/null
mkdir -p /dl /sysroot && cd /dl
apt-get download $(printf '%s:arm64 ' libglib2.0-dev libglib2.0-0t64 libdbus-1-dev libdbus-1-3 libbluetooth-dev libbluetooth3 libudev-dev libudev1 libglibutil-dev libglibutil libwspcodec-dev libwspcodec2 libdbus-glib-1-dev libdbus-glib-1-2 libpcre2-8-0 libpcre2-16-0 libpcre2-32-0 libpcre2-posix3 libpcre2-dev libffi8 libffi-dev libsystemd0 libcap2 libgcrypt20 liblz4-1 liblzma5 libzstd1 libgpg-error0 libmount1 libmount-dev libblkid1 libblkid-dev libselinux1 libselinux1-dev libsepol2 libsepol-dev zlib1g zlib1g-dev) mobile-broadband-provider-info >/dev/null 2>&1
for f in *.deb; do dpkg -x "$f" /sysroot; done
cd /w/src
QUILT_PATCHES=debian/patches quilt push -a -q >/dev/null
cd ofono
L=/sysroot/usr/lib/aarch64-linux-gnu
export PKG_CONFIG_LIBDIR=$L/pkgconfig:/sysroot/usr/share/pkgconfig PKG_CONFIG_SYSROOT_DIR=/sysroot
export CC=aarch64-linux-gnu-gcc CPPFLAGS="-D_FORTIFY_SOURCE=2"
export CFLAGS="-O2 -g -fstack-protector-strong -Wformat -Werror=format-security -Wno-unused-parameter -Wno-missing-field-initializers -DG_DISABLE_DEPRECATED"
export LDFLAGS="-L$L -Wl,-rpath-link=$L -Wl,-z,relro -Wl,-z,now"
autoreconf -fi >/dev/null 2>&1
# Same options as debian/rules of the package.
./configure -q --host=aarch64-linux-gnu --prefix=/usr --sysconfdir=/etc --localstatedir=/var \
  --libdir=/usr/lib/aarch64-linux-gnu --libexecdir=/usr/libexec --disable-static \
  --enable-sailfish-bt --enable-sailfish-manager --enable-sailfish-provision \
  --disable-isimodem --disable-qmimodem --includedir=/usr/include/ofono-sailfish \
  --without-systemdunitdir >/w/configure.log 2>&1
make -j"$(nproc)" >/w/make.log 2>&1
aarch64-linux-gnu-strip -o /w/ofonod src/ofonod
chown -R "$HOST_UID:$HOST_GID" /w
EOF
chmod +x build-in-container.sh
cp "$HERE/ubports-archive.gpg" .
docker run --rm -e HOST_UID="$(id -u)" -e HOST_GID="$(id -g)" -v "$DL/ofono:/w" ubuntu:24.04 /w/build-in-container.sh
mkdir -p "$OUT"
install -m 0755 ofonod "$OUT/ofonod"
echo "$OUT/ofonod"
