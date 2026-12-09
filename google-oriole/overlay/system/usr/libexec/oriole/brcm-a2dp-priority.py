#!/usr/bin/python3
# SPDX-License-Identifier: Apache-2.0
"""Mark Bluetooth audio links as high priority on Broadcom controllers.

Android's Bluetooth stack sends the Broadcom vendor command
HCI_BRCM_SET_ACL_PRIORITY (0xFC57, "Write High Priority Connection") when an
A2DP stream starts. The controller's BT/WLAN coexistence arbiter then prefers
that ACL link over WLAN on the shared 2.4 GHz radio. BlueZ does not know this
command, so under Ubuntu Touch the audio link competes with WLAN at normal
priority and A2DP drops out whenever WLAN is busy (weak 2.4 GHz signal,
roaming scans).

This daemon watches BlueZ for audio transports (org.bluez.MediaTransport1) and
sends the command for the connection of the device they belong to. It does
nothing on controllers from other manufacturers.
"""

import ctypes
import fcntl
import socket
import struct
import sys

import dbus
import dbus.mainloop.glib
from gi.repository import GLib

BROADCOM = 0x000F
OGF_VENDOR = 0x3F
OCF_BRCM_SET_ACL_PRIORITY = 0x0057
PRIORITY_HIGH = 0xFF

SOL_HCI = 0
HCI_FILTER = 2
HCI_COMMAND_PKT = 0x01
HCI_EVENT_PKT = 0x04
EVT_CMD_COMPLETE = 0x0E
HCIGETCONNLIST = 0x800448D4  # _IOR('H', 212, int)


def log(msg):
    print(msg, flush=True)


def opcode(ogf, ocf):
    return (ogf << 10) | ocf


def hci_socket(dev_id):
    s = socket.socket(socket.AF_BLUETOOTH, socket.SOCK_RAW, socket.BTPROTO_HCI)
    s.bind((dev_id,))
    # Only HCI events, only Command Complete.
    # struct hci_ufilter is 16 bytes including padding; shorter is EINVAL.
    flt = struct.pack("<IIIH2x", 1 << HCI_EVENT_PKT, 1 << EVT_CMD_COMPLETE, 0, 0)
    s.setsockopt(SOL_HCI, HCI_FILTER, flt)
    s.settimeout(2.0)
    return s


def hci_cmd(dev_id, ogf, ocf, params=b""):
    """Send an HCI command, return the Command Complete return parameters."""
    op = opcode(ogf, ocf)
    with hci_socket(dev_id) as s:
        s.send(struct.pack("<BHB", HCI_COMMAND_PKT, op, len(params)) + params)
        while True:
            pkt = s.recv(260)
            # 04 0e plen ncmd opcode(2) return-params...
            if len(pkt) >= 6 and pkt[1] == EVT_CMD_COMPLETE:
                if struct.unpack_from("<H", pkt, 4)[0] == op:
                    return pkt[6:]


def manufacturer(dev_id):
    # HCI_Read_Local_Version_Information: status, hci_ver, hci_rev(2),
    # lmp_ver, manufacturer(2), lmp_subver(2)
    rp = hci_cmd(dev_id, 0x04, 0x0001)
    return struct.unpack_from("<H", rp, 5)[0] if rp and rp[0] == 0 else None


def acl_handle(dev_id, address):
    """Connection handle of the ACL link to @address, or None."""
    n = 16
    req = ctypes.create_string_buffer(4 + n * 16)
    struct.pack_into("<HH", req, 0, dev_id, n)
    with socket.socket(socket.AF_BLUETOOTH, socket.SOCK_RAW, socket.BTPROTO_HCI) as s:
        fcntl.ioctl(s.fileno(), HCIGETCONNLIST, req)
    count = struct.unpack_from("<H", req, 2)[0]
    want = bytes(int(x, 16) for x in reversed(address.split(":")))
    for i in range(count):
        handle, bdaddr, link_type = struct.unpack_from("<H6sB", req, 4 + i * 16)
        if bdaddr == want and link_type == 1:  # ACL
            return handle
    return None


class Prioritizer:
    def __init__(self):
        self.bus = dbus.SystemBus()
        self.done = set()  # (adapter, address, handle)

    def device_of(self, transport_path):
        props = dbus.Interface(self.bus.get_object("org.bluez", transport_path),
                               "org.freedesktop.DBus.Properties")
        dev_path = props.Get("org.bluez.MediaTransport1", "Device")
        dev = dbus.Interface(self.bus.get_object("org.bluez", dev_path),
                             "org.freedesktop.DBus.Properties")
        address = str(dev.Get("org.bluez.Device1", "Address"))
        adapter = str(dev.Get("org.bluez.Device1", "Adapter"))  # /org/bluez/hciN
        return int(adapter.rsplit("hci", 1)[1]), address

    def apply(self, transport_path):
        try:
            dev_id, address = self.device_of(transport_path)
            if manufacturer(dev_id) != BROADCOM:
                return
            handle = acl_handle(dev_id, address)
            if handle is None or (dev_id, address, handle) in self.done:
                return
            # Exactly one attempt per ACL connection, whatever the result:
            # the controller rejects a repeat with 0x0C (Command Disallowed),
            # and on the Pixel 6 repeated vendor commands the Android HAL did
            # not send itself were followed by a HAL crash on disconnect.
            self.done.add((dev_id, address, handle))
            rp = hci_cmd(dev_id, OGF_VENDOR, OCF_BRCM_SET_ACL_PRIORITY,
                         struct.pack("<HB", handle, PRIORITY_HIGH))
            status = rp[0] if rp else None
            log(f"hci{dev_id} {address} handle {handle}: high priority, status {status}")
        except Exception as e:  # keep running, BlueZ objects come and go
            log(f"{transport_path}: {e}")
        return False  # for GLib.timeout_add

    def on_added(self, path, interfaces):
        if "org.bluez.MediaTransport1" in interfaces:
            GLib.timeout_add(500, self.apply, str(path))

    def on_changed(self, interface, changed, invalidated, path=None):
        if interface == "org.bluez.MediaTransport1" and "State" in changed:
            self.apply(str(path))
        # dbus.Boolean is not the bool singleton, so compare by value.
        elif interface == "org.bluez.Device1" and "Connected" in changed \
                and not changed["Connected"]:
            self.done = {d for d in self.done if not str(path).endswith(
                d[1].replace(":", "_"))}

    def run(self):
        om = dbus.Interface(self.bus.get_object("org.bluez", "/"),
                            "org.freedesktop.DBus.ObjectManager")
        self.bus.add_signal_receiver(self.on_added, "InterfacesAdded",
                                     "org.freedesktop.DBus.ObjectManager", "org.bluez")
        self.bus.add_signal_receiver(self.on_changed, "PropertiesChanged",
                                     "org.freedesktop.DBus.Properties", "org.bluez",
                                     path_keyword="path")
        for path, ifaces in om.GetManagedObjects().items():
            self.on_added(path, ifaces)
        GLib.MainLoop().run()


if __name__ == "__main__":
    dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)
    try:
        Prioritizer().run()
    except dbus.exceptions.DBusException as e:
        log(f"BlueZ not available: {e}")
        sys.exit(1)
