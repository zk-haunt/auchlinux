#!/usr/bin/env bash
# localsend.sh: LocalSend, Wi-Fi file sharing with phones and other computers
# (no account). Super+Alt+L and the Tools card's Quick Share tile open it; it's
# focused when it's already open.
#
#   localsend.sh            open or focus it
#   localsend.sh --status   one JSON line for the Tools card and its tile
#
# It needs port 53317 open in the firewall, TCP for transfers and UDP to be
# found; without it this computer never shows up on the other device:
#     sudo ufw allow 53317/tcp && sudo ufw allow 53317/udp
# Installed as the Flatpak (install-pac-nsetup.sh); a native build is used
# first if there is one.

# no -e: bound to keys and clicks (see menu-shim.sh)
set -uo pipefail

FLATPAK_ID="org.localsend.localsend_app"

launch=()
for c in localsend_app localsend; do
    command -v "$c" &>/dev/null && { launch=("$c"); break; }
done
# the user install first, then a system one
if (( ! ${#launch[@]} )) && command -v flatpak &>/dev/null; then
    if flatpak info --user "$FLATPAK_ID" &>/dev/null || flatpak info "$FLATPAK_ID" &>/dev/null; then
        launch=(flatpak run "$FLATPAK_ID")
    fi
fi

if [[ ${1:-} == --status ]]; then
    if (( ! ${#launch[@]} )); then
        printf '{"text":"󰒗","class":"none","summary":"Needs LocalSend (flatpak install flathub %s)","on":false}\n' "$FLATPAK_ID"
    # by name: -f would also match localsend.sh or an editor
    elif pgrep -x 'localsend_app|localsend' >/dev/null; then
        printf '{"text":"󰒗","class":"active","summary":"Open: ready to send and receive","on":true}\n'
    else
        printf '{"text":"󰒗","class":"ok","summary":"Send files to phones and computers nearby","on":false}\n'
    fi
    exit 0
fi

(( ${#launch[@]} )) || {
    notify-send -u critical "LocalSend" "Not installed.\nflatpak install --user flathub $FLATPAK_ID"
    exit 1
}

# focus by address: the Lua dispatch doesn't match by class
addr=$(hyprctl clients -j 2>/dev/null | jq -r '[.[] | select(.class | test("localsend"; "i"))][0].address // empty')
if [[ $addr =~ ^0x[0-9a-f]+$ ]]; then
    hyprctl dispatch "hl.dsp.focus({ window = \"address:$addr\" })" >/dev/null 2>&1
    exit 0
fi

exec "${launch[@]}"
