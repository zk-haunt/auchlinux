#!/usr/bin/env bash
# session.sh: leave the session after hyprshutdown asks every window to close (so apps
# save their work; Force quit and Cancel offered), else at once. Run by the power menu
# and launcher actions, not the lock screen's power buttons.
#
#   session.sh logout | reboot | poweroff | firmware
set -uo pipefail

case ${1:-} in
    logout)   label="Logging out…" ;;
    reboot)   label="Restarting…" ;;
    poweroff) label="Shutting down…" ;;
    firmware) label="Restarting into the firmware setup…" ;;
    *) sed -n '2,/^set /s/^# \{0,1\}//p' "$0" | sed '$d' >&2; exit 2 ;;
esac

# own scope: else it lives in the shell's cgroup and dies with it
if [[ -z ${AUCH_SESSION_SCOPED:-} && -S ${XDG_RUNTIME_DIR:-/nonexistent}/bus ]] && command -v systemd-run >/dev/null; then
    AUCH_SESSION_SCOPED=1 exec systemd-run --user --scope --quiet --collect "$0" "$@"
fi

if command -v hyprshutdown >/dev/null 2>&1 && [[ -n ${HYPRLAND_INSTANCE_SIGNATURE:-} ]]; then
    # waits for the windows to go (or Cancel); --no-exit: Hyprland is ended below
    hyprshutdown --no-fork --no-exit -t "$label" >/dev/null 2>&1
    # Cancel: windows remain, so stay
    left=$(hyprctl clients -j 2>/dev/null | jq '[.[] | select(.mapped)] | length' 2>/dev/null)
    [[ ${left:-0} == 0 ]] || exit 1
fi

case $1 in
    logout)
        # uwsm ends units then Hyprland; else Hyprland's own exit
        if uwsm check is-active >/dev/null 2>&1; then uwsm stop; else hyprctl dispatch 'hl.dsp.exit()'; fi ;;
    reboot)   systemctl reboot ;;
    poweroff) systemctl poweroff ;;
    firmware) systemctl reboot --firmware-setup ;;
esac
