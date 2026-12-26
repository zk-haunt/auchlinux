#!/usr/bin/env bash
# Quick Share: opens LocalSend (files to nearby devices, no account) from the
# Quick Share tool and tile.
#
#   quick-share.sh            open LocalSend (Flatpak or installed)
#   quick-share.sh --status   one JSON line for the tools card and its tile

# no -e: bound to clicks (see menu-shim.sh)
set -uo pipefail

app() {
    if command -v localsend_app >/dev/null; then echo localsend_app
    elif command -v localsend >/dev/null; then echo localsend
    elif flatpak info org.localsend.localsend_app >/dev/null 2>&1; then echo "flatpak run org.localsend.localsend_app"
    fi
}

if [[ ${1:-} == --status ]]; then
    a=$(app)
    if [[ -z $a ]]; then
        printf '{"text":"󰒗","class":"none","summary":"Needs LocalSend (flatpak install flathub org.localsend.localsend_app)","on":false}\n'
    # by name: -f would also match localsend.sh or an editor
    elif pgrep -x 'localsend_app|localsend' >/dev/null; then
        printf '{"text":"󰒗","class":"active","summary":"Open: ready to send and receive","on":true}\n'
    else
        printf '{"text":"󰒗","class":"ok","summary":"Send files to phones and computers nearby","on":false}\n'
    fi
    exit 0
fi

a=$(app)
[[ -n $a ]] || { notify-send -a "Quick Share" "Quick Share" "LocalSend isn't installed: flatpak install flathub org.localsend.localsend_app"; exit 1; }
# shellcheck disable=SC2086
setsid -f $a >/dev/null 2>&1
