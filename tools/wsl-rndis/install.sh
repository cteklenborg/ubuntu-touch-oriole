#!/bin/bash
# One-time: set up the RNDIS connection to the Ubuntu Touch phone under WSL2 permanently.
#  - installs cdc_ether.ko (with RNDIS detection) and rndis_host.ko to
#    /lib/modules/<kernel>/updates/ (takes precedence over the WSL kernel's cdc_ether)
#  - loads rndis_host on every WSL start (modules-load.d)
#  - udev rule: every new RNDIS interface gets 10.15.19.100/24
# Build the modules first: ./build.sh
# Usage: sudo ./install.sh      Undo: sudo ./install.sh --remove
set -euo pipefail
[ "$(id -u)" = 0 ] || { echo "Please run with sudo"; exit 1; }
HERE=$(dirname "$(realpath "$0")")
KVER=$(uname -r)
UPD=/lib/modules/$KVER/updates/oriole-rndis
HELPER=/usr/local/sbin/oriole-rndis-up
RULE=/etc/udev/rules.d/90-oriole-rndis.rules
LOAD=/etc/modules-load.d/oriole-rndis.conf

if [ "${1:-}" = --remove ]; then
    rm -rf "$UPD" "$HELPER" "$RULE" "$LOAD"
    depmod "$KVER"; udevadm control --reload
    echo "Removed."; exit 0
fi

KMOD_VER=$(modinfo -F vermagic "$HERE/rndis_host.ko" | awk '{print $1}')
[ "$KMOD_VER" = "$KVER" ] || { echo "Modules are built for $KMOD_VER, running kernel is $KVER – rebuild the modules"; exit 1; }

mkdir -p "$UPD"
install -m 644 "$HERE/cdc_ether.ko" "$HERE/rndis_host.ko" "$UPD/"
depmod "$KVER"
echo rndis_host > "$LOAD"

# Helper: configures every rndis_host interface. It searches by itself because
# udev may still pass the old kernel name (usb0) at RUN time while the
# interface is already called enx<mac>.
cat > "$HELPER" <<'HELPER_EOF'
#!/bin/sh
for n in /sys/class/net/*; do
    [ "$(basename "$(readlink -f "$n/device/driver" 2>/dev/null)")" = rndis_host ] || continue
    i=$(basename "$n")
    ip addr flush dev "$i"
    ip addr add 10.15.19.100/24 dev "$i"
    ip link set "$i" up
done
HELPER_EOF
chmod 755 "$HELPER"

echo "ACTION==\"add\", SUBSYSTEM==\"net\", DRIVERS==\"rndis_host\", RUN+=\"$HELPER\"" > "$RULE"
udevadm control --reload

# Activate right away: swap WSL's own cdc_ether for ours
if ! modinfo -F filename cdc_ether | grep -q oriole-rndis || ! lsmod | grep -q '^rndis_host'; then
    rmmod rndis_host 2>/dev/null || true
    rmmod cdc_ether 2>/dev/null || true
    modprobe rndis_host
fi
echo "cdc_ether: $(modinfo -F filename cdc_ether)"

# Configure already present phone interfaces immediately
"$HELPER"
ip -br addr | grep -E '^enx|^usb' || true
ping -c 1 -W 2 10.15.19.82 >/dev/null && echo "Phone reachable: ssh oriole" || echo "Phone not reachable (yet)"
