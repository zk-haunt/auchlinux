#!/usr/bin/env bash
# A picture behind the terminal (kitty), blurred, and not the wallpaper:
# Settings → Terminal → Background.
#
#   term-bg.sh --json          { on, picture, image, dim, blur }
#   term-bg.sh set PICTURE     use PICTURE (a video's still is used for a video)
#   term-bg.sh shuffle         a random wallpaper, never the one on the desktop
#   term-bg.sh off             the terminal's plain colour again
#   term-bg.sh dim PERCENT     how much the terminal's colour covers it (0-90)
#   term-bg.sh blur soft|strong|none
#   term-bg.sh corner PICTURE [ROWS]   a picture in the bottom-right corner
#   term-bg.sh corner off              (zsh/conf.d/70-kitty-corner.zsh draws it)
#   term-bg.sh corner-size ROWS
#
# The picture is blurred small once (~/.cache/auch/term-bg-*.png) and kitty draws it under the text, with its
# background colour over it (`dim`). kitty.conf reads ~/.local/state/auch/kitty-bg.conf (outside ~/.config,
# which a deploy rewrites); every open kitty reloads (SIGUSR1).
#
# Corner picture: a PNG copy (~/.cache/auch/term-corner-*.png) plus ~/.local/state/auch/term-corner (image=,
# source=, rows=), reread by every open zsh at its next prompt.
#
# Every command prints one JSON line {ok, msg}, except --json.

set -uo pipefail

STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/auch"
CACHE="${XDG_CACHE_HOME:-$HOME/.cache}/auch"
CONF="$STATE_DIR/kitty-bg.conf"
SAVED="$STATE_DIR/term-bg"     # picture=, dim=, blur= lines
mkdir -p "$STATE_DIR" "$CACHE"

DIR="${AUCH_WALLPAPER_DIR:-$(jq -r '.wallpaperDir // empty' "$STATE_DIR"/../quickshell/by-shell/*/settings.json 2>/dev/null | head -n1 || true)}"
DIR="${DIR:-$HOME/Pictures/wallpapers}"

reply() { jq -cn --argjson ok "$1" --arg msg "$2" '{ok: $ok, msg: $msg}'; }

# saved KEY DEFAULT
saved() {
    local v
    v=$(sed -n "s/^$1=//p" "$SAVED" 2>/dev/null | tail -n1)
    printf '%s' "${v:-$2}"
}

save() {   # KEY VALUE
    { grep -v "^$1=" "$SAVED" 2>/dev/null; printf '%s=%s\n' "$1" "$2"; } >"$SAVED.new" && mv "$SAVED.new" "$SAVED"
}

# A video wallpaper's still (wall-menu.sh makes them, named by the path's md5).
still() {
    case ${1,,} in
        *.mp4|*.webm|*.mkv|*.mov) printf '%s/video-frames/%s.jpg' "$CACHE" "$(printf '%s' "$1" | md5sum | cut -d' ' -f1)" ;;
        *) printf '%s' "$1" ;;
    esac
}

# kitty's lines, then every open kitty reloads its config
write_conf() {   # IMAGE (empty: off)
    if [[ -z $1 ]]; then
        : >"$CONF"
    else
        local dim
        dim=$(saved dim 55)
        cat >"$CONF" <<EOF
# term-bg.sh writes this (Settings → Terminal → Background)
background_image        $1
background_image_layout cscaled
background_image_linear yes
background_tint         $(awk -v d="$dim" 'BEGIN { printf "%.2f", d / 100 }')
background_tint_gaps    1
EOF
    fi
    pkill -USR1 -x kitty 2>/dev/null || true
}

# Blur PICTURE into a new image and point kitty at it. A new name each time:
# kitty only reads the file again when the path changes.
build() {   # PICTURE
    local src out blur sigma
    src=$(still "$1")
    [[ -r $src ]] || { reply false "Can't read $(basename -- "$1")"; return 1; }
    blur=$(saved blur soft)
    case $blur in strong) sigma=16 ;; none) sigma=0 ;; *) sigma=7 ;; esac
    out="$CACHE/term-bg-$(date +%s%N | cut -c1-13).png"
    # small first: the blur is cheap then, and kitty scales it smoothly to fill
    if ! magick -limit memory 256MiB -limit map 512MiB "${src}[0]" -auto-orient \
            -resize '1400x1400>' \
            $( ((sigma)) && echo "-blur 0x$sigma") -strip "$out" 2>/dev/null; then
        rm -f -- "$out"
        reply false "Couldn't make the picture"
        return 1
    fi
    find "$CACHE" -maxdepth 1 -name 'term-bg-*.png' ! -path "$out" -delete 2>/dev/null
    save picture "$1"
    write_conf "$out"
    reply true "Behind the terminal: $(basename -- "$1")"
}

current_image() { sed -n 's/^background_image  *//p' "$CONF" 2>/dev/null; }

CORNER="$STATE_DIR/term-corner"
corner_get() { sed -n "s/^$1=//p" "$CORNER" 2>/dev/null | tail -n1; }

# PICTURE ROWS: a PNG copy at most 600 px, then the state the shells read
corner_set() {
    local out rows=${2:-$(corner_get rows)}
    [[ -r $1 ]] || { reply false "Can't read $(basename -- "$1")"; return 1; }
    [[ $rows =~ ^[0-9]+$ ]] || rows=14
    out="$CACHE/term-corner-$(date +%s%N | cut -c1-13).png"
    if ! magick -limit memory 256MiB -limit map 512MiB "$1[0]" -auto-orient -resize '600x600>' -strip "$out" 2>/dev/null; then
        rm -f -- "$out"
        reply false "Couldn't use that picture"
        return 1
    fi
    find "$CACHE" -maxdepth 1 -name 'term-corner-*.png' ! -path "$out" -delete 2>/dev/null
    printf 'image=%s\nsource=%s\nrows=%s\n' "$out" "$1" "$rows" >"$CORNER.new" && mv "$CORNER.new" "$CORNER"
    reply true "In the corner: $(basename -- "$1")"
}

case ${1:-} in
    --json)
        img=$(current_image)
        [[ -n $img && -r $img ]] && on=true || on=false
        jq -cn --argjson on "$on" --arg picture "$(saved picture '')" --arg image "$img" \
            --argjson dim "$(saved dim 55)" --arg blur "$(saved blur soft)" \
            --arg corner "$( [[ -r $(corner_get image) ]] && corner_get source)" --arg rows "$(corner_get rows)" \
            '{on: $on, picture: $picture, image: $image, dim: $dim, blur: $blur,
              corner: $corner, cornerRows: (($rows | tonumber?) // 14)}' ;;
    corner)
        if [[ ${2:-} == off ]]; then
            rows=$(corner_get rows)
            printf 'rows=%s\n' "${rows:-14}" >"$CORNER"
            find "$CACHE" -maxdepth 1 -name 'term-corner-*.png' -delete 2>/dev/null
            reply true "No corner picture"
        else
            [[ -n ${2:-} ]] || { reply false "No picture given"; exit 0; }
            corner_set "$2" "${3:-}"
        fi ;;
    corner-size)
        [[ ${2:-} =~ ^[0-9]+$ ]] && (( $2 >= 4 && $2 <= 40 )) || { reply false "Rows are 4 to 40"; exit 0; }
        img=$(corner_get image) src=$(corner_get source)
        printf 'image=%s\nsource=%s\nrows=%s\n' "$img" "$src" "$2" >"$CORNER"
        reply true "Corner picture: $2 rows" ;;
    set)
        [[ -n ${2:-} ]] || { reply false "No picture given"; exit 0; }
        build "$2" ;;
    shuffle)
        wall=$(cat "$HOME/.cache/current_wallpaper" 2>/dev/null)
        last=$(saved picture '')
        # pictures only, and never the downloads from the anime sites
        pick=$(find "$DIR" -maxdepth 2 -type f \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' \) \
                 ! -path "$DIR/anime/*" ! -path "$DIR/booru/*" 2>/dev/null |
               grep -vxF -e "$wall" -e "$last" | shuf -n1)
        [[ -n $pick ]] || { reply false "No pictures in $DIR"; exit 0; }
        build "$pick" ;;
    off)
        write_conf ""
        reply true "The terminal's plain colour again" ;;
    dim)
        [[ ${2:-} =~ ^[0-9]+$ ]] && (( $2 <= 90 )) || { reply false "Dim is 0 to 90"; exit 0; }
        save dim "$2"
        img=$(current_image)
        [[ -n $img ]] && write_conf "$img"
        reply true "Dim: $2%" ;;
    blur)
        [[ ${2:-} =~ ^(soft|strong|none)$ ]] || { reply false "Blur is soft, strong or none"; exit 0; }
        save blur "$2"
        pic=$(saved picture '')
        if [[ -n $(current_image) && -n $pic ]]; then build "$pic"; else reply true "Blur: $2"; fi ;;
    *)
        sed -n '2,13p' "$0" | sed 's/^# \{0,1\}//'
        exit 2 ;;
esac
