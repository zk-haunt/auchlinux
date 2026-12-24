#!/usr/bin/env python3
"""window-memory.py PID...: how much memory each window's app uses, for the
Alt+Tab switcher (quickshell/windows/WindowSwitcher.qml).

Given the windows' process ids, prints one JSON object {"PID": MB, ...}: each
counts its process and everything it started (a browser's tabs, an editor's
helpers and terminals), each process going to the nearest window above it, so
an app started from another app's terminal (an emulator from VS Code) counts
as its own. A process's share is its own memory, in RAM (RssAnon) and in swap
(VmSwap): shared libraries aren't counted, so this is a little under an exact
(PSS) count, which would take ten times as long (the kernel walks every page
table): this reads one small file per process, about 40 ms for 400.
"""
import json
import os
import sys

windows = {int(a) for a in sys.argv[1:] if a.isdigit() and int(a) > 1}
parent, own = {}, {}
for d in os.listdir("/proc"):
    if not d.isdigit():
        continue
    try:
        with open(f"/proc/{d}/stat") as f:
            st = f.read()
        ppid = int(st[st.rindex(")") + 2:].split()[1])
        anon = swap = 0
        with open(f"/proc/{d}/status") as f:
            for line in f:
                if line.startswith("RssAnon:"):
                    anon = int(line.split()[1])
                elif line.startswith("VmSwap:"):
                    swap = int(line.split()[1])
    except (OSError, ValueError, IndexError):
        continue  # gone while being read, or not ours to read
    parent[int(d)] = ppid
    own[int(d)] = anon + swap

total = {}
for pid, kb in own.items():
    p, seen = pid, 0
    while p > 1 and p not in windows and seen < 64:
        p, seen = parent.get(p, 0), seen + 1
    if p in windows:
        total[p] = total.get(p, 0) + kb
print(json.dumps({str(p): round(kb / 1024) for p, kb in total.items()}))
