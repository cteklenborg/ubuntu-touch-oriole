#!/usr/bin/python3
# SPDX-License-Identifier: Apache-2.0
"""Keep Bluetooth headsets on A2DP after they connect on their own.

Some headsets (seen with Pixel Buds Pro 2) set up A2DP themselves when they
reconnect, while BlueZ starts its own A2DP setup in parallel. The stream BlueZ
configures plays for a few seconds, then the headset closes the A2DP channels
and keeps only HFP. PulseAudio then sets the card to "off" and audio falls back
to the phone speaker. Connecting A2DP again from the phone side is stable.

This user service watches BlueZ and PulseAudio:
  * the headset is still connected but its A2DP sink went away
    -> Device1.ConnectProfile(A2DP sink), a few times at most per connection
  * a Bluetooth card offers a2dp_sink but sits on "off"
    -> pactl set-card-profile <card> a2dp_sink
A call in progress keeps its HFP profile: cards on a headset profile are left
alone.
"""

import os
import subprocess

import dbus
import dbus.mainloop.glib
from gi.repository import GLib

A2DP_SINK_UUID = "0000110b-0000-1000-8000-00805f9b34fb"
MAX_RETRIES = 3
SETTLE_MS = 500


def log(msg):
    print(msg, flush=True)


def pactl(*args):
    env = dict(os.environ, LC_ALL="C")  # parse English output
    return subprocess.run(["pactl", *args], capture_output=True, text=True,
                          timeout=10, env=env).stdout


def card_states():
    """{card name: (active profile, a2dp_sink available)} for bluez cards."""
    cards = {}
    name = None
    for line in pactl("list", "cards").splitlines():
        s = line.strip()
        if s.startswith("Name: "):
            name = s[6:] if s[6:].startswith("bluez_card.") else None
            if name:
                cards[name] = [None, False]
        elif name and s.startswith("a2dp_sink:"):
            cards[name][1] = not s.endswith("available: no)")
        elif name and s.startswith("Active Profile:"):
            cards[name][0] = s.partition(":")[2].strip()
    return {k: tuple(v) for k, v in cards.items()}


class Keeper:
    def __init__(self):
        self.bus = dbus.SystemBus()
        self.retries = {}   # device path -> attempts this connection
        self.pending = set()

    def props(self, path):
        obj = self.bus.get_object("org.bluez", path)
        return dbus.Interface(obj, "org.freedesktop.DBus.Properties")

    def device_connected(self, path):
        try:
            return bool(self.props(path).Get("org.bluez.Device1", "Connected"))
        except dbus.exceptions.DBusException:
            return False

    def has_a2dp_sink(self, path):
        try:
            uuids = self.props(path).Get("org.bluez.Device1", "UUIDs")
        except dbus.exceptions.DBusException:
            return False
        return A2DP_SINK_UUID in [str(u) for u in uuids]

    def card_of(self, path):
        return "bluez_card." + path.rsplit("dev_", 1)[-1]

    def check(self, path):
        """Called a moment after A2DP changed for the device at @path."""
        self.pending.discard(path)
        if not self.device_connected(path) or not self.has_a2dp_sink(path):
            return False
        card = self.card_of(path)
        profile, a2dp_available = card_states().get(card, (None, False))
        if profile and profile not in ("off", "a2dp_sink"):
            return False  # headset profile, e.g. during a call
        if not a2dp_available:
            n = self.retries.get(path, 0)
            if n >= MAX_RETRIES:
                return False
            self.retries[path] = n + 1
            log(f"{path}: A2DP gone while connected, reconnecting ({n + 1}/{MAX_RETRIES})")
            dev = dbus.Interface(self.bus.get_object("org.bluez", path), "org.bluez.Device1")
            dev.ConnectProfile(A2DP_SINK_UUID, reply_handler=lambda: self.later(path),
                               error_handler=lambda e: log(f"{path}: {e}"), timeout=30)
        elif profile == "off":
            log(f"{card}: a2dp_sink available but card off, switching")
            pactl("set-card-profile", card, "a2dp_sink")
        return False

    def later(self, path):
        if path not in self.pending:
            self.pending.add(path)
            GLib.timeout_add(SETTLE_MS, self.check, path)

    def on_removed(self, path, interfaces):
        if "org.bluez.MediaTransport1" in interfaces:
            self.later(str(path).rsplit("/sep", 1)[0])

    def on_added(self, path, interfaces):
        if "org.bluez.MediaTransport1" in interfaces:
            self.later(str(path).rsplit("/sep", 1)[0])

    def on_changed(self, interface, changed, invalidated, path=None):
        if interface != "org.bluez.Device1" or "Connected" not in changed:
            return
        self.retries.pop(str(path), None)
        if changed["Connected"]:
            self.later(str(path))

    def run(self):
        self.bus.add_signal_receiver(self.on_added, "InterfacesAdded",
                                     "org.freedesktop.DBus.ObjectManager", "org.bluez")
        self.bus.add_signal_receiver(self.on_removed, "InterfacesRemoved",
                                     "org.freedesktop.DBus.ObjectManager", "org.bluez")
        self.bus.add_signal_receiver(self.on_changed, "PropertiesChanged",
                                     "org.freedesktop.DBus.Properties", "org.bluez",
                                     path_keyword="path")
        om = dbus.Interface(self.bus.get_object("org.bluez", "/"),
                            "org.freedesktop.DBus.ObjectManager")
        for path, ifaces in om.GetManagedObjects().items():
            if ifaces.get("org.bluez.Device1", {}).get("Connected"):
                self.later(str(path))
        GLib.MainLoop().run()


if __name__ == "__main__":
    dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)
    Keeper().run()
