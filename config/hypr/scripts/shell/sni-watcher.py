#!/usr/bin/env python3
"""sni-watcher.py: the tray's register (org.kde.StatusNotifierWatcher), kept
outside the shell so a shell restart doesn't lose tray icons (Electron apps
register only once). The shell then only hosts and reads the icons back from
here; if this stops, the shell's own watcher takes over.

Started by auch-sni-watcher.service (quickshell.service wants it); session bus only.
Follows freedesktop's StatusNotifierItem spec, as KDE and Quickshell do.
"""

import os
import socket
import sys

import gi

gi.require_version("Gio", "2.0")
from gi.repository import Gio, GLib  # noqa: E402

NAME = "org.kde.StatusNotifierWatcher"
PATH = "/StatusNotifierWatcher"
XML = """
<node>
  <interface name="org.kde.StatusNotifierWatcher">
    <method name="RegisterStatusNotifierItem"><arg name="service" type="s" direction="in"/></method>
    <method name="RegisterStatusNotifierHost"><arg name="service" type="s" direction="in"/></method>
    <property name="RegisteredStatusNotifierItems" type="as" access="read"/>
    <property name="IsStatusNotifierHostRegistered" type="b" access="read"/>
    <property name="ProtocolVersion" type="i" access="read"/>
    <signal name="StatusNotifierItemRegistered"><arg type="s"/></signal>
    <signal name="StatusNotifierItemUnregistered"><arg type="s"/></signal>
    <signal name="StatusNotifierHostRegistered"/>
    <signal name="StatusNotifierHostUnregistered"/>
  </interface>
</node>
"""

items = []    # "service" or "service/object/path", in order of arrival
hosts = []    # the hosts (the shell): (the name it gave, its own bus name)
bus = None
ready_sent = False


def notify_ready():
    """tell systemd (Type=notify) we're up, once"""
    global ready_sent
    if ready_sent:
        return
    ready_sent = True
    addr = os.environ.get("NOTIFY_SOCKET")
    if not addr:
        return
    if addr.startswith("@"):
        addr = "\0" + addr[1:]
    with socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM) as s:
        try:
            s.connect(addr)
            s.sendall(b"READY=1")
        except OSError:
            pass


def log(text):
    """one line to the journal (journalctl --user -u auch-sni-watcher): items and hosts
    coming and going, and who asked about a host, to trace missing icons"""
    print("sni-watcher: " + text, file=sys.stderr, flush=True)


def who(sender):
    """the bus name and its program, as "1.80 (Discord)" """
    try:
        pid = bus.call_sync("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus",
                            "GetConnectionUnixProcessID", GLib.Variant("(s)", (sender,)),
                            GLib.VariantType("(u)"), Gio.DBusCallFlags.NONE, 500, None).unpack()[0]
        with open(f"/proc/{pid}/comm") as f:
            return f"{sender} ({f.read().strip()})"
    except Exception:
        return sender


def emit(signal, args=None):
    bus.emit_signal(None, PATH, NAME, signal, args)


def changed(props):
    bus.emit_signal(None, PATH, "org.freedesktop.DBus.Properties", "PropertiesChanged",
                    GLib.Variant("(sa{sv}as)", (NAME, props, [])))


def owner_of(entry):
    return entry.split("/", 1)[0]


def on_call(conn, sender, path, iface, method, params, invocation):
    arg = params.unpack()[0] if params.n_children() else ""
    if method == "RegisterStatusNotifierItem":
        # Ayatana apps pass an object path: the item is theirs, at that path
        entry = sender + arg if arg.startswith("/") else arg
        log(f"item {entry} from {who(sender)}" + (" (already listed)" if entry in items else ""))
        if entry and entry not in items:
            items.append(entry)
            emit("StatusNotifierItemRegistered", GLib.Variant("(s)", (entry,)))
            changed({"RegisteredStatusNotifierItems": GLib.Variant("as", items)})
        invocation.return_value(None)
    elif method == "RegisterStatusNotifierHost":
        host = (arg if arg and not arg.startswith("/") else sender, sender)
        log(f"host {host[0]} from {who(sender)}")
        if host not in hosts:
            hosts.append(host)
            emit("StatusNotifierHostRegistered")
            changed({"IsStatusNotifierHostRegistered": GLib.Variant("b", True)})
        invocation.return_value(None)
    else:
        invocation.return_dbus_error("org.freedesktop.DBus.Error.UnknownMethod", method)


def on_get(conn, sender, path, iface, prop):
    if prop == "RegisteredStatusNotifierItems":
        return GLib.Variant("as", items)
    if prop == "IsStatusNotifierHostRegistered":
        log(f"asked whether a host is there by {who(sender)}: yes ({len(hosts)} registered)")
        # Always yes: apps starting before the shell (Discord at login) ask once, and
        # Electron/Chromium told no give up on the tray for good. Their icon waits here.
        return GLib.Variant("b", True)
    if prop == "ProtocolVersion":
        return GLib.Variant("i", 0)
    return None


def on_owner_changed(conn, sender, path, iface, signal, params):
    name, old, new = params.unpack()
    if new:
        return
    # a name gone: its items and its host with it
    gone = [e for e in items if owner_of(e) == name]
    if gone:
        log(f"{name} left: dropping {', '.join(gone)}")
    for e in gone:
        items.remove(e)
        emit("StatusNotifierItemUnregistered", GLib.Variant("(s)", (e,)))
    if gone:
        changed({"RegisteredStatusNotifierItems": GLib.Variant("as", items)})
    # a host goes with its name or with the connection that registered it
    left = [h for h in hosts if name in h]
    for h in left:
        hosts.remove(h)
        emit("StatusNotifierHostUnregistered")
    # (IsStatusNotifierHostRegistered stays true: see on_get)


def main():
    global bus
    bus = Gio.bus_get_sync(Gio.BusType.SESSION, None)
    info = Gio.DBusNodeInfo.new_for_xml(XML).interfaces[0]
    bus.register_object(PATH, info, on_call, on_get, None)
    bus.signal_subscribe("org.freedesktop.DBus", "org.freedesktop.DBus", "NameOwnerChanged",
                         "/org/freedesktop/DBus", None, Gio.DBusSignalFlags.NONE, on_owner_changed)
    loop = GLib.MainLoop()

    def acquired(*_):
        print("sni-watcher: watching the tray", file=sys.stderr, flush=True)
        notify_ready()

    def lost(*_):
        # queued behind the shell's own watcher: ours once it leaves
        print("sni-watcher: another watcher has the name; waiting for it", file=sys.stderr, flush=True)
        notify_ready()

    # NONE: queue when the name is taken, never force it
    Gio.bus_own_name_on_connection(bus, NAME, Gio.BusNameOwnerFlags.NONE, acquired, lost)
    try:
        gi.require_version("GLibUnix", "2.0")
        from gi.repository import GLibUnix
        add = GLibUnix.signal_add
    except (ImportError, ValueError):
        add = GLib.unix_signal_add
    add(GLib.PRIORITY_DEFAULT, 15, loop.quit)
    add(GLib.PRIORITY_DEFAULT, 2, loop.quit)
    loop.run()
    return 0


if __name__ == "__main__":
    sys.exit(main())
