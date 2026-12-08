# Ubuntu Touch für Google Pixel 6 (oriole)

Community-Port von Ubuntu Touch 24.04 (Halium 16) auf das Google Pixel 6
(Codename `oriole`, SoC Google Tensor GS101).

Vorlage ist der Pixel-Fold-Port (felix, GS201) von sandrrei:
<https://github.com/sandrrei/google-felix>. Kernelbasis sind UBports' gs-6.1-Repos,
die `google/gs101` und `google/raviole` bereits enthalten.

> ⚠️ **Anti-Rollback:** Niemals ältere `bootloader`- oder `radio`-Images flashen und
> kein Factory-`flash-all.sh` ausführen, das sie enthält. Das kann das Gerät
> dauerhaft unbrauchbar machen.

## Struktur

| Pfad         | Inhalt                                                        |
|--------------|---------------------------------------------------------------|
| `reference/` | geklonte Vorlagen (felix), nicht versioniert                  |
| `google-oriole/` | Geräte-Repo (deviceinfo, Kernel-Config, Overlays) |
| `sources/`   | Kernel-Quellen und Build-Tools, nicht versioniert (`sources/fetch.sh`) |

## Fortschritt

- [x] Repo angelegt, Vorlagen geklont
- [x] Kernel-Quellen heruntergeladen (`sources/fetch.sh`)
- [ ] Gerätedaten vom Pixel 6 auslesen (Firmware-Version, Kernel-Module, cmdline, DTBs)
- [~] Geräte-Repo `google-oriole` (deviceinfo, Kernel-Config, Modulliste) – Entwurf steht, `TODO(gerät)`-Werte offen
- [x] Kernel baut (6.1.145, 320 Module, boot/vendor_boot/dtbo-Images)
- [x] System-Image gebaut (rootfs 24.04-2.x + Halium 16 + device_oriole)
- [ ] Erster Boot, SSH über USB
- [ ] Lomiri-Oberfläche
- [ ] Touch, WLAN, Audio, Akku
- [ ] Mobilfunk (Anrufe, SMS, Daten)
- [ ] Kameras, GPS, Sensoren
- [ ] CI-Builds, Installer-Unterstützung, devices.ubuntu-touch.io

## Referenzgerät

Stand 2026-12-08, per `fastboot getvar`:

| Wert | |
|---|---|
| Firmware | Android 16, `CP1A.260405.005` |
| Bootloader | `slider-16.4-14548185` |
| Baseband | `g5123b-145971-260109-B-14688209` |
| `boot` / `vendor_boot` / `dtbo` | 64 MiB / 64 MiB / 16 MiB |
| `init_boot`, `vendor_kernel_boot` | nicht vorhanden |
| `super` | 0x1fc800000 (≈ 7,9 GiB) |

> ⚠️ Keine Bootloader-/Radio-Images flashen, die älter als die obigen Versionen sind.
