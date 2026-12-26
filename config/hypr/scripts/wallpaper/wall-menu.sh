#!/usr/bin/env bash
# Wallpaper row of the hub dropdown (sec-picker.sh): thumbnail picker (Super+Shift+W), random, rotation.
#
#   wall-menu.sh            the menu
#   wall-menu.sh --status   one JSON line for the hub row
#   wall-menu.sh random     a random wallpaper
#   wall-menu.sh next       next picture of the rotation (what its timer runs):
#                           the schedule's pick for now, else the rotation's own; shuffled or in order
#   wall-menu.sh rotation   rotation and schedule as JSON: every ("30min", "" off),
#                           from ("all", "favourites", "list:NAME"), order ("shuffle", "order"),
#                           schedule ([{at: "07:00", from}]), plus on and now
#   wall-menu.sh rotation set JSON   save those and write the timer (Settings → Display → Wallpaper & colours)
#   wall-menu.sh apply FILE set FILE (what Super+Shift+W's glass strip runs)
#   wall-menu.sh screen NAME [FILE]  FILE on screen NAME only (hyprctl monitors name); without
#                           FILE, back to the main wallpaper. A screen with its own keeps it
#                           (colours stay the main one's) until all have their own, then
#                           setting one puts it on all. Kept in ~/.local/state/auch/wallpaper-screens
#   wall-menu.sh adopt FILE what another picker already put on screen (the eclipse style's):
#                           remembered and recoloured from, not set again
#   wall-menu.sh colours FILE        colours matugen could build a theme from, one hex a line, dominant first
#   wall-menu.sh colour FILE N       build FILE's theme from colour N (0-4) from now on; set FILE if not on screen
#   wall-menu.sh scheme [NAME]       print or set matugen's scheme style (tonal-spot, vibrant, expressive, ...)
#   wall-menu.sh targets [OFF...]    print or set what ignores the wallpaper's colours: any of
#                                    hyprland terminal gtk qt ("none": all follow); recoloured at once
#   wall-menu.sh mode [dark|light]   print or set the mode (the panels' Dark mode tile); a
#                                    NAME-day.jpg / NAME-night.jpg pair swaps to the mode's half
#   wall-menu.sh transition [TYPE]   print or set how a new wallpaper comes in: trace (default),
#                                    colonies, melt, peel, ripple, glitch, crt, pixelate, dissolve,
#                                    shatter, stripes, iris, blinds, circle, magic, duotone (drawn
#                                    by the shell: desktop/WallpaperFx.qml, wall-fx.py's maps);
#                                    awww's grow, fade, wipe, wave, outer, center, left, right,
#                                    top, bottom; random or none
#   wall-menu.sh preset [NAME|off]   print or set a ready-made colour scheme instead of the
#                                    wallpaper's: catppuccin, gruvbox, rosepine, nord, tokyonight,
#                                    everforest, dracula, kanagawa, onedark, solarized... and the
#                                    gemstones (57, `ls ~/.config/matugen/presets`, from
#                                    scripts/extras/make-colour-presets.py; Super+Ctrl+T previews),
#                                    or your own (below); off = the wallpaper's colours
#   wall-menu.sh make NAME HEX [STYLE]  your own scheme from one colour (Settings → Display →
#                                    Make your own), matugen STYLE, kept in ~/.local/share/auch/colour-presets
#   wall-menu.sh mine                your own schemes' names
#   wall-menu.sh forget NAME         delete one of yours (back to the wallpaper's colours if in use)
#   wall-menu.sh resume              does nothing now (the shell plays video itself); kept for older autostarts
#   wall-menu.sh frames              a still of every video wallpaper, for the picker
#   wall-menu.sh thumbs              a small picture of every wallpaper (~/.cache/auch/wall-thumbs)
#   wall-menu.sh choose              system file chooser for a picture or video (the picker's
#                                    Pick a file..., Ctrl+P); one outside the folder is copied
#                                    in; prints its path (the shell sets it)
#
# Videos (.mp4 .webm .mkv .mov) are wallpapers too: the shell plays them
# (desktop/VideoWallpaper.qml, qt6-multimedia), silent, looping, paused under
# fullscreen. A still of each (ffmpeg, ~/.cache/auch/video-frames, named by the
# md5 of its path) is what awww, the lock screen, the colours and the picker use.
#   wall-menu.sh solid '#RRGGBB'     a plain colour as the wallpaper (as an image)
#   wall-menu.sh effect KIND FILE    FILE with an effect, saved in the wallpaper folder's
#                                    effects/ and set; prints it. KIND: blur darken grayscale
#                                    sepia pixelate oil sketch posterize (picker's Effects row)
#   wall-menu.sh original FILE       set (and print) the picture an effect picture was made from
#
# With a dark/ or light/ folder in the wallpaper folder, random and the rotation
# keep to the mode's folder (else the rest of the folder).
#
# Applying: awww with the transition, path saved to ~/.cache/current_wallpaper, matugen
# rewriting every colour file (kitty, Quickshell, Hyprland, Yazi, GTK, Qt), kitty told
# to reload. State in ~/.local/state/auch/: wallpaper-colours (colour per wallpaper, first
# = dominant), matugen-scheme, theme-mode. Terminal colours (kitty, Yazi, fastfetch)
# stay dark in light mode: their templates take matugen's dark palette.
# Rotation is a systemd user timer written when turned on
# (~/.config/systemd/user/auch-wallrotate.{service,timer}) from
# ~/.local/state/auch/wallpaper-rotation.json. Pictures: all (as random), favourites
# (wallpaper-favourites, a path a line) or one of your lists (wallpaper-lists.json, {NAME: [paths]}).

# -u and pipefail, but NOT -e: bound to clicks; see menu-shim.sh.
set -uo pipefail
MENU_APP="Wallpaper"; MENU_ICON="󰸉"
source "${BASH_SOURCE[0]%/*}/../lib/menu-lib.sh"

# $AUCH_WALLPAPER_DIR, else Settings → Services → Save paths (wallpaperDir), else ~/Pictures/wallpapers
DIR="${AUCH_WALLPAPER_DIR:-$(jq -r '.wallpaperDir // empty' "${XDG_STATE_HOME:-$HOME/.local/state}"/quickshell/by-shell/*/settings.json 2>/dev/null | head -n1 || true)}"
DIR="${DIR:-$HOME/Pictures/wallpapers}"
STATE="$HOME/.cache/current_wallpaper"
UNITS="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
TIMER=auch-wallrotate.timer
SELF="$HOME/.config/hypr/scripts/wallpaper/wall-menu.sh"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/auch"
COLOURS="$STATE_DIR/wallpaper-colours"   # "N<tab>FILE" lines
SCHEME_FILE="$STATE_DIR/matugen-scheme"
# Settings → Display → Theme → "Wallpaper colours for": targets left out (hyprland terminal gtk qt, one a line); the shell always follows
TARGETS_OFF="$STATE_DIR/colour-targets-off"
MODE_FILE="$STATE_DIR/theme-mode"
SCHEMES=(tonal-spot vibrant expressive fidelity content rainbow fruit-salad neutral monochrome)
TRANSITION_FILE="$STATE_DIR/wallpaper-transition"
TRANSITIONS=(grow fade wipe wave outer center left right top bottom)
# drawn by the shell over awww's (desktop/WallpaperFx.qml); trace's maps come from wall-fx.py
SHELL_FX=(trace colonies melt peel ripple glitch crt pixelate dissolve shatter stripes iris blinds circle magic duotone)
SOLID_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/auch/solid"
PRESET_FILE="$STATE_DIR/colour-preset"
ROTATION_FILE="$STATE_DIR/wallpaper-rotation.json"
FAV_FILE="$STATE_DIR/wallpaper-favourites"
LISTS_FILE="$STATE_DIR/wallpaper-lists.json"
# your own schemes (`make`)
MINE="${XDG_DATA_HOME:-$HOME/.local/share}/auch/colour-presets"
PRESETS="${XDG_CONFIG_HOME:-$HOME/.config}/matugen/presets"
# effect pictures and their origins ("EFFECT_FILE<tab>ORIGINAL"; an effect on an effect keeps the first original)
EFFECTS=(blur darken grayscale sepia pixelate oil sketch posterize)
EFFECTS_DIR="$DIR/effects"
EFFECT_SOURCES="$STATE_DIR/wallpaper-effects"
# each screen's own wallpaper, {"NAME": "FILE"} (`screen`)
SCREENS_FILE="$STATE_DIR/wallpaper-screens"

# find depth: 2 levels of folders, anime/<site>/sfw|nsfw 4 (where the Anime tab and random wallpapers save)
FRAMES="${XDG_CACHE_HOME:-$HOME/.cache}/auch/video-frames"
# the pickers' 640 px thumbnails, named by the md5 of the path (a 4K PNG is slow to decode)
THUMBS="${XDG_CACHE_HOME:-$HOME/.cache}/auch/wall-thumbs"
walls()   {
    local -a vids=()
    can_play && vids=(-o -iname '*.mp4' -o -iname '*.webm' -o -iname '*.mkv' -o -iname '*.mov')
    find "$DIR" -maxdepth 4 \( -path "$DIR/anime/*" -o ! -path "$DIR/*/*/*" \) -type f \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' -o -iname '*.bmp' -o -iname '*.gif' "${vids[@]}" \) 2>/dev/null | sort
}
is_video() { [[ ${1,,} =~ \.(mp4|webm|mkv|mov)$ ]]; }
# the shell can play video (Qt) and ffmpeg can make its still
can_play() { [[ -d /usr/lib/qt6/qml/QtMultimedia ]] && command -v ffmpeg >/dev/null; }
# still FILE: itself, or a video's still (made once)
still() {
    is_video "$1" || { printf '%s\n' "$1"; return 0; }
    local out; out="$FRAMES/$(printf '%s' "$1" | md5sum | cut -d' ' -f1).jpg"
    if [[ ! -s $out ]]; then
        mkdir -p "$FRAMES"
        ffmpeg -loglevel error -y -ss 1 -i "$1" -frames:v 1 -vf "scale='min(1920,iw)':-2" "$out" </dev/null >/dev/null 2>&1 ||
            ffmpeg -loglevel error -y -i "$1" -frames:v 1 -vf "scale='min(1920,iw)':-2" "$out" </dev/null >/dev/null 2>&1
    fi
    [[ -s $out ]] && printf '%s\n' "$out"
}
# every wallpaper's thumbnail not made yet (one of these at a time)
# choose: GTK file chooser with preview; fails (1) when nothing was picked (says why unless Cancel)
choose_file() {
    local pick name base ext mime out n=2
    # (own warnings kept out: a stderr line is the failure reason)
    pick=$(python3 - 2>/dev/null <<'CHOOSER'
import os
import sys
import gi
from gi.repository import GLib
# window class for Hyprland's floating rule
GLib.set_prgname("auch-chooser")
gi.require_version("Gtk", "3.0")
gi.require_version("GdkPixbuf", "2.0")
from gi.repository import GdkPixbuf, Gtk

dialog = Gtk.FileChooserDialog(title="A wallpaper", action=Gtk.FileChooserAction.OPEN)
dialog.add_buttons("Cancel", Gtk.ResponseType.CANCEL, "Set", Gtk.ResponseType.ACCEPT)
dialog.set_default_response(Gtk.ResponseType.ACCEPT)
kinds = Gtk.FileFilter()
kinds.set_name("Pictures and videos")
for t in ("image/jpeg", "image/png", "image/webp", "image/bmp", "image/gif",
          "video/mp4", "video/webm", "video/x-matroska", "video/quicktime"):
    kinds.add_mime_type(t)
dialog.add_filter(kinds)
pictures = os.path.expanduser("~/Pictures")
dialog.set_current_folder(pictures if os.path.isdir(pictures) else os.path.expanduser("~"))

# the picture under the pointer or the keys, beside the list (none for a
# video or a folder)
preview = Gtk.Image()
preview.set_size_request(340, -1)
dialog.set_preview_widget(preview)


def update(chooser):
    try:
        preview.set_from_pixbuf(GdkPixbuf.Pixbuf.new_from_file_at_scale(chooser.get_preview_filename(), 320, 320, True))
        chooser.set_preview_widget_active(True)
    except Exception:
        chooser.set_preview_widget_active(False)


dialog.connect("update-preview", update)
if dialog.run() == Gtk.ResponseType.ACCEPT and dialog.get_filename():
    print(dialog.get_filename())
else:
    sys.exit(1)
CHOOSER
    ) || return 1
    [[ -f $pick ]] || { echo "That file isn't there any more" >&2; return 1; }
    name=${pick##*/}
    base=${name%.*}; ext=${name##*.}
    [[ $name == *.* ]] || base=$name ext=""
    # unknown extension: take the kind from the file's type
    if [[ ! ${ext,,} =~ ^(jpg|jpeg|png|webp|bmp|gif|mp4|webm|mkv|mov)$ ]]; then
        mime=$(file -b --mime-type -- "$pick" 2>/dev/null)
        case $mime in
            image/jpeg) ext=jpg ;; image/png) ext=png ;; image/webp) ext=webp ;;
            image/bmp | image/x-ms-bmp) ext=bmp ;; image/gif) ext=gif ;;
            video/mp4) ext=mp4 ;; video/webm) ext=webm ;; video/x-matroska) ext=mkv ;; video/quicktime) ext=mov ;;
            *) echo "Not a picture or video a wallpaper can be (jpg, png, webp, bmp, gif, mp4, webm, mkv, mov)" >&2; return 1 ;;
        esac
        [[ $name == *.* ]] || base=$name
    elif [[ $pick == "$DIR"/* ]]; then
        # already in the folder
        printf '%s\n' "$pick"
        return 0
    fi
    mkdir -p -- "$DIR" || { echo "Couldn't make the wallpaper folder $DIR" >&2; return 1; }
    out="$DIR/$base.$ext"
    # same picture there: reuse; same name, different file: (2)...
    while [[ -e $out ]] && ! cmp -s -- "$pick" "$out"; do
        out="$DIR/$base ($n).$ext"
        n=$((n + 1))
    done
    [[ -e $out ]] || cp -- "$pick" "$out" || { echo "Couldn't copy it into $DIR" >&2; return 1; }
    printf '%s\n' "$out"
}

make_thumbs() {
    mkdir -p "$THUMBS"
    exec 8>"$THUMBS/.lock"
    flock -n 8 || return 0
    local f pic out
    while IFS= read -r f; do
        out="$THUMBS/$(printf '%s' "$f" | md5sum | cut -d' ' -f1).jpg"
        [[ -s $out ]] && continue
        pic=$(still "$f") || continue
        # capped so a 16K picture spills to disk
        nice -n 15 magick -limit memory 256MiB -limit map 512MiB -define jpeg:size=1280x1280 "${pic}[0]" -thumbnail '640x' -strip -quality 82 "$out.part.jpg" 2>/dev/null &&
            mv -f "$out.part.jpg" "$out"
        rm -f "$out.part.jpg"
    done < <(walls)
}
current() { [[ -s $STATE ]] && cat "$STATE"; }
rotating() { systemctl --user is-active -q "$TIMER" 2>/dev/null; }
# kitty re-reads colours on USR1. An if, not `pgrep && pkill`: no kitty returns 1, which apply() reported as failure.
reload_kitty() { if pgrep -u "$USER" -x kitty >/dev/null; then pkill -u "$USER" -USR1 kitty; fi; }
# Zen Browser (zen-theme.sh): new colours for its next start
zen_colours() {
    "$(dirname -- "${BASH_SOURCE[0]}")/../look/zen-theme.sh" apply >/dev/null 2>&1 || true
    # VS Code, Discord, Spotify, Obsidian (app-colours.sh)
    "$(dirname -- "${BASH_SOURCE[0]}")/../look/app-colours.sh" apply >/dev/null 2>&1 || true
}
# open Neovim editors take the colours now (nvim/init.lua's AuchColours; an expression, nothing typed in)
nvim_colours() {
    local s
    for s in "${XDG_RUNTIME_DIR:-/tmp}"/nvim.*.0; do
        [[ -S $s ]] && timeout 1 nvim --server "$s" --remote-expr 'luaeval("AuchColours and AuchColours() or \"\"")' >/dev/null 2>&1
    done
    return 0
}
interval() { sed -n 's/^OnUnitActiveSec=//p' "$UNITS/$TIMER" 2>/dev/null; }

# connected screens without their own wallpaper, comma-joined ("" when all have one); fails when none has
unpinned_outputs() {
    [[ -s $SCREENS_FILE ]] || return 1
    local all pins
    all=$(hyprctl monitors -j 2>/dev/null | jq -r '.[].name' 2>/dev/null)
    pins=$(jq -r 'keys[]' "$SCREENS_FILE" 2>/dev/null)
    [[ -n $all && -n $pins ]] || return 1
    grep -qxF -f <(printf '%s\n' "$pins") <<<"$all" || return 1
    grep -vxF -f <(printf '%s\n' "$pins") <<<"$all" | paste -sd, -
    return 0
}

apply() {   # FILE
    local f=$1 pic
    [[ -f $f ]] || { notify "Not found: $f"; return 1; }
    pic=$(still "$f") || { notify "Couldn't read that video"; return 1; }
    pgrep -x awww-daemon >/dev/null || { setsid -f awww-daemon >/dev/null 2>&1; sleep 0.3; }
    local old t outs=""
    old=$(current); [[ -n $old && -f $old ]] && old=$(still "$old")
    t=$(pick_transition)
    # screens with their own wallpaper keep it (awww changes the others); if all have one, all take this
    if outs=$(unpinned_outputs) && [[ -z $outs ]]; then
        rm -f -- "$SCREENS_FILE"
    fi
    # shell draws it, else awww
    if [[ -n $outs ]] || ! { [[ " ${SHELL_FX[*]} " == *" $t "* ]] && shell_fx "$t" "$old" "$pic" "$f"; }; then
        [[ " ${SHELL_FX[*]} " == *" $t "* ]] && t=grow
        local -a how
        mapfile -t how < <(transition_args "$t")
        awww img ${outs:+-o "$outs"} "$pic" --resize crop "${how[@]}" || { notify "awww couldn't set it"; return 1; }
    fi
    printf '%s\n' "$f" >"$STATE"
    # a video: the shell plays the saved path after the transition; the still stays under it
    is_video "$f" && ! can_play && notify "Videos need qt6-multimedia and ffmpeg: sudo pacman -S qt6-multimedia qt6-multimedia-ffmpeg ffmpeg"
    recolour "$f"
    dots_refresh
    return 0
}

# screen_wall NAME [FILE]: FILE on screen NAME alone (awww transition); no FILE: back to the main wallpaper
screen_wall() {
    local name=$1 f=${2:-} main pic map t
    hyprctl monitors -j 2>/dev/null | jq -e --arg n "$name" 'any(.[]; .name == $n)' >/dev/null || { notify "No screen called $name"; return 1; }
    main=$(current)
    [[ -n $f && $f == "$main" ]] && f=""
    if [[ -n $f ]]; then
        [[ -f $f ]] || { notify "Not found: $f"; return 1; }
        pic=$(still "$f") || { notify "Couldn't read that video"; return 1; }
    else
        [[ -n $main && -f $main ]] || { notify "No main wallpaper to go back to"; return 1; }
        pic=$(still "$main") || return 1
    fi
    pgrep -x awww-daemon >/dev/null || { setsid -f awww-daemon >/dev/null 2>&1; sleep 0.3; }
    t=$(pick_transition)
    [[ " ${SHELL_FX[*]} " == *" $t "* ]] && t=grow
    local -a how
    mapfile -t how < <(transition_args "$t")
    awww img -o "$name" "$pic" --resize crop "${how[@]}" || { notify "awww couldn't set it"; return 1; }
    mkdir -p "$STATE_DIR"
    map=$(cat "$SCREENS_FILE" 2>/dev/null)
    jq -e 'type == "object"' <<<"$map" >/dev/null 2>&1 || map='{}'
    if [[ -n $f ]]; then
        map=$(jq -c --arg n "$name" --arg f "$f" '.[$n] = $f' <<<"$map")
    else
        map=$(jq -c --arg n "$name" 'del(.[$n])' <<<"$map")
    fi
    if [[ $map == '{}' ]]; then
        rm -f -- "$SCREENS_FILE"
    else
        printf '%s\n' "$map" >"$SCREENS_FILE.tmp" && mv -f -- "$SCREENS_FILE.tmp" "$SCREENS_FILE"
    fi
}

# adopt FILE: already on screen (set by another picker): remember it (stops a video over it), recolour
adopt() {
    printf '%s\n' "$1" >"$STATE"
    recolour "$1"
    dots_refresh
}

transition() { local t; t=$(cat "$TRANSITION_FILE" 2>/dev/null); [[ " ${TRANSITIONS[*]} ${SHELL_FX[*]} random none " == *" $t "* ]] && echo "$t" || echo trace; }

# the transition for this change (random picks any)
pick_transition() {
    local t; t=$(transition)
    if [[ $t == random ]]; then local -a all=("${TRANSITIONS[@]}" "${SHELL_FX[@]}"); t=${all[RANDOM % ${#all[@]}]}; fi
    printf '%s\n' "$t"
}

# focused monitor's W/H as it stands (turned: swapped)
aspect() {
    hyprctl monitors -j 2>/dev/null | jq -r '[.[] | select(.focused)][0] // .[0] | if (.transform % 2) == 1 then "\(.height)/\(.width)" else "\(.width)/\(.height)" end' 2>/dev/null || echo 16/9
}

# shell_fx TYPE OLD NEW FILE: the shell draws the change from OLD and hands awww NEW once it covers the
# screen; 1 when it can't (no shell, nothing before), so awww does it alone.
shell_fx() {
    local t=$1 old=$2 pic=$3 file=$4 info=""
    [[ -n $old && -f $old && $old != "$pic" ]] || return 1
    # subject cut-out, once per wallpaper: waited for up to 4 s, else colonies this time
    [[ $t == trace ]] && info=$("${BASH_SOURCE[0]%/*}/wall-fx.py" map "$pic" --wait 4 --aspect "$(aspect)" 2>/dev/null | tail -n1)
    [[ -n $info ]] || info="{\"kind\":\"$t\"}"
    [[ $(qs ipc call wallfx play "$old" "$pic" "$info" 2>/dev/null) == ok ]] || return 1
    # if the shell left before handing it to awww, do it here, but only while FILE is still the wallpaper
    ( sleep 7; [[ $(cat "$STATE" 2>/dev/null) == "$file" ]] || exit 0
      awww query 2>/dev/null | grep -qF -- "$pic" || awww img "$pic" --resize crop --transition-type none ) >/dev/null 2>&1 & disown
    return 0
}

# awww's options for TYPE, one a line; grow and outer start at a random spot when random
transition_args() {
    local t=$1
    case $t in
        none) printf '%s\n' --transition-type none; return ;;
        fade) printf '%s\n' --transition-type fade --transition-duration 1.2; return ;;
        wipe | wave) printf '%s\n' --transition-type "$t" --transition-angle "$(( RANDOM % 360 ))" --transition-duration 1.2; return ;;
    esac
    printf '%s\n' --transition-type "$t" --transition-duration 1
    [[ $t == grow || $t == outer ]] && printf '%s\n' --transition-pos "$( [[ $(cat "$TRANSITION_FILE" 2>/dev/null) == random ]] && printf '0.%02d,0.%02d' $(( RANDOM % 90 + 5 )) $(( RANDOM % 90 + 5 )) || echo center)"
}

# a plain colour as an image (made once), applied like a picture
# effect_args KIND: ImageMagick steps into FX (0.6 to 1.5 s on a 5120 x 2880 picture cut to 2560)
effect_args() {
    case $1 in
        blur)      FX=(-resize 25% -blur 0x8 -resize 400%) ;;
        darken)    FX=(-modulate "55,90") ;;
        grayscale) FX=(-colorspace Gray -colorspace sRGB) ;;
        sepia)     FX=(-sepia-tone 82%) ;;
        pixelate)  FX=(-scale 2.5% -scale 4000%) ;;
        oil)       FX=(-paint 4) ;;
        sketch)    FX=(-charcoal 2 -negate) ;;
        posterize) FX=(-posterize 5) ;;
        *)         return 1 ;;
    esac
}

# effect_source FILE: the picture an effect made FILE from, else nothing
effect_source() { awk -F '\t' -v f="$1" '$1 == f { print $2; exit }' "$EFFECT_SOURCES" 2>/dev/null; }

# effect KIND FILE: FILE (video still, GIF first frame) with the effect, as effects/NAME-KIND.jpg
# (made once, again if FILE is newer), then set; same name elsewhere adds a few md5 hex digits.
effect() {
    local kind=$1 f=$2 src base out tmp root had FX=()
    effect_args "$kind" || { echo "effect: KIND is one of ${EFFECTS[*]}" >&2; return 2; }
    [[ -f $f ]] || { notify "Not found: $f"; return 1; }
    src=$(still "$f") || { notify "Couldn't read that video"; return 1; }
    root=$(effect_source "$f"); root=${root:-$f}
    base=${f##*/}; base=${base%.*}
    out="$EFFECTS_DIR/$base-$kind.jpg"
    had=$(effect_source "$out")
    [[ -n $had && $had != "$root" ]] && out="$EFFECTS_DIR/$base-$(printf '%s' "$f" | md5sum | cut -c1-6)-$kind.jpg"
    if [[ ! -s $out || $f -nt $out ]]; then
        mkdir -p "$EFFECTS_DIR"
        tmp="$EFFECTS_DIR/.$base-$kind.part.jpg"
        if ! nice -n 10 magick -limit memory 512MiB -limit map 1GiB "${src}[0]" -auto-orient -resize '2560x2560>' \
                -background black -alpha remove -alpha off "${FX[@]}" -strip -quality 90 "$tmp" 2>/dev/null || [[ ! -s $tmp ]]; then
            rm -f -- "$tmp"
            notify "Couldn't make the $kind picture"
            return 1
        fi
        mv -f -- "$tmp" "$out"
    fi
    mkdir -p "$STATE_DIR"
    { awk -F '\t' -v o="$out" '$1 != o' "$EFFECT_SOURCES" 2>/dev/null; printf '%s\t%s\n' "$out" "$root"; } >"$EFFECT_SOURCES.tmp" \
        && mv -f -- "$EFFECT_SOURCES.tmp" "$EFFECT_SOURCES"
    printf '%s\n' "$out"
    apply_latest "$out"
}

solid() {   # #RRGGBB
    local hex=${1#\#} f
    [[ $hex =~ ^[0-9a-fA-F]{6}$ ]] || { echo "usage: wall-menu.sh solid '#RRGGBB'" >&2; return 2; }
    hex=${hex,,}
    f="$SOLID_DIR/$hex.png"
    if [[ ! -f $f ]]; then
        mkdir -p "$SOLID_DIR"
        magick -size 64x64 "xc:#$hex" "$f" 2>/dev/null || { notify "Couldn't make the colour (magick)"; return 1; }
    fi
    apply_latest "$f"
}

# the colour FILE's theme is built from: the one picked, else 0
colour_index() {
    local n
    n=$(awk -F '\t' -v f="$1" '$2 == f { n = $1 } END { print n }' "$COLOURS" 2>/dev/null)
    [[ $n =~ ^[0-4]$ ]] && echo "$n" || echo 0
}

scheme() {
    local s
    s=$(cat "$SCHEME_FILE" 2>/dev/null)
    [[ " ${SCHEMES[*]} " == *" $s "* ]] && echo "$s" || echo tonal-spot
}

# dark (also for a missing or odd file) or light.
mode() {
    [[ $(cat "$MODE_FILE" 2>/dev/null) == light ]] && echo light || echo dark
}

# gtk_mode dark|light: GTK apps follow the mode via the colour-scheme hint, settings.ini's dark
# flag and the GTK theme (Electron apps ignore the hint and go by the theme). Light uses adw-gtk3
# and saves the replaced theme in $STATE_DIR/gtk-theme; dark restores it, else adw-gtk3-dark.
gtk_theme_exists() {
    local d
    for d in "$HOME/.themes" "${XDG_DATA_HOME:-$HOME/.local/share}/themes" /usr/share/themes; do
        [[ -d $d/$1 ]] && return 0
    done
    return 1
}

gtk_mode() {
    local m=$1 dark=1 cur t saved="$STATE_DIR/gtk-theme" f
    [[ $m == light ]] && dark=0
    gsettings set org.gnome.desktop.interface color-scheme "prefer-$m" 2>/dev/null
    cur=$(gsettings get org.gnome.desktop.interface gtk-theme 2>/dev/null | tr -d "'")
    # tahoe style: theme is MacTahoe light/dark (app-style.sh, after this): only the dark flag here
    if [[ $(cat "$STATE_DIR/style" 2>/dev/null) == tahoe ]]; then
        for f in "${XDG_CONFIG_HOME:-$HOME/.config}"/gtk-{3,4}.0/settings.ini; do
            [[ -f $f ]] && sed -i --follow-symlinks "s/^gtk-application-prefer-dark-theme=.*/gtk-application-prefer-dark-theme=$dark/" "$f"
        done
        return 0
    fi
    if [[ $m == light ]]; then
        t=adw-gtk3
        [[ -n $cur && $cur != adw-gtk3 && $cur != adw-gtk3-dark ]] && { mkdir -p "$STATE_DIR"; printf '%s\n' "$cur" >"$saved"; }
    else
        t=$(cat "$saved" 2>/dev/null)
        [[ -n $t ]] && gtk_theme_exists "$t" || t=adw-gtk3-dark
        # a theme picked by hand while dark (not adw-gtk3) stays
        [[ $cur != adw-gtk3 && $cur != adw-gtk3-dark && -n $cur ]] && t=$cur
    fi
    [[ $t != "$cur" ]] && gsettings set org.gnome.desktop.interface gtk-theme "$t" 2>/dev/null
    for f in "${XDG_CONFIG_HOME:-$HOME/.config}"/gtk-{3,4}.0/settings.ini; do
        [[ -f $f ]] || continue
        sed -i --follow-symlinks \
            -e "s/^gtk-application-prefer-dark-theme=.*/gtk-application-prefer-dark-theme=$dark/" \
            -e "s/^gtk-theme-name=.*/gtk-theme-name=$t/" "$f"
    done
}

# code_mode dark|light: Code - OSS via its theme setting (applied at once; its "follow the system"
# was unreliable). Light saves the replaced dark theme in $STATE_DIR/code-theme, dark restores it.
# Must be an installed theme: VS Code ignores unknown names.
code_mode() {
    local f="${XDG_CONFIG_HOME:-$HOME/.config}/Code - OSS/User/settings.json" light="Light Modern" saved="$STATE_DIR/code-theme" cur t
    [[ -f $f ]] || return 0
    cur=$(sed -n 's/^[[:space:]]*"workbench.colorTheme":[[:space:]]*"\([^"]*\)".*/\1/p' "$f" | head -1)
    [[ -n $cur ]] || return 0
    # our own theme (app-colours.sh vscode on) follows the mode itself
    [[ $cur == "Auch Wallpaper Dark" || $cur == "Auch Wallpaper Light" ]] && return 0
    if [[ $1 == light ]]; then
        t=$light
        [[ $cur != "$light" ]] && { mkdir -p "$STATE_DIR"; printf '%s\n' "$cur" >"$saved"; }
    else
        t=$(cat "$saved" 2>/dev/null)
        [[ -n $t ]] || t="Dark Modern"
        [[ $cur != "$light" ]] && t=$cur
    fi
    [[ $t == "$cur" ]] || sed -i --follow-symlinks "s/^\([[:space:]]*\"workbench.colorTheme\":[[:space:]]*\)\"[^\"]*\"/\1\"$t\"/" "$f"
}

# qt_mode: matugen renders both sets into ~/.local/state/auch/qt/{dark,light}/ (config/matugen/config.toml);
# this puts the mode's where Qt reads. Running Qt apps keep their look until reopened (qt6ct keeps its Kvantum style).
qt_mode() {
    local src="$STATE_DIR/qt/$(mode)" c="${XDG_CONFIG_HOME:-$HOME/.config}"
    [[ -f $src/kdeglobals ]] || return 0
    mkdir -p "$c/Kvantum/KvAuchMatugen" "$c/qt5ct/colors" "$c/qt6ct/colors"
    install -m 644 "$src/KvAuchMatugen.kvconfig" "$src/KvAuchMatugen.svg" "$c/Kvantum/KvAuchMatugen/"
    install -m 644 "$src/matugen.conf" "$c/qt5ct/colors/"
    install -m 644 "$src/matugen.conf" "$c/qt6ct/colors/"
    install -m 644 "$src/kdeglobals" "$c/kdeglobals"
}

# recolour FILE: every colour file from FILE, its colour, scheme style and mode; a picked colour
# the picture no longer has (matugen fails) falls back to the first.
# the ready-made scheme in use ("" for the wallpaper's colours)
preset() {
    local p
    p=$(cat "$PRESET_FILE" 2>/dev/null)
    [[ $p =~ ^[a-z0-9-]+$ ]] && preset_path "$p" >/dev/null && echo "$p"
}

# preset_path NAME: the scheme's file: yours, else ready-made
preset_path() {
    # (index.json beside them is the picker's list, not a scheme)
    [[ $1 =~ ^[a-z0-9-]+$ && $1 != index ]] || return 1
    if [[ -f $MINE/$1.json ]]; then echo "$MINE/$1.json"
    elif [[ -f $PRESETS/$1.json ]]; then echo "$PRESETS/$1.json"
    else return 1; fi
}

# apply_preset NAME: every colour file from the scheme in the mode in use ("default" colours made the mode's, then matugen json)
apply_preset() {
    local m tmp
    m=$(mode)
    tmp=$(mktemp "${XDG_RUNTIME_DIR:-/tmp}/auch-preset.XXXXXX.json") || return 1
    python3 -I - "$(preset_path "$1")" "$m" "$tmp" <<'PY' || { rm -f -- "$tmp"; return 1; }
import json, sys
src, mode, out = sys.argv[1:4]
d = json.load(open(src))
for group in ("colors", "base16"):
    for role in d.get(group, {}).values():
        if mode in role:
            role["default"] = dict(role[mode])
d["mode"] = mode
d["is_dark_mode"] = mode == "dark"
json.dump(d, open(out, "w"))
PY
    matugen json "$tmp" -c "$(matugen_cfg)" --mode "$m" >/dev/null 2>&1
    rm -f -- "$tmp"
    qt_mode
    reload_kitty
    zen_colours
    nvim_colours
    login_sync
}

# matugen_cfg: matugen's config: the usual one, or a copy in $XDG_RUNTIME_DIR without the disabled targets' templates
matugen_cfg() {
    local base="${XDG_CONFIG_HOME:-$HOME/.config}/matugen/config.toml" out off
    off=$(grep -xE 'hyprland|terminal|gtk|qt' "$TARGETS_OFF" 2>/dev/null | sort -u)
    if [[ -z $off || ! -f $base ]]; then echo "$base"; return 0; fi
    out="${XDG_RUNTIME_DIR:-/tmp}/auch-matugen-config.toml"
    # shellcheck disable=SC2086
    python3 -I - "$base" "$out" $off <<'PY' || { echo "$base"; return 0; }
import re, sys
src, out, off = sys.argv[1], sys.argv[2], set(sys.argv[3:])
groups = {"hyprland": ("hyprland",), "terminal": ("kitty", "yazi", "fastfetch_", "nvim"),
          "gtk": ("gtk3", "gtk4"), "qt": ("kvantum_", "qtct_", "kdeglobals_")}
names = tuple(n for g in off for n in groups.get(g, ()))
keep, lines = True, []
for line in open(src).read().split("\n"):
    m = re.match(r"^\[templates\.([A-Za-z0-9_]+)\]", line)
    if m:
        keep = not m.group(1).startswith(names)
    elif line.startswith("["):
        keep = True
    if keep:
        lines.append(line)
open(out, "w").write("\n".join(lines))
PY
    echo "$out"
}

# fastfetch's dots picture of the wallpaper: redone in the background for a new one when the look in use
# shows it (dots look, or "Wallpaper in dots" in Settings → Terminal); after recolour; not on colour/scheme/mode changes
dots_refresh() {
    grep -qF "assets/dots.txt" "${XDG_CONFIG_HOME:-$HOME/.config}/fastfetch/config.jsonc" 2>/dev/null \
        && { python3 "${BASH_SOURCE[0]%/*}/../look/braille-art.py" --look >/dev/null 2>&1 9>&- & }
    return 0
}

# login_sync: redo the login screen's wallpaper and colours (login-screen-sync.sh) in the background
# after every colour change, once the login screen is installed (install-greeter.sh).
# Background jobs drop the picker's lock (fd 9) so it ends with us.
login_sync() {
    [[ -d /var/lib/auch-greeter && -w /var/lib/auch-greeter ]] \
        && { "${BASH_SOURCE[0]%/*}/../look/login-screen-sync.sh" >/dev/null 2>&1 9>&- & }
    return 0
}

recolour() {
    command -v matugen >/dev/null || { login_sync; return 0; }
    local p; p=$(preset)
    if [[ -n $p ]]; then apply_preset "$p"; return 0; fi
    local f n type m
    f=$(still "$1") || return 0
    n=$(colour_index "$1"); type="scheme-$(scheme)"; m=$(mode)
    local cfg; cfg=$(matugen_cfg)
    matugen image "$f" -c "$cfg" --type "$type" --mode "$m" --source-color-index "$n" >/dev/null 2>&1 ||
        { (( n > 0 )) && matugen image "$f" -c "$cfg" --type "$type" --mode "$m" --source-color-index 0 >/dev/null 2>&1; } || true
    qt_mode
    reload_kitty
    zen_colours
    nvim_colours
    login_sync
}

# set_colour FILE N: remember N for FILE (0 is dropped)
set_colour() {
    local f=$1 n=$2 tmp
    mkdir -p "$STATE_DIR"
    tmp=$(mktemp "$STATE_DIR/.wallpaper-colours.XXXXXX") || return 1
    awk -F '\t' -v f="$f" '$2 != f' "$COLOURS" 2>/dev/null >"$tmp"
    (( n > 0 )) && printf '%s\t%s\n' "$n" "$f" >>"$tmp"
    mv -f "$tmp" "$COLOURS"
}

# locked CMD...: run CMD under the picker's lock so colour files aren't written concurrently; subshell: lock ends with CMD
locked() {
    ( exec 9>"${XDG_RUNTIME_DIR:-/tmp}/auch-wallpaper.lock"; flock 9; "$@" )
}

# apply_latest FILE: apply() for the picker; picks run one at a time under a lock, only the newest
# waiting one is applied, so quick clicks can't overlap matugen runs.
# pair_for FILE MODE: FILE's other half for MODE if it is one of a NAME-day.EXT / NAME-night.EXT pair, else nothing.
pair_for() {
    local f=$1 want stem e
    [[ $2 == dark ]] && want=night || want=day
    [[ $f =~ ^(.*)-(day|night)\.([A-Za-z0-9]+)$ ]] || return 0
    [[ ${BASH_REMATCH[2]} == "$want" ]] && return 0
    stem=${BASH_REMATCH[1]}
    for e in "${BASH_REMATCH[3]}" jpg jpeg png webp; do
        [[ -f "$stem-$want.$e" ]] && { printf '%s\n' "$stem-$want.$e"; return 0; }
    done
}

apply_latest() {
    local f=$1 run="${XDG_RUNTIME_DIR:-/tmp}"
    printf '%s\n' "$f" >"$run/auch-wallpaper.want"
    exec 9>"$run/auch-wallpaper.lock"
    flock 9
    [[ $(cat "$run/auch-wallpaper.want" 2>/dev/null) == "$f" ]] || return 0   # a newer pick is waiting
    apply "$f"
}

random_wall() {
    local cur all=() pick
    cur=$(current)
    # dark/ or light/ folder: the mode's only
    local only="$DIR/$(mode)/"
    # (never an effect's picture)
    if [[ -d $only ]]; then
        mapfile -t all < <(walls | grep -F -- "$only" | grep -vF -- "$EFFECTS_DIR/" | grep -vxF -- "${cur:-/nonexistent}")
    else
        mapfile -t all < <(walls | grep -vF -- "$EFFECTS_DIR/" | grep -vxF -- "${cur:-/nonexistent}")
    fi
    (( ${#all[@]} )) || { notify "No wallpapers in $DIR"; return 1; }
    pick=${all[RANDOM % ${#all[@]}]}
    apply "$pick"
}

# ── Rotation and schedule ──
# rotation_json: the saved settings, with the defaults filled in
rotation_json() {
    local every=""
    # older setup: the timer's own interval
    [[ -f $ROTATION_FILE ]] || { rotating && every=$(interval); }
    jq -c --arg every "$every" '{every: (.every // $every), from: (.from // "all"), order: (.order // "shuffle"), schedule: (.schedule // [])}' "$ROTATION_FILE" 2>/dev/null ||
        jq -cn --arg every "$every" '{every: $every, from: "all", order: "shuffle", schedule: []}'
}

# from_now: where pictures come from now: the schedule's latest entry (yesterday's last before the first), else the rotation's own
from_now() {
    local now; now=$(date +%H:%M)
    rotation_json | jq -r --arg now "$now" '
        (.schedule | sort_by(.at)) as $s
        | if ($s | length) == 0 then .from
          else ([$s[] | select(.at <= $now)] | last // ($s | last)).from end'
}

# pictures FROM: its files that still exist
pictures() {
    local only="$DIR/$(mode)/"
    case $1 in
        favourites) grep '^/' "$FAV_FILE" 2>/dev/null ;;
        list:*)     jq -r --arg n "${1#list:}" '.[$n][]? // empty' "$LISTS_FILE" 2>/dev/null ;;
        *)          if [[ -d $only ]]; then walls | grep -F -- "$only"; else walls; fi | grep -vF -- "$EFFECTS_DIR/" ;;
    esac | while IFS= read -r f; do [[ -f $f ]] && printf '%s\n' "$f"; done
}

next_wall() {
    local from order cur all=() i n pick
    from=$(from_now); order=$(rotation_json | jq -r .order)
    cur=$(current)
    mapfile -t all < <(pictures "$from")
    n=${#all[@]}
    (( n )) || { notify "Nothing to change to: ${from#list:} has no pictures"; return 1; }
    if [[ $order == order ]]; then
        # the one after the current (first if it isn't listed)
        for (( i = 0; i < n; i++ )); do [[ ${all[i]} == "$cur" ]] && break; done
        if (( i == n )); then pick=${all[0]}; else pick=${all[(i + 1) % n]}; fi
    else
        mapfile -t all < <(printf '%s\n' "${all[@]}" | grep -vxF -- "${cur:-/nonexistent}")
        (( ${#all[@]} )) || return 0
        pick=${all[RANDOM % ${#all[@]}]}
    fi
    [[ $pick == "$cur" ]] && return 0
    apply_latest "$pick"
}

# write_timer: the timer from the settings (every EVERY and at each schedule time; off when neither)
write_timer() {
    local j every times t
    j=$(rotation_json)
    every=$(jq -r .every <<<"$j")
    mapfile -t times < <(jq -r '.schedule[].at' <<<"$j" | sort -u)
    if [[ -z $every && ${#times[@]} -eq 0 ]]; then
        systemctl --user disable --now "$TIMER" >/dev/null 2>&1
        return 0
    fi
    mkdir -p "$UNITS"
    {
        echo "# Written by wall-menu.sh: the wallpaper rotation it turns on and off."
        echo "[Unit]"
        echo "Description=The next wallpaper (wall-menu.sh)"
        echo
        echo "[Service]"
        echo "Type=oneshot"
        echo "ExecStart=$SELF next"
    } >"$UNITS/auch-wallrotate.service"
    {
        echo "# Written by wall-menu.sh from $ROTATION_FILE: change it in Settings → Display."
        echo "[Unit]"
        echo "Description=Change the wallpaper${every:+ every $every}${times[0]:+ and at ${times[*]}}"
        echo
        echo "[Timer]"
        [[ -n $every ]] && printf 'OnActiveSec=%s\nOnUnitActiveSec=%s\n' "$every" "$every"
        for t in "${times[@]}"; do printf 'OnCalendar=*-*-* %s:00\n' "$t"; done
        echo
        echo "[Install]"
        echo "WantedBy=timers.target"
    } >"$UNITS/$TIMER"
    systemctl --user daemon-reload
    systemctl --user enable "$TIMER" >/dev/null 2>&1
    systemctl --user restart "$TIMER"
}

# save_rotation JSON: checked, saved, timer written
save_rotation() {
    local j
    j=$(jq -c '
        def span: test("^[0-9]{1,4}(min|h|d)$");
        def src: . == "all" or . == "favourites" or (startswith("list:") and length > 5);
        {
          every: (if (.every // "") == "" then "" elif (.every | span) then .every else error("every") end),
          from: (if ((.from // "all") | src) then (.from // "all") else error("from") end),
          order: (if (.order // "shuffle") == "order" then "order" else "shuffle" end),
          schedule: ([(.schedule // [])[] | select((.at | test("^([01][0-9]|2[0-3]):[0-5][0-9]$")) and (.from | src)) | {at, from}] | unique_by(.at))
        }' <<<"$1" 2>/dev/null) || { echo "rotation: every is like 30min, 1h or 1d; from is all, favourites or list:NAME; at is HH:MM" >&2; return 2; }
    mkdir -p "$STATE_DIR"
    printf '%s\n' "$j" >"$ROTATION_FILE.tmp" && mv -f "$ROTATION_FILE.tmp" "$ROTATION_FILE"
    write_timer
}

set_rotation() {   # INTERVAL (systemd time span) | off
    local j e=""
    [[ $1 == off ]] || e=$1
    j=$(rotation_json | jq -c --arg e "$e" '.every = $e')
    save_rotation "$j" || return
    if [[ $1 == off ]]; then notify "Rotation off"; else notify "Rotating every $1"; fi
}

status() {
    local cur name
    cur=$(current); name=${cur##*/}
    if rotating; then
        emit "󰸉" active "<b>Wallpaper · rotating every $(interval)</b>
Now: ${name:-?}" "${name:-?} · rotating every $(interval)"
    else
        emit "󰸉" ok "<b>Wallpaper</b>
Now: ${name:-?}
$(walls | grep -c .) in ${DIR/#$HOME/\~}" "${name:-none set} · $(walls | grep -c .) to pick from"
    fi
}

grid() {
    local files=() i
    mapfile -t files < <(walls)
    (( ${#files[@]} )) || { notify "No wallpapers in $DIR"; return; }
    i=$(for f in "${files[@]}"; do printf '%s\0icon\x1f%s\n' "${f##*/}" "$f"; done |
        rofi -dmenu -i -no-custom -format i -show-icons -p "Wallpaper" -mesg "${#files[@]} in ${DIR/#$HOME/\~} · type to filter") || return
    apply "${files[i]}" && notify "${files[i]##*/}"
}

rotation_menu() {
    local opts=("15min" "30min" "1h" "3h") i
    i=$( { printf '󰑖  Every %s\n' "${opts[@]}"; echo "󰜺  Off"; } |
        pick "Rotate" "$(rotating && echo "Now: every $(interval)" || echo "Now: off") · another wallpaper each time (Settings → Display: from which, in what order, a schedule)") || return
    if (( i < ${#opts[@]} )); then set_rotation "${opts[i]}"; else set_rotation off; fi
}

# colour_menu FILE: pick which colour builds the theme and the scheme style; any pick regenerates every colour
colour_menu() {
    local f=$1 cols=() i n s
    mapfile -t cols < <(matugen image "$(still "$f")" --show-source-colors 2>/dev/null | grep -E '^#[0-9a-fA-F]{6}$' | head -n 5)
    (( ${#cols[@]} )) || { notify "matugen found no colours in ${f##*/}"; return; }
    while :; do
        n=$(colour_index "$f"); s=$(scheme)
        i=$( { for i in "${!cols[@]}"; do
                   printf '%s  Colour %d · %s%s\n' "$([[ $i == "$n" ]] && echo 󰄵 || echo 󰄱)" $((i + 1)) "${cols[i]}" \
                       "$( (( i == 0 )) && echo " · most of the picture")"
               done
               echo "󰏘  Scheme style · $s ›"; } |
            pick "Colours" "$(printf '%s' "${f##*/}" | esc) · ${#cols[@]} colour(s) to build the theme from") || return
        if (( i < ${#cols[@]} )); then
            set_colour "$f" "$i" && locked recolour "$f" && notify "Colour $((i + 1)) · ${cols[i]}"
            return
        fi
        scheme_menu "$f"
    done
}

scheme_menu() {   # FILE: recoloured with the new style
    local i s
    s=$(scheme)
    i=$(for i in "${SCHEMES[@]}"; do printf '%s  %s\n' "$([[ $i == "$s" ]] && echo 󰄵 || echo 󰄱)" "$i"; done |
        pick "Scheme style" "How matugen turns the colour into a palette · now $s") || return
    printf '%s\n' "${SCHEMES[i]}" >"$SCHEME_FILE" && locked recolour "$1" && notify "Scheme style · ${SCHEMES[i]}"
}

menu() {
    local i cur
    while :; do
        cur=$(current)
        i=$(printf '%s\n' "󰸉  Pick a wallpaper ›" "󰒝  Random wallpaper" \
                "󰑖  Auto-rotate · $(rotating && echo "every $(interval)" || echo off) ›" \
                "󰏘  Colours from this wallpaper ›" "󰉋  Open the wallpaper folder" |
            pick "Wallpaper" "Now: ${cur##*/}") || return
        case $i in
            0) grid; return ;;
            1) random_wall && notify "$(current | sed 's#.*/##')"; return ;;
            2) rotation_menu ;;
            3) [[ -n $cur ]] && colour_menu "$cur" ;;
            4) setsid -f dolphin "$DIR" >/dev/null 2>&1; return ;;
        esac
    done
}

case ${1:-} in
    --status) status ;;
    random)   random_wall ;;
    next)     next_wall ;;
    rotation) if [[ ${2:-} == set ]]; then
                  [[ -n ${3:-} ]] || { echo "usage: wall-menu.sh rotation set JSON" >&2; exit 2; }
                  save_rotation "$3" || exit 2
              fi
              rotation_json | jq -c --argjson on "$(rotating && echo true || echo false)" --arg now "$(from_now)" '. + {on: $on, now: $now}' ;;
    apply)    [[ -n ${2:-} ]] || { echo "usage: wall-menu.sh apply FILE" >&2; exit 2; }
              apply_latest "$2" ;;
    screen)   [[ -n ${2:-} ]] || { echo "usage: wall-menu.sh screen NAME [FILE]" >&2; exit 2; }
              locked screen_wall "$2" "${3:-}" ;;
    adopt)    [[ -f ${2:-} ]] || { echo "usage: wall-menu.sh adopt FILE" >&2; exit 2; }
              locked adopt "$2" ;;
    colours)  [[ -f ${2:-} ]] || { echo "usage: wall-menu.sh colours FILE" >&2; exit 2; }
              matugen image "$(still "$2")" --show-source-colors 2>/dev/null | grep -E '^#[0-9a-fA-F]{6}$' | head -n 5 ;;
    colour)   [[ -f ${2:-} && ${3:-} =~ ^[0-4]$ ]] || { echo "usage: wall-menu.sh colour FILE 0-4" >&2; exit 2; }
              set_colour "$2" "$3" || exit 1
              if [[ $(current) == "$2" ]]; then locked recolour "$2"; else apply_latest "$2"; fi ;;
    scheme)   if [[ -z ${2:-} ]]; then scheme
              elif [[ " ${SCHEMES[*]} " == *" $2 "* ]]; then
                  mkdir -p "$STATE_DIR" && printf '%s\n' "$2" >"$SCHEME_FILE"
                  cur=$(current); [[ -n $cur ]] && locked recolour "$cur"
              else echo "usage: wall-menu.sh scheme [${SCHEMES[*]}]" >&2; exit 2; fi ;;
    targets)  if [[ -z ${2:-} ]]; then grep -xE 'hyprland|terminal|gtk|qt' "$TARGETS_OFF" 2>/dev/null
              else
                  shift
                  for t in "$@"; do [[ $t =~ ^(hyprland|terminal|gtk|qt|none)$ ]] || { echo "usage: wall-menu.sh targets [hyprland terminal gtk qt | none]" >&2; exit 2; }; done
                  mkdir -p "$STATE_DIR" && printf '%s\n' "$@" | grep -vx none >"$TARGETS_OFF"
                  cur=$(current); [[ -n $cur ]] && locked recolour "$cur"
              fi ;;
    transition) if [[ -z ${2:-} ]]; then transition
              elif [[ " ${TRANSITIONS[*]} ${SHELL_FX[*]} random none " == *" $2 "* ]]; then
                  mkdir -p "$STATE_DIR" && printf '%s\n' "$2" >"$TRANSITION_FILE"
              else echo "usage: wall-menu.sh transition [${SHELL_FX[*]} ${TRANSITIONS[*]} random none]" >&2; exit 2; fi ;;
    solid)    solid "${2:-}" ;;
    effect)   [[ -n ${2:-} && -f ${3:-} ]] || { echo "usage: wall-menu.sh effect KIND FILE (KIND: ${EFFECTS[*]})" >&2; exit 2; }
              effect "$2" "$3" ;;
    original) [[ -f ${2:-} ]] || { echo "usage: wall-menu.sh original FILE" >&2; exit 2; }
              orig=$(effect_source "$2")
              [[ -n $orig && -f $orig ]] || { echo "original: $2 wasn't made by an effect, or its picture is gone" >&2; exit 1; }
              printf '%s\n' "$orig"
              apply_latest "$orig" ;;
    resume)   : ;;
    frames)   walls | while IFS= read -r v; do is_video "$v" && still "$v" >/dev/null; done ;;
    thumbs)   make_thumbs ;;
    choose)   choose_file ;;
    preset)   if [[ -z ${2:-} ]]; then preset
              elif [[ $2 == off ]]; then
                  rm -f -- "$PRESET_FILE"
                  cur=$(current); [[ -n $cur ]] && locked recolour "$cur"
              elif preset_path "$2" >/dev/null; then
                  mkdir -p "$STATE_DIR" && printf '%s\n' "$2" >"$PRESET_FILE"
                  locked apply_preset "$2"
              else echo "usage: wall-menu.sh preset [off | $(cd "$PRESETS" 2>/dev/null && ls -- *.json 2>/dev/null | sed 's/\.json$//' | grep -vx index | tr '\n' ' ')$(cd "$MINE" 2>/dev/null && ls -- *.json 2>/dev/null | sed 's/\.json$//' | tr '\n' ' ')]" >&2; exit 2; fi ;;
    make)     name=${2:-} hex=${3:-} style=${4:-tonal-spot}
              [[ $name =~ ^[a-z0-9-]{1,32}$ ]] || { echo "make: a name of a-z, 0-9 and -" >&2; exit 2; }
              [[ -f $PRESETS/$name.json ]] && { echo "make: $name is a ready-made scheme's name" >&2; exit 2; }
              [[ $hex =~ ^#?[0-9a-fA-F]{6}$ ]] || { echo "make: a colour as #rrggbb" >&2; exit 2; }
              [[ $style =~ ^(tonal-spot|vibrant|expressive|fidelity|content|rainbow|fruit-salad|neutral|monochrome)$ ]] || { echo "make: an unknown style" >&2; exit 2; }
              command -v matugen >/dev/null || { echo "make: needs matugen" >&2; exit 1; }
              mkdir -p "$MINE"
              tmp=$(mktemp "$MINE/.$name.XXXXXX") || exit 1
              matugen color hex "#${hex#\#}" --type "scheme-$style" --mode dark --dry-run --json hex >"$tmp" 2>/dev/null &&
                  python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); assert d["colors"]["primary"]["dark"]["color"]' "$tmp" ||
                  { rm -f -- "$tmp"; echo "make: matugen couldn't make it" >&2; exit 1; }
              mv -f -- "$tmp" "$MINE/$name.json"
              echo "$name" ;;
    mine)     (cd "$MINE" 2>/dev/null && ls -- *.json 2>/dev/null | sed 's/\.json$//') ;;
    forget)   [[ ${2:-} =~ ^[a-z0-9-]+$ && -f $MINE/$2.json ]] || { echo "forget: no scheme of yours called ${2:-}" >&2; exit 2; }
              rm -f -- "$MINE/$2.json"
              if [[ $(cat "$PRESET_FILE" 2>/dev/null) == "$2" ]]; then
                  rm -f -- "$PRESET_FILE"
                  cur=$(current); [[ -n $cur ]] && locked recolour "$cur"
              fi ;;
    mode)     if [[ -z ${2:-} ]]; then mode
              elif [[ $2 == dark || $2 == light ]]; then
                  mkdir -p "$STATE_DIR"
                  tmp=$(mktemp "$MODE_FILE.XXXXXX") && printf '%s\n' "$2" >"$tmp" && mv -f -- "$tmp" "$MODE_FILE" || exit 1
                  gtk_mode "$2"
                  code_mode "$2"
                  # tahoe style icons: MacTahoe dark or light
                  [[ $(cat "$STATE_DIR/style" 2>/dev/null) == tahoe ]] && "${BASH_SOURCE[0]%/*}/../look/app-style.sh" tahoe >/dev/null 2>&1
                  cur=$(current)
                  # day/night pair (after vitrum-shell): the mode's half is set and recoloured
                  pair=$(pair_for "$cur" "$2")
                  if [[ -n $pair ]]; then locked apply "$pair"
                  elif [[ -n $cur ]]; then locked recolour "$cur"; fi
              else echo "usage: wall-menu.sh mode [dark|light]" >&2; exit 2; fi ;;
    *)        menu ;;
esac
