#!/usr/bin/env bash
# screenshot.sh: screenshots with grim and slurp, satty to mark up, the
# clipboard and a notification (both shells: Eclipse's capture menu too).
#
#   screenshot.sh [-d SECONDS] MODE   after a delay (before the area is picked)
#
#   p   all outputs            s   select area
#   sf  select area (frozen)   m   focused monitor
#   w   the window in focus, no clicking (Alt+Print, as on Windows), its
#       corners rounded as Hyprland rounds them
#   c   select area (frozen) → the clipboard only, not saved
#   sc  select area → its text to the clipboard (OCR, tesseract)
#   sq  select area → what its QR code says, to the clipboard (zbar)
#   lens  select area → searched with Google Lens (see lens_search)
#   from FILE MODE   the shell's screen picker (Super+Shift+A, Super+O, Super+Q;
#                    capture/RegionOverlay.qml) has already cut the picture out
#                    of the frozen screen: MODE is lens, sc, sq, copy (to the
#                    clipboard) or s (copy, mark up, save). Only files in its
#                    own folder are taken, and they are deleted after.
#
# SCREENSHOT_SOUND=0 leaves out the shutter sound; SCREENSHOT_OCR_LANG is
# tesseract's language list (eng; e.g. eng+spa with tesseract-data-spa).
set -uo pipefail

delay=0
if [[ ${1:-} == -d ]]; then
    [[ ${2:-} =~ ^[0-9]{1,2}$ ]] && delay=$2
    shift 2 2>/dev/null || shift
fi

# Settings → Services → Save paths (screenshotDir), else ~/Pictures/Screenshots
save_dir=$(jq -r '.screenshotDir // empty' "${XDG_STATE_HOME:-$HOME/.local/state}"/quickshell/by-shell/*/settings.json 2>/dev/null | head -n1 || true)
save_dir="${save_dir:-${XDG_PICTURES_DIR:-$HOME/Pictures}/Screenshots}"
mkdir -p "$save_dir"
save_file="$save_dir/$(date +'%y%m%d_%Hh%Mm%Ss')_screenshot.png"
temp="${XDG_RUNTIME_DIR:-/tmp}/screenshot_$$.png"

have()   { command -v "$1" &>/dev/null; }
notify() { notify-send -a "Screenshot" "$@"; }
wait_delay() { (( delay )) && sleep "$delay"; return 0; }
shutter() {
    [[ ${SCREENSHOT_SOUND:-1} == 0 ]] && return
    local snd=/usr/share/sounds/freedesktop/stereo/screen-capture.oga
    [[ -f $snd ]] || return
    if have pw-play; then pw-play "$snd" &>/dev/null &
    elif have paplay; then paplay "$snd" &>/dev/null & fi
}

# the window's corners cut round, as Hyprland draws them (ImageMagick)
round_corners() {   # PNG WIDTH HEIGHT
    local r cmd=magick
    r=$(hyprctl getoption decoration:rounding -j 2>/dev/null | jq -r '.int // 0')
    [[ $r =~ ^[0-9]+$ ]] && (( r > 0 )) || return 0
    have magick || cmd=convert
    have "$cmd" || return 0
    "$cmd" "$1" \( +clone -alpha extract -fill black -colorize 100 -fill white \
        -draw "roundrectangle 0,0 $(($2 - 1)),$(($3 - 1)) $r,$r" \) \
        -alpha off -compose CopyOpacity -composite "PNG32:$1" 2>/dev/null || true
}

# a picture to the clipboard, and the shell's preview card (capture/SnipCard.qml:
# Copy, Save, Edit, Text and Lens; kept half an hour); without the shell, a
# notification. The file is moved or deleted.
snip() {   # PNG
    wl-copy < "$1"
    local keep="${XDG_RUNTIME_DIR:-/tmp}/auch-snips" kept
    mkdir -p -m 700 "$keep" && find "$keep" -maxdepth 1 -name 'snip-*.png' -mmin +30 -delete 2>/dev/null
    kept="$keep/snip-$(date +%s%N).png"
    if mv -f -- "$1" "$kept" 2>/dev/null && qs -c auch ipc call bar snip "$kept" >/dev/null 2>&1; then
        return 0
    fi
    rm -f -- "$1" "$kept"
    notify -i document-scan "Copied to the clipboard"
}
# A one-time-password seed (otpauth://) or a Wi-Fi password (WIFI:) is copied
# as sensitive, so clipboard history (clip-watch.sh) skips it.
copy_text() {
    if [[ $1 =~ ^(otpauth(-migration)?://|WIFI:) ]]; then
        printf '%s' "$1" | wl-copy --sensitive
    else
        printf '%s' "$1" | wl-copy
    fi
}

# the screen frozen while selecting: hyprpicker's still overlay
freeze_pid=""
freeze_on()  { have hyprpicker && { hyprpicker -r -z & freeze_pid=$!; sleep 0.2; }; }
freeze_off() { [ -n "$freeze_pid" ] && kill "$freeze_pid" 2>/dev/null; }

focused_monitor() { hyprctl monitors -j 2>/dev/null | jq -r '.[] | select(.focused==true) | .name'; }

# Marked up in satty, then saved; just saved without it. Its settings are
# all here (no config/satty): the desktop's mono font for text, the block
# highlighter; the colours are satty's own.
annotate_and_save() {
    if have satty; then
        satty -f "$temp" -o "$save_file" --copy-command wl-copy \
            --font-family "JetBrainsMono Nerd Font" --font-style Regular --primary-highlighter block
    else
        cp "$temp" "$save_file"
    fi
}

# an area, or a click on a window: every visible window's box goes to slurp
select_region() {
    local vis
    vis=$(hyprctl monitors -j 2>/dev/null | jq '[.[].activeWorkspace.id]')
    hyprctl clients -j 2>/dev/null | jq -r --argjson vis "$vis" \
        '.[] | select(.hidden==false and .mapped==true and ((.workspace.id) as $w | $vis | index($w))) | "\(.at[0]),\(.at[1]) \(.size[0])x\(.size[1])"' \
        | slurp -d \
            -b "1e1e2e66" \
            -c "a6bbdaff" \
            -s "a6bbda33" \
            -B "89b4fa22"
}

# one repaint after slurp and hyprpicker exit, or their grey wash is in the shot
settle() { sleep 0.15; }

# lens: an area (the screen frozen) searched with Google Lens. The picture goes
# to Google's own upload (lens.google.com) and nowhere else, and isn't saved;
# the answer is a results page, which opens in the browser. If Google doesn't
# answer with one, the picture is put on the clipboard and Lens's own page
# opened to paste it into.
lens_offline() {   # offline mode on: said, and true
    [[ -e ${XDG_STATE_HOME:-$HOME/.local/state}/auch/offline ]] || return 1
    notify "Offline mode is on" "Google Lens needs to send the picture; turn offline mode off first."
}
lens_search() {   # PNG
    lens_offline && return 1
    have curl || { notify -u critical "curl is missing"; return 1; }
    local lang=${LANG%%[_.]*} url
    [[ $lang =~ ^[a-z]{2,3}$ ]] || lang=en
    notify -i system-search -t 3000 "Google Lens" "Sending the picture to Google…"
    url=$(curl -sS --max-time 25 -o /dev/null -w '%{redirect_url}' \
        -F "encoded_image=@$1;type=image/png" \
        "https://lens.google.com/v3/upload?hl=$lang&re=df&st=$(date +%s%3N)&ep=gsbubb" 2>/dev/null)
    if [[ $url == "https://www.google.com/search?"* || $url == "https://lens.google.com/"* ]]; then
        xdg-open "$url" >/dev/null 2>&1 &
    else
        wl-copy < "$1"
        xdg-open "https://lens.google.com/" >/dev/null 2>&1 &
        notify -u critical -i system-search "Google Lens didn't take it" "The picture is on the clipboard: paste it on the page that opened (Ctrl+V)."
    fi
}

# What a picture becomes: lens (searched with Google Lens), sc (its words, to
# the clipboard) or sq (what its QR code says). The file is deleted.
read_image() {   # sc|sq|lens PNG
    local text
    if [ "$1" = lens ]; then
        lens_search "$2"
        rm -f "$2"
        return
    fi
    if [ "$1" = sc ]; then
        have tesseract || { rm -f "$2"; notify -u critical "tesseract is missing (pacman -S tesseract tesseract-data-eng)"; return 1; }
        text=$(tesseract "$2" - -l "${SCREENSHOT_OCR_LANG:-eng}" 2>/dev/null)
    else
        have zbarimg || { rm -f "$2"; notify -u critical "zbarimg is missing (pacman -S zbar)"; return 1; }
        text=$(zbarimg --quiet --raw "$2" 2>/dev/null)
    fi
    rm -f "$2"
    if [ -z "${text//[[:space:]]/}" ]; then
        notify -i document-scan "$([ "$1" = sc ] && echo "No text found" || echo "No QR code found")"
    elif [ "$1" = sc ]; then
        copy_text "$text"
        notify -i document-scan "Text copied" "${#text} characters"
    else
        copy_text "$text"
        notify -i document-scan "QR code copied" "${#text} characters"
    fi
}

# sc / sq / lens by slurp: an area (the screen frozen) taken, then read.
read_area() {   # sc|sq|lens
    local geom
    freeze_on; geom=$(select_region); freeze_off; [ -z "$geom" ] && exit 0
    settle
    grim -g "$geom" "$temp" || { notify -u critical "Screenshot failed"; exit 1; }
    shutter
    read_image "$1" "$temp"
    exit $?
}

# from: the picture is the shell's own. Anywhere but its folder is refused,
# since the file is deleted afterwards.
from_file() {   # PNG MODE
    local img=${1:-} mode=${2:-}
    local dir="${XDG_RUNTIME_DIR:-/tmp}/auch-region"
    if [[ $img != "$dir"/*.png || $img == *..* || ! -f $img ]]; then
        notify -u critical "Screenshot failed"
        exit 1
    fi
    case "$mode" in
        lens|sc|sq) read_image "$mode" "$img"; exit $? ;;
        copy) snip "$img"; exit 0 ;;
        s) temp=$img ;;   # carries on below: copy, mark up in satty, save
        *) echo "from: lens|sc|sq|copy|s"; exit 1 ;;
    esac
}

[[ ${1:-} == from ]] || wait_delay
case "${1:-}" in
    p)  grim "$temp" ;;
    m)  mon=$(focused_monitor); [ -n "$mon" ] && grim -o "$mon" "$temp" || grim "$temp" ;;
    w)  geom=$(hyprctl activewindow -j 2>/dev/null | jq -r 'if (.at | type) == "array" then "\(.at[0]),\(.at[1]) \(.size[0])x\(.size[1])" else empty end')
        [ -z "$geom" ] && { notify "No window in focus"; exit 0; }
        size=${geom##* }
        grim -g "$geom" "$temp" && round_corners "$temp" "${size%x*}" "${size#*x}" ;;
    c)  freeze_on; geom=$(select_region); freeze_off; [ -z "$geom" ] && exit 0; settle
        grim -g "$geom" "$temp" || { notify -u critical "Screenshot failed"; exit 1; }
        shutter; snip "$temp"; exit 0 ;;
    s)  geom=$(select_region) || exit 0; [ -z "$geom" ] && exit 0; settle; grim -g "$geom" "$temp" ;;
    sf) freeze_on; geom=$(select_region); freeze_off; [ -z "$geom" ] && exit 0; settle; grim -g "$geom" "$temp" ;;
    lens)  lens_offline && exit 0; read_area "$1" ;;
    sc|sq) read_area "$1" ;;
    from) from_file "${2:-}" "${3:-}" ;;
    *)  echo "usage: $(basename "$0") [-d SECONDS] p|s|sf|m|w|c|sc|sq|lens|from FILE MODE"; exit 1 ;;
esac

[ -f "$temp" ] || { notify -u critical "Screenshot failed"; exit 1; }
shutter
wl-copy < "$temp"
annotate_and_save
[ -f "$save_file" ] && notify -i "$save_file" "Saved to $save_dir"
rm -f "$temp"
