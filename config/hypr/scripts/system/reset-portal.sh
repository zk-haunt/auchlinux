#!/usr/bin/env bash
# Restarts the desktop portals: the fix when screen sharing or file pickers
# hang. They are systemd user services, so systemd restarts them.
# no -e: bound to keys (see menu-shim.sh)
set -uo pipefail

note() { notify-send -a "System" -i dialog-information "Portal Reset" "$1"; }

note "Restarting the portals..."
units=()
for u in xdg-desktop-portal-hyprland xdg-desktop-portal-gtk xdg-desktop-portal; do
    systemctl --user cat "$u.service" &>/dev/null && units+=("$u.service")
done
if timeout 30 systemctl --user restart "${units[@]}"; then
    note "Portals restarted"
else
    notify-send -a "System" -u critical -i dialog-error "Portal Reset" "Restart failed: systemctl --user status xdg-desktop-portal"
fi
