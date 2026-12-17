#!/usr/bin/env bash
# gtk-theme-picker.sh: GTK theme, icon theme, cursor theme and font (the font
# in gtk-font-picker.sh), written where GTK 3 and 4 and GSettings read them.
#
#   gtk-theme-picker.sh [gtk|icon|cursor|font]   that menu, else the four

# no -e: bound to keys (see menu-shim.sh)
set -uo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/../lib/menu-shim.sh"

LBL_GTK=$'\U0001F3AD  GTK Theme'
LBL_ICON=$'\U0001F3A8  Icon Theme'
LBL_CURSOR=$'\U0001F5B1\UFE0F  Cursor Theme'
LBL_FONT=$'\U0001F524  Font'

GTK3="$HOME/.config/gtk-3.0/settings.ini"
GTK4="$HOME/.config/gtk-4.0/settings.ini"

# set_ini FILE KEY VALUE: the key's line replaced, or added under [Settings]
set_ini() {
    local file=$1 key=$2 val=$3 tmp
    mkdir -p "${file%/*}"
    [[ -s $file ]] || printf '[Settings]\n' >"$file"
    tmp=$(mktemp "$file.XXXXXX") || return 1
    awk -v k="$key" -v v="$val" '
        $0 ~ "^[[:space:]]*" k "[[:space:]]*=" { print k "=" v; done = 1; next }
        { print }
        END { if (!done) print k "=" v }' "$file" >"$tmp" && mv -f -- "$tmp" "$file"
}

get_current() {   # gtk|icon|cursor
    local key line
    case $1 in
        gtk)    key=gtk-theme-name ;;
        icon)   key=gtk-icon-theme-name ;;
        cursor) gsettings get org.gnome.desktop.interface cursor-theme 2>/dev/null | tr -d "'"; return ;;
    esac
    while IFS= read -r line; do
        [[ $line =~ ^[[:space:]]*$key[[:space:]]*=[[:space:]]*(.*)$ ]] && { printf '%s' "${BASH_REMATCH[1]}"; return; }
    done 2>/dev/null <"$GTK3"
}

main_menu() {
    options="${LBL_GTK}\n${LBL_ICON}\n${LBL_CURSOR}\n${LBL_FONT}"
    echo -e "$options" | rofi -dmenu -i -no-custom -p "Theme Switcher"
}

# 1. GTK Theme selection
select_gtk() {
    local current=$(get_current "gtk")
    local list=$(find /usr/share/themes "$HOME/.themes" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | rev | cut -d '/' -f 1 | rev | sort -u)
    local selected=$(echo "$list" | rofi -dmenu -i -no-custom -p "GTK (Current: ${current:-default})")
    
    if [ -n "$selected" ]; then
        set_ini "$GTK3" gtk-theme-name "$selected"
        set_ini "$GTK4" gtk-theme-name "$selected"
        gsettings set org.gnome.desktop.interface gtk-theme "$selected"
        
        notify-send -u low "GTK Theme" "Changed to $selected"
    fi
}

# 2. Icon Theme selection
select_icon() {
    local current=$(get_current "icon")
    local list=$(find "$HOME/.icons" "$HOME/.local/share/icons" /usr/share/icons -mindepth 1 -maxdepth 2 -name "index.theme" 2>/dev/null | while read -r file; do
        dir=$(dirname "$file")
        if [ ! -d "$dir/cursors" ]; then
            basename "$dir"
        fi
    done | sort -u)
    
    local selected=$(echo "$list" | rofi -dmenu -i -no-custom -p "Icon Theme (Current: ${current:-default})")
    
    if [ -n "$selected" ]; then
        set_ini "$GTK3" gtk-icon-theme-name "$selected"
        set_ini "$GTK4" gtk-icon-theme-name "$selected"
        gsettings set org.gnome.desktop.interface icon-theme "$selected"
        
        notify-send -u low "Icon Theme" "Changed to $selected"
    fi
}

# 3. Cursor Theme selection
select_cursor() {
    local current=$(get_current "cursor")
    local list=$(find "$HOME/.icons" "$HOME/.local/share/icons" /usr/share/icons -mindepth 2 -maxdepth 2 -type d -name "cursors" 2>/dev/null | awk -F'/' '{print $(NF-1)}' | sort -u)
    local selected=$(echo "$list" | rofi -dmenu -i -no-custom -p "Cursor Theme (Current: ${current:-default})")
    
    if [ -n "$selected" ]; then
        gsettings set org.gnome.desktop.interface cursor-theme "$selected"
        # apps that ask for the default theme
        mkdir -p "$HOME/.icons/default"
        printf '[Icon Theme]\nInherits=%s\n' "$selected" > "$HOME/.icons/default/index.theme"
        # Hyprland's cursor env at the next login (env_var.lua reads this), and
        # now for this session
        mkdir -p "$HOME/.config/hypr/user"
        printf '%s\n' "$selected" > "$HOME/.config/hypr/user/cursor"
        set_ini "$GTK3" gtk-cursor-theme-name "$selected"
        set_ini "$GTK4" gtk-cursor-theme-name "$selected"
        hyprctl setcursor "$selected" "${XCURSOR_SIZE:-24}" >/dev/null

        notify-send -u low "Cursor Theme" "Changed to $selected (Restart apps to fully apply)"
    fi
}

if [ "${1:-}" == "cursor" ]; then
    select_cursor
    exit 0
elif [ "${1:-}" == "gtk" ]; then
    select_gtk
    exit 0
elif [ "${1:-}" == "icon" ]; then
    select_icon
    exit 0
elif [ "${1:-}" == "font" ]; then
    exec "$(dirname -- "${BASH_SOURCE[0]}")/gtk-font-picker.sh"
fi

choice=$(main_menu)
[[ -z $choice ]] && exit 0
case "$choice" in
    "${LBL_GTK}")
        select_gtk
        ;;
    "${LBL_ICON}")
        select_icon
        ;;
    "${LBL_CURSOR}")
        select_cursor
        ;;
    "${LBL_FONT}")
        exec "$(dirname -- "${BASH_SOURCE[0]}")/gtk-font-picker.sh"
        ;;
    *)
        notify-send -u critical "Theme Picker" "Unrecognised menu choice: $choice"
        exit 1
        ;;
esac
