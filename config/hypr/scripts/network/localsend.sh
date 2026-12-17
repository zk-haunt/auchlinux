#!/usr/bin/env bash
# Opens LocalSend (Super+Alt+L), Wi-Fi file sharing with phones and other
# computers; focuses it when it's already open.
# It needs port 53317 open in the firewall, TCP for transfers and UDP to be
# found; without it this computer never shows up on the other device:
#     sudo ufw allow 53317/tcp && sudo ufw allow 53317/udp
# Installed as the Flatpak (install-pac-nsetup.sh); a native build is used
# first if there is one.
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
