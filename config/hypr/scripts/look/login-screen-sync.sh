#!/usr/bin/env bash
# login-screen-sync.sh [DIR]: the wallpaper and colours for the login screen
# (config/greeter, install-greeter.sh), which can't read your home folder,
# copied to DIR (/var/lib/auch-greeter):
#   background.jpg   the wallpaper (a video's first frame), at most 2560x1440
#   palette.png      the shell's colours, a pixel each (a picture, never code)
# wall-menu.sh runs it after each wallpaper or colour change; it does nothing
# while the login screen isn't installed.
set -uo pipefail

dir=${1:-/var/lib/auch-greeter}
[[ -d $dir && -w $dir ]] || exit 0
# one at a time (a new wallpaper and its colours come close together)
exec 9>"$dir/.lock" && flock 9 || exit 0

state=${XDG_STATE_HOME:-$HOME/.local/state}
colors="$state/quickshell/colors.json"
wall=$(head -n1 "$HOME/.cache/current_wallpaper" 2>/dev/null)

# ── the wallpaper, again only when it's another picture or it changed ──
stamp="$dir/.background.src"
if [[ -n $wall && -f $wall ]] && [[ "$(cat "$stamp" 2>/dev/null)" != "$wall $(stat -c %Y -- "$wall")" ]]; then
    tmp="$dir/.background.tmp.jpg"
    case ${wall,,} in
        *.mp4 | *.webm | *.mkv | *.mov | *.gif)
            ffmpeg -loglevel error -y -i "$wall" -frames:v 1 -vf "scale='min(2560,iw)':-2" -q:v 3 "$tmp" ;;
        *)
            magick "${wall}[0]" -auto-orient -resize '2560x1440>' -strip -quality 88 "$tmp" ;;
    esac && [[ -s $tmp ]] && chmod 644 "$tmp" && mv -f -- "$tmp" "$dir/background.jpg" \
        && printf '%s %s\n' "$wall" "$(stat -c %Y -- "$wall")" >"$stamp"
    rm -f -- "$tmp"
fi

# ── the colours, a strip of pixels ──
# A marker pixel (97, 117, 1: version 1), then one per name below, in the
# order of paletteNames in config/greeter/LoginScreen.qml (change both together); a
# missing colour is a clear pixel, the theme's default.
if [[ -f $colors ]]; then
    tmp="$dir/.palette.tmp.png"
    python3 -I - "$colors" "$tmp" <<'PY' && chmod 644 "$tmp" && mv -f -- "$tmp" "$dir/palette.png"
import json, re, struct, sys, zlib
NAMES = ["surface_container_lowest", "primary", "on_primary", "surface_container", "on_surface",
         "on_surface_variant", "outline_variant", "error", "on_error"]
src, out = sys.argv[1], sys.argv[2]
try:
    data = json.load(open(src))
except (OSError, ValueError):
    sys.exit(1)
if not isinstance(data, dict):
    sys.exit(1)
px = [(97, 117, 1, 255)]
for name in NAMES:
    v = str(data.get(name, ""))
    px.append((int(v[1:3], 16), int(v[3:5], 16), int(v[5:7], 16), 255)
              if re.fullmatch(r"#[0-9a-fA-F]{6}([0-9a-fA-F]{2})?", v) else (0, 0, 0, 0))
# a plain RGBA PNG, one row (no colour-space chunks: the values read back as written)
def chunk(kind, body):
    return struct.pack(">I", len(body)) + kind + body + struct.pack(">I", zlib.crc32(kind + body))
row = b"\x00" + b"".join(bytes(p) for p in px)
png = (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", len(px), 1, 8, 6, 0, 0, 0))
       + chunk(b"IDAT", zlib.compress(row)) + chunk(b"IEND", b""))
open(out, "wb").write(png)
PY
    rm -f -- "$tmp"
fi
exit 0
