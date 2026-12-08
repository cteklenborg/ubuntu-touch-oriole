#!/bin/bash
# Baut den libExynosHWCService-Ersatz und legt ihn ins Halium-Overlay.
# Aufruf aus google-oriole/:  ./hwcservice-stub/build.sh
set -euo pipefail
HERE=$(dirname "$(realpath "$0")")
ROOT=$(dirname "$HERE")
CLANG=$(find "$ROOT/workdir/downloads/linux-x86" -path '*/bin/clang' -type f 2>/dev/null | head -1)
[ -x "$CLANG" ] || CLANG=$(find "$ROOT/workdir/downloads/linux-x86" -path '*/bin/clang' | head -1)
[ -n "$CLANG" ] || { echo "clang nicht gefunden – erst ./build.sh -b workdir -k laufen lassen"; exit 1; }
LLD=$(dirname "$CLANG")/ld.lld
OUT="$ROOT/overlay/system/usr/share/halium-overlay/vendor/lib64/libExynosHWCService.so"
mkdir -p "$(dirname "$OUT")"
"$CLANG" --target=aarch64-linux-android31 -fuse-ld="$LLD" -O2 -fPIC -shared -nostdlib \
    -fno-stack-protector -Wl,-soname,libExynosHWCService.so -Wl,-z,max-page-size=16384 \
    -Wl,--hash-style=both -Wl,--build-id=sha1 \
    -o "$OUT" "$HERE/hwcservice_stub.c"
chmod 644 "$OUT"
echo "gebaut: $OUT"
