#!/usr/bin/env bash
# 2026-11-13: the tray's register moved out of the shell (sni-watcher.py,
# auch-sni-watcher.service, which quickshell.service now wants). Start it now:
# it takes over at the shell's next restart (update.sh restarts it), so tray
# icons survive restarts from then on. Apps that lost theirs before need one
# restart of their own.
set -uo pipefail
systemctl --user daemon-reload
systemctl --user start auch-sni-watcher.service 2> /dev/null || true
