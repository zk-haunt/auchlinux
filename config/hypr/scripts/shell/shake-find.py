#!/usr/bin/env python3
"""shake-find.py: shake the mouse and the cursor grows briefly.

After impasto's "shake to find" (andreumassanet/impasto, which uses the
hypr-dynamic-cursors plugin); ours needs no plugin: it polls Hyprland's
"cursorpos" and, on 4+ turns within 0.9 s, runs `hyprctl setcursor THEME BIG`,
then the normal size when the shaking stops. Theme and size come from
XCURSOR_THEME / XCURSOR_SIZE (env, else hyprland/env_var.lua); with neither it does nothing.

Run by shell.qml while Settings → Keyboard & mouse → "Shake to find the pointer"
is on; stopped during fullscreen. Restores the cursor on exit.

  shake-find.py [--scale N]   how many times bigger (default 3)
"""
import os
import re
import signal
import socket
import subprocess
import sys
import time

FAST = 0.035
SLOW = 0.2
TURNS = 4          # direction changes that make a shake
WINDOW = 0.9       # within this many seconds
MIN_SWING = 45     # px a swing must cover to count
CALM = 0.8         # s without a turn before it shrinks back



def cursor():
    """The cursor theme and size: the environment's, else hyprland/env_var.lua's
    (the shell starts before Hyprland's hl.env reaches it), else GNOME's
    setting. None when it can't be told: then nothing is changed."""
    theme = os.environ.get("XCURSOR_THEME") or os.environ.get("HYPRCURSOR_THEME") or ""
    size = os.environ.get("XCURSOR_SIZE") or ""
    if not theme:
        conf = os.path.join(os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config"), "hypr/hyprland/env_var.lua")
        try:
            text = open(conf, encoding="utf-8").read()
            m = re.search(r'hl\.env\(\s*"XCURSOR_THEME"\s*,\s*"([^"]+)"', text)
            theme = m.group(1) if m else ""
            m = re.search(r'hl\.env\(\s*"XCURSOR_SIZE"\s*,\s*"(\d+)"', text)
            size = size or (m.group(1) if m else "")
        except OSError:
            pass
    if not theme:
        try:
            out = subprocess.run(["gsettings", "get", "org.gnome.desktop.interface", "cursor-theme"],
                                 capture_output=True, text=True, timeout=3).stdout.strip().strip("'")
            theme = out
        except (OSError, subprocess.SubprocessError):
            pass
    try:
        size = int(size or 24)
    except ValueError:
        size = 24
    return (theme, size) if theme else None


found = cursor()
if found is None:
    sys.exit(0)
THEME, SIZE = found
SCALE = 3
if "--scale" in sys.argv[1:]:
    try:
        SCALE = max(2, min(6, int(sys.argv[sys.argv.index("--scale") + 1])))
    except (IndexError, ValueError):
        pass

big = False


def setcursor(size):
    subprocess.Popen(["hyprctl", "setcursor", THEME, str(size)],
                     stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def restore_and_exit(*_):
    if big:
        subprocess.run(["hyprctl", "setcursor", THEME, str(SIZE)],
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=3)
    sys.exit(0)


def only_one():
    """One of these at a time: an older one (left by a reload of the shell)
    is ended, and this one's pid kept for the next."""
    run = os.environ.get("XDG_RUNTIME_DIR") or f"/run/user/{os.getuid()}"
    pidfile = os.path.join(run, "auch-shake-find.pid")
    try:
        old = int(open(pidfile).read().strip())
        if old != os.getpid() and "shake-find" in open(f"/proc/{old}/cmdline", "rb").read().decode(errors="replace"):
            os.kill(old, signal.SIGTERM)
    except (OSError, ValueError):
        pass
    try:
        with open(pidfile, "w") as f:
            f.write(str(os.getpid()))
    except OSError:
        pass


def main():
    global big
    signal.signal(signal.SIGTERM, restore_and_exit)
    signal.signal(signal.SIGINT, restore_and_exit)
    only_one()
    sig = os.environ.get("HYPRLAND_INSTANCE_SIGNATURE", "")
    runtime = os.environ.get("XDG_RUNTIME_DIR") or f"/run/user/{os.getuid()}"
    path = os.path.join(runtime, "hypr", sig, ".socket.sock")
    parent = os.getppid()

    last = None          # (x, y)
    sign = 0             # direction: -1, 0, 1
    swing = 0.0          # px since the last turn
    turns = []           # when it turned
    moved = 0.0          # when it last moved
    missing = 0.0
    while True:
        if os.getppid() != parent:
            restore_and_exit()
        try:
            with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
                s.settimeout(1)
                s.connect(path)
                s.sendall(b"cursorpos")
                data = s.recv(64).decode("ascii", "replace").strip()
            missing = 0.0
        except OSError:
            missing += 1
            if missing > 30:
                restore_and_exit()
            time.sleep(1)
            continue
        now = time.monotonic()
        try:
            x, y = (float(v) for v in data.split(",")[:2])
        except ValueError:
            time.sleep(SLOW)
            continue
        if last is not None:
            dx = x - last[0]
            if abs(dx) > 2 or abs(y - last[1]) > 2:
                moved = now
            if abs(dx) > 6:
                way = 1 if dx > 0 else -1
                if sign and way != sign and swing >= MIN_SWING:
                    turns.append(now)
                    swing = 0.0
                elif way != sign:
                    swing = 0.0
                sign = way
                swing += abs(dx)
        last = (x, y)
        turns = [t for t in turns if now - t < WINDOW]
        if not big and len(turns) >= TURNS:
            big = True
            setcursor(SIZE * SCALE)
        elif big and (not turns or now - turns[-1] > CALM):
            big = False
            setcursor(SIZE)
        time.sleep(FAST if now - moved < 2 else SLOW)


if __name__ == "__main__":
    main()
