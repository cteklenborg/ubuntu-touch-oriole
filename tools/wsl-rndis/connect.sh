#!/bin/bash
# Set up USB networking (RNDIS) to the Ubuntu Touch phone under WSL2.
# The WSL kernel has no rndis_host; the module next to this script is built
# for 6.18.58.1-microsoft-standard-WSL2 (sources/wsl-kernel).
# Usage: sudo ./connect.sh
set -euo pipefail
[ "$(id -u)" = 0 ] || { echo "Please run with sudo"; exit 1; }
HERE=$(dirname "$(realpath "$0")")
HOST_IP=10.15.19.100/24
PHONE_IP=10.15.19.82

# The WSL kernel's cdc_ether is built without RNDIS (is_rndis() == 0) and rejects
# the phone with "bad CDC descriptors". Hence our own cdc_ether with RNDIS detection.
modprobe usbnet
rmmod rndis_host 2>/dev/null || true
rmmod cdc_ether  2>/dev/null || true
insmod "$HERE/cdc_ether.ko"
insmod "$HERE/rndis_host.ko"

IF=""
for i in $(seq 1 20); do
    for n in /sys/class/net/*; do
        [ "$(basename "$(readlink -f "$n/device/driver" 2>/dev/null)")" = rndis_host ] && IF=$(basename "$n")
    done
    [ -n "$IF" ] && break; sleep 1
done
[ -n "$IF" ] || { echo "No RNDIS interface found – is the phone attached to WSL via usbipd?"; exit 1; }

ip addr flush dev "$IF"
ip addr add "$HOST_IP" dev "$IF"
ip link set "$IF" up
echo "Interface $IF: $HOST_IP"
ping -c 2 -W 2 "$PHONE_IP" && echo "Phone reachable: ssh phablet@$PHONE_IP"
