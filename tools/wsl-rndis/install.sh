#!/bin/bash
# Einmalig: RNDIS-Verbindung zum Ubuntu-Touch-Telefon unter WSL2 dauerhaft einrichten.
#  - installiert cdc_ether.ko (mit RNDIS-Erkennung) und rndis_host.ko nach
#    /lib/modules/<kernel>/updates/ (hat Vorrang vor dem cdc_ether des WSL-Kernels)
#  - lädt rndis_host bei jedem WSL-Start (modules-load.d)
#  - udev-Regel: jede neue RNDIS-Schnittstelle bekommt 10.15.19.100/24
# Aufruf: sudo ./install.sh      Rückgängig: sudo ./install.sh --remove
set -euo pipefail
[ "$(id -u)" = 0 ] || { echo "Bitte mit sudo starten"; exit 1; }
HERE=$(dirname "$(realpath "$0")")
KVER=$(uname -r)
UPD=/lib/modules/$KVER/updates/oriole-rndis
HELPER=/usr/local/sbin/oriole-rndis-up
RULE=/etc/udev/rules.d/90-oriole-rndis.rules
LOAD=/etc/modules-load.d/oriole-rndis.conf

if [ "${1:-}" = --remove ]; then
    rm -rf "$UPD" "$HELPER" "$RULE" "$LOAD"
    depmod "$KVER"; udevadm control --reload
    echo "Entfernt."; exit 0
fi

KMOD_VER=$(modinfo -F vermagic "$HERE/rndis_host.ko" | awk '{print $1}')
[ "$KMOD_VER" = "$KVER" ] || { echo "Module sind für $KMOD_VER gebaut, laufender Kernel ist $KVER – Module neu bauen"; exit 1; }

mkdir -p "$UPD"
install -m 644 "$HERE/cdc_ether.ko" "$HERE/rndis_host.ko" "$UPD/"
depmod "$KVER"
echo rndis_host > "$LOAD"

# Helfer: richtet jede rndis_host-Schnittstelle ein. Er sucht selbst, weil udev
# beim RUN noch den alten Kernel-Namen (usb0) liefern kann, die Schnittstelle
# aber schon enx<mac> heißt.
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

# Jetzt gleich aktivieren: WSL-eigenes cdc_ether gegen unseres tauschen
if ! modinfo -F filename cdc_ether | grep -q oriole-rndis || ! lsmod | grep -q '^rndis_host'; then
    rmmod rndis_host 2>/dev/null || true
    rmmod cdc_ether 2>/dev/null || true
    modprobe rndis_host
fi
echo "cdc_ether: $(modinfo -F filename cdc_ether)"

# Schon vorhandene Telefon-Schnittstellen sofort einrichten
"$HELPER"
ip -br addr | grep -E '^enx|^usb' || true
ping -c 1 -W 2 10.15.19.82 >/dev/null && echo "Telefon erreichbar: ssh oriole" || echo "Telefon (noch) nicht erreichbar"
