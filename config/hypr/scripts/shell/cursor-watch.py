#!/usr/bin/env python3
"""cursor-watch.py: the pointer's position, a line "x, y" each time it moves.

For Bubble, the bar's pet (config/quickshell/bar/BarPet.qml), which looks at
the pointer. Hyprland sends no event when the pointer moves, so this asks its
request socket ("cursorpos") about 15 times a second and prints only what
changed: one small process, quiet while the pointer rests. The shell starts
it while the pet is awake and stops it otherwise. It ends by itself when
nobody reads its output any more, or when Hyprland has been gone a while.
"""
import os
import socket
import sys
import time

INTERVAL = 0.066


def main():
    sig = os.environ.get("HYPRLAND_INSTANCE_SIGNATURE", "")
    runtime = os.environ.get("XDG_RUNTIME_DIR") or f"/run/user/{os.getuid()}"
    path = os.path.join(runtime, "hypr", sig, ".socket.sock")
    last = b""
    missing = 0.0
    while True:
        try:
            with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
                s.settimeout(1)
                s.connect(path)
                s.sendall(b"cursorpos")
                data = s.recv(64).strip()
            missing = 0.0
        except OSError:
            missing += 1
            if missing > 30:
                return
            time.sleep(1)
            continue
        if data and data != last:
            last = data
            try:
                sys.stdout.write(data.decode("ascii", "replace") + "\n")
                sys.stdout.flush()
            except BrokenPipeError:
                return
        time.sleep(INTERVAL)


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        pass
