#!/usr/bin/env bash
# game-mode.sh: game mode, the same for both shells (Super+G, Eclipse's tile).
#   on | off | toggle   all of it, through luafunctions.set_gamemode: the
#                       gaming preset (workflows.lua), do not disturb and the
#                       performance power profile
#   status              {"on":true,"gamemoded":false}; gamemoded: a game asked
#                       Feral's gamemode for it (only when that's installed)
#   sync                the power profile and the shell's game bar to match
#                       game mode: performance while it's on, the one from
#                       before after (set_gamemode runs it)
#   restore             the same at login, for a session that ended in game mode
set -uo pipefail
STATE="${XDG_STATE_HOME:-$HOME/.local/state}/auch/game-mode-before"
LOCK="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/hypr/${HYPRLAND_INSTANCE_SIGNATURE:-}/gamemode.lck"
SHELL_CTL="$HOME/.config/hypr/scripts/shell/auch-shell.sh"

power_on() {
    command -v powerprofilesctl >/dev/null || return 0
    local p
    # the profile to go back to, kept from the first time only
    if [[ ! -s $STATE ]]; then
        p=$(timeout 5 powerprofilesctl get 2>/dev/null) && [[ -n $p ]] && printf '%s\n' "$p" >"$STATE"
    fi
    timeout 5 powerprofilesctl set performance 2>/dev/null
}

power_off() {   # kept for the next try if setting it back fails
    [[ -s $STATE ]] || return 0
    local p
    p=$(<"$STATE")
    if [[ $p =~ ^(performance|balanced|power-saver)$ ]]; then
        timeout 5 powerprofilesctl set "$p" 2>/dev/null || return 1
    fi
    rm -f -- "$STATE"
}

# one at a time, and from the lock file, not from on or off: two quick
# toggles can start theirs in either order
sync_mode() {
    local run="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/auch"
    mkdir -p "${STATE%/*}" "$run"
    exec 8>"$run/game-mode.lock"
    flock 8
    if [[ -e $LOCK ]]; then
        power_on
        timeout 5 "$SHELL_CTL" game on
    else
        power_off
        timeout 5 "$SHELL_CTL" game off
    fi
}

set_mode() {   # true, false or nil
    local out
    # loaded fresh: require would keep the copy from before an edit
    out=$(hyprctl eval "package.loaded['hyprland/luascript/luafunctions'] = nil; require('hyprland/luascript/luafunctions').set_gamemode($1)" 2>&1)
    [[ $out == ok ]] && return 0
    # a Lua error (a broken preset or style): said, not swallowed
    printf 'game-mode.sh: %s\n' "$out" >&2
    out=${out//&/"&amp;"}
    notify-send -a "Game Mode" -u critical "Game mode" "${out//</"&lt;"}" 2>/dev/null
    return 1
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
    sync | restore | power) sync_mode ;;
    *)       echo "usage: ${0##*/} on|off|toggle|status|sync|restore" >&2; exit 2 ;;
esac
