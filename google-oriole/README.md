# Ubuntu Touch for the Google Pixel 6 (oriole)

Device adaptation (Halium 16, Ubuntu Touch 24.04-2.x) for the Google Pixel 6
(`oriole`, Google Tensor GS101). Derived from the Pixel Fold port
[google-felix](https://github.com/sandrrei/google-felix) (Apache-2.0, see `NOTICE`).

> ⚠️ **Experimental.** Installing erases all data. The bootloader and modem firmware
> are **never** touched; the device can always be reset to Android via fastboot mode
> and <https://flash.android.com>.
>
> ⚠️ **Anti-rollback:** Never flash older `bootloader`/`radio` images and never run a
> factory `flash-all` with older firmware.

## Status

| Feature | Status |
|---|---|
| Boot, display (1080×2400), touch, Lomiri | ✅ |
| WLAN | ✅ (`wlan0` only; no hotspot yet) |
| Bluetooth | ✅ scan, pairing, headphones (A2DP without dropouts next to WLAN, HFP even without a SIM) |
| Speaker, microphone | ✅ / detected |
| Rear and front camera, photos | ✅ |
| Battery indicator | ✅ |
| GPS | 🟡 satellites are received, a position fix is not confirmed (no A-GPS) |
| Cellular (calls, SMS, data) | 🟡 oFono detects both modems (HIDL radio@1.x), not tested without a SIM |
| Fingerprint (under the display) | ✅ enrollment and unlock, including feedback on a rejected finger (background and tools: [ubuntu-touch-fingerprint](https://github.com/cteklenborg/ubuntu-touch-fingerprint)) |
| Hotspot, NFC, UWB | ❌ / open |

## Requirements

- Pixel 6 with **Android 16** (tested: `CP1A.260405.005`, bootloader `slider-16.4-14548185`)
- Unlocked bootloader (*Developer options → OEM unlocking*, then `fastboot flashing unlock`)
- `fastboot` (Android platform-tools)

## Building

```sh
./build.sh -b workdir                                     # kernel, boot images, device_oriole.tar.xz
./build/prepare-fake-ota.sh out/device_oriole.tar.xz ota  # downloads rootfs + Halium
./build/system-image-from-ota.sh ota/ubuntu_command out   # needs sudo
```

Result in `out/`: `boot.img`, `vendor_boot.img`, `dtbo.img`, `rootfs.img`.
For a release: `tools/make-release.sh <version>` packs them (with `rootfs.img.xz` and `SHA256SUMS`) into `release/<version>/`.

## Installing

**Prebuilt images and a step-by-step guide for users: [INSTALL.md](INSTALL.md).**
The following is for your own builds.

Phone in the bootloader (off, then **Power + Volume down**):

```sh
./flash.sh -n    # dry run, writes nothing
./flash.sh       # fresh install: erases userdata
./flash.sh -k    # update a running system, data is kept
```

Sequence: bootloader → `boot`, `vendor_boot`, `dtbo`; fastbootd → delete
`product`/`system_ext`, grow `system` to 4.5 GB and flash `rootfs.img`; bootloader →
erase `userdata`/`metadata` (except with `-k`).

On the first boot the initrd formats `userdata`, then the setup wizard starts.

## Fingerprint – how it works

Under Halium the Goodix UDFPS sensor needs these additions:

| Part | File | Reason |
|---|---|---|
| biometryd MR 54 + Lomiri/Settings UDFPS MRs | `usr/lib/local-patches/` | AIDL fingerprint HAL, sensor marker and progress display |
| Lomiri fixes on top of MR 338 | `patches/lomiri/` | clean sensor icon (no pixel garbage), "Try again" visible while charging |
| Shared secret negotiation | `oriole-sharedsecret.service` | replaces keystore2; otherwise HMAC errors during enrollment |
| `libudfps-uiready.so` (LD_PRELOAD in biometryd) | `biometryd.service.d/oriole-udfps.conf` | switches local HBM and sends `onUiReady` like SystemUI; sends finger down/up as `onPointer…WithContext` (otherwise the HAL silently aborts with "Finger is already lifted") and reports the finger again when recognition restarts |
| 90 Hz + storageproxyd only at post-fs-data | `halium-overlay/vendor/etc/init/…gadget-service.rc` | LHBM only works at 90 Hz; an early storageproxyd start leads to a Trusty panic when saving |

Sources of the two helper programs: project `ubuntu-touch-fingerprint`.

## Bluetooth headphones – what is adapted

Tested with Pixel Buds Pro 2.

| Problem | Cause | Solution |
|---|---|---|
| Audio drops out while WLAN (2.4 GHz) is active | Android sends the Broadcom command `HCI_BRCM_SET_ACL_PRIORITY` (0xFC57) when A2DP starts, BlueZ does not; without it the audio link loses against WLAN | `oriole-brcm-a2dp-priority.service` (`usr/libexec/oriole/brcm-a2dp-priority.py`): sends the command exactly once per connection, only on Broadcom controllers |
| Headphones disconnect a few seconds after auto-connecting | oFono offers HFP (hands-free) only with a ready SIM | `patches/ofono/` – HFP AG as soon as a voice-capable modem exists; `tools/ofono-hfp-payload.sh` builds `ofonod`, `local-patches` binds it only over the matching stock file |
| After auto-connecting, audio plays through the speaker | Headphones and BlueZ set up A2DP at the same time; the headphones close A2DP again, PulseAudio stays on "off" | User service `oriole-a2dp-keeper.service`: reconnects A2DP from the phone and switches the card to `a2dp_sink` (at most 3 attempts per connection) |

Open: the Bluetooth menu at the top does not list connected devices – that is how `ayatana-indicator-bluetooth` works (phone profile without a device list) and affects all UT devices.

## Access over USB

usb-moded provides RNDIS: phone `10.15.19.82`, SSH on **port 8022**
(key only, in `~phablet/.ssh/authorized_keys`).

## What the adaptation does (overview)

| Area | Where | Why |
|---|---|---|
| Kernel | `deviceinfo`, `kernel/` | UBports gs-6.1 kernel with `gs101`/`raviole` configuration |
| Boot modules | `vendor-ramdisk-overlay/lib/modules/modules.load` | order as in the stock `vendor_boot` (the Pixel 6 has no `vendor_kernel_boot`) |
| Graphics | `overlay/.../device-hacks`, `lsc-wrapper.d`, `halium-overlay` | vendor libc++ for Mali, `vndservicemanager` for Halium, replacement for `libExynosHWCService` (`hwcservice-stub/`) |
| Audio | `halium-overlay/.../audio_policy_configuration.xml`, headset jack | pulseaudio-modules-droid |
| WLAN/BT | `usr/lib/modules-load.d/oriole.conf`, NetworkManager, bluebinder | module order (netlink 31), `wlan0` only, `bcmbtlinux`; headphones see above |
| Cellular | `etc/ofono/binder.d/oriole.conf`, `oriole.yaml` (`OfonoPlugin: binder`) | HIDL radio via `/dev/hwbinder`, slots `/ril_0`, `/ril_1` |
| Camera | `device-hacks` | `ro.product.product.*` for JPEG/EXIF of the front camera |
| GPS | NetworkManager dispatcher | reference time after the first network connection |
| Debug | `ramdisk-overlay/scripts/halium` | optional: kernel log of every boot to `userdata/bootlogs/` (turn on: `sudo touch /userdata/.bootlog`, off by default) |

Origin of the replaced Android files: `overlay/system/usr/share/halium-overlay/README.md`.
