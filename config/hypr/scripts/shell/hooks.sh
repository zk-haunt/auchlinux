#!/usr/bin/env bash
# Your hooks on desktop events (after Noctalia's): executables named
# ~/.config/auch/hooks/EVENT or in EVENT.d/, given AUCH_* variables.
#   hooks.sh EVENT                 run them (the shell does)
#   hooks.sh --then EVENT CMD...   run, wait (10 s each), then CMD (power menu)
#   hooks.sh --list | --test EVENT
# Events: started, session_locked/unlocked, style_changed, theme_mode_changed,
# wallpaper_changed, battery_charging/discharging/full/percentage_changed,
# power_profile_changed, wifi_/bluetooth_/dnd_/caffeine_enabled/disabled,
# mic_/camera_/screen_share_started/stopped (AUCH_APPS), suspending,
# logging_out, rebooting, shutting_down. Failures go to journalctl -t auch-hooks.

# no -e (see menu-shim.sh)
set -uo pipefail

DIR="${XDG_CONFIG_HOME:-$HOME/.config}/auch/hooks"
EVENTS=(started session_locked session_unlocked style_changed theme_mode_changed wallpaper_changed
    battery_charging battery_discharging battery_full battery_percentage_changed power_profile_changed
    wifi_enabled wifi_disabled bluetooth_enabled bluetooth_disabled dnd_enabled dnd_disabled
    caffeine_enabled caffeine_disabled mic_started mic_stopped camera_started camera_stopped
    screen_share_started screen_share_stopped suspending logging_out rebooting shutting_down)

known() { [[ " ${EVENTS[*]} " == *" $1 "* ]]; }

hooks_for() {   # EVENT: the executable hooks, in order
    local f
    for f in "$DIR/$1" "$DIR/$1.d"/*; do
        [[ -f $f && -x $f ]] && printf '%s\n' "$f"
    done
}

run() {   # EVENT
    local f rc
    while IFS= read -r f; do
        AUCH_EVENT=$1 timeout 10 "$f"
        rc=$?
        (( rc == 0 )) || logger -t auch-hooks "$1: $f exited with $rc$( (( rc == 124 )) && echo ' (took over 10 s)')"
    done < <(hooks_for "$1")
}

case ${1:-} in
    --list)
        for e in "${EVENTS[@]}"; do
            mapfile -t found < <(hooks_for "$e")
            printf '%-24s %s\n' "$e" "${found[*]:-}"
        done
        ;;
    --then)
        ev=${2:-}
        known "$ev" && run "$ev"
        shift 2
        (( $# )) && exec "$@"
        ;;
    --test)
        known "${2:-}" || { echo "hooks.sh: not an event: ${2:-} (hooks.sh --list)" >&2; exit 2; }
        run "$2"
        ;;
    "" | -h | --help)
        sed -n '2,/^$/s/^# \{0,1\}//p' "$0"
        ;;
    *)
        known "$1" || { logger -t auch-hooks "not an event: $1"; exit 2; }
        [[ -d $DIR ]] || exit 0
        run "$1"
        ;;
esac
