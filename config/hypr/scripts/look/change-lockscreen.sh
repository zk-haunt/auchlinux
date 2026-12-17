#!/usr/bin/env bash
# change-lockscreen.sh: the look of the shell's lock screen (Super+Shift+L,
# config/quickshell/auch/lock/), or "auto", the desktop style's own. Under the
# Eclipse style, auto and eclipse lock with Eclipse's own lock (lock.sh).
# Picking one shows it at once as a 5 s test lock (the password unlocks it).
#
#   change-lockscreen.sh             the menu
#   change-lockscreen.sh NAME        set it without the menu (a look, or auto)
#
# The choice is ~/.local/state/auch/lock-style, which the shell watches.

# no -e: bound to keys (see menu-shim.sh)
set -uo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/../lib/menu-shim.sh"

STYLE_FILE="${XDG_STATE_HOME:-$HOME/.local/state}/auch/lock-style"
STYLES=(auto onmeds spyms aluminium tahoe pacman eclipse cypher terminal tvroom)
LABELS=("󰔄  Follow the desktop style: each style's own look"
        "󰌾  onmeds: big clock, password bar at the bottom (end-4 ii)"
        "󰖳  Spyms: the clock first, then the sign-in (end-4 waffle)"
        "󰊭  Aluminium: the hours over the minutes; a key shows the card"
        "󰀵  Tahoe: a large clock on top, the password capsule below"
        "󰝥  Pacman: a dot-matrix clock; a key shows the black pill"
        "󰵲  Eclipse: accent minutes and a password card"
        "󰌆  Cypher: a ring of hex round a decoding clock, the key as hex"
        "󰆍  Terminal: boot lines, the password as # marks"
        "󰔂  TV room: a dark room, the password box on an old TV's screen")

known() { local s; for s in "${STYLES[@]}"; do [[ $s == "$1" ]] && return 0; done; return 1; }

current=""
read -r current 2>/dev/null <"$STYLE_FILE"
known "$current" || current=auto

set_style() {   # STYLE
    mkdir -p "${STYLE_FILE%/*}"
    printf '%s\n' "$1" >"$STYLE_FILE"
}

try_it() {
    sleep 0.4   # let the menu close first
    qs -c auch ipc call lock test >/dev/null
}

if [[ -n ${1:-} ]]; then
    known "$1" || { echo "usage: change-lockscreen.sh [$(IFS='|'; echo "${STYLES[*]}")]" >&2; exit 2; }
    set_style "$1"
    exit 0
fi

rows=()
for i in "${!STYLES[@]}"; do
    mark=""; [[ ${STYLES[i]} == "$current" ]] && mark="  · now"
    rows+=("${LABELS[i]}$mark")
done
rows+=("󰔟  Try the current look (5 s test lock)")

i=$(printf '%s\n' "${rows[@]}" | rofi -dmenu -i -no-custom -format i -p "Lock screen" \
        -mesg "Now: $current · picking one shows it for 5 s (your password unlocks it too)") || exit 0

if [[ $i =~ ^[0-9]+$ ]] && (( i < ${#STYLES[@]} )); then
    set_style "${STYLES[i]}"
    try_it
elif [[ $i == "${#STYLES[@]}" ]]; then
    try_it
fi
