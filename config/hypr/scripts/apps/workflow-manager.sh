#!/usr/bin/env bash
# workflow-manager.sh (Super+Alt+W): app groups. Pick one and it goes to its
# workspace and opens its apps, or focuses them when they're open already:
# coding (kitty and Code on 2), browsing (Zen on 1), gaming (Steam on 5,
# listed only when Steam is installed).

# no -e: bound to keys (see menu-shim.sh)
set -uo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/../lib/menu-shim.sh"

ZEN=app.zen_browser.zen
LBL_CODING=$'\U000F0169  Coding'     # nf-md-code-braces
LBL_BROWSING=$'\U000F059F  Browsing' # nf-md-web
LBL_GAMING=$'\U000F0E5F  Gaming'     # nf-md-controller

open_class() {   # CLASS-REGEX: the address of an open window, if any
    hyprctl clients -j 2>/dev/null | jq -r --arg c "$1" '[.[] | select(.class | test($c; "i"))][0].address // empty'
}

# CLASS-REGEX COMMAND...: focus it when open, else start it
app() {
    local re=$1 addr; shift
    addr=$(open_class "$re")
    if [[ $addr =~ ^0x[0-9a-f]+$ ]]; then
        hyprctl dispatch "hl.dsp.focus({ window = \"address:$addr\" })" >/dev/null
    else
        setsid -f "$@" >/dev/null 2>&1 </dev/null
    fi
}

go() { hyprctl dispatch "hl.dsp.focus({ workspace = $1 })" >/dev/null; }

rows=("$LBL_CODING" "$LBL_BROWSING")
command -v steam >/dev/null && rows+=("$LBL_GAMING")

choice=$(printf '%s\n' "${rows[@]}" | rofi -dmenu -i -no-custom -p "App group")
case "$choice" in
    "$LBL_CODING")
        go 2
        app '^kitty$' kitty
        sleep 0.5
        app '^code(-oss)?$' code ;;
    "$LBL_BROWSING")
        go 1
        app '^(zen|app\.zen_browser\.zen)$' flatpak run "$ZEN" ;;
    "$LBL_GAMING")
        go 5
        app '^steam$' steam ;;
esac
