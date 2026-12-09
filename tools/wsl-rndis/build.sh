#!/bin/bash
# Build cdc_ether.ko and rndis_host.ko for the running WSL2 kernel.
#
# The WSL2 kernel has no RNDIS host driver, so it cannot talk to the phone's
# USB network (developer mode, 10.15.19.82). This builds the two modules from
# Microsoft's WSL2 kernel source for exactly the running kernel version, with
# the running kernel's config and RNDIS enabled. Microsoft builds the WSL
# kernel with GCC 13.2, so the build runs in the gcc:13.2 Docker image
# (no privileges needed). A full kernel build is required once to get
# Module.symvers for the module version checks (~15 min, ~10 GB).
#
# Usage: ./build.sh            then: sudo ./install.sh
# Result: cdc_ether.ko and rndis_host.ko next to this script.
set -euo pipefail
HERE=$(dirname "$(realpath "$0")")
KVER=$(uname -r)                       # e.g. 6.18.58.1-microsoft-standard-WSL2
TAG=linux-msft-wsl-${KVER%%-*}         # e.g. linux-msft-wsl-6.18.58.1
SRC=${WSL_KERNEL_SRC:-$HERE/../../sources/wsl-kernel}
JOBS=$(nproc)

case "$KVER" in *microsoft*) ;; *) echo "Not a WSL2 kernel: $KVER"; exit 1 ;; esac
[ -d "$SRC/.git" ] || git clone -q --depth 1 -b "$TAG" \
    https://github.com/microsoft/WSL2-Linux-Kernel "$SRC"
zcat /proc/config.gz > "$SRC/.config"

docker run --rm -v "$(realpath "$SRC")":/k -w /k gcc:13.2 bash -c "
set -e
apt-get update -qq && apt-get install -y -qq bc flex bison libelf-dev libssl-dev dwarves cpio kmod rsync >/dev/null
./scripts/config -m USB_NET_RNDIS_HOST
make -s LOCALVERSION= olddefconfig
make -s LOCALVERSION= -j$JOBS > /k/build-gcc13.log 2>&1
make -s LOCALVERSION= -j$JOBS M=drivers/net/usb modules >> /k/build-gcc13.log 2>&1
chown -R $(id -u):$(id -g) /k
"

cp "$SRC/drivers/net/usb/cdc_ether.ko" "$SRC/drivers/net/usb/rndis_host.ko" "$HERE/"
modinfo -F vermagic "$HERE/rndis_host.ko"
echo "Done. Now: sudo $HERE/install.sh"
