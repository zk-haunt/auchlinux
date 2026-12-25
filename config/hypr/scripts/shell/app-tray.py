#!/usr/bin/env python3
"""Tray icon for a minimised shell app window (the Phone app,
apps/PhoneApp.qml). A StatusNotifierItem on the session bus, so any tray
shows it; a click runs CMD, which brings the window back. The shell stops it
when the window returns or closes, and the icon goes with it.

Usage: app-tray.py ID TITLE ICON CMD...
"""
import os
import signal
import subprocess
import sys

import gi

gi.require_version("Gio", "2.0")
from gi.repository import Gio, GLib  # noqa: E402

if len(sys.argv) < 5:
    sys.exit("usage: app-tray.py ID TITLE ICON CMD...")
APP_ID, TITLE, ICON, COMMAND = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4:]
PATH = "/StatusNotifierItem"
NAME = f"org.kde.StatusNotifierItem-{os.getpid()}-1"

XML = """
<node>
  <interface name="org.kde.StatusNotifierItem">
    <property name="Category" type="s" access="read"/>
    <property name="Id" type="s" access="read"/>
    <property name="Title" type="s" access="read"/>
    <property name="Status" type="s" access="read"/>
    <property name="WindowId" type="i" access="read"/>
    <property name="IconName" type="s" access="read"/>
    <property name="IconThemePath" type="s" access="read"/>
    <property name="OverlayIconName" type="s" access="read"/>
    <property name="AttentionIconName" type="s" access="read"/>
    <property name="ItemIsMenu" type="b" access="read"/>
    <property name="ToolTip" type="(sa(iiay)ss)" access="read"/>
    <method name="Activate"><arg name="x" type="i" direction="in"/><arg name="y" type="i" direction="in"/></method>
    <method name="SecondaryActivate"><arg name="x" type="i" direction="in"/><arg name="y" type="i" direction="in"/></method>
    <method name="ContextMenu"><arg name="x" type="i" direction="in"/><arg name="y" type="i" direction="in"/></method>
    <method name="Scroll"><arg name="delta" type="i" direction="in"/><arg name="orientation" type="s" direction="in"/></method>
    <signal name="NewIcon"/>
    <signal name="NewTitle"/>
    <signal name="NewStatus"><arg name="status" type="s"/></signal>
  </interface>
</node>
"""

PROPS = {
    "Category": GLib.Variant("s", "ApplicationStatus"),
    "Id": GLib.Variant("s", APP_ID),
    "Title": GLib.Variant("s", TITLE),
    "Status": GLib.Variant("s", "Active"),
    "WindowId": GLib.Variant("i", 0),
    "IconName": GLib.Variant("s", ICON),
    "IconThemePath": GLib.Variant("s", ""),
    "OverlayIconName": GLib.Variant("s", ""),
    "AttentionIconName": GLib.Variant("s", ""),
    "ItemIsMenu": GLib.Variant("b", False),
    "ToolTip": GLib.Variant("(sa(iiay)ss)", (ICON, [], TITLE, "Click to bring it back")),
}


def restore():
    subprocess.Popen(COMMAND, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def on_call(_conn, _sender, _path, _iface, method, _params, invocation):
    if method in ("Activate", "SecondaryActivate", "ContextMenu"):
        restore()
    invocation.return_value(None)


def on_get(_conn, _sender, _path, _iface, prop):
    return PROPS.get(prop)


def main():
    loop = GLib.MainLoop()
    try:
        gi.require_version("GLibUnix", "2.0")
        from gi.repository import GLibUnix
        add = GLibUnix.signal_add
    except (ImportError, ValueError):
        add = GLib.unix_signal_add
    for sig in (signal.SIGTERM, signal.SIGINT, signal.SIGHUP):
        add(GLib.PRIORITY_DEFAULT, sig, loop.quit)

    bus = Gio.bus_get_sync(Gio.BusType.SESSION, None)
    info = Gio.DBusNodeInfo.new_for_xml(XML).interfaces[0]
    bus.register_object(PATH, info, on_call, on_get, None)

    def owned(*_):
        # the tray (the desktop's bar) keeps the list of icons: join it
        try:
            bus.call_sync("org.kde.StatusNotifierWatcher", "/StatusNotifierWatcher",
                          "org.kde.StatusNotifierWatcher", "RegisterStatusNotifierItem",
                          GLib.Variant("(s)", (NAME,)), None, Gio.DBusCallFlags.NONE, 3000, None)
        except GLib.Error as e:
            print(TITLE + " tray: no tray to join:", e.message, file=sys.stderr)

    Gio.bus_own_name_on_connection(bus, NAME, Gio.BusNameOwnerFlags.NONE, owned, None)
    loop.run()


if __name__ == "__main__":
    main()
