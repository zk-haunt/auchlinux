#!/usr/bin/env bash
# game-mode.sh: game mode, the same for both shells (Super+G, Eclipse's tile).
#   on | off | toggle   all of it, through luafunctions.set_gamemode: the
#                       gaming preset (workflows.lua), do not disturb and the
#                       performance power profile
#   status              {"on":true,"gamemoded":false}; gamemoded: a game asked
#                       Feral's gamemode for it (only when that's installed)
#   power on|off        the power profile alone (set_gamemode runs it)
#   restore             at login: the profile back if a session ended in game mode
set -uo pipefail
STATE="${XDG_STATE_HOME:-$HOME/.local/state}/auch/game-mode-before"
LOCK="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/hypr/${HYPRLAND_INSTANCE_SIGNATURE:-}/gamemode.lck"

power_on() {
    command -v powerprofilesctl >/dev/null || return 0
    mkdir -p "${STATE%/*}"
    # the profile to go back to, kept from the first time only
    [[ -s $STATE ]] || powerprofilesctl get >"$STATE" 2>/dev/null
    powerprofilesctl set performance 2>/dev/null
}

power_off() {
    [[ -s $STATE ]] || return 0
    local p
    p=$(<"$STATE")
    [[ $p =~ ^(performance|balanced|power-saver)$ ]] && powerprofilesctl set "$p" 2>/dev/null
    rm -f -- "$STATE"
}

set_mode() {   # true, false or nil
    # loaded fresh: require would keep the copy from before an edit
    hyprctl eval "package.loaded['hyprland/luascript/luafunctions'] = nil; require('hyprland/luascript/luafunctions').set_gamemode($1)" >/dev/null
}

status() {
    local on=false daemon=false
    [[ -e $LOCK ]] && on=true
    command -v gamemoded >/dev/null && gamemoded -s 2>/dev/null | grep -q "is active" && daemon=true
    printf '{"on":%s,"gamemoded":%s}\n' "$on" "$daemon"
}

case ${1:-} in
    on)      set_mode true ;;
    off)     set_mode false ;;
    toggle)  set_mode nil ;;
    status)  status ;;
    power)
        case ${2:-} in
            on)  power_on ;;
            off) power_off ;;
            *)   echo "usage: ${0##*/} power on|off" >&2; exit 2 ;;
        esac ;;
    restore) [[ -e $LOCK ]] || power_off ;;
    *)       echo "usage: ${0##*/} on|off|toggle|status|power on|off|restore" >&2; exit 2 ;;
esac
