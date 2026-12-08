#!/bin/bash
# Ubuntu Touch auf ein Google Pixel 6 (oriole) flashen.
#
# Ablauf nach dem erprobten Pixel-Fold-Verfahren (sandrrei/ubuntu-touch-pixel-fold,
# docs/13-flash-and-ssh.md):
#   1. Bootloader: boot, vendor_boot, dtbo         (physische Partitionen)
#   2. fastbootd:  product/system_ext löschen, system vergrößern und flashen
#   3. Bootloader: userdata + metadata löschen      (geht NUR im Bootloader)
#
# Nie angefasst: bootloader, radio, vbmeta*. Damit bleibt das Gerät jederzeit über
# den Fastboot-Modus (Power + Leiser) und flash.android.com rettbar.
#
# Aufruf:  ./flash.sh [-n] [-y] [-k] [image-verzeichnis]
#   -n   Probelauf: nur prüfen und anzeigen, nichts schreiben
#   -y   ohne Rückfrage (nur wenn du weißt, was du tust)
#   -k   Daten behalten: userdata/metadata NICHT löschen (Update eines laufenden Systems)
#   image-verzeichnis: Standard "out" (boot.img, vendor_boot.img, dtbo.img, rootfs.img)
set -euo pipefail

DRY=0; YES=0; KEEP=0
while getopts "nyk" o; do case $o in n) DRY=1;; y) YES=1;; k) KEEP=1;; *) exit 2;; esac; done
shift $((OPTIND-1))
IMG="${1:-out}"
EXPECTED_PRODUCT=oriole
SYSTEM_SIZE=4718592000   # = deviceinfo_system_partition_size (4500M)

say()  { printf '\n\033[1;34m==> %s\033[0m\n' "$*"; }
die()  { printf '\n\033[1;31mFEHLER: %s\033[0m\n' "$*" >&2; exit 1; }
run()  { echo "+ fastboot $*"; [ $DRY = 1 ] || fastboot "$@"; }
var()  { { fastboot getvar "$1" 2>&1 || true; } | sed -n "s/^$1: *//p" | head -1; }

command -v fastboot >/dev/null || die "fastboot nicht gefunden"

# Wartet, bis das Telefon im gewünschten Modus (bootloader|fastbootd) erscheint
wait_mode() {
    local want=$1 i
    for i in $(seq 1 60); do
        if fastboot devices 2>/dev/null | grep -q .; then
            local us; us=$(var is-userspace)
            if { [ "$want" = fastbootd ] && [ "$us" = yes ]; } || \
               { [ "$want" = bootloader ] && [ "$us" != yes ]; }; then return 0; fi
        fi
        sleep 2
    done
    die "Telefon nicht im Modus '$want' gefunden. Unter WSL: 'usbipd attach --wsl --busid <ID>' erneut ausführen (oder --auto-attach nutzen)."
}

# Vor jedem Schreibschritt: ist das wirklich ein entsperrtes Pixel 6?
check_device() {
    local p u
    p=$(var product); u=$(var unlocked)
    [ "$p" = "$EXPECTED_PRODUCT" ] || die "Verbundenes Gerät ist '$p', nicht '$EXPECTED_PRODUCT'"
    [ "$u" = yes ] || [ "$(var is-userspace)" = yes ] || die "Bootloader ist nicht entsperrt"
}

# --- Vorprüfungen ----------------------------------------------------------
for f in boot.img vendor_boot.img dtbo.img rootfs.img; do
    [ -f "$IMG/$f" ] || die "$IMG/$f fehlt (erst build.sh, prepare-fake-ota.sh, system-image-from-ota.sh)"
done
[ "$(stat -c %s "$IMG/rootfs.img")" -le $SYSTEM_SIZE ] || die "rootfs.img größer als $SYSTEM_SIZE Bytes"

say "Warte auf das Telefon im Bootloader (Power + Leiser)"
wait_mode bootloader
check_device
SLOT=$(var current-slot)
[ "$SLOT" = a ] || [ "$SLOT" = b ] || die "Unbekannter aktiver Slot: '$SLOT'"

cat <<EOF

  Gerät:       $(var product)  (Seriennr. $(fastboot devices | awk 'NR==1{print $1}'))
  Bootloader:  $(var version-bootloader)   – wird NICHT verändert
  Baseband:    $(var version-baseband)   – wird NICHT verändert
  Slot:        $SLOT
  Images:      $IMG/
  Modus:       $([ $DRY = 1 ] && echo "PROBELAUF – es wird nichts geschrieben" || echo "ECHT")

  Daten:       $([ $KEEP = 1 ] && echo "werden BEHALTEN (-k)" || echo "⚠️  werden GELÖSCHT")
  Rettung jederzeit: Fastboot-Modus -> flash.android.com -> Android 16 flashen.
EOF

if [ $YES = 0 ] && [ $DRY = 0 ]; then
    read -r -p "Zum Fortfahren 'ja' eingeben: " a
    [ "$a" = ja ] || die "Abgebrochen"
fi

# --- 1. Boot-Kette im Bootloader -------------------------------------------
say "1/3 Boot-Kette flashen (Bootloader, Slot $SLOT)"
check_device
run flash boot_$SLOT        "$IMG/boot.img"
run flash vendor_boot_$SLOT "$IMG/vendor_boot.img"
run flash dtbo_$SLOT        "$IMG/dtbo.img"

# --- 2. System in fastbootd -----------------------------------------------
say "2/3 System flashen (fastbootd)"
run reboot fastboot
[ $DRY = 1 ] || wait_mode fastbootd
[ $DRY = 1 ] || check_device
# Ein noch nicht abgeschlossenes Android-OTA (Virtual A/B) blockiert Änderungen an super
run snapshot-update cancel || true
# Ubuntu Touch braucht product/system_ext nicht; Platz für das 4,5-GB-System schaffen
run delete-logical-partition product_$SLOT    || true
run delete-logical-partition system_ext_$SLOT || true
run resize-logical-partition system_$SLOT $SYSTEM_SIZE
# "Invalid sparse file format at header magic" ist hier harmlos (fastboot sparst selbst)
run flash system_$SLOT "$IMG/rootfs.img"

# --- 3. Daten löschen im Bootloader ---------------------------------------
run reboot bootloader
[ $DRY = 1 ] || wait_mode bootloader
[ $DRY = 1 ] || check_device
if [ $KEEP = 1 ]; then
    say "3/3 userdata bleibt erhalten (-k)"
else
    say "3/3 userdata und metadata löschen (Bootloader)"
    run erase userdata
    run erase metadata
fi

say "Fertig. Neustart."
run reboot
cat <<'EOF'

Beim ersten Start formatiert das initrd userdata. Erwartet wird zunächst ein
USB-Netzwerkgerät (RNDIS); dann:   ssh phablet@10.15.19.82
Hängt der Bildschirm im Ladebildschirm: Power ~10 s halten, normal starten.
Zurück zu Android: Fastboot-Modus -> flash.android.com.
EOF
