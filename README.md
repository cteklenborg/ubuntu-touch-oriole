# Ubuntu Touch for the Google Pixel 6 (oriole)

Community port of Ubuntu Touch 24.04 (Halium 16) to the Google Pixel 6
(codename `oriole`, SoC Google Tensor GS101).

**Want to install it?** See [google-oriole/INSTALL.md](google-oriole/INSTALL.md).

The template is the Pixel Fold port (felix, GS201) by sandrrei:
<https://github.com/sandrrei/google-felix>. The kernel base is UBports' gs-6.1 repos,
which already contain `google/gs101` and `google/raviole`.

> ⚠️ **Anti-rollback:** Never flash older `bootloader` or `radio` images and never
> run a factory `flash-all.sh` that contains them. That can brick the device
> permanently.

## Layout

| Path         | Contents                                                      |
|--------------|---------------------------------------------------------------|
| `reference/` | cloned templates (felix), not versioned                       |
| `google-oriole/` | device repo (deviceinfo, kernel config, overlays) – see its README for the current feature status |
| `sources/`   | kernel sources and build tools, not versioned (`sources/fetch.sh`) |
| `tools/wsl-rndis/` | only for developing under Windows/WSL2: builds and installs the RNDIS driver WSL2 lacks, so the phone's USB network (SSH) works (`./build.sh`, then `sudo ./install.sh`) |

## Progress

- [x] Repo created, templates cloned
- [x] Kernel sources downloaded (`sources/fetch.sh`)
- [x] Device data read from the Pixel 6 (firmware version, kernel modules, cmdline, DTBs)
- [x] Device repo `google-oriole` (deviceinfo, kernel config, module list)
- [x] Kernel builds (6.1.145, 320 modules, boot/vendor_boot/dtbo images)
- [x] System image built (rootfs 24.04-2.x + Halium 16 + device_oriole)
- [x] First boot, SSH over USB
- [x] Lomiri UI
- [x] Touch, WLAN, audio, battery, Bluetooth, fingerprint
- [ ] Cellular (calls, SMS, data) – not tested with a SIM yet
- [ ] Cameras, GPS, sensors
- [ ] CI builds, installer support, devices.ubuntu-touch.io

## Reference device

As of 2026-12-08, via `fastboot getvar`:

| Value | |
|---|---|
| Firmware | Android 16, `CP1A.260405.005` |
| Bootloader | `slider-16.4-14548185` |
| Baseband | `g5123b-145971-260109-B-14688209` |
| `boot` / `vendor_boot` / `dtbo` | 64 MiB / 64 MiB / 16 MiB |
| `init_boot`, `vendor_kernel_boot` | not present |
| `super` | 0x1fc800000 (≈ 7.9 GiB) |

> ⚠️ Do not flash bootloader/radio images older than the versions above.
