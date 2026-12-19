#!/usr/bin/env bash
# The cursor and GTK themes bundled in assets/themes, each file checked
# against its SHA-256 before unpacking (no network). Ones already there stay.
#
#   install-themes.sh                 cursors, the GTK theme and MacTahoe
#   install-themes.sh cursors|gtk|tahoe   one of them
#   install-themes.sh fetch NAME      check an archive, print its path
set -euo pipefail

ICONS="$HOME/.icons"
THEMES="$HOME/.themes"
ASSETS="$(cd "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)/assets/themes"

# name | file in assets/themes | SHA-256
ITEMS=(
    "Bibata-Modern-Ice|bibata/Bibata-Modern-Ice.tar.xz|a68cae60c4dc706350e194ebc91c5fe48bc7bc9d59e119555834a2a7ee5078ef"
    "Bibata-Modern-Classic|bibata/Bibata-Modern-Classic.tar.xz|7d3495864e5bbef02f5e77de760b2905903b63c71495a78ef6306d19a3b556d8"
    "hypr_Bibata-Modern-Ice|bibata/hypr_Bibata-Modern-Ice.tar.gz|d5f8124479cd3ab67ab68547aa2313a67cd8da56a8660495f5f547bba3d2d102"
    "Gtk_Wallbash|hyde/Gtk_Wallbash.tar.gz|bb9d49ff2d4da2df8392868d6dce7e81d48e1d431a3db6fbb6501251cca47d00"
    "MacTahoe-Dark|mactahoe/MacTahoe-Dark.tar.xz|08e816e5352247955d1cfa64b44af0aeee77cfbc52b52b4f4d4becf650cf5e15"
    "MacTahoe-Light|mactahoe/MacTahoe-Light.tar.xz|cfbc592771b487e51375f28d4a3d25cb94d3abaaaece57d6b371d8186d308991"
)

fetch() {
    local item name file sum
    for item in "${ITEMS[@]}"; do
        IFS='|' read -r name file sum <<<"$item"
        [[ $name == "$1" ]] || continue
        # (sha256sum's report to stderr: stdout is the path)
        if ! echo "$sum  $ASSETS/$file" | sha256sum --check --quiet --strict >&2; then
            echo "$name: assets/themes/$file is missing or not the pinned file: nothing was installed." >&2
            return 1
        fi
        echo "$ASSETS/$file"
        return 0
    done
    echo "No theme called '$1'." >&2
    return 1
}

cursors() {
    mkdir -p "$ICONS"
    local c f
    for c in Bibata-Modern-Ice Bibata-Modern-Classic; do
        if [[ -d $ICONS/$c ]]; then echo "$c: already there"; continue; fi
        f=$(fetch "$c")
        tar -xJf "$f" -C "$ICONS"
        echo "$c: installed"
    done
    # Hyprland's own format, in the same folder
    if [[ ! -f $ICONS/Bibata-Modern-Ice/manifest.hl ]]; then
        f=$(fetch hypr_Bibata-Modern-Ice)
        tar -xzf "$f" -C "$ICONS/Bibata-Modern-Ice"
        echo "Bibata-Modern-Ice: hyprcursors added"
    fi
}

gtk() {
    mkdir -p "$THEMES"
    if [[ -d $THEMES/Wallbash-Gtk ]]; then echo "Wallbash-Gtk: already there"; return 0; fi
    local f; f=$(fetch Gtk_Wallbash)
    tar -xzf "$f" -C "$THEMES"
    echo "Wallbash-Gtk: installed"
}

# MacTahoe (the tahoe style): CSS and pictures only; its install.sh isn't run
tahoe() {
    mkdir -p "$THEMES"
    local t f
    for t in MacTahoe-Dark MacTahoe-Light; do
        if [[ -d $THEMES/$t || -d ${XDG_DATA_HOME:-$HOME/.local/share}/themes/$t ]]; then echo "$t: already there"; continue; fi
        f=$(fetch "$t")
        tar -xJf "$f" -C "$THEMES"
        echo "$t: installed"
    done
}

case ${1:-all} in
    all)     cursors; gtk; tahoe ;;
    cursors) cursors ;;
    gtk)     gtk ;;
    tahoe)   tahoe ;;
    fetch)   [[ -n ${2:-} ]] || { echo "usage: ${0##*/} fetch NAME" >&2; exit 2; }; fetch "$2" ;;
    *)       echo "usage: ${0##*/} [cursors | gtk | tahoe | fetch NAME]" >&2; exit 2 ;;
esac
