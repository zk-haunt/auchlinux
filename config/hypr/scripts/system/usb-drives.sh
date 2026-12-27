#!/usr/bin/env bash
# USB drives: the "USB drives" tool (services/Tools.qml) and what plugging one
# in does (services/Drives.qml): a USB stick, an SD card or a phone's storage
# is mounted as you plug it in (udisks, as your user, under /run/media/$USER),
# with a notification to Open it or Eject it. Eject unmounts every part of it
# and powers it off, so it can be pulled out.
#
#   usb-drives.sh                the menu: each drive, Open / Eject
#   usb-drives.sh --status       one JSON line for the tool hub
#   usb-drives.sh --json         the drives, as JSON (the shell's list)
#   usb-drives.sh mount DEV      mount one part (/dev/sdb1); prints where
#   usb-drives.sh open DEV       mount it if needed, then the file manager there
#   usb-drives.sh eject DEV      unmount all of DEV's drive and power it off
#   usb-drives.sh plugged DEV    what a newly plugged part does: mount it and
#                                notify with Open / Eject (Drives.qml runs it)
#
# Only removable or hot-plugged drives are touched, never the laptop's own
# disk. Mounting needs no password (polkit lets an active local session mount
# removable media).

# no -e: bound to clicks (see menu-shim.sh)
set -uo pipefail
MENU_APP="USB drives"; MENU_ICON="󰕓"
source "${BASH_SOURCE[0]%/*}/../lib/menu-lib.sh"

# removable or hot-plugged parts with a filesystem, one JSON object each:
# path, label, size, fstype, mount ("" if not), drive, model
parts() {
    lsblk -J -b -o NAME,PATH,TYPE,RM,HOTPLUG,TRAN,SIZE,FSTYPE,LABEL,MOUNTPOINT,MODEL,PKNAME 2>/dev/null | jq -c '
        [.blockdevices[] | select(.type == "disk" and (.rm or .hotplug) and .tran != "nvme") as $d
         | ([$d] + ($d.children // []))[]
         | select(.fstype != null and .fstype != "" and .fstype != "swap" and (.fstype | test("crypto_LUKS") | not))
         | {path, label: (.label // ""), size, fstype, mount: (.mountpoint // ""), drive: $d.path, model: (($d.model // "") | gsub("\\s+$"; ""))}]'
}

ok_dev() { [[ $1 =~ ^/dev/[a-z0-9]+$ ]] && parts | jq -e --arg p "$1" 'any(.[]; .path == $p or .drive == $p)' >/dev/null; }

name_of() {   # DEV -> "SanDisk 32 GB" or its label
    parts | jq -r --arg p "$1" 'first(.[] | select(.path == $p)) | (if .label != "" then .label else .model end) + " · " + ((.size / 1e9 * 10 | round / 10) | tostring) + " GB"'
}

mount_part() {   # DEV -> prints the mount point
    local dev=$1 at
    at=$(parts | jq -r --arg p "$dev" 'first(.[] | select(.path == $p)) | .mount')
    if [[ -z $at ]]; then
        udisksctl mount -b "$dev" --no-user-interaction >/dev/null 2>&1 || return 1
        at=$(parts | jq -r --arg p "$dev" 'first(.[] | select(.path == $p)) | .mount')
    fi
    [[ -n $at ]] && printf '%s\n' "$at"
}

open_part() {
    local at; at=$(mount_part "$1") || { notify "Couldn't open $(name_of "$1")"; return 1; }
    setsid -f xdg-open "$at" >/dev/null 2>&1
}

eject() {   # DEV (a part or its drive)
    local dev=$1 drive p
    drive=$(parts | jq -r --arg p "$dev" 'first(.[] | select(.path == $p or .drive == $p)) | .drive')
    [[ -n $drive ]] || { notify "That drive isn't here any more"; return 1; }
    for p in $(parts | jq -r --arg d "$drive" '.[] | select(.drive == $d and .mount != "") | .path'); do
        udisksctl unmount -b "$p" --no-user-interaction >/dev/null 2>&1 || { notify "Something on it is still in use: close it, then eject again"; return 1; }
    done
    udisksctl power-off -b "$drive" --no-user-interaction >/dev/null 2>&1
    notify "Safe to remove"
}

plugged() {   # DEV: just plugged in
    local dev=$1 at name choice
    ok_dev "$dev" || return 0
    name=$(name_of "$dev")
    at=$(mount_part "$dev") || { notify "$name: couldn't mount it ($(parts | jq -r --arg p "$dev" 'first(.[] | select(.path == $p)) | .fstype'))"; return 1; }
    choice=$(notify-send -a "$MENU_APP" -i drive-removable-media -A open=Open -A eject=Eject \
        "$MENU_ICON  $name" "$(printf 'Mounted at %s' "$at" | esc)" 2>/dev/null)
    case $choice in
        open) setsid -f xdg-open "$at" >/dev/null 2>&1 ;;
        eject) eject "$dev" ;;
    esac
}

status() {
    local n m
    n=$(parts | jq 'map(.drive) | unique | length')
    m=$(parts | jq '[.[] | select(.mount != "")] | length')
    if (( n > 0 )); then
        emit "󰕓" active "<b>USB drives</b> · $n plugged in, $m mounted" "$n plugged in · $m mounted"
    else
        emit "󰕓" none "<b>USB drives</b> · none plugged in" "none plugged in"
    fi
}

menu() {
    local -a rows=() devs=() acts=()
    local p mount label i
    while IFS=$'\t' read -r p mount label; do
        [[ -n $p ]] || continue
        rows+=("󰉋  Open $label${mount:+  ·  $mount}"); devs+=("$p"); acts+=(open)
        rows+=("󰕓  Eject $label"); devs+=("$p"); acts+=(eject)
    done < <(parts | jq -r '.[] | [.path, .mount, ((if .label != "" then .label else .model end) + " (" + ((.size / 1e9 * 10 | round / 10) | tostring) + " GB, " + .fstype + ")")] | @tsv')
    (( ${#rows[@]} )) || { notify "No USB drive plugged in"; return; }
    i=$(printf '%s\n' "${rows[@]}" | pick "USB drives" "Open one, or eject it before pulling it out") || return
    case ${acts[i]} in
        open) open_part "${devs[i]}" ;;
        eject) eject "${devs[i]}" ;;
    esac
}

case ${1:-} in
    "")        menu ;;
    --status)  status ;;
    --json)    parts ;;
    mount)     ok_dev "${2:-}" && mount_part "$2" ;;
    open)      ok_dev "${2:-}" && open_part "$2" ;;
    eject)     ok_dev "${2:-}" && eject "$2" ;;
    plugged)   plugged "${2:-}" ;;
    *)         sed -n '2,19p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 2 ;;
esac
