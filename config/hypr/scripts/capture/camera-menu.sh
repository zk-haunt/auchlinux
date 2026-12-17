#!/usr/bin/env bash
# Camera menu (Super+Alt+C): the webcam (webcam.sh) and the phone as a
# webcam (phone-camera.sh).
# no -e: bound to keys (see menu-shim.sh)
set -uo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/../lib/menu-shim.sh"

S="$HOME/.config/hypr/scripts"

opt=$(printf '%s\n' \
    "󰄀  Webcam preview" \
    "󰄄  Webcam snapshot" \
    "󰢑  Webcam settings" \
    "󰄀  Phone camera (USB)" \
    "󰄀  Phone camera (Wi-Fi) · unencrypted, anyone on the network can watch" \
    "󰜺  Stop phone camera" \
    | rofi -dmenu -i -no-custom -p "Camera")

case "$opt" in
    *"Webcam preview")    setsid "$S/capture/webcam.sh" view >/dev/null 2>&1 & ;;
    *"Webcam snapshot")   "$S/capture/webcam.sh" snap ;;
    *"Webcam settings")   setsid "$S/capture/webcam.sh" gui >/dev/null 2>&1 & ;;
    *"Phone camera (USB)")
        # scrcpy opens its own preview window
        setsid "$S/phone/phone-camera.sh" usb >/dev/null 2>&1 & ;;
    *"Phone camera (Wi-Fi)"*)
        ip=$(rofi -dmenu -p "Phone IP[:port]" -mesg "From the IP Webcam app, e.g. 192.168.1.42:8080" </dev/null)
        [[ $ip =~ ^[A-Za-z0-9.-]+(:[0-9]+)?$ ]] && setsid kitty --title PhoneCam -e "$S/phone/phone-camera.sh" start "$ip" >/dev/null 2>&1 &
        ;;
    *"Stop phone"*)       "$S/phone/phone-camera.sh" stop ;;
esac
