#!/usr/bin/env bash
# QR codes (Super+Q): two ways.
#   Scan   pick the code on the screen; what it says goes to the clipboard
#          (screenshot.sh sq)
#   Make   the tools card's QR code page (config/quickshell/auch/tools/QrPage.qml):
#          a code from text, a link or the Wi-Fi you're on
# no -e: bound to keys (see menu-shim.sh)
set -uo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/../lib/menu-shim.sh"
S="$HOME/.config/hypr/scripts"

opt=$(printf '%s\n' \
    "󰄀  Scan a QR code on the screen" \
    "󰐲  Make a QR code from text or a link" \
    | rofi -dmenu -i -no-custom -p "QR code")
case "$opt" in
    *"Scan a QR code"*)
        # the menu has to be gone, or it's in the picture
        sleep 0.2
        exec "$S/capture/screenshot.sh" sq ;;
    *"Make a QR code"*)
        exec qs -c auch ipc call bar tool qr ;;
esac
