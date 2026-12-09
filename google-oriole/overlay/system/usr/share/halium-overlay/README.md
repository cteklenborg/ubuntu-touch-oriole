# Halium overlay for the Pixel 6 (oriole)

At boot, `mount-halium-overlay` bind-mounts the files here over the files of the
same name under `/android/` (replace only, nothing can be added).
Permissions: `.rc` files must not be group/world writable, otherwise Android
init ignores them ("Skipping insecure file").

| File | Origin | Purpose |
|---|---|---|
| `vendor/bin/vndservicemanager` | UBports Pixel 9 port (google-zumapro), via google-felix; AOSP servicemanager, Apache-2.0 | Halium-capable variant: does not abort when binder delivers no SELinux context of the caller (`Did not get context from PID …`) |
| `vendor/etc/init/vndservicemanager.rc` | stock rc + `LD_PRELOAD libselinux_stubs.so` | without the stubs it aborts in `selinux_status_open()` |
| `vendor/etc/init/android.hardware.usb.gadget-service.rc` | stock rc with the service disabled; additionally `on init` → `vendor.display.preferred_mode=1080x2400@90`, `on early-boot` → `persist.vendor.udfps.lhbm_controlled_in_hal_supported=false`, and an `override` for `storageproxyd` (`disabled`), `on post-fs-data` → `vdc checkpoint needsCheckpoint` + `commitChanges` | the USB gadget belongs to usb-moded; 90 Hz is needed for local HBM (fingerprint); LHBM is switched by `libudfps-uiready.so`, not the HAL; start storageproxyd only once at post-fs-data, otherwise Trusty panics when the fingerprint template is saved; without commitChanges (normally sent by system_server) storageproxyd drops all secure-storage writes after a fresh flash |
| `vendor/lib64/libExynosHWCService.so` | own code, `hwcservice-stub/` | otherwise hwcomposer crashes in `exynos_open()` through a broken singleton pointer |
| `vendor/etc/audio_policy_configuration.xml` | stock + changes as in the Pixel Fold port | PCM_16_BIT profile for primary output/deep buffer, SPATIALIZER→DIRECT, BLE ports/routes removed, Bluetooth audio include off (pulseaudio-modules-droid API 30) |
