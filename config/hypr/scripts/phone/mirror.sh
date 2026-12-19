#!/usr/bin/env bash
# mirror.sh (Super+Alt+A): the phone's screen in a window you can control,
# with its sound (scrcpy; sound needs Android 11+), over USB or Wi-Fi.
#
#   mirror.sh                : mirror the connected phone (ANDROID_SERIAL picks one)
#   mirror.sh switch         : USB → Wi-Fi. scrcpy turns on adb's TCP mode on the
#                               phone, reconnects over it and mirrors; unplug after
#   mirror.sh wifi <ip[:port]>  mirror a phone already listening on Wi-Fi (port 5555
#                               after a switch, or Android 11+ wireless debugging)
#   mirror.sh audio          : forward phone audio only, no screen (Android 11+)
#   mirror.sh stop           : close the mirror and drop the Wi-Fi link (the
#                               phone webcam, a recording or an install keep adb)
#
# Tips: enable "USB debugging" in Developer options. For Wi-Fi the phone must be
# on the same network, and listening: either `switch` once over USB (lasts until
# the phone restarts), or Android 11+ Wireless debugging, paired once: the
# phone menu (phone-menu.sh) walks through both.
set -uo pipefail
S="$(dirname -- "${BASH_SOURCE[0]}")"

have(){ command -v "$1" &>/dev/null; }
notify(){ notify-send -a "Phone Mirror" "$@"; }

ensure_adb() {
    have adb || { notify -u critical "android-tools (adb) not installed: run install-pac-nsetup.sh"; exit 1; }
    adb start-server >/dev/null 2>&1
}

# scrcpy's flags: keep the phone awake, and the window's title: the phone menu
# finds it by that, and hyprland.lua floats "Phone" at the phone's size while
# "Phone · tiled" matches no rule and tiles. Which one comes from the phone
# menu (its Tile/Float row, or how the window was when mirroring stopped).
# The phone's own screen stays on: MIRROR_SCREEN_OFF=1 turns it off while
# mirroring to save battery; Alt+Shift+O in the window turns it back on.
title="Phone"
[[ $(cat "${XDG_CACHE_HOME:-$HOME/.cache}/auch/phone/mirror-layout" 2>/dev/null) == tile ]] && title="Phone · tiled"
SCRCPY_OPTS=(--stay-awake --window-title="$title")
[[ ${MIRROR_SCREEN_OFF:-} == 1 ]] && SCRCPY_OPTS+=(--turn-screen-off)

case "${1:-}" in
    ""|usb)
        have scrcpy || { notify -u critical "scrcpy not installed: run install-pac-nsetup.sh"; exit 1; }
        ensure_adb
        case "$(adb get-state 2>/dev/null)" in
            device) : ;;
            unauthorized) notify -u critical "Unauthorized: accept the USB-debugging prompt on the phone."; exit 1 ;;
            *) notify -u critical "No phone over USB. Plug in + enable USB debugging."; exit 1 ;;
        esac
        notify "Mirroring the phone"
        exec scrcpy "${SCRCPY_OPTS[@]}"
        ;;
    switch)
        have scrcpy || { notify -u critical "scrcpy not installed"; exit 1; }
        ensure_adb
        notify "Switching to Wi-Fi…"
        exec scrcpy --select-usb --tcpip "${SCRCPY_OPTS[@]}"
        ;;
    wifi)
        ip="${2:-}"
        [[ $ip =~ ^[A-Za-z0-9.-]+(:[0-9]{1,5})?$ ]] || { echo "usage: mirror.sh wifi <ip[:port]>"; exit 1; }
        [[ "$ip" == *:* ]] || ip="$ip:5555"
        have scrcpy || { notify -u critical "scrcpy not installed"; exit 1; }
        ensure_adb
        notify "Connecting to $ip…"
        adb connect "$ip" >/dev/null 2>&1
        exec scrcpy --tcpip="$ip" "${SCRCPY_OPTS[@]}"
        ;;
    audio)
        have scrcpy || { notify -u critical "scrcpy not installed"; exit 1; }
        ensure_adb
        notify "Forwarding phone audio"
        exec scrcpy --no-video --no-control
        ;;
    stop)
        # the mirror and its sound, not the phone webcam's scrcpy
        ps -C scrcpy -o pid=,args= 2>/dev/null | awk '!/--v4l2-sink/ { print $1 }' | xargs -r kill 2>/dev/null
        webcam=0
        ps -C scrcpy -o args= 2>/dev/null | grep -q -- --v4l2-sink && webcam=1
        if have adb && pgrep -x adb >/dev/null && (( ! webcam )) && ! "$S/phone-adb.sh" busy >/dev/null; then
            # A phone on the old unencrypted link (port 5555) goes back to
            # USB mode, which closes that port on the phone; then nothing
            # here needs adb, so its server (open to any local program) stops.
            for s in $(adb devices 2>/dev/null | awk 'NR > 1 && $1 ~ /:5555$/ { print $1 }'); do
                timeout 5 adb -s "$s" usb >/dev/null 2>&1
            done
            adb disconnect >/dev/null 2>&1
            adb kill-server >/dev/null 2>&1
        fi
        notify "Stopped"
        ;;
    *)
        echo "usage: mirror.sh [usb] | switch | wifi <ip[:port]> | audio | stop"
        ;;
esac
