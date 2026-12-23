#!/usr/bin/env bash
# Sticky notes: markdown files in ~/Documents/sticky-notes, a menu, and
# pinned notes as floating kitty windows (rules in hyprland.lua).
#   notes-menu.sh               the menu
#   notes-menu.sh new           quick capture
#   notes-menu.sh pin FILE      a sticky window
#   notes-menu.sh --list        JSON lines { path, time, text } (Notes.qml)
#   notes-menu.sh --status      one JSON line for the tools
# A note: "# Title", a blank line, the words. Delete trashes it.

# no -e (see menu-shim.sh)
set -uo pipefail

source "$(dirname -- "${BASH_SOURCE[0]}")/../lib/menu-shim.sh"

NOTES_DIR="${AUCH_NOTES_DIR:-$HOME/Documents/sticky-notes}"
SLOTS=3        # sticky windows take positions 1..SLOTS (hyprland.lua); more share the last

mkdir -p "$NOTES_DIR"

# ── helpers ─────────────────────────────────────────────────────────────────
esc()     { sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g'; }   # Pango
notify()  { notify-send -a "Notes" -u low -t 1500 "󰎞  Notes" "$1"; }
emit()    { jq -cn --arg text "$1" --arg class "$2" --arg tooltip "$3" --arg summary "${4:-}" \
                '{text: $text, class: $class, alt: $class, tooltip: $tooltip, summary: $summary}'; }
refresh() { "$HOME/.config/hypr/scripts/shell/auch-shell.sh" refresh notes >/dev/null 2>&1 || true; }   # the bar's notes count, now

# rows on stdin; prints the picked index, fails on Esc
pick() { rofi -dmenu -i -no-custom -format i -p "$1" -mesg "$2"; }

# newest first (our timestamp names: ls is safe)
notes()    { ls -1t "$NOTES_DIR"/*.md 2>/dev/null; }
title_of() { sed -n '/[^[:space:]]/{s/^[[:space:]]*#*[[:space:]]*//;p;q}' "$1"; }
age_of() {
    local s=$(( $(date +%s) - $(stat -c %Y "$1") ))
    if   (( s < 3600 ));  then echo "$((s / 60))m"
    elif (( s < 86400 )); then echo "$((s / 3600))h"
    else                       echo "$((s / 86400))d"; fi
}

# sticky windows: kitty, title "note:<file>", class sticky-note-<slot>
sticky_titles() { hyprctl clients -j 2>/dev/null | jq -r '.[] | select(.class | startswith("sticky-note-")) | .title'; }
free_slot() {
    local used s
    used=$(hyprctl clients -j 2>/dev/null | jq -r '.[].class')
    for (( s = 1; s <= SLOTS; s++ )); do
        grep -qx "sticky-note-$s" <<<"$used" || { echo "$s"; return; }
    done
    echo "$SLOTS"
}

# ── actions ─────────────────────────────────────────────────────────────────
pin() {
    local f=$1 name addr
    [[ -f $f ]] || { notify "No such note: $f"; return 1; }
    name=$(basename "$f")
    # on screen already: focus it by address
    addr=$(hyprctl clients -j 2>/dev/null | jq -r --arg t "note:$name" '.[] | select(.title == $t) | .address' | head -n1)
    if [[ -n $addr ]]; then
        hyprctl dispatch "hl.dsp.focus({ window = \"address:$addr\" })" >/dev/null
        return
    fi
    setsid -f kitty --class "sticky-note-$(free_slot)" --title "note:$name" \
        -o font_size=10 -o window_padding_width=8 -o confirm_os_window_close=0 \
        nano --modernbindings --zero --softwrap --mouse --autoindent "$f" >/dev/null 2>&1
}

new_note() {   # prints the new file's path
    local title text f stamp n=1
    # a title and words, both needed
    title=$(rofi -dmenu -p "Title" -mesg "A new note: its title first, then Enter." </dev/null) || return 1
    title=$(printf '%s' "$title" | tr -s '[:space:]' ' ' | sed 's/^ //; s/ $//')
    [[ -n $title ]] || { notify "A note needs a title"; return 1; }
    text=$(rofi -dmenu -p "Note" -mesg "$(printf '%s' "$title" | esc): one line, Enter saves it. Pin it from the notes menu to write more." \
               </dev/null) || return 1
    [[ -n ${text//[[:space:]]/} ]] || { notify "A note needs some words"; return 1; }
    stamp=$(date +%Y-%m-%d_%H-%M-%S); f="$NOTES_DIR/$stamp.md"
    while [[ -e $f ]]; do n=$((n + 1)); f="$NOTES_DIR/$stamp-$n.md"; done
    printf '# %s\n\n%s\n' "$title" "$text" > "$f"
    refresh
    notify "Saved: $title"
    echo "$f"
}

menu_note() {
    local f=$1 i
    while [[ -f $f ]]; do
        i=$(printf '%s\n' "󰁍  Back" "󰐃  Pin to screen" "󰏫  Edit in a terminal" "󰆏  Copy" "󰩹  Delete (moves it to the trash)" |
            pick "Note" "$(head -n 14 "$f" | esc)") || return
        case $i in
            0) return ;;
            1) pin "$f"; exit 0 ;;
            2) setsid -f kitty --title "note:$(basename "$f")" nano --modernbindings --softwrap "$f" >/dev/null 2>&1; exit 0 ;;
            3) wl-copy < "$f" && notify "Copied to the clipboard" ;;
            4) gio trash "$f" && { refresh; notify "Moved to the trash"; return; } ;;
        esac
    done
}

menu_main() {
    local i files=() rows=() f t on_screen mark
    while :; do
        mapfile -t files < <(notes)
        on_screen=$(sticky_titles)
        rows=()
        for f in "${files[@]}"; do
            t=$(title_of "$f")
            mark=""; grep -qxF "note:$(basename "$f")" <<<"$on_screen" && mark="  󰐃"
            rows+=("$(printf '󰎞  %s  · %s%s' "${t:-(empty)}" "$(age_of "$f")" "$mark")")
        done
        # `if`, not `&&`, under pipefail
        i=$( { echo "󰎜  New note"; if (( ${#rows[@]} )); then printf '%s\n' "${rows[@]}"; fi; } |
             pick "Notes" "${#files[@]} in ${NOTES_DIR/#"$HOME"/\~} · 󰐃 = pinned on screen") || return
        if (( i == 0 )); then new_note >/dev/null; else menu_note "${files[i-1]}"; fi
    done
}

status() {
    local files=() f tip
    mapfile -t files < <(notes)
    tip="<b>Notes</b> · ${#files[@]}"
    for f in "${files[@]:0:6}"; do tip+=$'\n'"• $(title_of "$f" | cut -c1-60 | esc)"; done
    (( ${#files[@]} > 6 )) && tip+=$'\n'"… and $(( ${#files[@]} - 6 )) more"
    tip+=$'\n\n'"<i>Click: notes · Right-click: new note</i>"
    if (( ${#files[@]} )); then
        emit "󰎞 ${#files[@]}" some "$tip" \
            "${#files[@]} note$( (( ${#files[@]} > 1 )) && echo s) · newest: $(title_of "${files[0]}" | cut -c1-28)"
    else
        emit "󰎚" none "$tip" "no notes yet"
    fi
}

list() {
    local f
    notes | head -n 200 | while IFS= read -r f; do
        jq -cn --arg path "$f" --arg time "$(stat -c %Y -- "$f")" --rawfile text "$f" \
            '{path: $path, time: ($time | tonumber), text: $text}'
    done
}

# ── main ────────────────────────────────────────────────────────────────────
case ${1:-} in
    --status) status; exit 0 ;;
    --list)   list; exit 0 ;;
    pin)      pin "${2:?usage: ${0##*/} pin FILE}"; exit ;;
esac

# a second click closes rofi's menu
if pgrep -u "$USER" -x rofi >/dev/null; then
    pkill -u "$USER" -x rofi
    exit 0
fi

case ${1:-} in
    new) new_note >/dev/null ;;
    "")  menu_main ;;
    *)   echo "usage: ${0##*/} [new | pin FILE | --list | --status]" >&2; exit 2 ;;
esac
