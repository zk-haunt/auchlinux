#!/usr/bin/env python3
"""Every process for cards/ProcessDetails.qml: one JSON line, [{pid, user, cpu, mb, name, args}];
cpu = share of one core over 0.8 s (as top), mb = resident memory. Reads /proc only.
"""
import json
import os
import pwd
import time

TICK = os.sysconf("SC_CLK_TCK")
PAGE_MB = os.sysconf("SC_PAGE_SIZE") / 1048576


def sample():
    out = {}
    for d in os.listdir("/proc"):
        if not d.isdigit():
            continue
        try:
            with open(f"/proc/{d}/stat", "rb") as f:
                raw = f.read().decode("utf-8", "replace")
            # the name is in parentheses and may hold spaces
            name = raw[raw.index("(") + 1:raw.rindex(")")]
            rest = raw[raw.rindex(")") + 2:].split()
            ticks = int(rest[11]) + int(rest[12])
            rss = int(rest[21]) * PAGE_MB
            out[int(d)] = (name, ticks, rss)
        except (OSError, ValueError, IndexError):
            continue
    return out


def main():
    a = sample()
    t0 = time.monotonic()
    time.sleep(0.8)
    b = sample()
    dt = time.monotonic() - t0
    users = {}
    procs = []
    for pid, (name, ticks, rss) in b.items():
        before = a.get(pid)
        cpu = (ticks - before[1]) / TICK / dt * 100 if before else 0.0
        try:
            uid = os.stat(f"/proc/{pid}").st_uid
            if uid not in users:
                try:
                    users[uid] = pwd.getpwuid(uid).pw_name
                except KeyError:
                    users[uid] = str(uid)
            with open(f"/proc/{pid}/cmdline", "rb") as f:
                args = f.read(600).replace(b"\0", b" ").decode("utf-8", "replace").strip()
        except OSError:
            continue
        procs.append({"pid": pid, "user": users[uid], "cpu": round(max(0.0, cpu), 1), "mb": round(rss, 1), "name": name, "args": args or "[" + name + "]"})
    print(json.dumps(procs, ensure_ascii=False))


if __name__ == "__main__":
    main()
