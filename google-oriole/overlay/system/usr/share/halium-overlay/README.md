# Halium-Overlay für das Pixel 6 (oriole)

Dateien hier werden beim Start von `mount-halium-overlay` per Bind-Mount über die
gleichnamigen Dateien unter `/android/` gelegt (nur Ersetzen, kein Hinzufügen).
Rechte: `.rc`-Dateien dürfen nicht gruppen-/weltbeschreibbar sein, sonst ignoriert
Android-init sie ("Skipping insecure file").

| Datei | Herkunft | Zweck |
|---|---|---|
| `vendor/bin/vndservicemanager` | UBports Pixel-9-Port (google-zumapro), über google-felix; AOSP servicemanager, Apache-2.0 | Halium-taugliche Variante: kein Abbruch, wenn Binder keinen SELinux-Kontext des Aufrufers liefert (`Did not get context from PID …`) |
| `vendor/etc/init/vndservicemanager.rc` | Stock-rc + `LD_PRELOAD libselinux_stubs.so` | ohne die Stubs Abbruch bei `selinux_status_open()` |
| `vendor/etc/init/android.hardware.usb.gadget-service.rc` | Stock-rc, Dienst deaktiviert | USB-Gadget gehört usb-moded |
| `vendor/lib64/libExynosHWCService.so` | eigener Code, `hwcservice-stub/` | hwcomposer stürzt sonst in `exynos_open()` über einen kaputten Singleton-Zeiger ab |
| `vendor/etc/audio_policy_configuration.xml` | Stock + Anpassungen wie im Pixel-Fold-Port | PCM_16_BIT-Profil für primary output/deep buffer, SPATIALIZER→DIRECT, BLE-Ports/Routen entfernt, Bluetooth-Audio-Include aus (pulseaudio-modules-droid API 30) |
