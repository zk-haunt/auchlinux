#!/usr/bin/env bash
# Phone menu: the "Phone" tile of the bar's tool hub
# (config/quickshell/auch/cards/ToolHub.qml) and of sec-picker.sh's dropdown. A click opens a
# dropdown under the button: mirror the screen, use the phone as a webcam, or
# watch it in a device monitor (battery + live top): mirror.sh and
# phone-camera.sh do that work. It also has device info, apps (disable /
# remove / restore), privacy (telemetry settings, reversible), files (the
# phone's Download folder), phone data (accounts, contacts, calls, SMS: shown,
# never saved) and reboot.
#
#   phone-menu.sh            the dropdown
#   phone-menu.sh --status   one JSON line for the tool hub
#   phone-menu.sh monitor    the device monitor (runs inside kitty)
#   phone-menu.sh --json     the Tools card's Phone page: state, and below the
#                            "Phone page" heading, its list and action subcommands
#   phone-menu.sh hub-json   aluminium's Phone Hub (styles/aluminium/PhoneHub.qml):
#                            name, battery, silent or not, and the apps with
#                            notifications waiting, in one round trip
#   phone-menu.sh hub-do ACTION   silence | sound | lock | ring | photo: the
#                            hub's buttons (ring: its ringtone at full volume in
#                            a media player; photo: the newest camera photo
#                            into ~/Pictures/Phone, opened)
#
# The bar button never runs adb: that would leave adb's server running for
# good. It spots a phone by its USB-debugging interface in /sys (class ff,
# subclass 42, protocol 01: what adb itself looks for). adb only starts once
# the dropdown is opened with such a phone plugged in.

# no -e: bound to clicks (see menu-shim.sh)
set -uo pipefail

S="$HOME/.config/hypr/scripts"
[[ -r $S/lib/menu-lib.sh ]] || S=$(dirname -- "$(dirname -- "$(readlink -f -- "$0")")")   # run from the repo, not deployed
LOOPDEV="${PHONECAM_DEV:-/dev/video10}"   # same default as phone-camera.sh
USB_SYSFS="${PHONE_USB_SYSFS:-/sys/bus/usb/devices}"   # overridable to test without a phone

# Shared helpers: pick/ask/confirm/list_rows/emit/….
MENU_APP="Phone"; MENU_ICON="󰄜"
source "$S/lib/menu-lib.sh"
# Help texts are long; give them longer than menu-lib's 3 s.
# Escaped like menu-lib.sh's: the body is markup, and names come from the phone.
notify()  { notify-send -a "Phone" -u low -t 7000 "󰄜  Phone" "$(printf '%s' "$1" | esc)"; }
refresh() { "$HOME/.config/hypr/scripts/shell/auch-shell.sh" refresh phone >/dev/null 2>&1 || true; }   # the bar's phone button, now

WIFI_LAST="$AUCH_CACHE/phone/wifi-address"   # the last address a phone answered on
LAYOUT_FILE="$AUCH_CACHE/phone/mirror-layout" # float | tile: how mirror.sh opens the next mirror

# The open mirror window as "ADDRESS true|false" (floating?), if there is one.
mirror_window() {
    hyprctl clients -j 2>/dev/null |
        jq -r '.[] | select(.class == "scrcpy" and (.title | test("^Phone( · tiled)?$"))) | "\(.address) \(.floating)"' | head -n1
}
remember_layout() { mkdir -p "${LAYOUT_FILE%/*}"; printf '%s\n' "$1" >"$LAYOUT_FILE"; }   # float|tile
# Float ⇄ tile the open mirror and remember it for the next one. Focus by
# address and the toggle go in one hyprctl batch, so nothing can take focus in
# between: a dispatcher that acts on "the focused window" must only ever meet
# the Phone window (a dispatcher given a bad argument acts on the focused
# window instead). Super+W does the same by hand.
toggle_layout() {
    local addr floating
    read -r addr floating < <(mirror_window)
    [[ -n $addr ]] || { notify "The Phone window isn't open"; return; }
    hyprctl --batch "dispatch hl.dsp.focus({ window = \"address:$addr\" }) ; dispatch hl.dsp.window.float({ action = \"toggle\" })" >/dev/null
    if [[ $floating == true ]]; then remember_layout tile; else remember_layout float; fi
}

# Phones on adb over Wi-Fi: IP:port serials, or the mDNS names Android 11+
# wireless debugging uses. Only asks a server that's already running: a Wi-Fi
# connection can't exist without one, and the bar must never start it.
wifi_serials() {
    pgrep -x adb >/dev/null || return 0
    adb devices 2>/dev/null | awk 'NR > 1 && $2 == "device" && $1 ~ /:[0-9]+$|_adb-tls-connect/ { print $1 }'
}
is_wifi() { [[ $1 =~ :[0-9]+$|_adb-tls-connect ]]; }

# Wi-Fi connections that died (phone restarted, Wireless debugging switched
# off) stay in adb as "offline" and are retried every 3 s forever, unusable.
# Dropped when the dropdown opens.
drop_stale() {
    local s
    pgrep -x adb >/dev/null || return 0
    for s in $(adb devices 2>/dev/null | awk 'NR > 1 && $2 == "offline" && $1 ~ /:[0-9]+$/ { print $1 }'); do
        adb disconnect "$s" >/dev/null 2>&1
    done
}

# The same phone on USB and Wi-Fi at once is two adb devices, and plain `adb`
# then refuses ("more than one device"). Prefer the cable; adb, scrcpy and
# everything below honour ANDROID_SERIAL.
pick_device() {
    local devs=() usb
    mapfile -t devs < <(adb devices 2>/dev/null | awk 'NR > 1 && $2 == "device" { print $1 }')
    (( ${#devs[@]} > 1 )) || return 0
    usb=$(printf '%s\n' "${devs[@]}" | grep -vE ':[0-9]+$|_adb-tls-connect' | head -n1)
    export ANDROID_SERIAL=${usb:-${devs[0]}}
}

usb_debug_present() {
    local d
    for d in "$USB_SYSFS"/*:*; do
        [[ -r $d/bInterfaceClass ]] || continue
        [[ $(<"$d/bInterfaceClass") == ff && $(<"$d/bInterfaceSubClass") == 42 \
           && $(<"$d/bInterfaceProtocol") == 01 ]] && return 0
    done
    return 1
}
# By process name first, then arguments: a bare `pgrep -f` pattern also matches
# any shell or editor that has the text in its command line. One `ps -C`
# call covers all three names: every
# pgrep walks the whole process list (~25 ms each) and the bar asks every 5 s.
# mirror.sh titles its scrcpy window "Phone"; the webcam scrcpy/ffmpeg write
# into the loopback device. scan_procs first, then ask.
PROCS=""
scan_procs()  { PROCS=$(ps -o pid=,comm=,args= -C scrcpy,ffmpeg 2>/dev/null); }
mirror_pids() { awk '$2 == "scrcpy" && /--window-title=Phone( · tiled)?( |$)/ { print $1 }' <<<"$PROCS"; }
mirroring()   { [[ -n $(mirror_pids) ]]; }
webcam_on() {
    awk -v dev="$LOOPDEV" '($2 == "scrcpy" && index($0, "--v4l2-sink=" dev)) || ($2 == "ffmpeg" && index($0, dev)) { found = 1 } END { exit !found }' <<<"$PROCS"
}

# These need adb up and a phone in "device" state.
model() { adb shell getprop ro.product.model 2>/dev/null | tr -d '\r'; }
battery_info() {   # "82% · charging · 31°C"
    adb shell dumpsys battery 2>/dev/null | tr -d '\r' | awk -F': *' '
        /^ *level:/ { lvl = $2 }  /^ *status:/ { st = $2 }  /^ *temperature:/ { t = $2 }
        END {
            s = (st == 2) ? "charging" : (st == 5) ? "full" : (st == 3 || st == 4) ? "on battery" : ""
            if (lvl == "") exit
            printf "%s%%%s%s", lvl, (s ? " · " s : ""), (t ? sprintf(" · %.0f°C", t / 10) : "")
        }'
}

# ── Status ─────────────────────────────────────────────────────────────────
status() {
    local nl=$'\n'
    scan_procs
    if mirroring; then
        emit "󰦉" active "<b>Phone · mirroring</b>${nl}The phone screen is in the \"Phone\" window.${nl}${nl}<i>Click: phone menu</i>" "mirroring the screen"
    elif webcam_on; then
        emit "󰖠" active "<b>Phone · webcam on</b>${nl}Streaming into \"Phone Camera\" ($LOOPDEV).${nl}${nl}<i>Click: phone menu</i>" "webcam on"
    elif usb_debug_present; then
        emit "󰄜" connected "<b>Phone connected</b> · USB debugging on${nl}${nl}<i>Click: mirror, webcam, apps, privacy, files and more</i>" "connected · USB debugging on"
    elif [[ -n $(wifi_serials) ]]; then
        emit "󰄜" connected "<b>Phone connected</b> · over Wi-Fi ($(wifi_serials | head -n1))${nl}${nl}<i>Click: mirror, apps, privacy, files and more</i>" "connected over Wi-Fi"
    else
        emit "󰄜" none "<b>No phone</b>${nl}Plug it in with USB debugging on, or use the webcam over Wi-Fi.${nl}${nl}<i>Click: phone menu</i>" "not connected"
    fi
}

# ── the device monitor (inside kitty) ───────────────────────────────────────
# phone-monitor.sh's terminal view (the Phone page's Monitor tab shows the
# same), for the phone picked here: with its serial, so a phone adb lists
# twice (its Wi-Fi name and IP:port) is still one phone.
monitor() {
    attach
    if [[ $STATE != device || -z ${ANDROID_SERIAL:-} ]]; then
        printf 'No phone connected (%s). Connect it from the Phone page in the Tools card.\nPress Enter to close.\n' "${STATE:-none}"
        read -r _
        exit 0
    fi
    exec "$S/phone/phone-monitor.sh" "$ANDROID_SERIAL" term
}

# What else still needs adb: a copy in the Files tab, or a recording, an
# install or a terminal from the ADB tab (phone-files.sh, phone-adb.sh).
# Prints what it is; fails when nothing is.
phone_busy() {
    local what
    what=$("$S/phone/phone-files.sh" x busy 2>/dev/null | jq -r 'select(.busy == true) | (.label // "a file copy")' 2>/dev/null)
    [[ -z $what ]] && what=$("$S/phone/phone-adb.sh" busy 2>/dev/null | jq -r 'select(.busy == true) | .msg | sub("^Busy: "; "")' 2>/dev/null)
    [[ -n $what ]] && printf '%s' "$what"
}

# ── phone tools ─────────────────────────────────────────────────────────────
# Never offered for removal: the core system apps, plus the name patterns
# that mark a package as system-critical.
PROTECTED=(android com.android.systemui com.android.settings com.android.phone
    com.android.providers.telephony com.android.providers.media com.android.providers.settings
    com.android.packageinstaller com.android.keychain com.android.shell com.android.permissioncontroller
    com.android.vending com.android.bluetooth com.android.nfc com.android.se com.android.inputmethod.latin
    com.google.android.gms com.google.android.setupwizard com.google.android.documentsui
    com.google.android.apps.restore com.google.android.health.connect.backuprestore
    com.samsung.android.incallui com.samsung.android.launcher com.samsung.android.dialer
    com.samsung.android.app.contacts com.sec.android.app.camera com.sec.android.app.launcher
    com.sec.android.app.clockpackage com.sec.android.app.myfiles com.miui.home)
PROTECTED_RE='\.overlay\.|\.networkstack|\.mainline\.|\.permissioncontroller|\.webview|\.cellbroadcast|\.captiveportallogin|\.sdksandbox|\.modulemetadata|\.configupdater|\.onetimeinitializer|\.server\.deviceconfig|\.federatedcompute|\.adservices|\.ondevicepersonalization|\.providers\.|\.photopicker|\.printservice|\.packageinstaller|\.safetycenter|\.connectivity\.resources|\.ext\.shared|\.ext\.services|\.gsf|\.as\.oss|\.feedback|\.partnersetup|\.hardware\.|\.system\.|\.framework\.|vendor\.|qualcomm|samsung\.framework|sec\.android\.provider'
declare -A IS_PROTECTED=()
for _p in "${PROTECTED[@]}"; do IS_PROTECTED[$_p]=1; done; unset _p
is_protected() { [[ -n ${IS_PROTECTED[$1]:-} || ${1,,} =~ $PROTECTED_RE ]]; }
declare -A FRIENDLY=(
    [com.google.android.gm]="Gmail" [com.google.android.apps.docs]="Google Drive"
    [com.google.android.apps.tachyon]="Google Meet" [com.google.android.projection.gearhead]="Android Auto"
    [com.google.android.googlequicksearchbox]="Google Search" [com.google.android.tts]="Google Text-to-Speech"
    [com.google.android.as]="Android System Intelligence" [com.google.android.turbo]="Device Health Services"
    [com.google.android.gms]="Google Play Services" [com.google.ar.lens]="Google Lens"
    [com.android.chrome]="Chrome" [com.google.android.youtube]="YouTube"
    [com.google.android.apps.photos]="Google Photos" [com.google.android.apps.messaging]="Messages"
    [com.google.android.apps.maps]="Google Maps" [com.google.android.calendar]="Google Calendar"
    [com.google.android.keep]="Google Keep" [com.google.android.apps.youtube.music]="YouTube Music"
    [com.google.android.videos]="Google TV" [com.google.android.apps.wellbeing]="Digital Wellbeing"
    [com.android.vending]="Play Store"
    [com.facebook.katana]="Facebook" [com.facebook.orca]="Messenger" [com.facebook.appmanager]="Facebook App Manager"
    [com.facebook.system]="Facebook App Installer" [com.facebook.services]="Facebook Services"
    [com.instagram.android]="Instagram" [com.whatsapp]="WhatsApp" [org.telegram.messenger]="Telegram"
    [com.microsoft.skydrive]="OneDrive" [com.linkedin.android]="LinkedIn" [com.netflix.mediaclient]="Netflix"
    [com.spotify.music]="Spotify")
friendly() {   # PKG -> a readable name, printed and left in FN (the app list
    local last  # calls it a few hundred times; no subshell each time)
    if [[ -n ${FRIENDLY[$1]:-} ]]; then FN=${FRIENDLY[$1]}
    else
        last=${1##*.}
        [[ $last == android || $last == app ]] && { last=${1%.*}; last=${last##*.}; }
        FN=${last^}
    fi
    printf '%s\n' "$FN"
}
pkglist() { adb shell pm list packages "$@" 2>/dev/null | tr -d '\r' | sed -n 's/^package://p' | sort -u; }

device_info() {
    local p
    mapfile -t p < <(adb shell 'getprop ro.product.manufacturer; getprop ro.product.model; getprop ro.build.version.release; getprop ro.build.version.sdk; getprop ro.build.version.security_patch; getprop ro.serialno; getprop ro.build.display.id' 2>/dev/null | tr -d '\r')
    printf '%s\n' \
        "󰄜  ${p[0]:-?} ${p[1]:-?}" \
        "󰀲  Android ${p[2]:-?} (API ${p[3]:-?}) · build ${p[6]:-?}" \
        "󰒃  Security patch: ${p[4]:-unknown}" \
        "󰁹  Battery: $(battery_info)" \
        "󰋊  Storage: $(adb shell df -h /data 2>/dev/null | tr -d '\r' | awk 'NR == 2 { print $3 " used of " $2 " (" $5 ")" }')" \
        "󰈏  Serial: ${p[5]:-$(adb get-serialno 2>/dev/null | tr -d '\r')}" |
        list_rows "Device info" "Pick a line to copy it"
}

app_action() {   # PKG STATE GROUP
    local pkg=$1 state=$2 warn="" i opts=() cmds=() asks=() name
    name=$(friendly "$pkg")
    [[ $3 == google ]] && warn=" Google apps can take others down with them (Maps, Pay, Messages lean on them): Disable is the safer choice."
    case $state in
        active)   opts=("󰜺  Disable · reversible, survives a reboot" "󰆴  Remove for this user · Restore brings it back")
                  cmds=("pm disable-user --user 0 $pkg" "pm uninstall -k --user 0 $pkg")
                  asks=("Disable $name?" "Remove $name for this user?") ;;
        disabled) opts=("󰄬  Enable it again"); cmds=("pm enable --user 0 $pkg") ;;
        removed)  opts=("󰑐  Restore it"); cmds=("cmd package install-existing $pkg") ;;
    esac
    i=$(printf '%s\n' "${opts[@]}" | pick "$name" "$pkg · $state") || return
    if [[ $state == active ]]; then
        confirm "${asks[i]}$warn" || return
    fi
    if adb shell "${cmds[i]}" 2>&1 | tr -d '\r' | grep -qiE 'success|disabled|enabled|installed for user'; then
        notify "$name: done"
    else
        notify "$name: the phone refused (${cmds[i]%% *})"
    fi
}

app_list() {   # google | third | all
    local group=$1 i rows=() pkgs=() states=() list=() p st icon
    local -A inst=() dis=() third=()
    while :; do
        rows=(); pkgs=(); states=(); inst=(); dis=(); third=()
        mapfile -t list < <(pkglist);   for p in "${list[@]}"; do inst[$p]=1; done
        mapfile -t list < <(pkglist -d); for p in "${list[@]}"; do dis[$p]=1; done
        if [[ $group == third ]]; then mapfile -t list < <(pkglist -3 -u); for p in "${list[@]}"; do third[$p]=1; done; fi
        mapfile -t list < <(pkglist -u)
        for p in "${list[@]}"; do
            [[ -n $p ]] || continue
            case $group in
                google) [[ $p =~ ^com\.google\.|^com\.android\.(chrome|vending)$ ]] || continue ;;
                third)  [[ -n ${third[$p]:-} ]] || continue ;;
            esac
            if [[ -z ${inst[$p]:-} ]]; then st=removed; icon="󰆴"
            elif [[ -n ${dis[$p]:-} ]]; then st=disabled; icon="󰜺"
            else st=active; icon="󰄬"; fi
            is_protected "$p" && icon="󰌾"
            friendly "$p" >/dev/null
            pkgs+=("$p"); states+=("$st")
            rows+=("$icon  $FN: $p · $st")
        done
        (( ${#rows[@]} )) || { notify "No apps in that list"; return; }
        i=$(printf '%s\n' "${rows[@]}" | pick "Apps" "${#rows[@]} apps · type to search · 󰌾 the phone needs it, not removable") || return
        # A protected app that is already off can still be turned back on.
        if is_protected "${pkgs[i]}" && [[ ${states[i]} == active ]]; then
            notify "$(friendly "${pkgs[i]}") is protected: the phone needs it"; continue
        fi
        app_action "${pkgs[i]}" "${states[i]}" "$group"
    done
}

apps_menu() {
    local i groups=(google third all)
    i=$(printf '%s\n' "󰊭  Google apps" "󰀻  Third-party apps" "󰏗  All apps · type to search" |
        pick "Apps" "Disable and remove are both reversible: removing is per user, Restore brings it back") || return
    app_list "${groups[i]}"
}

# The telemetry settings: NAME|namespace|key|privacy value. A key the phone
# doesn't have ("null") is left alone; the first change of each key saves the
# original, so it can be put back.
PRIVACY=(
    "App crash reports|system|send_action_app_error|0"
    "Security diagnostic reports|system|send_security_reports|0"
    "Samsung diagnostics agreement|system|samsung_errorlog_agree|0"
    "Personalisation service API|global|settings_use_psd_api|0"
    "External provider analytics|global|settings_use_external_provider_api|0"
    "Network recommendation scoring|global|network_recommendations_enabled|0"
    "Limit ad tracking|global|limit_ad_tracking|1"
    "Auto-upload of debug logs|system|upload_debug_log|0"
    "Device data sent with app checks|secure|package_verifier_include_device_data|0"
    "Full feedback reports|system|user_full_report|0"
)
privacy_menu() {
    local serial bak vals=() rows=() i j e name ns key want cur orig cmd n ok
    serial=$(adb get-serialno 2>/dev/null | tr -d '\r')
    bak="$AUCH_CACHE/phone/${serial:-unknown}-settings.tsv"; mkdir -p "${bak%/*}"
    while :; do
        cmd=""; for e in "${PRIVACY[@]}"; do IFS='|' read -r _ ns key _ <<<"$e"; cmd+="settings get $ns $key; "; done
        mapfile -t vals < <(adb shell "$cmd" 2>/dev/null | tr -d '\r')
        rows=(); n=0
        for i in "${!PRIVACY[@]}"; do
            IFS='|' read -r name ns key want <<<"${PRIVACY[i]}"
            cur=${vals[i]:-null}
            if [[ $cur == null ]]; then rows+=("󰘥  $name · not on this phone")
            elif [[ $cur == "$want" ]]; then rows+=("󰄬  $name · private")
            else rows+=("󰀪  $name · on (value $cur)"); n=$((n + 1)); fi
        done
        rows+=("󰒃  Make all private · $( ((n)) && echo "$n still on" || echo "all done")" "󰑐  Put back everything changed here")
        i=$(printf '%s\n' "${rows[@]}" | pick "Privacy" "Telemetry settings on the phone · each change is reversible") || return
        if (( i < ${#PRIVACY[@]} )); then
            IFS='|' read -r name ns key want <<<"${PRIVACY[i]}"; cur=${vals[i]:-null}
            [[ $cur == null ]] && continue
            if [[ $cur == "$want" ]]; then
                orig=$(awk -F'\t' -v n="$ns" -v k="$key" '$1 == n && $2 == k { print $3 }' "$bak" 2>/dev/null | tail -n1)
                [[ -n $orig ]] || { notify "$name was already private: there's no earlier value to put back"; continue; }
                adb shell settings put "$ns" "$key" "$orig" >/dev/null 2>&1 && notify "$name: back to $orig" || notify "$name: the phone refused"
            else
                grep -qP "^$ns\t$key\t" "$bak" 2>/dev/null || printf '%s\t%s\t%s\n' "$ns" "$key" "$cur" >>"$bak"
                adb shell settings put "$ns" "$key" "$want" >/dev/null 2>&1 && notify "$name: private" || notify "$name: the phone refused"
            fi
        elif (( i == ${#PRIVACY[@]} )); then
            (( n )) || { notify "All of them are private already"; continue; }
            confirm "Make all $n private? Each original value is saved, so this can be undone." || continue
            ok=0
            for j in "${!PRIVACY[@]}"; do
                IFS='|' read -r name ns key want <<<"${PRIVACY[j]}"; cur=${vals[j]:-null}
                [[ $cur == null || $cur == "$want" ]] && continue
                grep -qP "^$ns\t$key\t" "$bak" 2>/dev/null || printf '%s\t%s\t%s\n' "$ns" "$key" "$cur" >>"$bak"
                adb shell settings put "$ns" "$key" "$want" </dev/null >/dev/null 2>&1 && ok=$((ok + 1))
            done
            notify "$ok of $n settings made private"
        else
            [[ -s $bak ]] || { notify "Nothing changed here yet"; continue; }
            confirm "Put every setting changed here back to its original value?" || continue
            # </dev/null: adb shell forwards stdin, and would swallow the rest of the file.
            while IFS=$'\t' read -r ns key orig; do adb shell settings put "$ns" "$key" "$orig" </dev/null >/dev/null 2>&1; done <"$bak"
            rm -f "$bak"; notify "Original values restored"
        fi
    done
}

phone_get() {
    local names=() i
    mapfile -t names < <(adb shell ls -1t /sdcard/Download 2>/dev/null | tr -d '\r' | grep -v '^$')
    (( ${#names[@]} )) || { notify "The phone's Download folder is empty"; return; }
    i=$(printf '󰈔  %s\n' "${names[@]}" | pick "Phone downloads" "Newest first · a pick copies it to ~/Downloads") || return
    adb pull "/sdcard/Download/${names[i]}" "$HOME/Downloads/" >/dev/null 2>&1 &&
        notify "Saved to ~/Downloads/${names[i]}" || notify "Couldn't copy ${names[i]}"
}
phone_send() {
    local files=() i
    mapfile -t files < <(find "$HOME/Downloads" -maxdepth 1 -type f -printf '%T@\t%f\n' 2>/dev/null | sort -rn | head -n 60 | cut -f2-)
    (( ${#files[@]} )) || { notify "~/Downloads is empty"; return; }
    i=$(printf '󰈔  %s\n' "${files[@]}" | pick "Send to phone" "From ~/Downloads, newest first · goes to the phone's Download folder") || return
    adb push "$HOME/Downloads/${files[i]}" /sdcard/Download/ >/dev/null 2>&1 &&
        notify "Sent ${files[i]} to the phone" || notify "Couldn't send ${files[i]}"
}
files_menu() {
    local i
    i=$(printf '%s\n' "󰇚  Get a file from the phone ›" "󰕒  Send a file to the phone ›" "󰒃  Scan the phone's Download folder for viruses · copies it here first" |
        pick "Files" "The phone's Download folder (/sdcard/Download)") || return
    case $i in
        0) phone_get ;;
        1) phone_send ;;
        2) command -v clamscan >/dev/null || { notify "Needs ClamAV: install it from Virus scan in the shield menu"; return; }
           # The copy stays in the cache (replaced each scan), so Virus scan's results point at real files.
           in_terminal "Scan phone downloads" "d='$AUCH_CACHE/phone/scan'; rm -rf \"\$d\" && mkdir -p \"\$d\" && echo \"Copying the phone's Download folder…\" && adb pull /sdcard/Download \"\$d\" >/dev/null && '$S/security/virus-menu.sh' scan \"\$d/Download\" && echo && echo 'These are copies: anything found is still on the phone: delete it there.'" ;;
    esac
}

# shown TITLE MESSAGE: list_rows, or a note when the phone sent nothing back.
shown() {
    local rows=()
    mapfile -t rows
    (( ${#rows[@]} )) || { notify "Nothing came back: it's empty, or this Android doesn't allow reading it over USB"; return; }
    printf '%s\n' "${rows[@]}" | list_rows "$1" "$2"
}

phone_data() {   # accounts, contacts, calls, SMS: shown, never saved
    local i
    # Messages, contacts and calls never cross the unencrypted Wi-Fi link,
    # where anyone on the network could read them.
    if [[ ${ANDROID_SERIAL:-} == *:5555 ]]; then
        notify "Phone data isn't read over the unencrypted Wi-Fi link: plug in the cable, or switch to encrypted Wi-Fi (Android 11+)"
        return
    fi
    i=$(printf '%s\n' "󰇮  Accounts" "󰀉  Contacts" "󰏲  Call log" "󰍦  Messages (SMS)" |
        pick "Phone data" "Read from the phone over USB or encrypted Wi-Fi: shown here, saved nowhere") || return
    case $i in
        0) adb shell dumpsys account 2>/dev/null | tr -d '\r' | grep -oE 'Account \{name=[^,]+, type=[^}]+\}' |
               sed -E 's/Account \{name=(.*), type=(.*)\}/󰇮  \1 · \2/' | sort -u | shown "Accounts" "Accounts signed in on the phone" ;;
        1) adb shell content query --uri content://com.android.contacts/data/phones --projection display_name:data1 2>/dev/null | tr -d '\r' |
               sed -nE 's/^Row: [0-9]+ display_name=(.*), data1=(.*)$/󰀉  \1 · \2/p' | sort -u | shown "Contacts" "Name · number" ;;
        2) adb shell content query --uri content://call_log/calls --projection date:type:name:number --sort "date DESC" 2>/dev/null | tr -d '\r' |
               sed -nE 's/^Row: [0-9]+ date=([0-9]+), type=([0-9]+), name=(.*), number=(.*)$/\1\x1f\2\x1f\3\x1f\4/p' | head -n 300 |
               while IFS=$'\x1f' read -r d t n num; do
                   case $t in 1) t="in";; 2) t="out";; 3) t="missed";; 5) t="declined";; *) t="?";; esac
                   [[ $n == NULL ]] && n=""
                   printf '󰏲  %s · %s · %s\n' "$(date -d "@$((d / 1000))" '+%F %H:%M')" "$t" "${n:+$n }$num"
               done | shown "Call log" "Newest first, up to 300" ;;
        3) adb shell content query --uri content://sms --projection date:type:address:body --sort "date DESC" 2>/dev/null | tr -d '\r' |
               sed -nE 's/^Row: [0-9]+ date=([0-9]+), type=([0-9]+), address=([^,]*), body=(.*)$/\1\x1f\2\x1f\3\x1f\4/p' | head -n 300 |
               while IFS=$'\x1f' read -r d t a b; do
                   [[ $t == 2 ]] && t="to" || t="from"
                   printf '󰍦  %s · %s %s · %s\n' "$(date -d "@$((d / 1000))" '+%F %H:%M')" "$t" "$a" "${b:0:120}"
               done | shown "Messages" "Newest first, up to 300 · a pick copies one" ;;
    esac
}

# Safe mode starts the phone with every downloaded app switched off: to find
# an app that crashes it or drains the battery; the next normal restart leaves
# it. Android enters it from a boot flag (persist.sys.safemode) that its own
# power menu sets, and most phones don't let adb set that flag. So: try, read
# it back, and reboot only if it took; otherwise say how to do it on the phone.
safe_mode() {
    confirm "Restart into safe mode? Downloaded apps stay off until the next normal restart." || return
    adb shell setprop persist.sys.safemode 1 >/dev/null 2>&1
    if [[ $(adb shell getprop persist.sys.safemode 2>/dev/null | tr -d '\r') == 1 ]]; then
        if adb reboot; then notify "Restarting into safe mode: a normal restart leaves it"
        else adb shell setprop persist.sys.safemode 0 >/dev/null 2>&1; notify "The restart didn't go through: safe mode is off again"; fi
    else
        notify "This phone doesn't let a computer start safe mode. On the phone: open the power menu, touch and hold Power off (or Restart), then tap OK."
    fi
}

reboot_menu() {
    local i modes=("" recovery bootloader safe) names=("Restart" "Recovery mode" "Bootloader (fastboot)" "Safe mode")
    i=$(printf '%s\n' "󰜉  Restart" "󰑓  Recovery mode" "󰘚  Bootloader (fastboot)" "󰒃  Safe mode · downloaded apps off until a normal restart" |
        pick "Reboot" "Mirroring and the webcam stop while it restarts · over Wi-Fi it comes back on a new port") || return
    if [[ ${modes[i]} == safe ]]; then safe_mode; return; fi
    confirm "${names[i]}: the phone restarts now." || return
    adb reboot ${modes[i]} && notify "${names[i]}…"
}

# ── finding the phone's port ────────────────────────────────────────────────
# With Wireless debugging on, the phone announces its connect port, and while
# the pairing popup is open, its pairing port: on the network (DNS-SD over
# mDNS: _adb-tls-connect._tcp / _adb-tls-pairing._tcp). adb's own discovery
# first (Arch's adb has it since 37: `adb mdns services`, the address straight
# from the phone's announcement); then systemd-resolved's mDNS, which on some
# networks answers nothing while adb sees the phone, and whose
# address for a phone's host name ("Android.local", shared by every Android
# on the network) can be another phone's. Prints "IP:PORT" per phone. Connect
# ports are checked live first (2 s TCP): either can remember an old port.
# Pairing ports are never touched: a stray connection could close the popup.
# Best effort: a network that blocks multicast gives nothing, and the menu
# asks for the port as before.
adb_mdns() {    # connect|pairing [NAME]: "NAME IP:PORT" lines from adb's discovery
    local i out
    # a server just started needs a moment to hear the phones
    for i in 1 2 3; do
        out=$(timeout 4 adb mdns services 2>/dev/null | awk -v s="_adb-tls-$1._tcp" -v n="${2:-}" \
            '$2 == s && (n == "" || $1 == n) && $3 ~ /^[0-9]+(\.[0-9]+){3}:[0-9]+$/ { print $1, $3 }')
        [[ -n $out ]] && { printf '%s\n' "$out"; return 0; }
        [[ $i -lt 3 ]] && sleep 1
    done
    return 1
}

mdns_find() {   # connect|pairing [IP]; MDNS_FRESH=1 asks the network, not the cache
    local svc="_adb-tls-$1._tcp.local" want=${2:-} inst port target ip found=""
    while read -r _ ip; do
        [[ -n $ip ]] || continue
        [[ -z $want || ${ip%:*} == "$want" ]] || continue
        if [[ $1 == connect ]]; then timeout 2 bash -c '</dev/tcp/"$1"/"$2"' _ "${ip%:*}" "${ip#*:}" 2>/dev/null || continue; fi
        echo "$ip"
        found=1
    done < <(adb_mdns "$1")
    [[ -n $found ]] && return 0
    local q=(timeout 4 resolvectl query --protocol=mdns --legend=no)
    [[ -n ${MDNS_FRESH:-} ]] && q+=(--cache=no)
    while read -r inst; do
        read -r port target < <("${q[@]}" -t SRV "$inst" 2>/dev/null | awk '$2 == "IN" && $3 == "SRV" { print $6, $7; exit }')
        [[ $port =~ ^[0-9]+$ && -n $target ]] || continue
        while read -r ip; do
            [[ -z $want || $ip == "$want" ]] || continue
            [[ $ip =~ ^[0-9]{1,3}(\.[0-9]{1,3}){3}$ ]] || continue
            if [[ $1 == connect ]]; then timeout 2 bash -c '</dev/tcp/"$1"/"$2"' _ "$ip" "$port" 2>/dev/null || continue; fi
            echo "$ip:$port"
        done < <("${q[@]}" -t A "$target" 2>/dev/null | awk '$2 == "IN" && $3 == "A" { print $4 }')
    done < <("${q[@]}" -t PTR "$svc" 2>/dev/null | awk '$2 == "IN" && $3 == "PTR" { print $4 }' | sort -u)
}

# ── mirroring over Wi-Fi ────────────────────────────────────────────────────
# The phone's Wi-Fi address, asked over the cable. It's what the phone says,
# so it has to look like one before it goes anywhere.
phone_ip() {
    local ip
    ip=$(adb shell ip -f inet addr show wlan0 2>/dev/null | tr -d '\r' | awk '/inet / { sub(/\/.*/, "", $2); print $2; exit }')
    [[ -n $ip ]] || { notify "The phone isn't on Wi-Fi: join the same network as this laptop first"; return 1; }
    [[ $ip =~ ^[0-9]{1,3}(\.[0-9]{1,3}){3}$ ]] || { notify "The phone reported an odd address"; return 1; }
    printf '%s\n' "$ip"
}

# USB -> Wi-Fi, encrypted (Android 11+): turn on Wireless debugging over the
# cable, then connect to the port it announces. That link is TLS. A phone that
# hasn't paired with this laptop is walked through pairing (wifi_connect).
# When mDNS is blocked on the network, the port is typed from the phone's
# Wireless debugging screen.
wifi_switch_tls() {
    local ip addr
    ip=$(phone_ip) || return
    adb shell settings put global adb_wifi_enabled 1 >/dev/null 2>&1
    notify "Turning on Wireless debugging on the phone ($ip)…"
    for _ in 1 2 3 4; do
        addr=$(mdns_find connect "$ip" | head -n1)
        [[ -n $addr ]] && break
        sleep 1
    done
    if [[ -z $addr ]]; then
        addr=$(ask "Phone address" "On the phone: Developer options → Wireless debugging (switch it on if it's off), then type the IP:port it shows" "$ip:") || return
    fi
    wifi_connect "$addr"
}

# USB -> Wi-Fi, the old way (any Android): note the phone's address for next
# time, then `scrcpy --tcpip` turns on adb's TCP mode on the phone (port
# 5555), reconnects over it and mirrors; the cable can come out once the
# window is up. UNENCRYPTED: anyone on the same Wi-Fi can read what goes over
# it (messages, files, the screen), and port 5555 stays open on the phone
# until it restarts or mirroring stops here (mirror.sh stop closes it).
wifi_switch() {
    local ip
    ip=$(phone_ip) || return
    mkdir -p "${WIFI_LAST%/*}"; printf '%s:5555\n' "$ip" >"$WIFI_LAST"
    notify "Moving to Wi-Fi ($ip): unplug the cable once the Phone window opens"
    env -u ANDROID_SERIAL setsid -f "$S/phone/mirror.sh" switch >/dev/null 2>&1
}

# adb connect's answers, as this adb words them:
#   "connected to X" / "already connected to X"   in
#   "failed to connect to 'X': Connection refused" nothing listening at that port
#   "failed to connect to X" (no reason)           the phone answered and turned
#                                                  this laptop away: not paired yet
wifi_connect() {   # ADDRESS[:PORT] [after-pair]: connect, then reopen the dropdown
    local addr=$1 out
    [[ $addr == *:* ]] || addr="$addr:5555"
    out=$(timeout 8 adb connect "$addr" 2>&1)
    case $out in
        *"connected to"*) ;;
        *"refused"*)
            notify "Nothing is listening at $addr. Wireless debugging is off, or its port changed (it changes every time it's switched on; the main Wireless debugging screen shows the current one). Older phones: plug in once and pick Switch to Wi-Fi."
            return 1 ;;
        ""|*"timed out"*|*"No route"*|*"unreachable"*)
            notify "No answer from $addr: is the phone on this Wi-Fi network?"
            return 1 ;;
        *)
            if [[ -z ${2:-} ]]; then
                notify "The phone answered, but doesn't know this laptop yet. Pair it: open the pairing popup on the phone"
                wifi_pair "$addr"
                return
            fi
            notify "Paired, but the phone still turned the laptop away at $addr: check that address on the main Wireless debugging screen"
            return 1 ;;
    esac
    if [[ $(adb -s "$addr" get-state 2>/dev/null) != device ]]; then
        notify "Connected, but the phone hasn't allowed it: accept the prompt on the phone, then try again"
        return 1
    fi
    mkdir -p "${WIFI_LAST%/*}"; printf '%s\n' "$addr" >"$WIFI_LAST"
    # Connecting doesn't start the mirror: the dropdown comes back with every
    # row (mirror, webcam, apps…) to pick from.
    notify "Connected over Wi-Fi ($addr)"
    exec "$S/phone/phone-menu.sh"
}

# Android 11+, no cable ever: Developer options → Wireless debugging → "Pair
# device with pairing code" pops up an IP:port and a six-digit code. That port
# is for pairing only: the one to connect to afterwards is on the main
# Wireless debugging screen, and typing that one here fails the handshake.
# The popup's code and port change every time it opens and it closes if you
# leave it, so both go in one prompt (filled in when mDNS finds the popup).
lan_prefix() {   # "172.16.2.": this laptop's LAN, skipping VPN and bridge interfaces
    ip -4 -o addr show scope global 2>/dev/null |
        awk '$2 !~ /^(wg|tun|tap|tailscale|docker|br-|virbr|veth)/ { split($4, a, "."); print a[1] "." a[2] "." a[3] "."; exit }'
}
wifi_pair() {   # [CONNECT-ADDRESS]: known already when a connect led here
    local last pre input t addr="" code="" out conn
    last=$(head -n1 "$WIFI_LAST" 2>/dev/null)
    pick "Pair" "On the phone: Developer options → Wireless debugging → Pair device with pairing code, and keep that popup open" \
        <<<"󰐊  The pairing popup is open" >/dev/null || return
    pre=$(mdns_find pairing | head -n1)
    if [[ -n $pre ]]; then
        input=$(ask "Pair" "Found the pairing popup at $pre: type the six-digit code it shows" "$pre ") || return
    else
        pre=$( [[ -n $last ]] && echo "${last%:*}:" || lan_prefix)
        input=$(ask "Pair" "Type the POPUP's IP:port and code, e.g. 172.16.2.35:37123 482915" "$pre") || return
    fi
    # Forgiving: the box starts filled in, and typing the whole address after
    # it gives "172.16.2.172.16.2.35:…", so take the last IP:port found
    # anywhere, or "IP port"; the code is the six-digit run (ports have ≤5 digits).
    addr=$(grep -oE '([0-9]{1,3}\.){3}[0-9]{1,3}:[0-9]{2,5}' <<<"$input" | tail -n1)
    if [[ -z $addr && $input =~ (([0-9]{1,3}\.){3}[0-9]{1,3})[[:space:]]+([0-9]{2,5})([^0-9]|$) ]]; then
        addr="${BASH_REMATCH[1]}:${BASH_REMATCH[3]}"
    fi
    code=$(grep -oE '[0-9]{6}' <<<"${input//"${addr%:*}"/ }" | tail -n1)
    [[ -n $addr ]] || { notify "No IP:port found: type the popup's address, e.g. 172.16.2.35:37123, then the code"; return; }
    [[ -n $code ]] || code=$(ask "Pairing code" "The six-digit code in the popup" "") || return
    # The code on stdin, not the command line, where any process can read it.
    out=$(printf '%s\n' "$code" | timeout 15 adb pair "$addr" 2>&1)
    if [[ $out != *"Successfully paired"* ]]; then
        case $out in
            *"Wrong password"*|*"dropped"*)
                notify "The phone refused the pairing. Either the code didn't match (the popup's code and port change each time it opens, and it closes when you leave it or the screen locks), or the address was the main screen's instead of the popup's. Open the popup again and type both while it's up. No-pairing route: plug in once and pick Switch to Wi-Fi." ;;
            *)  notify "Nothing answered at $addr: use the address in the pairing popup. (${out:-no answer})" ;;
        esac
        return
    fi
    if [[ -n ${1:-} ]]; then notify "Paired: connecting to $1"; wifi_connect "$1" after-pair; return; fi
    conn=$(mdns_find connect "${addr%:*}" | head -n1)
    if [[ -n $conn ]]; then notify "Paired: connecting to $conn"; wifi_connect "$conn" after-pair; return; fi
    conn=$(ask "Connect address" "Paired. Now the IP:port on the main Wireless debugging screen (the popup has closed)" "${addr%:*}:") || return
    wifi_connect "$conn" after-pair
}

# The saved port goes stale whenever Wireless debugging restarts: after a phone
# restart, or switching it off and on. So check it
# first (a 2 s TCP probe, no adb): open → connect; refused → the phone is there
# but on a new port, ask for it; no answer → the phone isn't on this network.
wifi_reconnect() {
    local last ip port rc addr
    last=$(head -n1 "$WIFI_LAST" 2>/dev/null); [[ -n $last ]] || return
    ip=${last%:*}; port=${last##*:}
    [[ $ip =~ ^[0-9]{1,3}(\.[0-9]{1,3}){3}$ && $port =~ ^[0-9]{1,5}$ ]] || { notify "The saved phone address looks wrong: use Connect over Wi-Fi"; return; }
    timeout 2 bash -c '</dev/tcp/"$1"/"$2"' _ "$ip" "$port" 2>/dev/null; rc=$?
    case $rc in
        0)   wifi_connect "$last" ;;
        124) # No answer at that IP. Maybe it has a new one, so look for it on the network.
             addr=$(mdns_find connect | head -n1)
             if [[ -n $addr ]]; then notify "Found the phone at $addr"; wifi_connect "$addr"
             else notify "No answer from the phone at $ip: is it on this Wi-Fi network, with Wireless debugging on?"; fi ;;
        *)   # The phone is there, on a new port: ask it, then the user.
             addr=$(mdns_find connect "$ip" | head -n1)
             if [[ -n $addr ]]; then notify "Found the new port: $addr"; wifi_connect "$addr"; return; fi
             addr=$(ask "New port" "The phone's Wireless debugging port has changed (it does after a restart). Type the IP:port on its Wireless debugging screen" "$ip:") || return
             wifi_connect "$addr" ;;
    esac
}

# Forget the phone on this side: disconnect it and drop the saved address. The
# pairing itself lives on the phone (adb keeps no pairing file here) so the
# phone has to forget the laptop too.
wifi_forget() {
    local last ip s
    last=$(head -n1 "$WIFI_LAST" 2>/dev/null); ip=${last%:*}
    [[ -z $ip ]] && is_wifi "${ANDROID_SERIAL:-}" && ip=${ANDROID_SERIAL%:*}
    confirm "Forget this phone${ip:+ ($ip)}? The laptop disconnects and drops the saved address. To unpair completely, the phone forgets the laptop too: Wireless debugging → Paired devices → this laptop → Forget." || return
    for s in $(adb devices 2>/dev/null | awk -v ip="$ip" 'NR > 1 && index($1, ip ":") == 1 { print $1 }'); do adb disconnect "$s" >/dev/null 2>&1; done
    rm -f "$WIFI_LAST"
    notify "Forgotten on the laptop. On the phone: Wireless debugging → Paired devices → this laptop → Forget."
}

wifi_conn_menu() {   # connected over Wi-Fi
    local i
    i=$(printf '%s\n' "󰖪  Disconnect · Reconnect over Wi-Fi brings it back" "󰆴  Forget this phone · disconnect and drop the saved address" |
        pick "Wi-Fi connection" "${ANDROID_SERIAL:-}") || return
    case $i in
        0) adb disconnect "$ANDROID_SERIAL" >/dev/null 2>&1; notify "Disconnected from the phone's Wi-Fi" ;;
        1) wifi_forget ;;
    esac
}

wifi_menu() {
    local last i addr rows=() acts=() found=()
    last=$(head -n1 "$WIFI_LAST" 2>/dev/null)
    if [[ -n $last ]]; then rows+=("󰖩  Connect to $last$([[ $last == *:5555 ]] && echo " · unencrypted")"); acts+=(last); fi
    rows+=("󰍉  Find phones on this network · with Wireless debugging on" "󰐕  Another address…" "󰌆  Pair a new phone · Android 11+, no cable needed")
    acts+=(find other pair)
    if [[ -n $last ]]; then rows+=("󰆴  Forget this phone · drop the saved address"); acts+=(forget); fi
    i=$(printf '%s\n' "${rows[@]}" | pick "Connect over Wi-Fi" "The phone has to be on this Wi-Fi network") || return
    case ${acts[i]:-} in
        last)  wifi_connect "$last" ;;
        other) addr=$(ask "Phone address" "IP[:port]. Android 11+: the address on the Wireless debugging screen; after a USB switch: port 5555" "${last%:*}") || return
               wifi_connect "$addr" ;;
        pair)  wifi_pair ;;
        find)  mapfile -t found < <(mdns_find connect)
               case ${#found[@]} in
                   0) notify "No phone announcing Wireless debugging here: is it switched on (Developer options)? Some networks block this; Another address… still works." ;;
                   1) wifi_connect "${found[0]}" ;;
                   *) i=$(printf '󰄜  %s\n' "${found[@]}" | pick "Phones found" "Pick one to connect") || return
                      wifi_connect "${found[i]}" ;;
               esac ;;
        forget) wifi_forget ;;
    esac
}

# ── the dropdown ────────────────────────────────────────────────────────────
rows=(); acts=(); plain=()
row() {   # ICON COLOUR NAME SUMMARY ACTION: shown as markup, searched as plain text
    rows+=("<span foreground='$2'>$1</span>   <b>$3</b>   <span foreground='#a6adc8'>$(printf '%s' "$4" | esc)</span>")
    # Typing searches the row's name, word starts only (like the shield's
    # dropdown), plus a hyphen-free copy ("WiFi"); escaped: rofi reads it as markup.
    plain+=("$(printf '%s' "$3 ${3//-/}" | esc)")
    acts+=("$5")
}

# Stop the adb server once nothing needs it: it listens on localhost:5037 for
# any local program (a sandboxed app with network access included), which
# could then drive the phone with this laptop's adb key. Kept while a mirror,
# the webcam or a Wi-Fi connection (which lives in the server) is up; the
# next phone action starts it again.
release_adb() {
    pgrep -x adb >/dev/null || return 0
    # a copy, a recording or an install still running keeps it
    [[ -n $(phone_busy) ]] && return 0
    scan_procs
    mirroring || webcam_on || [[ -n $(wifi_serials) ]] || adb kill-server >/dev/null 2>&1
}

act() {
    local ip
    case $1 in
        mirror)      setsid -f "$S/phone/mirror.sh" >/dev/null 2>&1 ;;
        mirror-off)  MIRROR_SCREEN_OFF=1 setsid -f "$S/phone/mirror.sh" >/dev/null 2>&1 ;;
        # Not `mirror.sh stop`: that kills every scrcpy, the webcam one included.
        # Keep the layout it had: a Super+W toggle counts too.
        mirror-stop) case $(mirror_window | cut -d' ' -f2) in true) remember_layout float ;; false) remember_layout tile ;; esac
                     scan_procs; mirror_pids | xargs -r kill && notify "Mirroring stopped"
                     ( sleep 1; release_adb ) >/dev/null 2>&1 & ;;
        mirror-layout) toggle_layout ;;
        cam-front)   setsid -f "$S/phone/phone-camera.sh" usb front >/dev/null 2>&1 ;;
        cam-back)    setsid -f "$S/phone/phone-camera.sh" usb back >/dev/null 2>&1 ;;
        cam-stop)    "$S/phone/phone-camera.sh" stop >/dev/null 2>&1
                     ( sleep 1; release_adb ) >/dev/null 2>&1 & ;;
        cam-wifi)
            ip=$(ask "Phone IP[:port]" \
                     "Shown by the IP Webcam app on the phone, e.g. 192.168.1.42:8080") || return
            [[ -n ${ip//[[:space:]]/} ]] && setsid -f kitty --title "Phone camera" "$S/phone/phone-camera.sh" start "$ip" >/dev/null 2>&1 ;;
        monitor)     setsid -f kitty --class sysmon-float --title "Phone monitor" "$S/phone/phone-menu.sh" monitor >/dev/null 2>&1 ;;
        wifi-switch-tls) wifi_switch_tls ;;
        wifi-switch) wifi_switch ;;
        wifi)        wifi_menu ;;
        wifi-again)  wifi_reconnect ;;
        wifi-conn)   wifi_conn_menu ;;
        info|apps|privacy|files|data|reboot)
            case $1 in
                info) device_info ;; apps) apps_menu ;; privacy) privacy_menu ;;
                files) files_menu ;; data) phone_data ;; reboot) reboot_menu ;;
            esac ;;
        help)        notify "Plug the phone in by USB. On the phone: Settings → About phone → tap Build number 7 times → Developer options → turn on USB debugging." ;;
        help-auth)   notify "Unlock the phone and accept \"Allow USB debugging?\" (tick \"Always allow from this computer\"), then open this menu again." ;;
        help-replug) notify "Unplug the cable and plug it back in, unlocked. If it stays unreachable: toggle USB debugging off and on in Developer options." ;;
    esac
    # Let the started process appear, then update the button.
    ( sleep 2; refresh ) >/dev/null 2>&1 &
}

dropdown() {
    local state="" model batt i serial sdk=0
    scan_procs
    drop_stale
    if usb_debug_present || [[ -n $(wifi_serials) ]]; then
        adb start-server >/dev/null 2>&1
        pick_device
        state=$(adb get-state 2>/dev/null)
        serial=$(adb get-serialno 2>/dev/null)
        export ANDROID_SERIAL=${ANDROID_SERIAL:-$serial}
    fi
    case $state in
        device)
            model=$(model); batt=$(battery_info)
            # Android 11 (SDK 30) and newer can do encrypted Wireless debugging.
            sdk=$(adb shell getprop ro.build.version.sdk 2>/dev/null | tr -d '\r')
            [[ $sdk =~ ^[0-9]+$ ]] || sdk=0
            if mirroring; then
                row "󰓛" "#f38ba8" "Stop mirroring" "closes the Phone window" mirror-stop
                if [[ $(mirror_window | cut -d' ' -f2) == false ]]; then
                    row "󰊓" "#b4befe" "Float the Phone window" "phone-sized, on top · remembered for next time" mirror-layout
                else
                    row "󰕰" "#b4befe" "Tile the Phone window" "into the layout · remembered for next time" mirror-layout
                fi
            else
                row "󰦉" "#b4befe" "Mirror screen" "over $(is_wifi "$serial" && echo Wi-Fi || echo USB) with sound · the phone stays usable" mirror
                row "󰶐" "#b4befe" "Mirror · phone screen off" "saves battery · Alt+Shift+O turns it back on" mirror-off
                if ! is_wifi "$serial"; then
                    if (( sdk >= 30 )); then
                        row "󰖩" "#b4befe" "Switch to Wi-Fi" "encrypted · Wireless debugging · unplug the cable after" wifi-switch-tls
                        row "󰖪" "#f9e2af" "Switch to Wi-Fi · old way" "unencrypted · anyone on this Wi-Fi can read it" wifi-switch
                    else
                        row "󰖪" "#f9e2af" "Switch to Wi-Fi" "unencrypted (Android 10 and older) · anyone on this Wi-Fi can read it" wifi-switch
                    fi
                fi
            fi
            if webcam_on; then row "󰓛" "#f38ba8" "Stop webcam" "\"Phone Camera\" stops streaming" cam-stop
            else
                row "󰄂" "#b4befe" "Webcam · front camera" "into \"Phone Camera\" for any app · Android 12+" cam-front
                row "󰄆" "#b4befe" "Webcam · back camera"  "into \"Phone Camera\" for any app · Android 12+" cam-back
            fi
            row "󰗶" "#a6e3a1" "Device monitor" "${model:+$model · }${batt:-battery unknown}" monitor
            row "󰋽" "#cdd6f4" "Device info"  "Android, security patch, storage, serial" info
            row "󰀻" "#cdd6f4" "Apps"         "Google and third-party · disable, remove, restore" apps
            row "󰒃" "#cdd6f4" "Privacy"      "10 telemetry settings · reversible" privacy
            row "󰉋" "#cdd6f4" "Files"        "Download folder · get, send, scan" files
            row "󰇮" "#cdd6f4" "Phone data"   "accounts, contacts, calls, SMS" data
            row "󰜉" "#cdd6f4" "Reboot"       "restart, recovery, bootloader" reboot
            if is_wifi "$serial" && ! mirroring; then row "󰖩" "#cdd6f4" "Wi-Fi connection ›" "disconnect, or forget this phone" wifi-conn; fi
            ;;
        unauthorized)
            row "󰣮" "#f9e2af" "Allow USB debugging" "accept the prompt on the phone, then reopen" help-auth ;;
        "")
            if usb_debug_present; then   # plugged in, but adb got no answer
                row "󰥐" "#f9e2af" "Phone found, adb can't reach it" "unplug and replug, then reopen" help-replug
            else
                row "󰥐" "#7f849c" "No phone connected" "plug in with USB debugging on: tap for how" help
            fi
            if [[ -s $WIFI_LAST ]]; then
                row "󰖩" "#b4befe" "Reconnect over Wi-Fi" "$(head -n1 "$WIFI_LAST") · then mirror, webcam, apps…" wifi-again
                row "󰖩" "#b4befe" "Connect over Wi-Fi ›" "another address, or pair a new phone" wifi
            else
                row "󰖩" "#b4befe" "Connect over Wi-Fi ›" "a phone on this network · Android 11+ pairs with a code" wifi
            fi ;;
        *)  # offline, recovery, bootloader, …
            row "󰥐" "#f9e2af" "Phone is $state" "unplug and replug, or restart the phone" help-replug ;;
    esac
    # No cable needed for this one: the IP Webcam app, same Wi-Fi network.
    webcam_on || row "󰖩" "#f9e2af" "Webcam over Wi-Fi" "IP Webcam app · unencrypted, anyone on this network can watch" cam-wifi

    # Typing filters the plain text; each row's "display" is what's shown.
    i=$(for j in "${!rows[@]}"; do printf '%s\0display\x1f%s\n' "${plain[j]}" "${rows[j]}"; done |
        rofi -dmenu -i -no-custom -markup-rows -matching prefix -format i -p "") || { release_adb; exit 0; }
    [[ $i =~ ^[0-9]+$ ]] && act "${acts[i]:-}"
}

# ── the Tools card's Phone page ─────────────────────────────────────────────
# Quickshell's Phone page (config/quickshell/auch/tools/PhonePage.qml) asks for
# everything it shows as one JSON object (--json) and runs its buttons through
# the subcommands below. None of them draws a menu or opens a prompt: each
# prints ONE JSON line, {"ok": bool, "msg": "..."} plus whatever the page needs
# (a list, or "need": what to ask the user for next). Like the dropdown, they
# only start adb when a phone is plugged in or already on Wi-Fi.
#
#   --json                        state, model, battery, storage, mirror/webcam
#   privacy-json, apps-json GROUP, data-json KIND, files-json, wifi-find,
#   wifi-pair-find, wifi-auto, qr-start / qr-wait / qr-stop (pairing by QR)
#                                 lists for the page's sections (read-only)
#   do ACTION                     mirror, mirror-off, mirror-stop, mirror-layout,
#                                 cam-front, cam-back, cam-stop, monitor
#   apps-save                     every app's name into ~/Downloads: installedapps.txt
#                                 (yours) and system.txt (phone-apps.sh)
#   app-do PKG disable|remove|enable|restore|bg-allow|bg-limit
#                                 bg-allow: off the phone's battery optimisation
#                                 (it may run in the background; Android's
#                                 "Unrestricted"), bg-limit: back on it
#   privacy-set N, privacy-all, privacy-restore
#   file-get NAME, file-send NAME, files-scan
#   wifi-connect ADDR, wifi-pair ADDR CODE, wifi-reconnect, wifi-switch-tls,
#   wifi-switch, wifi-disconnect, wifi-forget, cam-wifi ADDR
#   reboot restart|recovery|bootloader, safe-mode
#   release                       stop adb's server when nothing needs it

# say OK MESSAGE [EXTRA-JSON-OBJECT]: the one line every action prints.
say() {
    local extra=${3:-}
    [[ -n $extra ]] || extra='{}'
    jq -cn --argjson ok "$1" --arg msg "$2" --argjson extra "$extra" '{ok: $ok, msg: $msg} + $extra'
}

# Sets STATE (none | usb-noadb | device | unauthorized | offline …) and SERIAL,
# and ANDROID_SERIAL for everything that follows, as the dropdown does.
attach() {
    STATE=""; SERIAL=""
    drop_stale
    if usb_debug_present || [[ -n $(wifi_serials) ]]; then
        adb start-server >/dev/null 2>&1
        pick_device
        STATE=$(adb get-state 2>/dev/null)
        SERIAL=$(adb get-serialno 2>/dev/null)
        export ANDROID_SERIAL=${ANDROID_SERIAL:-$SERIAL}
    fi
    if [[ -z $STATE ]]; then
        if usb_debug_present; then STATE=usb-noadb; else STATE=none; fi
    fi
}
need_phone() { attach; [[ $STATE == device ]] || { say false "No phone is connected and authorised"; return 1; }; }
ok_addr()    { [[ $1 =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}(:[0-9]{1,5})?$ ]]; }

json_state() {
    # PHONE_FAKE_STATE=FILE: print that file instead, to draw the page without a phone.
    if [[ -n ${PHONE_FAKE_STATE:-} && -r $PHONE_FAKE_STATE ]]; then cat "$PHONE_FAKE_STATE"; return; fi
    local raw p=() batt=() disk=() mir=false float=false cam=false wifi=false win
    scan_procs
    mirroring && mir=true
    webcam_on && cam=true
    if $mir; then win=$(mirror_window | cut -d' ' -f2); [[ $win == false ]] || float=true; fi
    attach
    is_wifi "$SERIAL" && wifi=true
    if [[ $STATE == device ]]; then
        # One round trip for everything the page shows. Storage is the shared
        # storage's (/sdcard): newer Android shows the shell nothing for /data.
        # The name is the one the owner gave the phone (Settings, About phone),
        # where the model is only a code ("A142").
        raw=$(adb shell 'echo @@p; getprop ro.product.manufacturer; getprop ro.product.model; getprop ro.build.version.release; getprop ro.build.version.sdk; getprop ro.build.version.security_patch; getprop ro.build.display.id; settings get global device_name; echo @@b; dumpsys battery; echo @@d; df -k /sdcard' 2>/dev/null | tr -d '\r')
        mapfile -t p < <(sed -n '/^@@p$/,/^@@/{/^@@/d;p}' <<<"$raw")
        [[ ${p[6]:-} == null ]] && p[6]=""
        mapfile -t batt < <(sed -n '/^@@b$/,/^@@/{/^@@/d;p}' <<<"$raw" | awk -F': *' '
            /^ *level:/ { l = $2 }  /^ *status:/ { s = $2 }  /^ *temperature:/ { t = $2 }
            END { print l; print (s == 2) ? "charging" : (s == 5) ? "full" : (s == 3 || s == 4) ? "on battery" : ""; print t }')
        mapfile -t disk < <(sed -n '/^@@d$/,$p' <<<"$raw" | awk 'NR == 2 { print $2; print $3; print $5 }')
    fi
    jq -cn --arg state "$STATE" --arg serial "$SERIAL" --argjson usb "$(usb_debug_present && echo true || echo false)" \
        --argjson wifi "$wifi" --arg lastWifi "$(head -n1 "$WIFI_LAST" 2>/dev/null)" \
        --argjson mirroring "$mir" --argjson floating "$float" --argjson webcam "$cam" \
        --arg maker "${p[0]:-}" --arg model "${p[1]:-}" --arg android "${p[2]:-}" --arg sdk "${p[3]:-}" \
        --arg patch "${p[4]:-}" --arg build "${p[5]:-}" --arg name "${p[6]:-}" \
        --arg level "${batt[0]:-}" --arg charge "${batt[1]:-}" --arg temp "${batt[2]:-}" \
        --arg total "${disk[0]:-}" --arg used "${disk[1]:-}" --arg pct "${disk[2]:-}" \
        --argjson clam "$(command -v clamscan >/dev/null && echo true || echo false)" \
        '{state: $state, serial: $serial, usb: $usb, wifi: $wifi, lastWifi: $lastWifi,
          mirroring: $mirroring, floating: $floating, webcam: $webcam,
          maker: $maker, model: $model, android: $android, sdk: ($sdk | tonumber? // 0),
          patch: $patch, build: $build, name: $name,
          battery: {level: ($level | tonumber? // -1), charge: $charge, temp: (($temp | tonumber? // 0) / 10)},
          storage: {totalKb: ($total | tonumber? // 0), usedKb: ($used | tonumber? // 0), pct: ($pct | rtrimstr("%") | tonumber? // 0)},
          unencrypted: ($serial | test(":5555$")), clam: $clam}'
}

# ── lists ───────────────────────────────────────────────────────────────────
apps_json() {   # google | third | all
    local group=${1:-all} p st prot bg list=()
    local -A inst=() dis=() third=() free=()
    need_phone >/dev/null || { say false "No phone is connected and authorised"; return; }
    # off battery optimisation, by the user ("user,PKG,UID" lines; the
    # system's own exemptions are "system," / "system-excidle,")
    while IFS=, read -r who p _; do [[ $who == user && -n $p ]] && free[$p]=1; done < <(adb shell dumpsys deviceidle whitelist 2>/dev/null | tr -d '\r')
    mapfile -t list < <(pkglist);   for p in "${list[@]}"; do inst[$p]=1; done
    mapfile -t list < <(pkglist -d); for p in "${list[@]}"; do dis[$p]=1; done
    if [[ $group == third ]]; then mapfile -t list < <(pkglist -3 -u); for p in "${list[@]}"; do third[$p]=1; done; fi
    mapfile -t list < <(pkglist -u)
    for p in "${list[@]}"; do
        [[ -n $p ]] || continue
        case $group in
            google) [[ $p =~ ^com\.google\.|^com\.android\.(chrome|vending)$ ]] || continue ;;
            third)  [[ -n ${third[$p]:-} ]] || continue ;;
        esac
        if [[ -z ${inst[$p]:-} ]]; then st=removed
        elif [[ -n ${dis[$p]:-} ]]; then st=disabled
        else st=active; fi
        is_protected "$p" && prot=1 || prot=0
        [[ -n ${free[$p]:-} ]] && bg=1 || bg=0
        friendly "$p" >/dev/null
        printf '%s\t%s\t%s\t%s\t%s\n' "$p" "$FN" "$st" "$prot" "$bg"
    done | jq -Rnc --arg group "$group" '[inputs | split("\t") | {pkg: .[0], name: .[1], state: .[2], protected: (.[3] == "1"), background: (.[4] == "1")}] | sort_by(.name | ascii_downcase) as $a | {ok: true, group: $group, apps: $a}'
}

app_do() {   # PKG ACTION
    local pkg=${1:-} act=${2:-} cmd name
    [[ $pkg =~ ^[A-Za-z0-9._]+$ ]] || { say false "That doesn't look like an app name"; return; }
    need_phone >/dev/null || { say false "No phone is connected and authorised"; return; }
    name=$(friendly "$pkg")
    case $act in
        disable) cmd="pm disable-user --user 0 $pkg" ;;
        remove)  cmd="pm uninstall -k --user 0 $pkg" ;;
        enable)  cmd="pm enable --user 0 $pkg" ;;
        restore) cmd="cmd package install-existing $pkg" ;;
        bg-allow|bg-limit)
            # a reply line: "Added: PKG" / "Removed: PKG"
            if adb shell dumpsys deviceidle whitelist "$([[ $act == bg-allow ]] && echo + || echo -)$pkg" 2>&1 | tr -d '\r' | grep -qiE '^(added|removed)'; then
                say true "$name: $([[ $act == bg-allow ]] && echo "may run in the background now (no battery optimisation)" || echo "battery optimised again")"
            else
                say false "$name: the phone refused"
            fi
            return ;;
        *) say false "Unknown action"; return ;;
    esac
    if [[ $act == disable || $act == remove ]] && is_protected "$pkg"; then
        say false "$name is protected: the phone needs it"; return
    fi
    if adb shell "$cmd" 2>&1 | tr -d '\r' | grep -qiE 'success|disabled|enabled|installed for user'; then
        say true "$name: done"
    else
        say false "$name: the phone refused (${cmd%% *})"
    fi
}

priv_read() {   # PVALS: current values, in PRIVACY's order; BAK: the saved originals
    local cmd="" e ns key
    BAK="$AUCH_CACHE/phone/${SERIAL:-unknown}-settings.tsv"; mkdir -p "${BAK%/*}"
    for e in "${PRIVACY[@]}"; do IFS='|' read -r _ ns key _ <<<"$e"; cmd+="settings get $ns $key; "; done
    mapfile -t PVALS < <(adb shell "$cmd" 2>/dev/null | tr -d '\r')
}
priv_save() { grep -qP "^$1\t$2\t" "$BAK" 2>/dev/null || printf '%s\t%s\t%s\n' "$1" "$2" "$3" >>"$BAK"; }

privacy_json() {
    local i name ns key want cur st undo
    need_phone >/dev/null || { say false "No phone is connected and authorised"; return; }
    priv_read
    for i in "${!PRIVACY[@]}"; do
        IFS='|' read -r name ns key want <<<"${PRIVACY[i]}"
        cur=${PVALS[i]:-null}
        if [[ $cur == null ]]; then st=missing; elif [[ $cur == "$want" ]]; then st=private; else st=on; fi
        grep -qP "^$ns\t$key\t" "$BAK" 2>/dev/null && undo=1 || undo=0
        printf '%s\t%s\t%s\t%s\t%s\n' "$name" "$cur" "$want" "$st" "$undo"
    done | jq -Rnc --argjson restorable "$([[ -s $BAK ]] && echo true || echo false)" \
        '[inputs | split("\t") | {name: .[0], cur: .[1], want: .[2], state: .[3], undo: (.[4] == "1")}] as $a
         | {ok: true, items: $a, on: ([$a[] | select(.state == "on")] | length), restorable: $restorable}'
}
privacy_set() {   # INDEX: private if it is on, the saved original if it is private
    local i=${1:-} name ns key want cur orig
    [[ $i =~ ^[0-9]+$ ]] && (( i < ${#PRIVACY[@]} )) || { say false "No such setting"; return; }
    need_phone >/dev/null || { say false "No phone is connected and authorised"; return; }
    priv_read
    IFS='|' read -r name ns key want <<<"${PRIVACY[i]}"; cur=${PVALS[i]:-null}
    [[ $cur == null ]] && { say false "$name isn't on this phone"; return; }
    if [[ $cur == "$want" ]]; then
        orig=$(awk -F'\t' -v n="$ns" -v k="$key" '$1 == n && $2 == k { print $3 }' "$BAK" 2>/dev/null | tail -n1)
        [[ -n $orig ]] || { say false "$name was already private: there's no earlier value to put back"; return; }
        adb shell settings put "$ns" "$key" "$orig" >/dev/null 2>&1 && say true "$name: back to $orig" || say false "$name: the phone refused"
    else
        priv_save "$ns" "$key" "$cur"
        adb shell settings put "$ns" "$key" "$want" >/dev/null 2>&1 && say true "$name: private" || say false "$name: the phone refused"
    fi
}
privacy_all() {
    local j name ns key want cur ok=0 n=0
    need_phone >/dev/null || { say false "No phone is connected and authorised"; return; }
    priv_read
    for j in "${!PRIVACY[@]}"; do
        IFS='|' read -r name ns key want <<<"${PRIVACY[j]}"; cur=${PVALS[j]:-null}
        [[ $cur == null || $cur == "$want" ]] && continue
        n=$((n + 1)); priv_save "$ns" "$key" "$cur"
        adb shell settings put "$ns" "$key" "$want" </dev/null >/dev/null 2>&1 && ok=$((ok + 1))
    done
    (( n )) && say "$([[ $ok == "$n" ]] && echo true || echo false)" "$ok of $n settings made private" || say true "All of them are private already"
}
privacy_restore() {
    local ns key orig
    need_phone >/dev/null || { say false "No phone is connected and authorised"; return; }
    priv_read
    [[ -s $BAK ]] || { say false "Nothing changed here yet"; return; }
    while IFS=$'\t' read -r ns key orig; do adb shell settings put "$ns" "$key" "$orig" </dev/null >/dev/null 2>&1; done <"$BAK"
    rm -f "$BAK"; say true "Original values restored"
}

# The app list as two text files in ~/Downloads, one name a line: the apps
# you installed (installedapps.txt) and the phone's own (system.txt), by the
# names they show on the phone (hypr/scripts/phone/phone-apps.sh). On the Apps tab's
# Save the list.
apps_save() {
    local dir="$HOME/Downloads" out why note=""
    need_phone >/dev/null || { say false "No phone is connected and authorised"; return; }
    mkdir -p -- "$dir"
    if ! out=$("$(dirname -- "${BASH_SOURCE[0]}")/phone-apps.sh" "$dir" 2>&1); then
        # its own words when it gave them, else the last line it printed
        why=$(grep 'phone-apps:' <<<"$out" | tail -n1)
        [[ -n $why ]] || why=$(grep . <<<"$out" | tail -n1)
        [[ -n $why ]] || why="The app list could not be saved"
        say false "${why#phone-apps: }"
        return
    fi
    [[ $out == *"names unavailable"* ]] && note=" (by package name: the names couldn't be read)"
    say true "Saved to ~/Downloads: installedapps.txt ($(grep -c . "$dir/installedapps.txt") of yours) and system.txt ($(grep -c . "$dir/system.txt") of the phone's own)$note"
}

data_json() {   # accounts | contacts | calls | sms: read, shown, never saved
    local kind=${1:-} title
    [[ $kind =~ ^(accounts|contacts|calls|sms)$ ]] || { say false "Unknown list"; return; }
    need_phone >/dev/null || { say false "No phone is connected and authorised"; return; }
    if [[ ${ANDROID_SERIAL:-} == *:5555 ]]; then
        say false "Phone data isn't read over the unencrypted Wi-Fi link: plug in the cable, or switch to encrypted Wi-Fi (Android 11+)"; return
    fi
    # the title first: the case below is the left side of a pipe (a subshell),
    # so a title set inside it never reached jq
    case $kind in
        accounts) title="Accounts signed in on the phone" ;;
        contacts) title="Name · number" ;;
        *)        title="Newest first, up to 300" ;;
    esac
    case $kind in
        accounts)
            adb shell dumpsys account 2>/dev/null | tr -d '\r' | grep -oE 'Account \{name=[^,]+, type=[^}]+\}' |
                sed -E 's/Account \{name=(.*), type=(.*)\}/\1 · \2/' | sort -u ;;
        contacts)
            adb shell content query --uri content://com.android.contacts/data/phones --projection display_name:data1 2>/dev/null | tr -d '\r' |
                sed -nE 's/^Row: [0-9]+ display_name=(.*), data1=(.*)$/\1 · \2/p' | sort -u ;;
        calls)
            adb shell content query --uri content://call_log/calls --projection date:type:name:number --sort "date DESC" 2>/dev/null | tr -d '\r' |
                sed -nE 's/^Row: [0-9]+ date=([0-9]+), type=([0-9]+), name=(.*), number=(.*)$/\1\x1f\2\x1f\3\x1f\4/p' | head -n 300 |
                while IFS=$'\x1f' read -r d t n num; do
                    case $t in 1) t="in";; 2) t="out";; 3) t="missed";; 5) t="declined";; *) t="?";; esac
                    [[ $n == NULL ]] && n=""
                    printf '%s · %s · %s\n' "$(date -d "@$((d / 1000))" '+%F %H:%M')" "$t" "${n:+$n }$num"
                done ;;
        sms)
            adb shell content query --uri content://sms --projection date:type:address:body --sort "date DESC" 2>/dev/null | tr -d '\r' |
                sed -nE 's/^Row: [0-9]+ date=([0-9]+), type=([0-9]+), address=([^,]*), body=(.*)$/\1\x1f\2\x1f\3\x1f\4/p' | head -n 300 |
                while IFS=$'\x1f' read -r d t a b; do
                    [[ $t == 2 ]] && t="to" || t="from"
                    printf '%s · %s %s · %s\n' "$(date -d "@$((d / 1000))" '+%F %H:%M')" "$t" "$a" "${b:0:120}"
                done ;;
    esac | jq -Rnc --arg title "$title" '[inputs | select(. != "")] as $r | {ok: true, title: $title, rows: $r}'
}

# ── Connections (after adb-phone's Connections tab, MIT; our own code) ───────
# Who the phone talks to right now: its connection tables (/proc/net/tcp,
# tcp6, udp, udp6, read as the shell user) with the app behind each (by its
# uid, from `pm list packages -U`). Read over the cable and shown here;
# nothing is sent anywhere. `who-is IP` asks whois about one address, once
# (the answer is kept in the cache); the page asks only on a click, or for
# every address when Settings → "Look up every address" is on.
conns_json() {
    need_phone >/dev/null || { say false "No phone is connected and authorised"; return; }
    adb shell 'for f in tcp tcp6 udp udp6; do echo "#$f"; cat /proc/net/$f 2>/dev/null; done; echo "#uids"; pm list packages -U 2>/dev/null' 2>/dev/null | tr -d '\r' |
        python3 -I -c '
import ipaddress, json, sys
STATES = {"01": "open", "02": "opening", "08": "closing", "06": "closing", "0A": "listening"}
SPECIAL = {"0": "Android (root)", "1000": "Android (system)", "1001": "Phone (radio)", "1013": "Media", "1021": "Location", "1051": "DNS", "1073": "Network stack", "2000": "adb shell"}
sect, rows, uids = "", [], {}
def ip_of(h):
    if len(h) == 8:
        return str(ipaddress.IPv4Address(bytes.fromhex(h)[::-1]))
    b = b"".join(bytes.fromhex(h[i:i + 8])[::-1] for i in range(0, 32, 8))
    a = ipaddress.IPv6Address(b)
    return str(a.ipv4_mapped) if a.ipv4_mapped else str(a)
for line in sys.stdin:
    line = line.strip()
    if line.startswith("#"):
        sect = line[1:]; continue
    if sect == "uids":
        if line.startswith("package:") and " uid:" in line:
            pkg, uid = line[8:].split(" uid:", 1)
            uids.setdefault(uid.strip(), []).append(pkg.strip())
        continue
    f = line.split()
    if len(f) < 8 or ":" not in f[1] or f[0] == "sl":
        continue
    try:
        rip, rport = f[2].split(":"); state = f[3]; uid = f[7]
        ip, port = ip_of(rip), int(rport, 16)
    except Exception:
        continue
    if port == 0 or ip in ("0.0.0.0", "::"):
        continue
    if sect.startswith("tcp") and state not in ("01", "02", "08", "06"):
        continue
    a = ipaddress.ip_address(ip)
    where = "this phone" if a.is_loopback else "your network" if (a.is_private or a.is_link_local) else "internet"
    rows.append((uid, sect.rstrip("6").upper(), ip, port, STATES.get(state, "") if sect.startswith("tcp") else "", where))
seen, out = {}, []
for uid, proto, ip, port, st, where in rows:
    k = (uid, proto, ip, port)
    if k in seen:
        seen[k]["count"] += 1; continue
    pk = uids.get(uid, [])
    item = {"uid": uid, "pkg": pk[0] if pk else "", "shared": len(pk) - 1 if pk else 0,
            "who": SPECIAL.get(uid, "") if not pk else "", "proto": proto, "ip": ip, "port": port,
            "state": st, "where": where, "count": 1}
    seen[k] = item; out.append(item)
out.sort(key=lambda r: (r["where"] != "internet", r["pkg"] or r["who"], r["ip"]))
print("\n".join(json.dumps(r) for r in out))
' | while IFS= read -r line; do
            pkg=$(jq -r .pkg <<<"$line")
            if [[ -n $pkg ]]; then friendly "$pkg" >/dev/null; jq -c --arg n "$FN" '. + {name: $n}' <<<"$line"
            else jq -c '. + {name: (if .who != "" then .who else "uid " + .uid end)}' <<<"$line"; fi
        done | jq -sc '{ok: true, conns: ., internet: ([.[] | select(.where == "internet")] | length)}'
}

WHOIS_CACHE="$AUCH_CACHE/phone/whois.json"
who_is() {   # IP: who has that address (whois, once; kept)
    local ip=${1:-} ans org country
    [[ $ip =~ ^[0-9a-fA-F:.]+$ ]] || { say false "That isn't an address"; return; }
    mkdir -p "${WHOIS_CACHE%/*}"; [[ -s $WHOIS_CACHE ]] || echo '{}' > "$WHOIS_CACHE"
    ans=$(jq -r --arg ip "$ip" '.[$ip] // empty' "$WHOIS_CACHE")
    if [[ -n $ans ]]; then jq -cn --arg ip "$ip" --argjson a "$ans" '{ok: true, ip: $ip} + $a'; return; fi
    [[ -e ${XDG_STATE_HOME:-$HOME/.local/state}/auch/offline ]] && { say false "Offline mode: nothing is looked up"; return; }
    command -v whois >/dev/null || { say false "Needs whois: sudo pacman -S whois"; return; }
    ans=$(timeout 12 whois "$ip" 2>/dev/null | tr -d '\r')
    # the owner's name, then the network's, as "Google LLC (GOGL)"
    org=$(grep -iE '^(OrgName|org-name|owner|descr):' <<<"$ans" | head -n1 | sed 's/^[^:]*:[[:space:]]*//')
    local net; net=$(grep -iE '^(NetName|netname):' <<<"$ans" | head -n1 | sed 's/^[^:]*:[[:space:]]*//')
    if [[ -z $org ]]; then org=$net; elif [[ -n $net && $net != "$org" ]]; then org="$org ($net)"; fi
    org=${org:0:120}
    country=$(grep -iE '^country:' <<<"$ans" | head -n1 | sed 's/^[^:]*:[[:space:]]*//' | cut -c1-8)
    [[ -n $org ]] || { say false "whois had no answer for $ip"; return; }
    ans=$(jq -cn --arg org "$org" --arg c "$country" '{org: $org, country: $c}')
    jq --arg ip "$ip" --argjson a "$ans" '.[$ip] = $a' "$WHOIS_CACHE" > "$WHOIS_CACHE.tmp" && mv -f "$WHOIS_CACHE.tmp" "$WHOIS_CACHE"
    jq -cn --arg ip "$ip" --argjson a "$ans" '{ok: true, ip: $ip} + $a'
}
# the answers already kept, for the page to show without asking again
whois_known() { [[ -s $WHOIS_CACHE ]] && jq -c '{ok: true, known: .}' "$WHOIS_CACHE" || jq -cn '{ok: true, known: {}}'; }

# ── Tweaks: adb-phone's "Nuke Phone" taken apart (MIT; our own code) ────────
# Each step on its own, with what it costs, for any Android phone (Nothing,
# Pixel, Samsung, Xiaomi...): the switches save the old value first (in the
# Privacy tab's file, so its "Put back everything" covers them) and put it
# back; "until restart" ones reset when the phone restarts; the one-off ones
# ask twice.
#   id|name|kind|settings (ns:key,...)|value|what it does|the catch
TWEAKS=(
    "anim|Animations off|switch|global:window_animation_scale,global:transition_animation_scale,global:animator_duration_scale|0.0|Windows open and close at once|Harmless; some apps look abrupt"
    "wifiscan|Wi-Fi scanning off|switch|global:wifi_scan_always_enabled|0|The phone stops looking for Wi-Fi networks while Wi-Fi is off|Location is a little less precise indoors"
    "blescan|Bluetooth scanning off|switch|global:ble_scan_always_enabled|0|The phone stops looking for Bluetooth devices while Bluetooth is off|Nearby Share and Find My Device's offline finding need it"
    "adaptive|Adaptive battery off|switch|global:adaptive_battery_management_enabled|0|Android stops learning which apps to hold back|Usually worse battery life"
    "location|Location off|switch|secure:location_mode|0|No app gets your location|Maps, weather and Find My Device stop until you turn it on"
    "phantom|Child processes capped at 2|devcfg|activity_manager:max_phantom_processes|2|Apps may run 2 helper processes instead of 32|Termux and similar apps lose their background jobs"
    "gpu|GPU drawing, no hardware overlays|boot|||Every frame drawn by the GPU (a developer debug switch)|More battery, no real gain; resets when the phone restarts"
    "trim|Trim app caches|once|||Android drops cached files to free space|Apps reload things; nothing lost"
    "clearcache|Clear every app's cache|once|||Each app you installed loses its cache|Slower first start; a few apps log you out"
    "stopall|Force-stop every app|once|||Every app you installed is stopped now|Their notifications stop until you open them"
    "thumbs|Delete media thumbnails|once|||The cached previews of your pictures and videos are deleted|Galleries rebuild them slowly; nothing gained"
)

# The preinstalled extras (adb-phone's Samsung and Microsoft list, made for
# any phone): the maker's own apps, Google's optional ones and the partners'
# (Facebook, Microsoft, Netflix...) found on this phone, never a protected
# one (is_protected); RISKY ones lose something you'd miss and say so.
EXTRA_MAKER=(
    "samsung|com.samsung.|com.sec."
    "nothing|com.nothing."
    "xiaomi|com.miui.|com.xiaomi.|com.mi."
    "redmi|com.miui.|com.xiaomi.|com.mi."
    "poco|com.miui.|com.xiaomi.|com.mi."
    "oneplus|com.oneplus.|com.oplus.|com.heytap."
    "oppo|com.oplus.|com.coloros.|com.heytap."
    "realme|com.oplus.|com.coloros.|com.heytap."
    "motorola|com.motorola."
    "huawei|com.huawei."
    "honor|com.hihonor."
    "vivo|com.vivo.|com.bbk."
    "sony|com.sony.|com.sonymobile."
    "asus|com.asus."
    "lge|com.lge."
)
EXTRA_PARTNER='^(com\.facebook\.|com\.microsoft\.|com\.linkedin\.|com\.netflix\.|com\.amazon\.|com\.booking|com\.skype\.|com\.spotify\.music$|com\.instagram\.|com\.tiktok|com\.zhiliaoapp\.|com\.whatsapp$)'
EXTRA_GOOGLE='^com\.google\.android\.(apps\.(youtube\.music|tachyon|podcasts|magazines|subscriptions\.red|docs|photos|maps|restore|wellbeing|googleassistant|nbu\.files|messaging|recorder|safetyhub|turbo|bard|labs)|youtube|videos|music|feedback|keep|googlequicksearchbox|apps\.walletnfcrel|projection\.gearhead)$|^com\.android\.chrome$'
EXTRA_RISKY='launcher|camera|dialer|contacts|messag|mms|calendar|clock|keyboard|inputmethod|fmm|findmy|devicesecurity|security|pass|authfw|knox|mdm|location|googlequicksearchbox|wellbeing|settings|systemui|telephony|phone|weather|gallery|photos|recorder'

tweak_find() {   # ID: TW_* from TWEAKS
    local e
    for e in "${TWEAKS[@]}"; do
        IFS='|' read -r TW_ID TW_NAME TW_KIND TW_KEYS TW_WANT TW_WHAT TW_CATCH <<<"$e"
        [[ $TW_ID == "$1" ]] && return 0
    done
    return 1
}

tweaks_json() {
    local e cmd="" kv k i st cur kind keys want id name what catch
    need_phone >/dev/null || { say false "No phone is connected and authorised"; return; }
    BAK="$AUCH_CACHE/phone/${SERIAL:-unknown}-settings.tsv"; mkdir -p "${BAK%/*}"
    # every value in one adb call: one line each, in order
    for e in "${TWEAKS[@]}"; do
        IFS='|' read -r _ _ kind keys _ _ _ <<<"$e"
        case $kind in
            switch) IFS=',' read -ra kv <<<"$keys"; for k in "${kv[@]}"; do cmd+="settings get ${k%%:*} ${k#*:}; "; done ;;
            devcfg) cmd+="device_config get ${keys%%:*} ${keys#*:}; " ;;
            boot)   cmd+="getprop debug.composition.type; " ;;
        esac
    done
    cmd+='echo "#MAKER"; getprop ro.product.manufacturer; echo "#PKGS"; pm list packages -d | sed "s/^/d:/"; pm list packages | sed "s/^/i:/"; echo "#THUMBS"; find /sdcard -type d -name .thumbnails 2>/dev/null | while read -r d; do du -sk "$d" 2>/dev/null; done | awk "{s+=\$1; n++} END {print n+0, s+0}"'
    local raw; mapfile -t raw < <(adb shell "$cmd" 2>/dev/null | tr -d '\r')
    i=0
    local rows=()
    for e in "${TWEAKS[@]}"; do
        IFS='|' read -r id name kind keys want what catch <<<"$e"
        st=""; local undo=0
        case $kind in
            switch)
                IFS=',' read -ra kv <<<"$keys"; st=on
                for k in "${kv[@]}"; do
                    cur=${raw[i]:-null}; i=$((i + 1))
                    [[ $cur == "$want" || ( $want == 0.0 && $cur == 0 ) ]] || st=off
                    grep -qP "^${k%%:*}\t${k#*:}\t" "$BAK" 2>/dev/null && undo=1
                done ;;
            devcfg) cur=${raw[i]:-null}; i=$((i + 1)); [[ $cur == "$want" ]] && st=on || st=off ;;
            boot)   cur=${raw[i]:-}; i=$((i + 1)); [[ $cur == gpu ]] && st=on || st=off ;;
        esac
        rows+=("$id"$'\t'"$name"$'\t'"$kind"$'\t'"$st"$'\t'"$what"$'\t'"$catch"$'\t'"$undo")
    done
    # the preinstalled extras on this phone, and the thumbnails
    local -A dis=() inst=()
    local line sect="" thumbs="0 0" maker=""
    for line in "${raw[@]:i}"; do
        case $line in
            "#MAKER") sect=m ;; "#PKGS") sect=p ;; "#THUMBS") sect=t ;;
            d:package:*) dis[${line#d:package:}]=1 ;;
            i:package:*) inst[${line#i:package:}]=1 ;;
            *) [[ $sect == m && -n $line ]] && maker=${line,,}
               [[ $sect == t && -n $line ]] && thumbs=$line ;;
        esac
    done
    local prefixes=() m pf pkg from risky pkgs=()
    for m in "${EXTRA_MAKER[@]}"; do
        [[ $maker == "${m%%|*}"* ]] && IFS='|' read -ra pf <<<"${m#*|}" && prefixes+=("${pf[@]}")
    done
    for pkg in "${!inst[@]}"; do
        from=""
        for k in "${prefixes[@]}"; do [[ $pkg == "$k"* ]] && { from=maker; break; }; done
        [[ -z $from && $pkg =~ $EXTRA_GOOGLE ]] && from=google
        [[ -z $from && $pkg =~ $EXTRA_PARTNER ]] && from=partner
        [[ -n $from ]] || continue
        is_protected "$pkg" && continue
        [[ ${pkg,,} =~ $EXTRA_RISKY ]] && risky=1 || risky=0
        friendly "$pkg" >/dev/null
        pkgs+=("$pkg"$'\t'"$FN"$'\t'"$([[ -n ${dis[$pkg]:-} ]] && echo 1 || echo 0)"$'\t'"$risky"$'\t'"$from")
    done
    jq -nc --arg rows "$(printf '%s\n' "${rows[@]}")" --arg pkgs "$(printf '%s\n' "${pkgs[@]}")" --arg thumbs "$thumbs" --arg maker "$maker" '
        {ok: true, maker: $maker,
         items: [$rows | split("\n")[] | select(. != "") | split("\t") | {id: .[0], name: .[1], kind: .[2], state: .[3], what: .[4], catch: .[5], undo: (.[6] == "1")}],
         extras: ([$pkgs | split("\n")[] | select(. != "") | split("\t") | {pkg: .[0], name: .[1], disabled: (.[2] == "1"), risky: (.[3] == "1"), from: .[4]}] | sort_by(.from, (.name | ascii_downcase))),
         thumbs: {count: ($thumbs | split(" ")[0] | tonumber? // 0), kb: ($thumbs | split(" ")[1] | tonumber? // 0)}}'
}

tweaks_do() {   # ID: a switch flips (on saves the old value first), a one-off runs
    local id=${1:-} kv k ns key cur orig all_on=1
    tweak_find "$id" || { say false "No such tweak"; return; }
    need_phone >/dev/null || { say false "No phone is connected and authorised"; return; }
    BAK="$AUCH_CACHE/phone/${SERIAL:-unknown}-settings.tsv"; mkdir -p "${BAK%/*}"
    case $TW_KIND in
        switch)
            IFS=',' read -ra kv <<<"$TW_KEYS"
            for k in "${kv[@]}"; do
                cur=$(adb shell settings get "${k%%:*}" "${k#*:}" 2>/dev/null | tr -d '\r')
                [[ $cur == "$TW_WANT" || ( $TW_WANT == 0.0 && $cur == 0 ) ]] || all_on=0
            done
            if ((all_on)); then   # on: put the saved values back
                for k in "${kv[@]}"; do
                    ns=${k%%:*}; key=${k#*:}
                    orig=$(awk -F'\t' -v n="$ns" -v k="$key" '$1 == n && $2 == k { print $3 }' "$BAK" 2>/dev/null | tail -n1)
                    if [[ -z $orig || $orig == null ]]; then adb shell settings delete "$ns" "$key" >/dev/null 2>&1
                    else adb shell settings put "$ns" "$key" "$orig" >/dev/null 2>&1; fi
                done
                say true "$TW_NAME: put back"
            else
                for k in "${kv[@]}"; do
                    ns=${k%%:*}; key=${k#*:}
                    cur=$(adb shell settings get "$ns" "$key" 2>/dev/null | tr -d '\r')
                    priv_save "$ns" "$key" "${cur:-null}"
                    adb shell settings put "$ns" "$key" "$TW_WANT" >/dev/null 2>&1
                done
                say true "$TW_NAME: done (Put back undoes it)"
            fi ;;
        devcfg)
            ns=${TW_KEYS%%:*}; key=${TW_KEYS#*:}
            cur=$(adb shell device_config get "$ns" "$key" 2>/dev/null | tr -d '\r')
            if [[ $cur == "$TW_WANT" ]]; then
                adb shell device_config delete "$ns" "$key" >/dev/null 2>&1; say true "$TW_NAME: back to Android's own (32)"
            else
                adb shell device_config put "$ns" "$key" "$TW_WANT" >/dev/null 2>&1; say true "$TW_NAME: done (Put back undoes it)"
            fi ;;
        boot)
            if [[ $(adb shell getprop debug.composition.type 2>/dev/null | tr -d '\r') == gpu ]]; then
                adb shell setprop debug.composition.type "''" >/dev/null 2>&1
                adb shell service call SurfaceFlinger 1008 i32 0 >/dev/null 2>&1
                say true "$TW_NAME: off (a restart clears it fully)"
            else
                adb shell setprop debug.composition.type gpu >/dev/null 2>&1
                adb shell service call SurfaceFlinger 1008 i32 1 >/dev/null 2>&1
                say true "$TW_NAME: on until the phone restarts"
            fi ;;
        once)
            case $id in
                trim)       adb shell pm trim-caches 1000G >/dev/null 2>&1 && say true "App caches trimmed" || say false "The phone refused" ;;
                clearcache) adb shell 'n=0; for p in $(pm list packages -3 | cut -d: -f2); do pm clear --cache-only "$p" >/dev/null 2>&1 && n=$((n+1)); done; echo $n' 2>/dev/null | tr -d '\r' | {
                                read -r n; [[ ${n:-0} -gt 0 ]] && say true "Cleared the cache of $n apps" || say false "This Android can't clear caches one app at a time (needs 14 or newer): Trim app caches instead"; } ;;
                stopall)    adb shell 'for p in $(pm list packages -3 | cut -d: -f2); do am force-stop "$p"; done' >/dev/null 2>&1; say true "Every app you installed is stopped" ;;
                # only .thumbnails folders under /sdcard, and only what's in them
                thumbs)     adb shell 'find /sdcard/ -type d -name .thumbnails 2>/dev/null | while read -r d; do case "$d" in /sdcard/*/.thumbnails) find "$d" -mindepth 1 -delete ;; esac; done' >/dev/null 2>&1
                            say true "Thumbnails deleted: galleries make new ones as you look" ;;
            esac ;;
    esac
}

# ── Safety check (after ppkcomputers/adb-phone's Secure, Cam/Mic and Install
# tabs and its how-to videos, MIT; our own code) ─────────────────────────────
# What someone watching through the phone would need: an app that is a device
# admin, one that reads the screen (accessibility) or every notification,
# one allowed to install other apps, and apps that may use the camera, the
# microphone or the location. Read in one adb call, changed only on a click.
# Known-good components are marked so they don't look alarming.
SAFE_EXPECTED='com.google.android.gms/.mdm.receivers.MdmDeviceAdminReceiver|com.samsung.android.kgclient/.receiver.KGAdminReceiver'

safety_json() {
    local raw
    need_phone >/dev/null || { say false "No phone is connected and authorised"; return; }
    raw=$(adb shell '
        echo "#ADMIN"; dumpsys device_policy 2>/dev/null | sed -n "/Enabled Device Admins/,/^  [A-Z]/p" | sed -n "s/^ *\([A-Za-z0-9_.]*\/[^: ]*\):$/\1/p"
        echo "#ACCESS"; settings get secure enabled_accessibility_services 2>/dev/null | tr ":" "\n"
        echo "#LISTEN"; settings get secure enabled_notification_listeners 2>/dev/null | tr ":" "\n"
        echo "#INSTALL"; cmd appops query-op --user 0 REQUEST_INSTALL_PACKAGES allow 2>/dev/null
        echo "#CHECK"
        echo "lock=$(dumpsys lock_settings 2>/dev/null | grep -m1 -oiE "CredentialType: *[A-Z_]+" | sed "s/.*: *//")"
        echo "off=$(settings get system screen_off_timeout)"
        echo "after=$(settings get secure lock_screen_lock_after_timeout)"
        echo "notif=$(settings get secure lock_screen_allow_private_notifications)"
        echo "protect=$(settings get global package_verifier_user_consent)"
        echo "dev=$(settings get global development_settings_enabled)"
        echo "patch=$(getprop ro.build.version.security_patch)"
        echo "#SENSORS"
        for p in $(pm list packages -3 2>/dev/null | cut -d: -f2); do
            g=$(dumpsys package "$p" 2>/dev/null | grep -E "android.permission.(CAMERA|RECORD_AUDIO|ACCESS_FINE_LOCATION|ACCESS_COARSE_LOCATION|ACCESS_BACKGROUND_LOCATION): granted=true" | sed -E "s/.*permission\.([A-Z_]+):.*/\1/" | sort -u | tr "\n" ",")
            [ -n "$g" ] && echo "$p|$g"
        done' 2>/dev/null | tr -d '\r')
    safety_parse <<< "$raw"
}

# safety_parse: the raw sections (#ADMIN, #ACCESS, #LISTEN, #INSTALL, #SENSORS)
# as the page's JSON
safety_parse() {
    local sect="" line pkg e rows=()
    local -A ck=()
    while IFS= read -r line; do
        [[ $line == \#* ]] && { sect=${line#\#}; continue; }
        [[ -z $line || $line == null ]] && continue
        case $sect in
            ADMIN|ACCESS|LISTEN)
                [[ $line == */* ]] || continue
                pkg=${line%%/*}; friendly "$pkg" >/dev/null
                [[ $line =~ ^($SAFE_EXPECTED)$ ]] && e=1 || e=0
                rows+=("$sect"$'\t'"$line"$'\t'"$pkg"$'\t'"$FN"$'\t'"$e") ;;
            INSTALL)
                [[ $line =~ ^[A-Za-z0-9._]+$ ]] || continue
                friendly "$line" >/dev/null; rows+=("$sect"$'\t'"$line"$'\t'"$line"$'\t'"$FN"$'\t'"0") ;;
            SENSORS)
                pkg=${line%%|*}; friendly "$pkg" >/dev/null
                rows+=("$sect"$'\t'"${line#*|}"$'\t'"$pkg"$'\t'"$FN"$'\t'"0") ;;
            CHECK) [[ $line == *=* ]] && ck[${line%%=*}]=${line#*=} ;;
        esac
    done
    # the checklist (adb-phone's Install tab): each line name|state|what we saw|screen
    local checks=() v m findmy=bad
    printf '%s\n' "${rows[@]}" | grep -q 'MdmDeviceAdminReceiver' && findmy=good
    v=${ck[lock]:-}
    case ${v^^} in
        PIN|PASSWORD|PATTERN|PASSWORD_OR_PIN) checks+=("Screen lock|good|${v,,}|lock") ;;
        NONE) checks+=("Screen lock|bad|none: anyone holding the phone is in|lock") ;;
        *) checks+=("Screen lock|unknown|this Android doesn't say|lock") ;;
    esac
    v=${ck[off]:-}
    if [[ $v =~ ^[0-9]+$ ]]; then
        m=$((v / 1000))
        if ((m <= 60)); then checks+=("Screen goes off quickly|good|after ${m} s|display")
        elif ((m <= 120)); then checks+=("Screen goes off quickly|info|after ${m} s|display")
        else checks+=("Screen goes off quickly|bad|only after $((m / 60)) min|display"); fi
    fi
    v=${ck[notif]:-}
    case $v in
        0) checks+=("Lock screen hides message text|good|hidden|notifications") ;;
        1) checks+=("Lock screen hides message text|info|messages show in full on the lock screen|notifications") ;;
    esac
    v=${ck[protect]:-}
    case $v in
        1) checks+=("Play Protect scans apps|good|on|playprotect") ;;
        0|-1) checks+=("Play Protect scans apps|bad|off|playprotect") ;;
        *) checks+=("Play Protect scans apps|unknown|not reported|playprotect") ;;
    esac
    checks+=("Find My Device|$findmy|$([[ $findmy == good ]] && echo "on: a lost phone can be found and locked" || echo "not set up")|findmy")
    v=${ck[patch]:-}
    if [[ -n $v ]]; then
        m=$(( ( $(date +%s) - $(date -d "$v" +%s 2>/dev/null || date +%s) ) / 2629746 ))
        if ((m <= 3)); then checks+=("Security updates|good|patch $v|update")
        elif ((m <= 6)); then checks+=("Security updates|info|patch $v, $m months old|update")
        else checks+=("Security updates|bad|patch $v, $m months old|update"); fi
    fi
    [[ ${ck[dev]:-} == 1 ]] && checks+=("Developer options|info|on (this page needs them); switch off USB debugging when you're done|devopts")
    printf '%s\n' "${rows[@]}" | jq -Rnc --arg checks "$(printf '%s\n' "${checks[@]}")" '[inputs | select(. != "") | split("\t") | {kind: .[0], what: .[1], pkg: .[2], name: .[3], expected: (.[4] == "1")}] as $r
        | {ok: true,
           checks: [$checks | split("\n")[] | select(. != "") | split("|") | {name: .[0], state: .[1], seen: .[2], open: .[3]}],
           admins: [$r[] | select(.kind == "ADMIN")],
           access: [$r[] | select(.kind == "ACCESS")],
           listeners: [$r[] | select(.kind == "LISTEN")],
           installers: [$r[] | select(.kind == "INSTALL")],
           sensors: [$r[] | select(.kind == "SENSORS") | . + {camera: (.what | test("CAMERA")), mic: (.what | test("RECORD_AUDIO")),
                     location: (.what | test("LOCATION")), background: (.what | test("BACKGROUND"))}]}'
}

safety_do() {   # ACTION ARG
    local act=${1:-} arg=${2:-} cur rest
    need_phone >/dev/null || { say false "No phone is connected and authorised"; return; }
    case $act in
        revoke)     # the camera, microphone and location taken away
            [[ $arg =~ ^[A-Za-z0-9._]+$ ]] || { say false "That doesn't look like an app name"; return; }
            for perm in CAMERA RECORD_AUDIO ACCESS_FINE_LOCATION ACCESS_COARSE_LOCATION ACCESS_BACKGROUND_LOCATION; do
                adb shell pm revoke "$arg" "android.permission.$perm" >/dev/null 2>&1
            done
            friendly "$arg" >/dev/null; say true "$FN can't use the camera, microphone or location now (it may ask again)" ;;
        no-access)  # an accessibility service switched off
            [[ $arg =~ ^[A-Za-z0-9._]+/[A-Za-z0-9._$]+$ ]] || { say false "That isn't a service name"; return; }
            cur=$(adb shell settings get secure enabled_accessibility_services 2>/dev/null | tr -d '\r')
            rest=$(tr ':' '\n' <<< "$cur" | grep -vxF "$arg" | grep -v '^null$' | paste -sd:)
            if [[ -n $rest ]]; then adb shell settings put secure enabled_accessibility_services "'$rest'" >/dev/null 2>&1
            else adb shell settings delete secure enabled_accessibility_services >/dev/null 2>&1; adb shell settings put secure accessibility_enabled 0 >/dev/null 2>&1; fi
            say true "Switched off: it can't read the screen any more" ;;
        no-listen)  # notification access taken away
            [[ $arg =~ ^[A-Za-z0-9._]+/[A-Za-z0-9._$]+$ ]] || { say false "That isn't a component name"; return; }
            adb shell cmd notification disallow_listener "$arg" >/dev/null 2>&1 && say true "It can't read your notifications any more" || say false "The phone refused: switch it off in Notification access" ;;
        no-install) # may no longer install apps
            [[ $arg =~ ^[A-Za-z0-9._]+$ ]] || { say false "That doesn't look like an app name"; return; }
            adb shell appops set --user 0 "$arg" REQUEST_INSTALL_PACKAGES deny >/dev/null 2>&1 && { friendly "$arg" >/dev/null; say true "$FN can't install apps any more"; } || say false "The phone refused" ;;
        open)       # a settings screen on the phone, to look or change by hand
            local -A screen=(
                [admins]="-n com.android.settings/.Settings\$DeviceAdminSettingsActivity"
                [access]="-a android.settings.ACCESSIBILITY_SETTINGS"
                [listeners]="-a android.settings.ACTION_NOTIFICATION_LISTENER_SETTINGS"
                [installers]="-a android.settings.MANAGE_UNKNOWN_APP_SOURCES"
                [permissions]="-a android.intent.action.REVIEW_PERMISSION_USAGE"
                [messages]="-n com.google.android.apps.messaging/.ui.ConversationListActivity"
                [safety]="-a android.settings.SAFETY_CENTER"
                [security]="-a android.settings.SECURITY_SETTINGS"
                [lock]="-a android.app.action.SET_NEW_PASSWORD"
                [display]="-a android.settings.DISPLAY_SETTINGS"
                [notifications]="-a android.settings.NOTIFICATION_SETTINGS"
                [playprotect]="-n com.google.android.gms/.security.settings.VerifyAppsSettingsActivity"
                [findmy]="-a com.google.android.gms.mdm.MY_DEVICE_SETTINGS"
                [update]="-a android.settings.SYSTEM_UPDATE_SETTINGS"
                [devopts]="-a android.settings.APPLICATION_DEVELOPMENT_SETTINGS"
            )
            [[ -n ${screen[$arg]:-} ]] || { say false "Unknown screen"; return; }
            # shellcheck disable=SC2086
            if adb shell am start ${screen[$arg]} 2>&1 | tr -d '\r' | grep -qiE 'Error|not found|does not exist'; then
                adb shell am start -a android.settings.SETTINGS >/dev/null 2>&1
                say false "This phone doesn't have that screen: opened Settings instead"
            else
                say true "Opened on the phone"
            fi ;;
        *) say false "Unknown action" ;;
    esac
}

# Every app you installed, its APK copied here and scanned by ClamAV (in a
# terminal; after the video "Scanning Your Android Phone With ClamAV").
apps_scan() {
    command -v clamscan >/dev/null || { say false "Needs ClamAV: install it from Virus scan"; return; }
    need_phone >/dev/null || { say false "No phone is connected and authorised"; return; }
    in_terminal "Scan the phone's apps" "d='$AUCH_CACHE/phone/apk-scan'; rm -rf \"\$d\" && mkdir -p \"\$d\" && echo \"Copying each app you installed (its APK)…\" && for p in \$(adb shell pm list packages -3 | tr -d '\r' | cut -d: -f2); do adb shell pm path \"\$p\" | tr -d '\r' | cut -d: -f2 | while read -r a; do mkdir -p \"\$d/\$p\" && adb pull \"\$a\" \"\$d/\$p/\" >/dev/null 2>&1; done; printf '.'; done; echo; '$S/security/virus-menu.sh' scan \"\$d\" && echo && echo 'These are copies: an app found here is still on the phone: remove it from the Apps tab.'"
    say true "Scanning the apps in a terminal window"
}

files_json() {
    local phone="" local_files=""
    need_phone >/dev/null || { say false "No phone is connected and authorised"; return; }
    phone=$(adb shell ls -1t /sdcard/Download 2>/dev/null | tr -d '\r' | grep -v '^$' | head -n 60)
    local_files=$(find "$HOME/Downloads" -maxdepth 1 -type f -printf '%T@\t%f\n' 2>/dev/null | sort -rn | head -n 60 | cut -f2-)
    jq -cn --arg phone "$phone" --arg local "$local_files" \
        '{ok: true, phone: ($phone | split("\n") | map(select(. != ""))), local: ($local | split("\n") | map(select(. != "")))}'
}
ok_name() { [[ -n $1 && $1 != */* && $1 != .. && $1 != -* ]]; }
file_get() {
    ok_name "${1:-}" || { say false "That file name isn't allowed"; return; }
    need_phone >/dev/null || { say false "No phone is connected and authorised"; return; }
    mkdir -p "$HOME/Downloads"
    adb pull "/sdcard/Download/$1" "$HOME/Downloads/" >/dev/null 2>&1 && say true "Saved to ~/Downloads/$1" || say false "Couldn't copy $1"
}
file_send() {
    ok_name "${1:-}" && [[ -f $HOME/Downloads/$1 ]] || { say false "That file isn't in ~/Downloads"; return; }
    need_phone >/dev/null || { say false "No phone is connected and authorised"; return; }
    adb push "$HOME/Downloads/$1" /sdcard/Download/ >/dev/null 2>&1 && say true "Sent $1 to the phone" || say false "Couldn't send $1"
}
files_scan() {
    command -v clamscan >/dev/null || { say false "Needs ClamAV: install it from Virus scan"; return; }
    need_phone >/dev/null || { say false "No phone is connected and authorised"; return; }
    # The copy stays in the cache (replaced each scan), so Virus scan's results point at real files.
    in_terminal "Scan phone downloads" "d='$AUCH_CACHE/phone/scan'; rm -rf \"\$d\" && mkdir -p \"\$d\" && echo \"Copying the phone's Download folder…\" && adb pull /sdcard/Download \"\$d\" >/dev/null && '$S/security/virus-menu.sh' scan \"\$d/Download\" && echo && echo 'These are copies: anything found is still on the phone: delete it there.'"
    say true "Scanning in a terminal window"
}

# ── Wi-Fi, without prompts ──────────────────────────────────────────────────
# The dropdown asks for what it needs with rofi; here a missing piece comes back
# as "need" ("address", "pair") and the page asks.
phone_ip_q() {
    local ip
    ip=$(adb shell ip -f inet addr show wlan0 2>/dev/null | tr -d '\r' | awk '/inet / { sub(/\/.*/, "", $2); print $2; exit }')
    [[ $ip =~ ^[0-9]{1,3}(\.[0-9]{1,3}){3}$ ]] && printf '%s\n' "$ip"
}
wj_connect() {   # ADDRESS[:PORT] [after-pair]
    local addr=$1 out
    [[ $addr == *:* ]] || addr="$addr:5555"
    out=$(timeout 8 adb connect "$addr" 2>&1)
    case $out in
        *"connected to"*) ;;
        *refused*) say false "Nothing is listening at $addr. Wireless debugging is off, or its port changed (it changes every time it is switched on). Older phones: plug in once and pick Switch to Wi-Fi." '{"need":"address"}'; return ;;
        ""|*"timed out"*|*"No route"*|*unreachable*) say false "No answer from $addr: is the phone on this Wi-Fi network?"; return ;;
        *) if [[ -z ${2:-} ]]; then say false "The phone answered, but doesn't know this laptop yet. Pair it first." '{"need":"pair"}'
           else say false "Paired, but the phone still turned the laptop away at $addr: check the address on the main Wireless debugging screen" '{"need":"address"}'; fi
           return ;;
    esac
    if [[ $(adb -s "$addr" get-state 2>/dev/null) != device ]]; then
        say false "Connected, but the phone hasn't allowed it: accept the prompt on the phone, then try again"; return
    fi
    mkdir -p "${WIFI_LAST%/*}"; printf '%s\n' "$addr" >"$WIFI_LAST"
    say true "Connected over Wi-Fi ($addr)"
}
wifi_find_json() {
    mdns_find connect | jq -Rnc '[inputs | select(. != "")] as $f | {ok: true, found: $f}'
}
# wifi-pair-find: the pairing popup's IP:port while it is open on a phone
# here (it announces itself, as the connect port does), so the page can fill
# it in and only the code is left to type.
wifi_pair_find_json() {
    mdns_find pairing | jq -Rnc '[inputs | select(. != "")] as $f | {ok: true, found: $f}'
}
wifi_pair_json() {   # ADDRESS CODE; ADDRESS can be the popup's port alone
    local addr=${1:-} code=${2:-} out conn ip
    # only the port: the IP is the phone's, from the popup announcing itself,
    # the phone's connect port, or the last address it answered on
    if [[ $addr =~ ^[0-9]{1,5}$ ]]; then
        ip=$(mdns_find pairing | grep -m1 ":$addr\$")
        ip=${ip%:*}
        [[ -n $ip ]] || { ip=$(mdns_find connect | head -n1); ip=${ip%:*}; }
        [[ -n $ip ]] || { ip=$(head -n1 "$WIFI_LAST" 2>/dev/null); ip=${ip%:*}; }
        [[ -n $ip ]] || { say false "Type the popup's IP address too, as IP:port"; return; }
        addr="$ip:$addr"
    fi
    ok_addr "$addr" && [[ $addr == *:* && $code =~ ^[0-9]{6}$ ]] || { say false "Type the pairing popup's IP:port and its six-digit code"; return; }
    # The code on stdin, not the command line, where any process can read it.
    out=$(printf '%s\n' "$code" | timeout 15 adb pair "$addr" 2>&1)
    if [[ $out != *"Successfully paired"* ]]; then
        case $out in
            *"Wrong password"*|*"dropped"*) say false "The phone refused the pairing. The popup's code and port change each time it opens: open it again and type both while it is up." ;;
            *) say false "Nothing answered at $addr: use the address in the pairing popup." ;;
        esac
        return
    fi
    conn=$(mdns_find connect "${addr%:*}" | head -n1)
    if [[ -n $conn ]]; then wj_connect "$conn" after-pair
    else say true "Paired. Now type the IP:port from the main Wireless debugging screen." '{"need":"address"}'; fi
}
# wifi-auto: connect to a phone that is paired already and has Wireless
# debugging on, without being asked (the page runs it every few seconds while
# it shows and no phone is there). The last address first if its port still
# answers, then any phone announcing itself here, from resolved's cache and
# then fresh (the port changes each time Wireless debugging comes back on).
# Quiet: {ok: false, quiet: true} unless it connected.
wifi_auto_json() {
    local last addr out cands=()
    last=$(head -n1 "$WIFI_LAST" 2>/dev/null)
    ok_addr "$last" || last=""
    if [[ -n $last ]] && timeout 1 bash -c '</dev/tcp/"$1"/"$2"' _ "${last%:*}" "${last##*:}" 2>/dev/null; then cands+=("$last"); fi
    (( ${#cands[@]} )) || mapfile -t cands < <(mdns_find connect)
    (( ${#cands[@]} )) || mapfile -t cands < <(MDNS_FRESH=1 mdns_find connect)
    for addr in "${cands[@]}"; do
        ok_addr "$addr" || continue
        out=$(timeout 6 adb connect "$addr" 2>&1)
        [[ $out == *"connected to"* ]] || continue
        if [[ $(adb -s "$addr" get-state 2>/dev/null) == device ]]; then
            mkdir -p "${WIFI_LAST%/*}"; printf '%s\n' "$addr" >"$WIFI_LAST"
            say true "Connected over Wi-Fi ($addr)"; return
        fi
        adb disconnect "$addr" >/dev/null 2>&1   # not paired with this laptop
    done
    jq -cn '{ok: false, quiet: true}'
}

# ── pairing by QR code ──────────────────────────────────────────────────────
# What Android Studio does: a QR code holding WIFI:T:ADB;S:NAME;P:PASSWORD;;
# that the phone scans in Wireless debugging, Pair device with QR code. The
# phone then announces a pairing service called NAME on the network; the
# laptop finds it and pairs with PASSWORD, then connects. NAME and PASSWORD
# are new each time and kept only in $XDG_RUNTIME_DIR (private), for three
# minutes.
QR_STATE="${XDG_RUNTIME_DIR:-/tmp}/auch-phone-qr"
QR_TTL=180

qr_stop() { rm -f -- "$QR_STATE" "${XDG_RUNTIME_DIR:-/tmp}"/auch-phone-qr-*.png; }

qr_start_json() {
    local name pass img
    command -v qrencode >/dev/null || { say false "Needs qrencode: sudo pacman -S qrencode"; return; }
    qr_stop
    name="auch-$(LC_ALL=C tr -dc 'a-z0-9' </dev/urandom | head -c 8)"
    pass=$(LC_ALL=C tr -dc 'A-Za-z0-9' </dev/urandom | head -c 12)
    img="${XDG_RUNTIME_DIR:-/tmp}/auch-phone-qr-$name.png"
    ( umask 077; printf '%s\n%s\n%s\n' "$name" "$pass" "$(date +%s)" >"$QR_STATE" )
    # the text on stdin, not the command line, where any process can read it;
    # the picture holds the password too, so it is private as well
    ( umask 077; printf 'WIFI:T:ADB;S:%s;P:%s;;' "$name" "$pass" | qrencode -o "$img" -s 8 -m 2 -l M 2>/dev/null ) ||
        { qr_stop; say false "Couldn't draw the QR code"; return; }
    jq -cn --arg image "$img" --arg name "$name" --argjson ttl "$QR_TTL" '{ok: true, image: $image, name: $name, ttl: $ttl}'
}

# qr-wait: has the phone scanned it yet? {state: waiting | expired | none |
# connected | paired | failed, msg}. Pairs and connects the moment it has.
qr_wait_json() {
    local name pass born inst port target ip out conn i why
    [[ -r $QR_STATE ]] && { read -r name; read -r pass; read -r born; } <"$QR_STATE" || { jq -cn '{ok: false, state: "none"}'; return; }
    if (( $(date +%s) - ${born:-0} > QR_TTL )); then qr_stop; jq -cn '{ok: false, state: "expired", msg: "The QR code ran out: here is a new one"}'; return; fi
    # the phone announces the code's name once it has scanned it: adb's own
    # discovery first (the address from the announcement itself), then
    # systemd-resolved's
    read -r _ target < <(adb_mdns pairing "$name" | head -n1)
    if [[ -n $target ]]; then
        ip=${target%:*} port=${target##*:}
    else
        local q=(timeout 4 resolvectl query --protocol=mdns --legend=no --cache=no)
        inst=$("${q[@]}" -t PTR _adb-tls-pairing._tcp.local 2>/dev/null |
               awk -v n="$name._adb-tls-pairing._tcp.local" '$2 == "IN" && $3 == "PTR" && $4 == n { print $4; exit }')
        [[ -n $inst ]] || { jq -cn '{ok: true, state: "waiting"}'; return; }
        read -r port target < <("${q[@]}" -t SRV "$inst" 2>/dev/null | awk '$2 == "IN" && $3 == "SRV" { print $6, $7; exit }')
        ip=$("${q[@]}" -t A "$target" 2>/dev/null | awk '$2 == "IN" && $3 == "A" { print $4; exit }')
    fi
    [[ $port =~ ^[0-9]+$ ]] && ok_addr "$ip" || { jq -cn '{ok: true, state: "waiting"}'; return; }
    out=$(printf '%s\n' "$pass" | timeout 15 adb pair "$ip:$port" 2>&1)
    qr_stop
    if [[ $out != *"Successfully paired"* ]]; then
        # adb's own words (never the code): in the journal, and on the page
        why=$(printf '%s\n' "$out" | grep -v -e '^\* daemon' -e '^Enter pairing code' | tr -s ' \n' ' ' | sed 's/^ //; s/ $//' | cut -c1-160)
        logger -t phone-menu "QR pairing with $ip:$port failed: ${why:-no answer}"
        jq -cn --arg msg "The phone scanned it but the pairing failed (${why:-no answer from adb}): try a new code" '{ok: false, state: "failed", msg: $msg}'
        return
    fi
    # its connect port shows up a moment after pairing
    for i in 1 2 3; do
        conn=$(MDNS_FRESH=1 mdns_find connect "$ip" | head -n1)
        [[ -n $conn ]] && break
        sleep 1
    done
    if [[ -n $conn ]]; then
        out=$(wj_connect "$conn" after-pair)
        jq -cn --argjson r "$out" '$r + {state: (if $r.ok then "connected" else "paired" end)}'
    else
        jq -cn '{ok: true, state: "paired", msg: "Paired. Type the IP:port from the main Wireless debugging screen to connect.", need: "address"}'
    fi
}
# wifi-disconnect: every Wi-Fi link at once. One that adb made by itself from
# the phone announcing Wireless debugging goes by its mDNS name, which
# "adb disconnect NAME" takes for a host and can't find; and adb's server
# would connect it again on its own a moment later, so the server goes too
# (unless a cable still needs it). Reconnect, or the Phone page opening again,
# brings it back.
wifi_disconnect_json() {
    local what
    [[ -n $(wifi_serials) ]] || { say false "The phone isn't connected over Wi-Fi"; return; }
    what=$(phone_busy)
    [[ -z $what ]] || { say false "Still busy with $what: stop it first, or disconnecting would cut it"; return; }
    adb disconnect >/dev/null 2>&1
    usb_debug_present || adb kill-server >/dev/null 2>&1
    say true "Disconnected. Wireless debugging is still on: Reconnect, or open this page again, to connect"
}
wifi_reconnect_json() {
    local last ip port rc addr
    last=$(head -n1 "$WIFI_LAST" 2>/dev/null); [[ -n $last ]] || { say false "No saved phone address"; return; }
    ip=${last%:*}; port=${last##*:}
    [[ $ip =~ ^[0-9]{1,3}(\.[0-9]{1,3}){3}$ && $port =~ ^[0-9]{1,5}$ ]] || { say false "The saved phone address looks wrong"; return; }
    timeout 2 bash -c '</dev/tcp/"$1"/"$2"' _ "$ip" "$port" 2>/dev/null; rc=$?
    case $rc in
        0)   wj_connect "$last" ;;
        124) addr=$(mdns_find connect | head -n1)
             if [[ -n $addr ]]; then wj_connect "$addr"; else say false "No answer from the phone at $ip: is it on this Wi-Fi network, with Wireless debugging on?"; fi ;;
        *)   addr=$(mdns_find connect "$ip" | head -n1)
             if [[ -n $addr ]]; then wj_connect "$addr"
             else say false "The phone's Wireless debugging port has changed (it does after a restart). Type the IP:port from its Wireless debugging screen." '{"need":"address"}'; fi ;;
    esac
}
wifi_switch_tls_json() {
    local ip addr
    need_phone >/dev/null || { say false "Plug the phone in first"; return; }
    ip=$(phone_ip_q) || { say false "The phone isn't on Wi-Fi: join the same network as this laptop first"; return; }
    adb shell settings put global adb_wifi_enabled 1 >/dev/null 2>&1
    # asked fresh, not from resolved's cache: the port is a new one each time
    # Wireless debugging comes on; the time covers the phone asking to allow
    # wireless debugging on this network the first time
    for _ in 1 2 3 4 5 6 7 8; do
        addr=$(MDNS_FRESH=1 mdns_find connect "$ip" | head -n1)
        [[ -n $addr ]] && break
        sleep 1
    done
    if [[ -n $addr ]]; then wj_connect "$addr"
    else say false "Wireless debugging didn't come up. If the phone asks to allow wireless debugging on this network, tap Allow and try again; else on the phone: Developer options, Wireless debugging, and type the IP:port it shows." "$(jq -cn --arg ip "$ip:" '{need: "address", suggest: $ip}')"; fi
}
wifi_switch_json() {
    local ip
    need_phone >/dev/null || { say false "Plug the phone in first"; return; }
    ip=$(phone_ip_q) || { say false "The phone isn't on Wi-Fi: join the same network as this laptop first"; return; }
    mkdir -p "${WIFI_LAST%/*}"; printf '%s:5555\n' "$ip" >"$WIFI_LAST"
    env -u ANDROID_SERIAL setsid -f "$S/phone/mirror.sh" switch >/dev/null 2>&1
    say true "Moving to Wi-Fi ($ip): unplug the cable once the Phone window opens"
}
wifi_forget_json() {
    local what
    what=$(phone_busy)
    [[ -z $what ]] || { say false "Still busy with $what: stop it first, or forgetting would cut it"; return; }
    # the Wi-Fi links go as on Disconnect (an mDNS-named one included)
    if [[ -n $(wifi_serials) ]]; then
        adb disconnect >/dev/null 2>&1
        usb_debug_present || adb kill-server >/dev/null 2>&1
    fi
    rm -f "$WIFI_LAST"
    say true "Forgotten here. To unpair completely, on the phone: Wireless debugging, Paired devices, this laptop, Forget."
}

# ── aluminium's Phone Hub ──────────────────────────────────────────────────
hub_json() {
    need_phone >/dev/null || { jq -cn --arg state "${STATE:-none}" '{ok: false, state: $state}'; return; }
    local raw name level charge zen apps
    raw=$(adb shell 'echo @@n; settings get global device_name; getprop ro.product.model; echo @@b; dumpsys battery; echo @@z; settings get global zen_mode; echo @@a; cmd notification list 2>/dev/null' 2>/dev/null | tr -d '\r')
    name=$(sed -n '/^@@n$/,/^@@/{/^@@/d;p}' <<<"$raw" | grep -v '^null$' | head -n1)
    level=$(sed -n '/^@@b$/,/^@@/{/^@@/d;p}' <<<"$raw" | awk -F': *' '/^ *level:/ { print $2; exit }')
    charge=$(sed -n '/^@@b$/,/^@@/{/^@@/d;p}' <<<"$raw" | awk -F': *' '/^ *status:/ { print ($2 == 2) ? "charging" : ($2 == 5) ? "full" : ""; exit }')
    zen=$(sed -n '/^@@z$/,/^@@/{/^@@/d;p}' <<<"$raw" | head -n1)
    # "0|com.whatsapp|1234|null|10123": the apps with notifications, and how many
    apps=$(sed -n '/^@@a$/,$p' <<<"$raw" | sed '1d' | cut -d'|' -f2 | grep -v '^android$\|^com.android.systemui$' | sort | uniq -c | sort -rn | head -n 6 |
        awk '{ printf "%s{\"pkg\":\"%s\",\"count\":%d}", (NR > 1 ? "," : ""), $2, $1 }')
    jq -cn --arg name "$name" --arg level "$level" --arg charge "$charge" --arg zen "$zen" --argjson apps "[${apps}]" \
        '{ok: true, state: "device", name: $name, battery: ($level | tonumber? // -1), charge: $charge, silent: ($zen != "0" and $zen != ""), apps: $apps}'
}

hub_do() {   # silence | sound | lock | ring | photo
    need_phone >/dev/null || { say false "No phone is connected and authorised"; return; }
    local f dest
    case ${1:-} in
        silence) adb shell cmd notification set_dnd priority >/dev/null 2>&1 && say true "The phone is silenced" || say false "It didn't take that" ;;
        sound)   adb shell cmd notification set_dnd off >/dev/null 2>&1 && say true "The phone has its sound back" || say false "It didn't take that" ;;
        lock)    adb shell input keyevent 223 >/dev/null 2>&1 && say true "The phone's screen is off" || say false "It didn't take that" ;;
        ring)
            f=$(adb shell 'ls /system/media/audio/ringtones/ /product/media/audio/ringtones/ 2>/dev/null' | tr -d '\r' | grep -iE '\.(ogg|mp3|wav)$' | head -n1)
            [[ -n $f ]] || { say false "No ringtone found on the phone"; return; }
            dest=$(adb shell "ls -d /product/media/audio/ringtones/$f /system/media/audio/ringtones/$f 2>/dev/null" | tr -d '\r' | head -n1)
            adb shell cmd media_session volume --stream 3 --set 15 >/dev/null 2>&1
            adb shell am start -a android.intent.action.VIEW -d "file://$dest" -t audio/ogg >/dev/null 2>&1 &&
                say true "Ringing: look for it, then stop the player" || say false "No player on the phone took the ringtone" ;;
        photo)
            f=$(adb shell 'ls -t /sdcard/DCIM/Camera/ 2>/dev/null' | tr -d '\r' | grep -iE '\.(jpe?g|png|heic|webp)$' | head -n1)
            [[ -n $f ]] || { say false "No camera photos on the phone"; return; }
            mkdir -p "$HOME/Pictures/Phone"
            adb pull "/sdcard/DCIM/Camera/$f" "$HOME/Pictures/Phone/$f" >/dev/null 2>&1 &&
                { setsid -f xdg-open "$HOME/Pictures/Phone/$f" >/dev/null 2>&1; say true "$f is in Pictures/Phone"; } || say false "It didn't come across" ;;
        *) say false "Unknown action" ;;
    esac
}

reboot_json() {   # restart | recovery | bootloader
    local mode=${1:-}
    case $mode in restart) mode="" ;; recovery|bootloader) ;; *) say false "Unknown mode"; return ;; esac
    need_phone >/dev/null || { say false "No phone is connected and authorised"; return; }
    # shellcheck disable=SC2086
    adb reboot $mode && say true "The phone is restarting" || say false "The restart didn't go through"
}
safe_mode_json() {
    need_phone >/dev/null || { say false "No phone is connected and authorised"; return; }
    adb shell setprop persist.sys.safemode 1 >/dev/null 2>&1
    if [[ $(adb shell getprop persist.sys.safemode 2>/dev/null | tr -d '\r') == 1 ]]; then
        if adb reboot; then say true "Restarting into safe mode: a normal restart leaves it"
        else adb shell setprop persist.sys.safemode 0 >/dev/null 2>&1; say false "The restart didn't go through: safe mode is off again"; fi
    else
        say false "This phone doesn't let a computer start safe mode. On the phone: open the power menu, touch and hold Power off (or Restart), then tap OK."
    fi
}

# do ACTION: the buttons that start mirroring, the webcam or the monitor.
do_json() {
    case ${1:-} in
        mirror|mirror-off|mirror-stop|mirror-layout|cam-front|cam-back|cam-stop|monitor) ;;
        *) say false "Unknown action"; return ;;
    esac
    need_phone >/dev/null || { say false "No phone is connected and authorised"; return; }
    scan_procs
    act "$1" >/dev/null 2>&1
    say true "Done"
}
# The phone's saved Wi-Fi networks and their passwords into ~/Documents, and
# back onto it (the Wi-Fi tab's Saved networks): phone-wifi.sh does it and
# answers in JSON, its progress in $XDG_RUNTIME_DIR/auch-phone-wifi.
wifi_nets_json() {   # export | import
    need_phone >/dev/null || { say false "No phone is connected and authorised"; return; }
    local out
    out=$("$(dirname -- "${BASH_SOURCE[0]}")/phone-wifi.sh" "$1" --json 2>/dev/null) || true
    if jq -e . >/dev/null 2>&1 <<<"$out"; then printf '%s\n' "$out"; else say false "The Wi-Fi passwords script stopped without an answer"; fi
}
cam_wifi_json() {   # IP[:PORT] of the IP Webcam app
    ok_addr "${1:-}" || { say false "Type the phone's address as the IP Webcam app shows it, e.g. 192.168.1.42:8080"; return; }
    setsid -f kitty --title "Phone camera" "$S/phone/phone-camera.sh" start "$1" >/dev/null 2>&1
    say true "Starting the camera window"
}

# ── main ────────────────────────────────────────────────────────────────────
case ${1:-} in
    --status) status; exit 0 ;;
    monitor)  monitor; exit 0 ;;
    --json)         json_state; exit 0 ;;
    privacy-json)   privacy_json; exit 0 ;;
    apps-json)      apps_json "${2:-all}"; exit 0 ;;
    apps-save)      apps_save; exit 0 ;;
    data-json)      data_json "${2:-}"; exit 0 ;;
    files-json)     files_json; exit 0 ;;
    wifi-find)      wifi_find_json; exit 0 ;;
    do)             do_json "${2:-}"; exit 0 ;;
    app-do)         app_do "${2:-}" "${3:-}"; exit 0 ;;
    privacy-set)    privacy_set "${2:-}"; exit 0 ;;
    privacy-all)    privacy_all; exit 0 ;;
    privacy-restore) privacy_restore; exit 0 ;;
    file-get)       file_get "${2:-}"; exit 0 ;;
    file-send)      file_send "${2:-}"; exit 0 ;;
    files-scan)     files_scan; exit 0 ;;
    safety-json)    safety_json; exit 0 ;;
    tweaks-json)    tweaks_json; exit 0 ;;
    conns-json)     conns_json; exit 0 ;;
    who-is)         who_is "${2:-}"; exit 0 ;;
    whois-known)    whois_known; exit 0 ;;
    tweaks-do)      tweaks_do "${2:-}"; exit 0 ;;
    safety-do)      safety_do "${2:-}" "${3:-}"; exit 0 ;;
    apps-scan)      apps_scan; exit 0 ;;
    wifi-connect)   if ok_addr "${2:-}"; then wj_connect "$2"; else say false "That isn't an IP address"; fi; exit 0 ;;
    wifi-pair)      wifi_pair_json "${2:-}" "${3:-}"; exit 0 ;;
    wifi-pair-find) wifi_pair_find_json; exit 0 ;;
    wifi-auto)      wifi_auto_json; exit 0 ;;
    qr-start)       qr_start_json; exit 0 ;;
    qr-wait)        qr_wait_json; exit 0 ;;
    qr-stop)        qr_stop; jq -cn '{ok: true}'; exit 0 ;;
    wifi-reconnect) wifi_reconnect_json; exit 0 ;;
    wifi-switch-tls) wifi_switch_tls_json; exit 0 ;;
    wifi-switch)    wifi_switch_json; exit 0 ;;
    wifi-disconnect) wifi_disconnect_json; exit 0 ;;
    wifi-forget)    wifi_forget_json; exit 0 ;;
    cam-wifi)       cam_wifi_json "${2:-}"; exit 0 ;;
    wifi-save)      wifi_nets_json export; exit 0 ;;
    wifi-restore)   wifi_nets_json import; exit 0 ;;
    reboot)         reboot_json "${2:-}"; exit 0 ;;
    hub-json)       hub_json; exit 0 ;;
    hub-do)         hub_do "${2:-}"; exit 0 ;;
    safe-mode)      safe_mode_json; exit 0 ;;
    release)        release_adb; exit 0 ;;
esac

# A second click on the button closes the dropdown instead of stacking another.
if pgrep -u "$UID" -x rofi >/dev/null; then
    pkill -u "$UID" -x rofi
    exit 0
fi
dropdown
