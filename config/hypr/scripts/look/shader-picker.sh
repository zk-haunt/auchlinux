#!/usr/bin/env bash
# shader-picker.sh: the screen shaders (grayscale, invert, paper, off), set with
# `hyprctl eval` (a Lua config refuses `keyword`). One at a time: the control
# centre's flashbang, greyscale, invert and paper toggles are the same kind.

# no -e: bound to keys (see menu-shim.sh)
set -uo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/../lib/menu-shim.sh"

SHADER_DIR="$HOME/.config/hypr/shaders"

LBL_GRAY=$'\U0001F39E\UFE0F  Grayscale'
LBL_INVERT=$'\U0001F47D  Invert Colors'
LBL_PAPER=$'\U0001F4D6  Paper (for reading)'
LBL_OFF=$'\U0001F3AF  Disable Shaders'

# a Lua "string" (not [[...]]: the off value is the literal [[EMPTY]])
lua_str() {
    local v="$1"
    v="${v//\\/\\\\}"   # backslashes first
    v="${v//\"/\\\"}"     # then double quotes
    printf '"%s"' "$v"
}

apply_shader() {
    local path="$1" name="$2"
    local out
    if out="$(hyprctl eval "hl.config({ decoration = { screen_shader = $(lua_str "$path") } })" 2>&1)" \
       && [[ "$out" != *rror* ]]; then
        notify-send -u low "Shaders" "$name"
    else
        notify-send -u critical "Shaders: failed to apply $name" "${out:-hyprctl eval failed}"
        return 1
    fi
}

now=$(hyprctl getoption decoration:screen_shader -j 2>/dev/null | jq -r '.str // empty' 2>/dev/null)
mark() { [[ $now == "$1" ]] && printf '  · now'; }
options="${LBL_GRAY}$(mark "$SHADER_DIR/grayscale.frag")
${LBL_INVERT}$(mark "$SHADER_DIR/invert.frag")
${LBL_PAPER}$(mark "$SHADER_DIR/paper.frag")
${LBL_OFF}"

choice="$(printf '%s\n' "$options" | rofi -dmenu -i -no-custom -p "Screen Shaders")"
choice=${choice%  · now}
[[ -z "$choice" ]] && exit 0

case "$choice" in
  "$LBL_GRAY")   apply_shader "$SHADER_DIR/grayscale.frag" "Grayscale applied" ;;
  "$LBL_INVERT") apply_shader "$SHADER_DIR/invert.frag"    "Invert Colors applied" ;;
  "$LBL_PAPER")  apply_shader "$SHADER_DIR/paper.frag"     "Paper applied" ;;
  "$LBL_OFF")    apply_shader "[[EMPTY]]"                  "Shaders disabled" ;;
  *)
    notify-send -u critical "Shaders" "Unrecognised menu choice: $choice"
    exit 1
    ;;
esac
