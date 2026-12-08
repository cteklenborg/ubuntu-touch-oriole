#!/bin/bash
# USB-Netzwerk (RNDIS) zum Ubuntu-Touch-Telefon unter WSL2 herstellen.
# Der WSL-Kernel hat kein rndis_host; das Modul daneben ist für
# 6.18.58.1-microsoft-standard-WSL2 gebaut (sources/wsl-kernel).
# Aufruf: sudo ./connect.sh
set -euo pipefail
[ "$(id -u)" = 0 ] || { echo "Bitte mit sudo starten"; exit 1; }
HERE=$(dirname "$(realpath "$0")")
HOST_IP=10.15.19.100/24
PHONE_IP=10.15.19.82

modprobe usbnet
modprobe cdc_ether
lsmod | grep -q '^rndis_host' || insmod "$HERE/rndis_host.ko"

IF=""
for i in $(seq 1 20); do
    for n in /sys/class/net/*; do
        [ "$(basename "$(readlink -f "$n/device/driver" 2>/dev/null)")" = rndis_host ] && IF=$(basename "$n")
    done
    [ -n "$IF" ] && break; sleep 1
done
[ -n "$IF" ] || { echo "Keine RNDIS-Schnittstelle gefunden – ist das Telefon per usbipd an WSL gehängt?"; exit 1; }

ip addr flush dev "$IF"
ip addr add "$HOST_IP" dev "$IF"
ip link set "$IF" up
echo "Schnittstelle $IF: $HOST_IP"
ping -c 2 -W 2 "$PHONE_IP" && echo "Telefon erreichbar: ssh phablet@$PHONE_IP"
