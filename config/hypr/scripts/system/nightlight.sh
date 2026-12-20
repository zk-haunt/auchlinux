#!/usr/bin/env bash
# Night light: a warmer, dimmer screen through hyprsunset.
#
#   nightlight.sh toggle | on | off             (Super+N toggles)
#   nightlight.sh set K [GAMMA]                 e.g. `set 3200`, `set 3200 80`
#   nightlight.sh warmer | cooler               ±200 K (Super+Shift+N / Super+Alt+N)
#   nightlight.sh gamma-up | gamma-down         ±5 %   (Super+Shift+G / Super+Alt+G)
#   nightlight.sh gamma PERCENT                 10–100, the warmth kept (the controls card)
#   nightlight.sh restore                       at login: back on if it was on
#   nightlight.sh is-on                         exit 0 when the filter is really on
#   nightlight.sh status                        one JSON line
#
# hyprsunset runs as a user unit, left running; changes go over its socket, so
# no flicker, and "off" sets it neutral. Each change shows on the shell's OSD
# (NIGHTLIGHT_QUIET=1 skips it). State, warmth and gamma are kept in
# ~/.cache/nightlight_*; "on" also needs the unit running after a reboot.

# no -e: bound to keys (see menu-shim.sh)
set -uo pipefail

UNIT=auch-nightlight.service
MIN_TEMP=1500
MAX_TEMP=6500
STEP=200
DEFAULT_TEMP="${NIGHTLIGHT_TEMP:-4000}"
DEFAULT_GAMMA="${NIGHTLIGHT_GAMMA:-80}"
STATE_FILE="$HOME/.cache/nightlight_state"
TEMP_FILE="$HOME/.cache/nightlight_temp"
GAMMA_FILE="$HOME/.cache/nightlight_gamma"
SCRIPTS="${BASH_SOURCE[0]%/*}/.."

saved_temp() {
    local t
    t=$(cat "$TEMP_FILE" 2> /dev/null)
    [[ $t =~ ^[0-9]+$ ]] && echo "$t" || echo "$DEFAULT_TEMP"
}

saved_gamma() {
    local g
    g=$(cat "$GAMMA_FILE" 2> /dev/null)
    [[ $g =~ ^[0-9]+$ ]] && echo "$g" || echo "$DEFAULT_GAMMA"
}

running() { systemctl --user is-active --quiet "$UNIT"; }
is_on()   { [[ $(cat "$STATE_FILE" 2> /dev/null) == on ]] && running; }
ipc()     { hyprctl hyprsunset "$@" > /dev/null 2>&1; }

# hyprsunset up, neutral, and answering on its socket.
daemon() {
    if ! running; then
        pkill -x hyprsunset 2> /dev/null   # one started by hand
        systemd-run --user --quiet --collect --unit="$UNIT" -p Restart=on-failure \
            /usr/bin/hyprsunset --identity > /dev/null 2>&1 || return 1
    fi
    local _
    for _ in {1..40}; do
        hyprctl hyprsunset temperature > /dev/null 2>&1 && return 0
        sleep 0.05
    done
    return 1
}

refresh_bar() { "$SCRIPTS/shell/auch-shell.sh" refresh nightlight > /dev/null 2>&1 || true; }

# the shell's OSD; value = how warm, 0 (6500 K) to 100
osd() {
    [[ ${NIGHTLIGHT_QUIET:-} == 1 ]] && return 0
    command -v notify-send > /dev/null || return 0
    local args=(-a "Night light" -u low -t 1200 -e -h "string:x-canonical-private-synchronous:nightlight")
    [[ -n ${2:-} ]] && args+=(-h "int:value:$2")
    notify-send "${args[@]}" $'\U000F0594  Night light' "$1"
}

warmth() { echo $(( (MAX_TEMP - $1) * 100 / (MAX_TEMP - MIN_TEMP) )); }

apply() {   # TEMP GAMMA
    local t=$1 g=$2
    (( t < MIN_TEMP )) && t=$MIN_TEMP
    (( t > MAX_TEMP )) && t=$MAX_TEMP
    (( g < 10 )) && g=10
    (( g > 100 )) && g=100
    if ! daemon; then
        notify-send -u critical "Night light" "hyprsunset didn't start: journalctl --user -u $UNIT"
        return 1
    fi
    ipc temperature "$t"
    ipc gamma "$g"
    echo on > "$STATE_FILE"
    echo "$t" > "$TEMP_FILE"
    echo "$g" > "$GAMMA_FILE"
    osd "$t K · ${g}% brightness" "$(warmth "$t")"
    refresh_bar
}

off() {
    if running; then
        ipc identity
        ipc gamma 100
    fi
    echo off > "$STATE_FILE"
    osd "Off"
    refresh_bar
}

case "${1:-}" in
    toggle)
        if is_on; then off; else apply "$(saved_temp)" "$(saved_gamma)"; fi
        ;;
    on)
        apply "$(saved_temp)" "$(saved_gamma)"
        ;;
    off)
        off
        ;;
    set)
        [[ ${2:-} =~ ^[0-9]+$ && ${3:-0} =~ ^[0-9]+$ ]] || { printf 'Usage: %s set <K> [gamma %%]\n' "$0" >&2; exit 2; }
        apply "$2" "${3:-$(saved_gamma)}"
        ;;
    warmer)
        apply $(( $(saved_temp) - STEP )) "$(saved_gamma)"
        ;;
    cooler)
        t=$(( $(saved_temp) + STEP ))
        if (( t >= MAX_TEMP )); then
            echo "$MAX_TEMP" > "$TEMP_FILE"
            off
        else
            apply "$t" "$(saved_gamma)"
        fi
        ;;
    gamma-up)
        apply "$(saved_temp)" $(( $(saved_gamma) + 5 ))
        ;;
    gamma-down)
        apply "$(saved_temp)" $(( $(saved_gamma) - 5 ))
        ;;
    gamma)
        [[ ${2:-} =~ ^[0-9]+$ ]] || { printf 'Usage: %s gamma <percent>\n' "$0" >&2; exit 2; }
        apply "$(saved_temp)" "$2"
        ;;
    restore)
        [[ $(cat "$STATE_FILE" 2> /dev/null) == on ]] && NIGHTLIGHT_QUIET=1 apply "$(saved_temp)" "$(saved_gamma)"
        exit 0
        ;;
    is-on)
        is_on
        ;;
    status)
        if is_on; then
            printf '{"text":"\\uf186","class":"on","tooltip":"Night light on: %s K, %s%%","temp":%s,"gamma":%s}\n' \
                "$(saved_temp)" "$(saved_gamma)" "$(saved_temp)" "$(saved_gamma)"
        else
            printf '{"text":"\\uf186","class":"off","tooltip":"Night light off","temp":%s,"gamma":%s}\n' \
                "$(saved_temp)" "$(saved_gamma)"
        fi
        ;;
    *)
        sed -n '2,/^$/s/^# \{0,1\}//p' "$0" >&2
        exit 2
        ;;
esac
