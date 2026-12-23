#!/usr/bin/env python3
"""Data this laptop moved (today, per network, 7 days, this month) from the
real network cards' byte counters; nothing is sent anywhere.

    data-usage.py sample    add what moved since the last sample, print the report
    data-usage.py           print the report

State: $XDG_STATE_HOME/auch/data-usage.json (62 days). Report: one JSON line
{ today: {rx, tx, nets}, days: [{date, rx, tx}] (7), month: {rx, tx} }.
"""
import datetime
import json
import os
import subprocess
import sys

STATE = os.path.join(os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state"), "auch", "data-usage.json")
NET = "/sys/class/net"
KEEP_DAYS = 62


def read(path, default=""):
    try:
        with open(path) as f:
            return f.read().strip()
    except OSError:
        return default


def interfaces():
    """{name: (kind, rx, tx)} for the real network cards."""
    out = {}
    for name in sorted(os.listdir(NET)):
        base = os.path.join(NET, name)
        if name == "lo" or not os.path.exists(os.path.join(base, "device")):
            continue  # virtual: VPN tunnels, bridges, containers
        if os.path.isdir(os.path.join(base, "wireless")) or os.path.isdir(os.path.join(base, "phy80211")):
            kind = "wifi"
        elif "usb" in os.path.realpath(os.path.join(base, "device", "subsystem")):
            kind = "usb"
        else:
            kind = "wired"
        try:
            rx = int(read(os.path.join(base, "statistics", "rx_bytes"), "0"))
            tx = int(read(os.path.join(base, "statistics", "tx_bytes"), "0"))
        except ValueError:
            continue
        out[name] = (kind, rx, tx)
    return out


def connection_names():
    """{interface: NetworkManager's name for what it's connected to}."""
    try:
        r = subprocess.run(["nmcli", "-t", "-f", "NAME,DEVICE", "connection", "show", "--active"],
                           capture_output=True, text=True, timeout=5)
    except (OSError, subprocess.TimeoutExpired):
        return {}
    names = {}
    for line in r.stdout.splitlines():
        # nmcli -t escapes ":" as "\:"
        parts = line.replace("\\:", "\0").rsplit(":", 1)
        if len(parts) == 2 and parts[1]:
            names[parts[1]] = parts[0].replace("\0", ":")
    return names


def load():
    try:
        with open(STATE) as f:
            d = json.load(f)
        if isinstance(d, dict):
            d.setdefault("last", {})
            d.setdefault("days", {})
            return d
    except (OSError, ValueError):
        pass
    return {"boot": "", "last": {}, "days": {}}


def save(d):
    os.makedirs(os.path.dirname(STATE), exist_ok=True)
    tmp = STATE + ".tmp"
    with open(tmp, "w") as f:
        json.dump(d, f, separators=(",", ":"))
    os.replace(tmp, STATE)


def sample(d):
    boot = read("/proc/sys/kernel/random/boot_id")
    same_boot = d.get("boot") == boot
    today = datetime.date.today().isoformat()
    day = d["days"].setdefault(today, {"rx": 0, "tx": 0, "nets": {}})
    names = None
    last = {}
    for name, (kind, rx, tx) in interfaces().items():
        before = d["last"].get(name) if same_boot else None
        if before and rx >= before["rx"] and tx >= before["tx"]:
            drx, dtx = rx - before["rx"], tx - before["tx"]
        else:
            # first seen this boot, or the interface came back: counters restarted
            drx, dtx = rx, tx
        last[name] = {"rx": rx, "tx": tx}
        if drx == 0 and dtx == 0:
            continue
        if names is None:
            names = connection_names()
        net = names.get(name) or name
        day["rx"] += drx
        day["tx"] += dtx
        n = day["nets"].setdefault(net, {"kind": kind, "rx": 0, "tx": 0})
        n["kind"] = kind
        n["rx"] += drx
        n["tx"] += dtx
    d["boot"] = boot
    d["last"] = last
    for old in sorted(d["days"])[:-KEEP_DAYS]:
        del d["days"][old]


def report(d):
    today = datetime.date.today()
    t = d["days"].get(today.isoformat(), {"rx": 0, "tx": 0, "nets": {}})
    nets = sorted(({"name": k, "kind": v.get("kind", ""), "rx": v.get("rx", 0), "tx": v.get("tx", 0)}
                   for k, v in t.get("nets", {}).items()), key=lambda n: -(n["rx"] + n["tx"]))
    days = []
    for i in range(6, -1, -1):
        day = (today - datetime.timedelta(days=i)).isoformat()
        v = d["days"].get(day, {})
        days.append({"date": day, "rx": v.get("rx", 0), "tx": v.get("tx", 0)})
    month = today.strftime("%Y-%m")
    mrx = sum(v.get("rx", 0) for k, v in d["days"].items() if k.startswith(month))
    mtx = sum(v.get("tx", 0) for k, v in d["days"].items() if k.startswith(month))
    return {"today": {"rx": t.get("rx", 0), "tx": t.get("tx", 0), "nets": nets},
            "days": days, "month": {"rx": mrx, "tx": mtx}}


def main():
    d = load()
    if sys.argv[1:2] == ["sample"]:
        sample(d)
        save(d)
    elif sys.argv[1:]:
        print(__doc__.strip())
        return
    print(json.dumps(report(d), ensure_ascii=False))


if __name__ == "__main__":
    main()
