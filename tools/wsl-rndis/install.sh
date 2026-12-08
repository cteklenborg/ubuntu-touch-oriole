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

cat > "$HELPER" <<'EOF'
#!/bin/sh
# von udev aufgerufen: $1 = Schnittstellenname
ip addr flush dev "$1"
ip addr add 10.15.19.100/24 dev "$1"
ip link set "$1" up
EOF
chmod 755 "$HELPER"

cat > "$RULE" <<EOF
ACTION=="add", SUBSYSTEM=="net", DRIVERS=="rndis_host", RUN+="$HELPER %k"
EOF
udevadm control --reload

# Jetzt gleich aktivieren: WSL-eigenes cdc_ether gegen unseres tauschen
rmmod rndis_host 2>/dev/null || true
rmmod cdc_ether 2>/dev/null || true
modprobe rndis_host
echo "Geladen: $(modinfo -F filename cdc_ether)"

# Schon vorhandene Telefon-Schnittstellen sofort einrichten
for n in /sys/class/net/*; do
    [ "$(basename "$(readlink -f "$n/device/driver" 2>/dev/null)")" = rndis_host ] && "$HELPER" "$(basename "$n")" && echo "Eingerichtet: $(basename "$n")"
done
ping -c 1 -W 2 10.15.19.82 >/dev/null && echo "Telefon erreichbar: ssh oriole" || echo "Telefon (noch) nicht erreichbar"
