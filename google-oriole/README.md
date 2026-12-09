# Ubuntu Touch für Google Pixel 6 (oriole)

Geräteanpassung (Halium 16, Ubuntu Touch 24.04-2.x) für das Google Pixel 6
(`oriole`, Google Tensor GS101). Abgeleitet vom Pixel-Fold-Port
[google-felix](https://github.com/sandrrei/google-felix) (Apache-2.0, siehe `NOTICE`).

> ⚠️ **Experimentell.** Installation löscht alle Daten. Bootloader und Modem-Firmware
> werden **nie** angefasst; das Gerät lässt sich jederzeit über den Fastboot-Modus und
> <https://flash.android.com> auf Android zurücksetzen.
>
> ⚠️ **Anti-Rollback:** Niemals ältere `bootloader`/`radio`-Images flashen und kein
> Factory-`flash-all` mit älterer Firmware ausführen.

## Stand

| Funktion | Status |
|---|---|
| Boot, Display (1080×2400), Touch, Lomiri | ✅ |
| WLAN | ✅ (nur `wlan0`; Hotspot noch nicht) |
| Bluetooth | ✅ Scan, Koppeln, Kopfhörer (A2DP ohne Aussetzer neben WLAN, HFP auch ohne SIM) |
| Lautsprecher, Mikrofon | ✅ / erkannt |
| Haupt- und Frontkamera, Fotos | ✅ |
| Akku-Anzeige | ✅ |
| GPS | 🟡 Satelliten werden empfangen, Ortung nicht bestätigt (kein A-GPS) |
| Mobilfunk (Anrufe, SMS, Daten) | 🟡 oFono erkennt beide Modems (HIDL radio@1.x), ohne SIM nicht getestet |
| Fingerabdruck (unter dem Display) | ✅ Anlernen und Entsperren (Hintergrund und Werkzeuge: `../../ubuntu-touch-fingerprint`) |
| Hotspot, NFC, UWB | ❌ / offen |

## Voraussetzungen

- Pixel 6 mit **Android 16** (getestet: `CP1A.260405.005`, Bootloader `slider-16.4-14548185`)
- Bootloader entsperrt (*Entwickleroptionen → OEM-Entsperrung*, dann `fastboot flashing unlock`)
- `fastboot` (Android platform-tools)

## Bauen

```sh
./build.sh -b workdir                                     # Kernel, Boot-Images, device_oriole.tar.xz
./build/prepare-fake-ota.sh out/device_oriole.tar.xz ota  # lädt rootfs + Halium
./build/system-image-from-ota.sh ota/ubuntu_command out   # braucht sudo
```

Ergebnis in `out/`: `boot.img`, `vendor_boot.img`, `dtbo.img`, `rootfs.img`.

## Installieren

Telefon im Bootloader (aus, dann **Power + Leiser**):

```sh
./flash.sh -n    # Probelauf, schreibt nichts
./flash.sh       # Neuinstallation: löscht userdata
./flash.sh -k    # Update eines laufenden Systems, Daten bleiben
```

Ablauf: Bootloader → `boot`, `vendor_boot`, `dtbo`; fastbootd → `product`/`system_ext`
löschen, `system` auf 4,5 GB vergrößern und `rootfs.img` flashen; Bootloader →
`userdata`/`metadata` löschen (außer bei `-k`).

Beim ersten Start formatiert das initrd `userdata`, danach startet der
Einrichtungsassistent.

## Fingerabdruck – wie es funktioniert

Der Goodix-UDFPS-Sensor braucht unter Halium vier Ergänzungen:

| Teil | Datei | Grund |
|---|---|---|
| biometryd MR 54 + Lomiri/Settings-UDFPS-MRs | `usr/lib/local-patches/` | AIDL-Fingerprint-HAL, Sensor-Markierung und Fortschrittsanzeige |
| Shared-Secret-Aushandlung | `oriole-sharedsecret.service` | ersetzt keystore2; sonst HMAC-Fehler beim Anlernen |
| `libudfps-uiready.so` (LD_PRELOAD in biometryd) | `biometryd.service.d/oriole-udfps.conf` | schaltet lokales HBM und sendet `onUiReady` wie SystemUI; schickt Finger auf/ab als `onPointer…WithContext` (sonst bricht der HAL still mit „Finger is already lifted“ ab) und meldet den Finger nach einem Neustart der Erkennung erneut |
| 90 Hz + storageproxyd erst bei post-fs-data | `halium-overlay/vendor/etc/init/…gadget-service.rc` | LHBM nur bei 90 Hz; früher Start von storageproxyd führt zu Trusty-Panic beim Speichern |

Quellen der beiden Hilfsprogramme: Projekt `ubuntu-touch-fingerprint`.

## Bluetooth-Kopfhörer – was angepasst ist

Getestet mit Pixel Buds Pro 2.

| Problem | Ursache | Lösung |
|---|---|---|
| Ton setzt aus, solange WLAN (2,4 GHz) aktiv ist | Android schickt beim A2DP-Start den Broadcom-Befehl `HCI_BRCM_SET_ACL_PRIORITY` (0xFC57), BlueZ nicht; ohne ihn verliert die Audio-Verbindung gegen WLAN | `oriole-brcm-a2dp-priority.service` (`usr/libexec/oriole/brcm-a2dp-priority.py`): sendet den Befehl genau einmal je Verbindung, nur bei Broadcom-Controllern |
| Kopfhörer trennen sich ein paar Sekunden nach dem automatischen Verbinden | oFono bietet HFP (Freisprechen) nur bei bereiter SIM an | `patches/ofono/` – HFP AG, sobald ein anrufbares Modem da ist; `tools/ofono-hfp-payload.sh` baut `ofonod`, `local-patches` bindet es nur über die passende Stock-Datei |
| Nach dem automatischen Verbinden läuft der Ton über den Lautsprecher | Kopfhörer und BlueZ richten A2DP gleichzeitig ein; der Kopfhörer schließt A2DP danach wieder, PulseAudio bleibt auf „off“ | Benutzerdienst `oriole-a2dp-keeper.service`: verbindet A2DP vom Telefon aus neu und stellt die Karte auf `a2dp_sink` (höchstens 3 Versuche je Verbindung) |

Offen: Das Bluetooth-Menü oben zeigt verbundene Geräte nicht an – das ist so in `ayatana-indicator-bluetooth` (Telefon-Profil ohne Geräteliste) und betrifft alle UT-Geräte.

## Zugriff per USB

usb-moded stellt RNDIS bereit: Telefon `10.15.19.82`, SSH auf **Port 8022**
(nur mit Schlüssel in `~phablet/.ssh/authorized_keys`).

## Was die Anpassung macht (Überblick)

| Bereich | Wo | Warum |
|---|---|---|
| Kernel | `deviceinfo`, `kernel/` | UBports gs-6.1-Kernel mit `gs101`/`raviole`-Konfiguration |
| Startmodule | `vendor-ramdisk-overlay/lib/modules/modules.load` | Reihenfolge wie Stock-`vendor_boot` (Pixel 6 hat kein `vendor_kernel_boot`) |
| Grafik | `overlay/.../device-hacks`, `lsc-wrapper.d`, `halium-overlay` | Vendor-libc++ für Mali, `vndservicemanager` für Halium, Ersatz für `libExynosHWCService` (`hwcservice-stub/`) |
| Audio | `halium-overlay/.../audio_policy_configuration.xml`, Kopfhörerbuchse | pulseaudio-modules-droid |
| WLAN/BT | `usr/lib/modules-load.d/oriole.conf`, NetworkManager, bluebinder | Modulreihenfolge (Netlink 31), nur `wlan0`, `bcmbtlinux`; Kopfhörer siehe oben |
| Mobilfunk | `etc/ofono/binder.d/oriole.conf`, `oriole.yaml` (`OfonoPlugin: binder`) | HIDL-Radio über `/dev/hwbinder`, Slots `/ril_0`, `/ril_1` |
| Kamera | `device-hacks` | `ro.product.product.*` für JPEG/EXIF der Frontkamera |
| GPS | NetworkManager-Dispatcher | Referenzzeit nach erster Netzverbindung |
| Debug | `ramdisk-overlay/scripts/halium` | Kernel-Log jedes Starts nach `userdata/bootlogs/` (abschalten: `touch /userdata/.no-bootlog`) |

Herkunft der ersetzten Android-Dateien: `overlay/system/usr/share/halium-overlay/README.md`.
