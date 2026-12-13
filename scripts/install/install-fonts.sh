#!/usr/bin/env bash
# Fonts the desktop styles need that Arch doesn't package, bundled in
# assets/fonts (each with its licence; sources and SHA-256s in SOURCES.txt).
# Installed for you only (~/.local/share/fonts/auch), each file checked first.
#
#   install-fonts.sh              every style's fonts
#   install-fonts.sh STYLE        one style's: spyms, aluminium, tahoe,
#                                 pacman, eclipse, cypher
#   install-fonts.sh --list       what would be installed
#
#   spyms       Selawik (Segoe UI's open stand-in), Fluent UI icons
#   aluminium   Google Sans Flex, Readex Pro (end-4's quote pill)
#   tahoe       Phosphor icons (SF Symbols' stand-in)
#   pacman      Doto (dot matrix), Space Grotesk
#   eclipse     Geist (the Eclipse style's type)
#   cypher      Oxanium, Share Tech Mono
set -euo pipefail
FONT_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/fonts/auch"
ASSETS="$(cd "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)/assets/fonts"

# style | folder in assets/fonts
ITEMS=(
    "spyms|selawik"
    "spyms|fluent-icons"
    "aluminium|google-sans-flex"
    "aluminium|readex-pro"
    "tahoe|phosphor"
    "pacman|doto"
    "pacman|space-grotesk"
    "eclipse|geist"
    "cypher|oxanium"
    "cypher|share-tech-mono"
)

want=${1:-all}
case $want in
    all | spyms | aluminium | tahoe | pacman | eclipse | cypher) ;;
    --list)
        for item in "${ITEMS[@]}"; do
            IFS='|' read -r style folder <<<"$item"
            files=("$ASSETS/$folder"/*)
            printf '%-10s %-16s %s\n' "$style" "$folder" "${files[*]##*/}"
        done
        exit 0
        ;;
    *)
        echo "usage: ${0##*/} [spyms|aluminium|tahoe|pacman|eclipse|cypher|--list]" >&2
        exit 2
        ;;
esac

[[ -f $ASSETS/SOURCES.txt ]] || { echo "No $ASSETS/SOURCES.txt: run this from a full copy of the repo." >&2; exit 1; }

# verified FOLDER: every file of it matches its SHA-256 in SOURCES.txt
verified() {
    local file sum
    while IFS='|' read -r file sum; do
        echo "$sum  $ASSETS/$1/$file" | sha256sum --check --quiet --strict || return 1
    done < <(awk -F' *[|] *' -v f="$1" '$1 == f && NF >= 3 { print $2 "|" $3 }' "$ASSETS/SOURCES.txt")
}

n=0
for item in "${ITEMS[@]}"; do
    IFS='|' read -r style folder <<<"$item"
    [[ $want == all || $want == "$style" ]] || continue
    if ! verified "$folder"; then
        echo "$folder: missing, or not the files SOURCES.txt pins: skipped." >&2
        continue
    fi
    mkdir -p "$FONT_DIR/$folder"
    install -m 0644 -- "$ASSETS/$folder"/* "$FONT_DIR/$folder/"
    echo "Installed $folder -> $FONT_DIR/$folder"
    n=$((n + 1))
done
(( n )) && fc-cache -f "$FONT_DIR" >/dev/null
echo "Done; new windows see the fonts at once, running apps after a restart."
