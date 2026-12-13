#!/usr/bin/env bash
# Icon themes Arch doesn't package, bundled in assets/icons (licence and
# source beside them) and checked against their SHA-256 before unpacking.
# Installed for you only (~/.local/share/icons), no sudo, no network.
#
#   install-icons.sh [tahoe]      WhiteSur, the Tahoe style's dock icons
#   install-icons.sh --force      install again over the copy already there
#
# WhiteSur's own install.sh does the copying (read at this commit: it only
# copies, recolours with sed, links and runs gtk-update-icon-cache, under
# ~/.local/share/icons). Web links left inside its SVGs are cut afterwards.
set -euo pipefail

ICON_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/icons"

# vinceliuice/WhiteSur-icon-theme at its 2026-09-10 tag (GPL-3.0)
WHITESUR=73d8040da51a9ed74e47c7366e7e9ff437601a5c
WHITESUR_SHA256=96661649071d8a9664b40d42abea75286175234473106156e9a4b25f54e6cb0c
WHITESUR_TAR="$(cd "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)/assets/icons/whitesur/WhiteSur-icon-theme-$WHITESUR.tar.gz"

force=false
case ${1:-all} in
    all | tahoe) ;;
    --force) force=true ;;
    *) echo "usage: ${0##*/} [tahoe | --force]" >&2; exit 2 ;;
esac

if [[ -f $ICON_DIR/WhiteSur/index.theme ]] && ! $force; then
    echo "WhiteSur: already there (--force installs it again)."
    exit 0
fi

command -v gtk-update-icon-cache >/dev/null || { echo "gtk-update-icon-cache is needed (gtk3)" >&2; exit 1; }
if ! echo "$WHITESUR_SHA256  $WHITESUR_TAR" | sha256sum --check --quiet --strict; then
    echo "WhiteSur: assets/icons/whitesur is missing or not the pinned file: nothing installed." >&2
    exit 1
fi

tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
mkdir -p "$tmp/src" "$ICON_DIR"
tar -xzf "$WHITESUR_TAR" -C "$tmp/src" --strip-components=1
bash "$tmp/src/install.sh" -d "$ICON_DIR"

# icons never reach out, whatever renders them
for theme in WhiteSur WhiteSur-light WhiteSur-dark; do
    [[ -d $ICON_DIR/$theme ]] || continue
    # (no match is fine: grep's 1 must not end the script under pipefail)
    { grep -rlZE 'href="https?:' --include='*.svg' "$ICON_DIR/$theme" 2>/dev/null || true; } |
        xargs -0 -r sed -i -E 's#(xlink:)?href="https?:[^"]*"##g'
done
echo "Done: WhiteSur in $ICON_DIR."
