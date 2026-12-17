#!/usr/bin/env bash
# clip.sh: what the shell's clipboard (Super+V) runs on its entries. Entries
# are cliphist IDs; pins are lines of ~/.cache/cliphist_favorites (base64),
# counted from 1.
#
#   clip.sh copy ID [--paste]       copy an entry; --paste also pastes it
#   clip.sh copy-pin N [--paste]    the same for pin N
#   clip.sh pin ID                  pin a text entry
#   clip.sh delete ID...            delete entries from the history
#   clip.sh copy-many ID... [--paste]  copy the texts of several entries as one,
#                                   a line each (in the order given)
#   clip.sh copy-pins N... [--paste]   the same for pins
#   clip.sh unpin N...              remove pins (several at once too)
#   clip.sh text ID                 print an entry's whole text (the preview pane)
#   clip.sh ocr ID                  copy the text read from an image entry
#   clip.sh qr ID                   copy what the QR code in an image entry says
#   clip.sh paste                   only the Ctrl+V (the snippets' Shift+Enter)
#   clip.sh thumbs                  the image entries decoded into $TMP, once:
#                                   "ID<TAB>PATH" lines (the card's thumbnails)
#
# --paste: Ctrl+V into the window you came from, except the apps listed in
# ~/.cache/ignore.paste (terminals, where a pasted newline would run).

# no -e: bound to clicks (see menu-shim.sh)
set -uo pipefail

PINS="$HOME/.cache/cliphist_favorites"
IGNORE="$HOME/.cache/ignore.paste"
TMP="${XDG_RUNTIME_DIR:-/tmp}/cliphist"

notify() { notify-send -a "Clipboard" -u low -t 1500 "󰅇  Clipboard" "$1"; }
# OTP seeds and Wi-Fi passwords are copied as sensitive, so the history skips them
copy_text() {
    if [[ $1 =~ ^(otpauth(-migration)?://|WIFI:) ]]; then
        printf '%s' "$1" | wl-copy --sensitive
    else
        printf '%s' "$1" | wl-copy
    fi
}
is_id()  { [[ ${1:-} =~ ^[0-9]+$ ]]; }

paste() {
    command -v wtype >/dev/null || return 0
    if [[ ! -e $IGNORE ]]; then
        mkdir -p "${IGNORE%/*}"
        printf '%s\n' kitty org.kde.konsole terminator XTerm Alacritty xterm-256color >"$IGNORE"
    fi
    sleep 0.3
    local class
    class=$(hyprctl -j activewindow 2>/dev/null | jq -r '.initialClass // empty')
    [[ -n $class ]] && grep -Fxq -- "$class" "$IGNORE" && return 0
    wtype -M ctrl v -m ctrl
}

# image ID → a decoded copy in $TMP, path on stdout
image() {
    mkdir -p "$TMP"
    local out="$TMP/scan-$1"
    cliphist decode "$1" >"$out" 2>/dev/null && [[ -s $out ]] && printf '%s' "$out" && return
    rm -f -- "$out"; return 1
}

# every image entry as ID<TAB>PATH, decoded when not yet; copies of entries
# no longer listed are removed (only our own ID.ext files: scans live here too)
thumbs() {
    local line id f re='^([0-9]+)'$'\t''\[\[ binary data .*[^a-z](png|jpe?g|bmp|gif) [0-9]+x[0-9]+ \]\]$'
    local -A live=()
    mkdir -p "$TMP"
    while IFS= read -r line; do
        [[ $line =~ $re ]] || continue
        id=${BASH_REMATCH[1]} f="$TMP/$id.${BASH_REMATCH[2]}"
        if [[ ! -s $f ]]; then
            cliphist decode "$id" >"$f.part" 2>/dev/null && [[ -s $f.part ]] && mv -f -- "$f.part" "$f" || { rm -f -- "$f.part"; continue; }
        fi
        live[$f]=1
        printf '%s\t%s\n' "$id" "$f"
    done < <(cliphist list 2>/dev/null)
    for f in "$TMP"/*; do
        [[ ${f##*/} =~ ^[0-9]+\.(png|jpe?g|bmp|gif)$ && -f $f && -z ${live[$f]:-} ]] && rm -f -- "$f"
    done
}

cmd=${1:-}; arg=${2:-}; flag=${3:-}
case $cmd in
    paste)
        paste ;;
    thumbs)
        thumbs ;;
    copy)
        is_id "$arg" || exit 2
        cliphist decode "$arg" | wl-copy || { notify "Couldn't copy that entry"; exit 1; }
        [[ $flag == --paste ]] && paste ;;
    copy-pin)
        is_id "$arg" || exit 2
        line=$(sed -n "${arg}p" "$PINS" 2>/dev/null)
        [[ -n $line ]] || { notify "That pin is gone"; exit 1; }
        base64 -d <<<"$line" | wl-copy
        [[ $flag == --paste ]] && paste ;;
    pin)
        is_id "$arg" || exit 2
        enc=$(cliphist decode "$arg" | base64 -w 0)
        [[ -n $enc ]] || exit 1
        mkdir -p "${PINS%/*}"; touch "$PINS"
        grep -Fxq -- "$enc" "$PINS" || printf '%s\n' "$enc" >>"$PINS" ;;
    unpin)
        shift
        expr=""
        for n in "$@"; do is_id "$n" && (( n > 0 )) && expr+="${n}d;"; done
        [[ -n $expr ]] || exit 2
        sed -i "$expr" "$PINS" ;;
    copy-pins)
        shift
        paste_too=0 out="" n=0
        for p in "$@"; do
            [[ $p == --paste ]] && { paste_too=1; continue; }
            is_id "$p" || continue
            line=$(sed -n "${p}p" "$PINS" 2>/dev/null)
            [[ -n $line ]] || continue
            out+="${out:+$'\n'}$(base64 -d <<<"$line")"; n=$((n + 1))
        done
        (( n > 0 )) || { notify "Nothing to copy"; exit 1; }
        copy_text "$out"
        (( paste_too )) && paste
        notify "$n pins copied as one" ;;
    delete)
        shift
        for id in "$@"; do
            # and its thumbnail
            is_id "$id" && printf '%s\t\n' "$id" | cliphist delete && rm -f -- "$TMP/$id".*
        done ;;
    copy-many)
        shift
        paste_too=0 out="" n=0
        for id in "$@"; do
            [[ $id == --paste ]] && { paste_too=1; continue; }
            is_id "$id" || continue
            t=$(cliphist decode "$id" 2>/dev/null) || continue
            out+="${out:+$'\n'}$t"; n=$((n + 1))
        done
        (( n > 0 )) || { notify "Nothing to copy"; exit 1; }
        copy_text "$out"
        (( paste_too )) && paste
        notify "$n entries copied as one" ;;
    text)
        is_id "$arg" || exit 2
        cliphist decode "$arg" 2>/dev/null | head -c 200000 ;;

    ocr)
        is_id "$arg" || exit 2
        command -v tesseract >/dev/null || { notify "tesseract is missing (pacman -S tesseract tesseract-data-eng)"; exit 1; }
        f=$(image "$arg") || { notify "Couldn't read that image"; exit 1; }
        text=$(tesseract --psm 6 --oem 3 -l eng "$f" stdout 2>/dev/null); rm -f "$f"
        if [[ -n ${text//[[:space:]]/} ]]; then
            copy_text "$text"
            notify "Text copied: ${#text} characters"
        else
            notify "No text found in the image"
        fi ;;
    qr)
        is_id "$arg" || exit 2
        command -v zbarimg >/dev/null || { notify "zbarimg is missing (pacman -S zbar)"; exit 1; }
        f=$(image "$arg") || { notify "Couldn't read that image"; exit 1; }
        text=$(zbarimg --quiet --raw "$f" 2>/dev/null); rm -f "$f"
        if [[ -n $text ]]; then
            copy_text "$text"
            notify "QR code copied: ${#text} characters"
        else
            notify "No QR code found in the image"
        fi ;;
    *)
        sed -n '2,/^$/s/^# \{0,1\}//p' "$0" >&2; exit 2 ;;
esac
