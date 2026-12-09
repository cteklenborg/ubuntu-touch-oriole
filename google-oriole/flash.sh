#!/bin/bash
# Flash Ubuntu Touch onto a Google Pixel 6 (oriole).
#
# Follows the proven Pixel Fold procedure (sandrrei/ubuntu-touch-pixel-fold,
# docs/13-flash-and-ssh.md):
#   1. bootloader: boot, vendor_boot, dtbo          (physical partitions)
#   2. fastbootd:  delete product/system_ext, grow system and flash it
#   3. bootloader: erase userdata + metadata        (works ONLY in the bootloader)
#
# Never touched: bootloader, radio, vbmeta*. So the device can always be rescued
# via fastboot mode (Power + Volume down) and flash.android.com.
#
# Usage:  ./flash.sh [-n] [-y] [-k] [image-dir]
#   -n   dry run: only check and show, write nothing
#   -y   no confirmation prompt (only if you know what you are doing)
#   -k   keep data: do NOT erase userdata/metadata (update a running system)
#   image-dir: default "out" (boot.img, vendor_boot.img, dtbo.img, rootfs.img)
set -euo pipefail

DRY=0; YES=0; KEEP=0
while getopts "nyk" o; do case $o in n) DRY=1;; y) YES=1;; k) KEEP=1;; *) exit 2;; esac; done
shift $((OPTIND-1))
IMG="${1:-out}"
EXPECTED_PRODUCT=oriole
SYSTEM_SIZE=4718592000   # = deviceinfo_system_partition_size (4500M)

say()  { printf '\n\033[1;34m==> %s\033[0m\n' "$*"; }
die()  { printf '\n\033[1;31mERROR: %s\033[0m\n' "$*" >&2; exit 1; }
run()  { echo "+ fastboot $*"; [ $DRY = 1 ] || fastboot "$@"; }
var()  { { fastboot getvar "$1" 2>&1 || true; } | sed -n "s/^$1: *//p" | head -1; }

command -v fastboot >/dev/null || die "fastboot not found"

# Wait until the phone shows up in the requested mode (bootloader|fastbootd)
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
    die "Phone not found in mode '$want'. Under WSL: run 'usbipd attach --wsl --busid <ID>' again (or use --auto-attach)."
}

# Before every write step: is this really an unlocked Pixel 6?
check_device() {
    local p u
    p=$(var product); u=$(var unlocked)
    [ "$p" = "$EXPECTED_PRODUCT" ] || die "Connected device is '$p', not '$EXPECTED_PRODUCT'"
    [ "$u" = yes ] || [ "$(var is-userspace)" = yes ] || die "Bootloader is not unlocked"
}

# --- Pre-checks ------------------------------------------------------------
for f in boot.img vendor_boot.img dtbo.img rootfs.img; do
    [ -f "$IMG/$f" ] || die "$IMG/$f is missing (run build.sh, prepare-fake-ota.sh, system-image-from-ota.sh first)"
done
[ "$(stat -c %s "$IMG/rootfs.img")" -le $SYSTEM_SIZE ] || die "rootfs.img is larger than $SYSTEM_SIZE bytes"

say "Waiting for the phone in the bootloader (Power + Volume down)"
wait_mode bootloader
check_device
SLOT=$(var current-slot)
[ "$SLOT" = a ] || [ "$SLOT" = b ] || die "Unknown active slot: '$SLOT'"

cat <<EOF

  Device:      $(var product)  (serial $(fastboot devices | awk 'NR==1{print $1}'))
  Bootloader:  $(var version-bootloader)   – will NOT be changed
  Baseband:    $(var version-baseband)   – will NOT be changed
  Slot:        $SLOT
  Images:      $IMG/
  Mode:        $([ $DRY = 1 ] && echo "DRY RUN – nothing will be written" || echo "REAL")

  Data:        $([ $KEEP = 1 ] && echo "will be KEPT (-k)" || echo "⚠️  will be ERASED")
  Rescue at any time: fastboot mode -> flash.android.com -> flash Android 16.
EOF

if [ $YES = 0 ] && [ $DRY = 0 ]; then
    read -r -p "Type 'yes' to continue: " a
    [ "$a" = yes ] || die "Aborted"
fi

# --- 1. Boot chain in the bootloader ---------------------------------------
say "1/3 Flashing the boot chain (bootloader, slot $SLOT)"
check_device
run flash boot_$SLOT        "$IMG/boot.img"
run flash vendor_boot_$SLOT "$IMG/vendor_boot.img"
run flash dtbo_$SLOT        "$IMG/dtbo.img"

# --- 2. System in fastbootd -----------------------------------------------
say "2/3 Flashing system (fastbootd)"
run reboot fastboot
[ $DRY = 1 ] || wait_mode fastbootd
[ $DRY = 1 ] || check_device
# An unfinished Android OTA (Virtual A/B) blocks changes to super
run snapshot-update cancel || true
# Ubuntu Touch does not need product/system_ext; make room for the 4.5 GB system
run delete-logical-partition product_$SLOT    || true
run delete-logical-partition system_ext_$SLOT || true
run resize-logical-partition system_$SLOT $SYSTEM_SIZE
# "Invalid sparse file format at header magic" is harmless here (fastboot sparses itself)
run flash system_$SLOT "$IMG/rootfs.img"

# --- 3. Erase data in the bootloader --------------------------------------
run reboot bootloader
[ $DRY = 1 ] || wait_mode bootloader
[ $DRY = 1 ] || check_device
if [ $KEEP = 1 ]; then
    say "3/3 Keeping userdata (-k)"
else
    say "3/3 Erasing userdata and metadata (bootloader)"
    run erase userdata
    run erase metadata
fi

say "Done. Rebooting."
run reboot
cat <<'EOF'

On the first boot the initrd formats userdata. First a USB network device
(RNDIS) should appear; then:   ssh phablet@10.15.19.82
If the screen hangs on the splash screen: hold Power ~10 s, boot normally.
Back to Android: fastboot mode -> flash.android.com.
EOF
