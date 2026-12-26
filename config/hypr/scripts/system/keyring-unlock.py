#!/usr/bin/env python3
"""Lock screen's "Unlock the keyring too" (Settings → Display → Lock screen,
Prefs.lockKeyring; after end-4's). lock/LockContext.qml runs this after unlock
and writes the password on stdin (never the command line). Every locked
gnome-keyring keyring with that password is unlocked.

A keyring with its own password stays locked; one notification per login says so.

  exit 0  nothing left locked (or nothing was)
       1  no gnome-keyring running, or no password given
       2  a keyring kept a different password and stays locked
"""
import os
import subprocess
import sys

from gi.repository import Gio, GLib

BUS = "org.freedesktop.secrets"
ROOT = "/org/freedesktop/secrets"
SERVICE = "org.freedesktop.Secret.Service"
COLLECTION = "org.freedesktop.Secret.Collection"
# gnome-keyring's password unlock with no prompt (Seahorse uses it); standard Unlock() opens a window
GNOME = "org.gnome.keyring.InternalUnsupportedGuiltRiddenInterface"
TOLD = os.path.join(os.environ.get("XDG_RUNTIME_DIR") or "/tmp", "auch-keyring-told")


def call(bus, path, iface, method, args, reply):
    # NO_AUTO_START: never start a keyring or other secret service from here
    return bus.call_sync(BUS, path, iface, method, args, GLib.VariantType(reply),
                         Gio.DBusCallFlags.NO_AUTO_START, 5000, None).unpack()


def prop(bus, path, iface, name):
    return call(bus, path, "org.freedesktop.DBus.Properties", "Get",
                GLib.Variant("(ss)", (iface, name)), "(v)")[0]


def is_gnome_keyring(bus):
    # other secret services (KeePassXC) have no password unlock: leave them alone
    try:
        pid = bus.call_sync("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus",
                            "GetConnectionUnixProcessID", GLib.Variant("(s)", (BUS,)),
                            GLib.VariantType("(u)"), Gio.DBusCallFlags.NONE, 2000, None).unpack()[0]
        with open(f"/proc/{pid}/comm") as f:
            return f.read().startswith("gnome-keyring")
    except (GLib.Error, OSError):
        return False


def main():
    password = sys.stdin.buffer.read()
    if not password:
        return 1
    try:
        bus = Gio.bus_get_sync(Gio.BusType.SESSION, None)
        if not is_gnome_keyring(bus):
            return 1
        locked = [c for c in prop(bus, ROOT, SERVICE, "Collections")
                  if prop(bus, c, COLLECTION, "Locked")]
    except GLib.Error:
        return 1
    if not locked:
        return 0

    try:
        session = call(bus, ROOT, SERVICE, "OpenSession",
                       GLib.Variant("(sv)", ("plain", GLib.Variant("s", ""))), "(vo)")[1]
    except GLib.Error:
        return 1
    kept = []
    for c in locked:
        try:
            call(bus, ROOT, GNOME, "UnlockWithMasterPassword",
                 GLib.Variant("(o(oayays))", (c, (session, b"", password, "text/plain"))), "()")
        except GLib.Error:
            kept.append(c)
    del password
    try:
        call(bus, session, "org.freedesktop.Secret.Session", "Close", None, "()")
    except GLib.Error:
        pass
    if not kept:
        return 0

    if not os.path.exists(TOLD):
        names = []
        for c in kept:
            try:
                names.append(prop(bus, c, COLLECTION, "Label") or c.rsplit("/", 1)[-1])
            except GLib.Error:
                names.append(c.rsplit("/", 1)[-1])
        subprocess.run(["notify-send", "-a", "Lock screen", "-i", "dialog-password",
                        "Keyring still locked",
                        f"“{'”, “'.join(names)}” has a password other than your login one, so "
                        "unlocking the screen can't open it. Settings → Display → Lock screen "
                        "says how to fix it, or turn this off there."],
                       check=False)
        try:
            open(TOLD, "w").close()
        except OSError:
            pass
    return 2


if __name__ == "__main__":
    sys.exit(main())
