# Installing Ubuntu Touch on the Google Pixel 6 (oriole)

> ⚠️ **Experimental community port.** Installing erases **all data** on the phone.
> You can always go back to Android (see the end of this guide).
>
> ⚠️ **Anti-rollback:** never flash older Android `bootloader` or `radio` images,
> and never run a factory `flash-all` with an older Android version. This can
> brick the phone permanently. This installer never touches them.

## What works

| | |
|---|---|
| ✅ | Display (90 Hz), touch, Lomiri |
| ✅ | WLAN, Bluetooth (including headphones with A2DP and hands-free) |
| ✅ | Speaker, microphone |
| ✅ | Rear and front camera |
| ✅ | Fingerprint under the display (enrollment and unlock) |
| ✅ | Battery and charging |
| 🟡 | Calls, SMS, mobile data: the modem is detected, not yet tested with a SIM |
| 🟡 | GPS: satellites are received, a position fix is not confirmed |
| ❌ | WLAN hotspot, NFC, UWB |

Known limitations:

- **No automatic updates.** Updates are installed by flashing a new release with
  data kept (see "Updating").
- **USB is always in developer mode.** When the phone is connected to a computer,
  it is reachable over the USB network (`10.15.19.82`, SSH on port 8022) with the
  user `phablet` and your lock screen PIN or password. Only connect it to
  computers you trust. File transfer over MTP is not available yet.
- The Bluetooth menu at the top does not list connected devices (same on all
  Ubuntu Touch devices with this indicator).

## What you need

- A **Google Pixel 6** (`oriole`). Not the 6 Pro (`raven`) or 6a (`bluejay`).
- **Android 16** on the phone. Tested with `CP1A.260405.005`. If your phone runs
  an older Android, first update it to the latest Android 16 via the Android
  settings or <https://flash.android.com>. The port reuses the Android vendor
  firmware on the phone, so the Android version matters.
- An **unlockable bootloader**. Phones from some carriers cannot be unlocked.
- A computer with **Linux** and the Android platform tools (`fastboot`), e.g.
  `sudo apt install fastboot` or the platform tools from Google.
  Windows works through WSL2 with [usbipd-win](https://github.com/dorssel/usbipd-win)
  (the phone has to be attached again after every reboot into another mode).
- About **6 GB** free disk space and a USB-C cable.

## 1. Unlock the bootloader

Skip this if it is already unlocked. **This erases the phone.**

1. Android: *Settings → About phone*, tap *Build number* seven times.
2. *Settings → System → Developer options*: enable **OEM unlocking**.
3. Turn the phone off, then hold **Power + Volume down** until the bootloader
   (fastboot mode) appears. Connect it to the computer.
4. Run `fastboot flashing unlock` and confirm on the phone with the volume keys
   and the power button.

## 2. Download and check the files

From the [latest release](https://github.com/cteklenborg/ubuntu-touch-oriole/releases),
download all files into an empty folder:

`boot.img`, `vendor_boot.img`, `dtbo.img`, `rootfs.img.xz`, `flash.sh`, `SHA256SUMS`

```sh
sha256sum -c SHA256SUMS      # every line must end with "OK"
unxz rootfs.img.xz           # gives rootfs.img (4.5 GB)
chmod +x flash.sh
```

## 3. Install

Put the phone into the bootloader (off, then **Power + Volume down**) and connect it.

```sh
./flash.sh -n .   # dry run: checks the phone and shows the steps, writes nothing
./flash.sh .      # install; asks for confirmation, then erases the phone
```

The script only accepts a Pixel 6 with an unlocked bootloader. It writes
`boot`, `vendor_boot` and `dtbo`, then switches to fastbootd, deletes the Android
`product` and `system_ext` partitions to make room, writes the system, and
finally erases the user data. It never touches `bootloader`, `radio` or `vbmeta`.

The first boot takes a little longer, because the data partition is formatted.
Then the setup wizard starts.

## Updating

Download the files of the new release as in step 2, put the phone into the
bootloader and run:

```sh
./flash.sh -k .   # keeps your data
```

## Back to Android

Open <https://flash.android.com> in Chrome or Edge, connect the phone in the
bootloader, and flash the latest **Android 16** factory image (with "Wipe" and
"Force flash all partitions" enabled). This restores all partitions. Lock the
bootloader again only after Android has booted.

## Problems

- **The phone is not found** (`flash.sh` waits): use another cable or USB port;
  under WSL2, run `usbipd attach --wsl --busid <ID>` again. The phone changes its
  USB ID between bootloader and fastbootd.
- **It hangs on the boot logo**: hold **Power** for about 10 seconds, then let it
  boot normally once more.
- **Reporting bugs:** please open an issue at
  <https://github.com/cteklenborg/ubuntu-touch-oriole/issues> with the release
  version and what you did.
