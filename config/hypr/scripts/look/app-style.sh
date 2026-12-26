#!/usr/bin/env bash
# app-style.sh: the apps' side of the desktop style (Ctrl+Alt+W, change-style.sh): pacman dresses Dolphin
# as Nothing OS, aluminium gives it Google Sans Flex, tahoe sets MacTahoe icons and GTK theme (GTK 3 and
# libadwaita); other styles go back to the wallpaper's colours (wall-menu.sh). Also writes GTK's user CSS
# (gtk-3.0/gtk.css, gtk-4.0/gtk.css) that decides whether matugen's colors.css loads.
#
#   app-style.sh          for the style in use (~/.local/state/auch/style)
#   app-style.sh NAME     for style NAME
#
# Pacman's Dolphin only: black views, white Space Grotesk type, Nothing red (#D71921) accents, white Papirus
# folders, via its own Kvantum theme (KvAuchPacman, from scripts/extras/make-pacman-kvantum.py), colour scheme,
# icon theme and view font in dolphinrc (which wins over kdeglobals). An open Dolphin changes on reopen.
# apply-config.sh runs this after a deploy, which resets dolphinrc and kvantum.kvconfig.

# -u and pipefail, but NOT -e: run from a key; see menu-shim.sh.
set -uo pipefail

CONF="${XDG_CONFIG_HOME:-$HOME/.config}"
DATA="${XDG_DATA_HOME:-$HOME/.local/share}"
STATE="${XDG_STATE_HOME:-$HOME/.local/state}/auch/style"
style=${1:-$(cat "$STATE" 2>/dev/null)}
style=${style:-material}

command -v kwriteconfig6 >/dev/null || { echo "app-style.sh: kwriteconfig6 is missing (kconfig)" >&2; exit 1; }

SCHEME=AuchPacman
ICONS=AuchPacman
FONT="Space Grotesk,10,-1,5,400,0,0,0,0,0,0,0,0,0,0,1"
MODES=(IconsMode DetailsMode CompactMode)

# K FILE GROUP KEY VALUE: write a key; K FILE GROUP KEY: delete it.
k() {
    if (( $# == 4 )); then
        kwriteconfig6 --file "$1" --group "$2" --key "$3" -- "$4"
    else
        kwriteconfig6 --file "$1" --group "$2" --key "$3" --delete
    fi
}
kread() { kreadconfig6 --file "$1" --group "$2" --key "$3" 2>/dev/null; }

# Nothing's colours for KDE's colour roles: views, places panel, tooltips, what Kvantum doesn't draw.
write_scheme() {
    local f="$DATA/color-schemes/$SCHEME.colors" g
    mkdir -p "${f%/*}"
    {
        printf '[General]\nName=Auch Nothing\nColorScheme=%s\n\n' "$SCHEME"
        # group  background  alternate  text  muted
        while read -r g bg alt fg muted; do
            printf '[Colors:%s]\nBackgroundNormal=%s\nBackgroundAlternate=%s\n' "$g" "$bg" "$alt"
            printf 'ForegroundNormal=%s\nForegroundInactive=%s\nForegroundActive=215,25,33\n' "$fg" "$muted"
            printf 'ForegroundLink=215,25,33\nForegroundVisited=160,20,26\nForegroundNegative=215,25,33\n'
            printf 'ForegroundNeutral=255,176,32\nForegroundPositive=140,140,140\n'
            printf 'DecorationFocus=255,255,255\nDecorationHover=140,140,140\n\n'
        done <<'EOF'
Window 0,0,0 14,14,14 255,255,255 140,140,140
View 0,0,0 8,8,8 255,255,255 140,140,140
Button 28,28,28 42,42,42 255,255,255 140,140,140
Selection 46,46,46 58,58,58 255,255,255 200,200,200
Tooltip 28,28,28 14,14,14 255,255,255 140,140,140
Complementary 0,0,0 14,14,14 255,255,255 140,140,140
Header 0,0,0 14,14,14 255,255,255 140,140,140
EOF
        printf '[ColorEffects:Disabled]\nColor=40,40,40\nColorAmount=0\nColorEffect=0\nContrastAmount=0.6\nContrastEffect=1\nIntensityAmount=0.1\nIntensityEffect=2\n\n'
        printf '[ColorEffects:Inactive]\nChangeSelectionColor=false\nEnable=false\n\n'
        printf '[WM]\nactiveBackground=0,0,0\nactiveForeground=255,255,255\ninactiveBackground=0,0,0\ninactiveForeground=140,140,140\n'
    } >"$f.tmp" && mv -f "$f.tmp" "$f"
}

# Papirus-Dark with white folders (what papirus-folders does system-wide), as our own theme of links into
# Papirus in ~/.local/share/icons; remade each time.
write_icons() {
    local papirus=/usr/share/icons/Papirus out="$DATA/icons/$ICONS" dir link target white dirs=()
    [[ -d $papirus ]] || return 1
    rm -rf -- "${out:?}"
    mkdir -p "$out"
    for dir in "$papirus"/*/places; do
        [[ -d $dir ]] || continue
        local size=${dir%/places}; size=${size##*/}
        # every link ending at a blue icon, to its white twin
        for link in "$dir"/*.svg; do
            [[ -L $link ]] || continue
            target=$(readlink -f "$link")
            [[ ${target##*/} == *-blue* ]] || continue
            white=${target%/*}/$(basename "${target/-blue/-white}")
            [[ -e $white ]] || continue
            mkdir -p "$out/$size/places"
            ln -sfn "$white" "$out/$size/places/${link##*/}"
        done
        # small sizes: plain blue folder.svg with a white one beside it
        if [[ ! -L $dir/folder.svg && -e $dir/folder-white.svg ]]; then
            mkdir -p "$out/$size/places"
            ln -sfn "$dir/folder-white.svg" "$out/$size/places/folder.svg"
        fi
        [[ -d $out/$size/places ]] && dirs+=("$size/places")
    done
    {
        printf '[Icon Theme]\nName=Auch Nothing\nComment=Papirus-Dark with white folders (hypr/scripts/look/app-style.sh)\nInherits=Papirus-Dark,breeze-dark,hicolor\n'
        printf 'Directories=%s\n\n' "$(IFS=,; echo "${dirs[*]}")"
        for dir in "${dirs[@]}"; do
            local size=${dir%%/*} n=${dir%%x*} scale=1
            [[ $size == *@2x ]] && { scale=2; n=${n%%@*}; }
            [[ $size == scalable ]] && n=64
            printf '[%s]\nContext=Places\nSize=%s\nScale=%s\nType=Fixed\n\n' "$dir" "$n" "$scale"
        done
    } >"$out/index.theme"
}

pacman_on() {
    write_scheme
    k "$CONF/Kvantum/kvantum.kvconfig" Applications KvAuchPacman dolphin
    k "$CONF/dolphinrc" UiSettings ColorScheme "$SCHEME"
    if write_icons; then
        k "$CONF/dolphinrc" Icons Theme "$ICONS"
    fi
    for m in "${MODES[@]}"; do
        k "$CONF/dolphinrc" "$m" UseSystemFont false
        k "$CONF/dolphinrc" "$m" ViewFont "$FONT"
    done
}

# aluminium's Dolphin: wallpaper colours (KvAuchMatugen) in Google Sans Flex, like ChromeOS Files.
GFONT="Google Sans Flex,10,-1,5,400,0,0,0,0,0,0,0,0,0,0,1"
aluminium_on() {
    pacman_off
    fc-list -q "Google Sans Flex" || return 0
    for m in "${MODES[@]}"; do
        k "$CONF/dolphinrc" "$m" UseSystemFont false
        k "$CONF/dolphinrc" "$m" ViewFont "$GFONT"
    done
}

aluminium_off() {
    [[ -f $CONF/dolphinrc ]] || return 0
    for m in "${MODES[@]}"; do
        if [[ $(kread "$CONF/dolphinrc" "$m" ViewFont) == "$GFONT" ]]; then
            k "$CONF/dolphinrc" "$m" ViewFont
            k "$CONF/dolphinrc" "$m" UseSystemFont
        fi
    done
}

# tahoe icons: MacTahoe (vinceliuice's, installed in ~/.local/share/icons; dark set in dark mode) for Qt apps
# (qt5ct, qt6ct, kdeglobals) and GTK (settings.ini, gsettings). The previous themes are kept in
# ~/.local/state/auch/icons-before-tahoe for tahoe_off. No MacTahoe: no change.
ICON_KEEP="${XDG_STATE_HOME:-$HOME/.local/state}/auch/icons-before-tahoe"
DATA_DIRS=("${XDG_DATA_HOME:-$HOME/.local/share}/icons" /usr/share/icons)

have_theme() { local d; for d in "${DATA_DIRS[@]}"; do [[ -d $d/$1 ]] && return 0; done; return 1; }

icons_now() {   # qt6 qt5 kde gtk3 gtk4 gsettings, one a line
    sed -n 's/^icon_theme=//p' "$CONF/qt6ct/qt6ct.conf" 2>/dev/null | head -n1
    sed -n 's/^icon_theme=//p' "$CONF/qt5ct/qt5ct.conf" 2>/dev/null | head -n1
    kread "$CONF/kdeglobals" Icons Theme
    sed -n 's/^gtk-icon-theme-name=//p' "$CONF/gtk-3.0/settings.ini" 2>/dev/null | head -n1
    sed -n 's/^gtk-icon-theme-name=//p' "$CONF/gtk-4.0/settings.ini" 2>/dev/null | head -n1
    gsettings get org.gnome.desktop.interface icon-theme 2>/dev/null | tr -d "'"
}

icons_set() {   # qt6 qt5 kde gtk3 gtk4 gsettings
    [[ -n ${1:-} && -f $CONF/qt6ct/qt6ct.conf ]] && sed -i "s|^icon_theme=.*|icon_theme=$1|" "$CONF/qt6ct/qt6ct.conf"
    [[ -n ${2:-} && -f $CONF/qt5ct/qt5ct.conf ]] && sed -i "s|^icon_theme=.*|icon_theme=$2|" "$CONF/qt5ct/qt5ct.conf"
    [[ -n ${3:-} ]] && k "$CONF/kdeglobals" Icons Theme "$3"
    [[ -n ${4:-} && -f $CONF/gtk-3.0/settings.ini ]] && sed -i "s|^gtk-icon-theme-name=.*|gtk-icon-theme-name=$4|" "$CONF/gtk-3.0/settings.ini"
    [[ -n ${5:-} && -f $CONF/gtk-4.0/settings.ini ]] && sed -i "s|^gtk-icon-theme-name=.*|gtk-icon-theme-name=$5|" "$CONF/gtk-4.0/settings.ini"
    [[ -n ${6:-} ]] && gsettings set org.gnome.desktop.interface icon-theme "$6" 2>/dev/null
    return 0
}

tahoe_on() {
    have_theme MacTahoe || return 0
    local mode t
    mode=$(cat "${XDG_STATE_HOME:-$HOME/.local/state}/auch/theme-mode" 2>/dev/null)
    t=MacTahoe; [[ $mode == light ]] || { have_theme MacTahoe-dark && t=MacTahoe-dark; }
    # keep the old themes once, never a MacTahoe; read whole first (`| grep -q` stops early, pipefail fails)
    local now; now=$(icons_now)
    if [[ ! -s $ICON_KEEP ]] && ! grep -q '^MacTahoe' <<<"$now"; then
        mkdir -p "${ICON_KEEP%/*}"
        icons_now >"$ICON_KEEP"
    fi
    icons_set "$t" "$t" "$t" "$t" "$t" "$t"
}

tahoe_off() {
    [[ -s $ICON_KEEP ]] || return 0
    local now; now=$(icons_now)
    grep -q '^MacTahoe' <<<"$now" || { rm -f "$ICON_KEEP"; return 0; }
    local -a was
    mapfile -t was <"$ICON_KEEP"
    icons_set "${was[@]}"
    rm -f "$ICON_KEEP"
}

# ── GTK: MacTahoe in tahoe, the wallpaper's colours elsewhere ─────────────
# MacTahoe-Dark/Light (vinceliuice's MacTahoe-gtk-theme, MIT; prebuilt release in ~/.local/share/themes) is the
# GTK 3 theme in tahoe, by mode; libadwaita ignores theme names, so GTK 4's user CSS imports it. The previous
# theme is kept in ~/.local/state/auch/gtk-before-tahoe for gtk_off. No MacTahoe: no change. Font stays Inter.
GTK_KEEP="${XDG_STATE_HOME:-$HOME/.local/state}/auch/gtk-before-tahoe"
THEME_DIRS=("$HOME/.themes" "${XDG_DATA_HOME:-$HOME/.local/share}/themes" /usr/share/themes)

gtk_dir() { local d; for d in "${THEME_DIRS[@]}"; do [[ -d $d/$1 ]] && { echo "$d/$1"; return 0; }; done; return 1; }

write_file() {   # FILE TEXT: all at once (GTK may read it any moment)
    mkdir -p "${1%/*}"
    printf '%s\n' "$2" >"$1.tmp" && mv -f -- "$1.tmp" "$1"
}

# what GTK loads over its theme: tahoe THEME-DIR, or the wallpaper's colours
gtk_css() {
    local head="/* Written by hypr/scripts/look/app-style.sh for the desktop style; the
   wallpaper's colours are in colors.css beside it (matugen). Edit that
   script, not this file. */"
    if [[ ${1:-} == tahoe ]]; then
        write_file "$CONF/gtk-3.0/gtk.css" "$head
/* tahoe: MacTahoe is the GTK theme, nothing over it */"
        write_file "$CONF/gtk-4.0/gtk.css" "$head
/* tahoe: libadwaita apps in MacTahoe too */
@import url(\"file://$2/gtk-4.0/gtk.css\");"
        # libadwaita's dark sheet: MacTahoe's dark
        rm -f -- "$CONF/gtk-4.0/gtk-dark.css"
        write_file "$CONF/gtk-4.0/gtk-dark.css" "$head
@import url(\"file://${2%-*}-Dark/gtk-4.0/gtk.css\");"
    else
        write_file "$CONF/gtk-3.0/gtk.css" "$head
@import url(\"colors.css\");"
        write_file "$CONF/gtk-4.0/gtk.css" "$head
/* libadwaita apps ignore the theme's name: adw-gtk3-dark here, the
   wallpaper's colours over it */
@import url(\"file:///usr/share/themes/adw-gtk3-dark/gtk-4.0/gtk.css\");
@import url(\"colors.css\");"
        if [[ ! -L $CONF/gtk-4.0/gtk-dark.css && -e /usr/share/themes/adw-gtk3-dark/gtk-4.0/gtk-dark.css ]]; then
            rm -f -- "$CONF/gtk-4.0/gtk-dark.css"
            ln -s /usr/share/themes/adw-gtk3-dark/gtk-4.0/gtk-dark.css "$CONF/gtk-4.0/gtk-dark.css"
        fi
    fi
}

gtk_now() {
    gsettings get org.gnome.desktop.interface gtk-theme 2>/dev/null | tr -d "'"
}

gtk_set() {   # THEME
    local f
    [[ -n ${1:-} ]] || return 0
    gsettings set org.gnome.desktop.interface gtk-theme "$1" 2>/dev/null
    for f in "$CONF"/gtk-{3,4}.0/settings.ini; do
        [[ -f $f ]] && sed -i --follow-symlinks "s|^gtk-theme-name=.*|gtk-theme-name=$1|" "$f"
    done
    return 0
}

gtk_on() {
    local mode t dir now
    mode=$(cat "${XDG_STATE_HOME:-$HOME/.local/state}/auch/theme-mode" 2>/dev/null)
    t=MacTahoe-Dark; [[ $mode == light ]] && t=MacTahoe-Light
    dir=$(gtk_dir "$t") || { gtk_css other; return 0; }
    now=$(gtk_now)
    if [[ ! -s $GTK_KEEP ]] && ! grep -q '^MacTahoe' <<<"$now"; then
        mkdir -p "${GTK_KEEP%/*}"
        printf '%s\n' "$now" >"$GTK_KEEP"
    fi
    gtk_css tahoe "$dir"
    gtk_set "$t"
}

gtk_off() {
    gtk_css other
    [[ -s $GTK_KEEP ]] || return 0
    local -a was
    mapfile -t was <"$GTK_KEEP"
    # only if still MacTahoe's (a theme picked later stays)
    if [[ $(gtk_now) == MacTahoe* ]] || grep -q '^gtk-theme-name=MacTahoe' "$CONF/gtk-3.0/settings.ini" 2>/dev/null; then
        gtk_set "${was[0]:-}"
    fi
    rm -f "$GTK_KEEP"
}

# Undo only what pacman_on set (a scheme or font picked in Dolphin stays).
pacman_off() {
    [[ -f $CONF/Kvantum/kvantum.kvconfig ]] && k "$CONF/Kvantum/kvantum.kvconfig" Applications KvAuchPacman
    [[ -f $CONF/dolphinrc ]] || return 0
    [[ $(kread "$CONF/dolphinrc" UiSettings ColorScheme) == "$SCHEME" ]] && k "$CONF/dolphinrc" UiSettings ColorScheme
    [[ $(kread "$CONF/dolphinrc" Icons Theme) == "$ICONS" ]] && k "$CONF/dolphinrc" Icons Theme
    for m in "${MODES[@]}"; do
        if [[ $(kread "$CONF/dolphinrc" "$m" ViewFont) == "$FONT" ]]; then
            k "$CONF/dolphinrc" "$m" ViewFont
            k "$CONF/dolphinrc" "$m" UseSystemFont
        fi
    done
}

case $style in
    pacman)    aluminium_off; tahoe_off; gtk_off; pacman_on ;;
    aluminium) tahoe_off; gtk_off; aluminium_on ;;
    tahoe)      pacman_off; aluminium_off; tahoe_on; gtk_on ;;
    *)          pacman_off; aluminium_off; tahoe_off; gtk_off ;;
esac
