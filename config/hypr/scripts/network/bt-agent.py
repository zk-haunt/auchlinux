#!/usr/bin/env python3
"""Bluetooth pairing agent (BlueZ org.bluez.Agent1) for the shell's PairCard.
Started by services/BtAgent.qml; talks over stdin/stdout, one JSON object a line:

  out  {"ready": true}                         registered as the default agent
       {"ready": false, "error": "…"}          couldn't (no bluetoothd, …)
       {"id": N, "kind": K, "device": {name, address, icon, paired, trusted},
        "code": "123456", "entered": 3, "service": "Audio sink"}
                 K: confirm (same code on the device?), authorize (may it pair?),
                    service (may an untrusted device use a service?),
                    pin (type the PIN), passkey (type the 6-digit key),
                    show (type `code` on the device; `entered` = keys so far)
       {"cancel": true}                        BlueZ gave up (timeout, the device left)
       {"done": N}                             request N got its answer
  in   {"id": N, "ok": true|false, "secret": "…"}

  bt-agent.py --session-test   the same on the session bus, without BlueZ
"""
import json
import sys

import dbus
import dbus.mainloop.glib
import dbus.service
from gi.repository import GLib

AGENT_PATH = "/org/auch/btagent"
TEST = "--session-test" in sys.argv

# services a device may ask for, by short UUID prefix
SERVICES = {
    "0000110a": "Audio source", "0000110b": "Audio sink", "0000110c": "Remote control target",
    "0000110e": "Remote control", "0000111e": "Hands-free", "0000111f": "Hands-free gateway",
    "00001108": "Headset", "00001112": "Headset gateway", "00001124": "Keyboard or mouse",
    "00001105": "File transfer (push)", "00001106": "File transfer", "00001116": "Network access",
    "0000112f": "Phone book", "00001132": "Messages", "0000180f": "Battery",
}


class Rejected(dbus.DBusException):
    _dbus_error_name = "org.bluez.Error.Rejected"


class Canceled(dbus.DBusException):
    _dbus_error_name = "org.bluez.Error.Canceled"


def say(obj):
    sys.stdout.write(json.dumps(obj, ensure_ascii=False) + "\n")
    sys.stdout.flush()


class Agent(dbus.service.Object):
    def __init__(self, bus):
        super().__init__(bus, AGENT_PATH)
        self.bus = bus
        self.next = 1
        self.pending = {}   # id -> (kind, ok, err)

    def device(self, path):
        info = {"name": "", "address": "", "icon": "", "paired": False, "trusted": False}
        if TEST:
            info.update(name="Test device", address="00:11:22:33:44:55", icon="audio-headphones")
            return info
        try:
            props = dbus.Interface(self.bus.get_object("org.bluez", path), "org.freedesktop.DBus.Properties")
            got = props.GetAll("org.bluez.Device1")
            info["name"] = str(got.get("Alias") or got.get("Name") or "")
            info["address"] = str(got.get("Address", ""))
            info["icon"] = str(got.get("Icon", ""))
            info["paired"] = bool(got.get("Paired", False))
            info["trusted"] = bool(got.get("Trusted", False))
        except dbus.DBusException:
            pass
        info["name"] = info["name"] or info["address"] or "A device"
        return info

    def trust(self, path):
        if TEST:
            return
        try:
            props = dbus.Interface(self.bus.get_object("org.bluez", path), "org.freedesktop.DBus.Properties")
            props.Set("org.bluez.Device1", "Trusted", dbus.Boolean(True))
        except dbus.DBusException:
            pass

    def ask(self, kind, path, ok, err, **extra):
        rid = self.next
        self.next += 1
        self.pending[rid] = (kind, path, ok, err)
        say(dict({"id": rid, "kind": kind, "device": self.device(path)}, **extra))

    def answer(self, msg):
        rid = msg.get("id")
        if rid not in self.pending:
            return
        kind, path, ok, err = self.pending.pop(rid)
        say({"done": rid})
        if not msg.get("ok"):
            err(Rejected("Declined in the shell"))
            return
        secret = str(msg.get("secret", "")).strip()
        if kind == "pin":
            if not (1 <= len(secret) <= 16):
                err(Rejected("No PIN"))
                return
            ok(dbus.String(secret))
        elif kind == "passkey":
            if not secret.isdigit() or int(secret) > 999999:
                err(Rejected("Not a passkey"))
                return
            ok(dbus.UInt32(int(secret)))
        else:
            if kind in ("confirm", "authorize"):
                self.trust(path)
            ok()

    def cancel_all(self):
        for rid, (_, _, _, err) in list(self.pending.items()):
            err(Canceled("Cancelled"))
        self.pending.clear()

    @dbus.service.method("org.bluez.Agent1", in_signature="", out_signature="")
    def Release(self):
        self.cancel_all()
        say({"cancel": True})

    @dbus.service.method("org.bluez.Agent1", in_signature="o", out_signature="s", async_callbacks=("ok", "err"))
    def RequestPinCode(self, device, ok, err):
        self.ask("pin", device, ok, err)

    @dbus.service.method("org.bluez.Agent1", in_signature="os", out_signature="")
    def DisplayPinCode(self, device, pincode):
        say({"id": 0, "kind": "show", "device": self.device(device), "code": str(pincode), "entered": -1})

    @dbus.service.method("org.bluez.Agent1", in_signature="o", out_signature="u", async_callbacks=("ok", "err"))
    def RequestPasskey(self, device, ok, err):
        self.ask("passkey", device, ok, err)

    @dbus.service.method("org.bluez.Agent1", in_signature="ouq", out_signature="")
    def DisplayPasskey(self, device, passkey, entered):
        say({"id": 0, "kind": "show", "device": self.device(device), "code": "%06d" % int(passkey), "entered": int(entered)})

    @dbus.service.method("org.bluez.Agent1", in_signature="ou", out_signature="", async_callbacks=("ok", "err"))
    def RequestConfirmation(self, device, passkey, ok, err):
        self.ask("confirm", device, ok, err, code="%06d" % int(passkey))

    @dbus.service.method("org.bluez.Agent1", in_signature="o", out_signature="", async_callbacks=("ok", "err"))
    def RequestAuthorization(self, device, ok, err):
        self.ask("authorize", device, ok, err)

    @dbus.service.method("org.bluez.Agent1", in_signature="os", out_signature="", async_callbacks=("ok", "err"))
    def AuthorizeService(self, device, uuid, ok, err):
        info = self.device(device)
        if info["trusted"] or info["paired"]:
            ok()   # paired or trusted: no question
            return
        self.ask("service", device, ok, err, service=SERVICES.get(str(uuid)[:8].lower(), str(uuid)))

    @dbus.service.method("org.bluez.Agent1", in_signature="", out_signature="")
    def Cancel(self):
        self.cancel_all()
        say({"cancel": True})


def main():
    if "-h" in sys.argv or "--help" in sys.argv:
        print(__doc__.strip())
        return
    dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)
    loop = GLib.MainLoop()
    bus = dbus.SessionBus() if TEST else dbus.SystemBus()
    agent = Agent(bus)

    def on_stdin(source, condition):
        line = sys.stdin.readline()
        if not line:   # the shell went away
            loop.quit()
            return False
        try:
            agent.answer(json.loads(line))
        except (ValueError, AttributeError):
            pass
        return True

    GLib.io_add_watch(sys.stdin, GLib.IO_IN | GLib.IO_HUP, on_stdin)

    if TEST:
        bus.request_name("org.auch.BtAgentTest")
        say({"ready": True, "test": True})
    else:
        try:
            manager = dbus.Interface(bus.get_object("org.bluez", "/org/bluez"), "org.bluez.AgentManager1")
            manager.RegisterAgent(AGENT_PATH, "KeyboardDisplay")
            manager.RequestDefaultAgent(AGENT_PATH)
            say({"ready": True})
        except dbus.DBusException as e:
            say({"ready": False, "error": e.get_dbus_message() or str(e)})
            return

    try:
        loop.run()
    finally:
        if not TEST:
            try:
                manager.UnregisterAgent(AGENT_PATH)
            except Exception:
                pass


if __name__ == "__main__":
    main()
