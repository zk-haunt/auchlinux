#!/usr/bin/env bash
# gtk-font-picker.sh: a font family and size, applied live to GTK 3 and 4,
# GSettings, and XWayland apps (xsettingsd). The GTK theme picker's Font menu.
#
#   gtk-font-picker.sh                 the menus
#   gtk-font-picker.sh FAMILY [SIZE]   that font, no menu (Eclipse's Settings →
#                                      Personalization uses it)

# no -e: bound to keys (see menu-shim.sh)
set -uo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/../lib/menu-shim.sh"

current=$(gsettings get org.gnome.desktop.interface font-name 2>/dev/null | tr -d "'")

# All installed font families, one per line, deduped + sorted.
families=$(fc-list : family | sed 's/,.*//' | sort -u | grep -v '^$')

if [[ -n ${1:-} ]]; then
    # only an installed family (the name goes into files)
    grep -qxF -- "$1" <<<"$families" || { echo "gtk-font-picker.sh: no font family '$1'" >&2; exit 1; }
    family=$1
    size=${2:-11}
    quiet=true
else
    family=$(echo "$families" | rofi -dmenu -i -no-custom -p "Font (now: ${current:-default})")
    [ -z "$family" ] && exit 0

    # Pick a size (type a custom number too: no -no-custom here on purpose).
    size=$(printf '%s\n' 9 10 11 12 13 14 16 | rofi -dmenu -i -p "Size")
    [ -z "$size" ] && size=11
    quiet=false
fi

[[ $size =~ ^[0-9]{1,2}(\.[0-9])?$ ]] || size=11
font="$family $size"

gsettings set org.gnome.desktop.interface font-name "$font"

# GTK 3 and 4: the line replaced, or added under [Settings]
for d in gtk-3.0 gtk-4.0; do
    f="$HOME/.config/$d/settings.ini"
    mkdir -p "${f%/*}"
    [[ -s $f ]] || printf '[Settings]\n' > "$f"
    tmp=$(mktemp "$f.XXXXXX") || continue
    awk -v v="$font" '/^[[:space:]]*gtk-font-name[[:space:]]*=/ { print "gtk-font-name=" v; done = 1; next } { print }
        END { if (!done) print "gtk-font-name=" v }' "$f" > "$tmp" && mv -f -- "$tmp" "$f"
done

# xsettingsd: XWayland and GTK 2 apps
xs="$HOME/.config/xsettingsd/xsettingsd.conf"
if [ -f "$xs" ]; then
    tmp=$(mktemp "$xs.XXXXXX") && awk -v v="$font" '/^Gtk\/FontName/ { print "Gtk/FontName \"" v "\""; done = 1; next } { print }
        END { if (!done) print "Gtk/FontName \"" v "\"" }' "$xs" > "$tmp" && mv -f -- "$tmp" "$xs"
    pkill -HUP xsettingsd 2>/dev/null
fi

$quiet || notify-send -u low "GTK Font" "Set to $font"
