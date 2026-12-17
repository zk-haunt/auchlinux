#!/usr/bin/env bash
# phone-wifi.sh: the Wi-Fi networks saved on an Android phone (names and
# passwords) into a file over adb, and back onto the phone from it, say
# after the phone has been reset. The Phone page's Wi-Fi tab has both as
# buttons (Saved networks: Save Wi-Fi passwords, Put them back).
#
#   phone-wifi.sh export [FILE] [--json]   from the phone into FILE
#   phone-wifi.sh import [FILE] [--json]   from FILE back onto the phone
#
# --json (the Phone page): what it does goes to stderr, how far it got to
# $XDG_RUNTIME_DIR/auch-phone-wifi, and the outcome to stdout as
# {"ok": true|false, "msg": "..."}.
#
# FILE: ~/Documents/phone-wifi-<date>.txt by default (import takes the
# newest of those). One network a line: name, security, password, between
# tabs. Only you can read it (chmod 600); it holds the passwords as they
# are, so keep it to yourself and remove it once they're back.
#
# Export, without root: Android gives adb the names but never the
# passwords, so it goes through Settings the way you would by hand: each
# saved network, Share, and the password under its QR code. The phone may
# ask for your fingerprint or PIN at each Share. Keep it unlocked and leave
# it alone until this is done (it taps through Settings itself; it only
# ever taps a network's name and its Share button). Its language has to be
# English for that ("Share").
#
# Import: USB debugging on again first (Settings → About phone → tap
# "Build number" 7 times, then System → Developer options → USB debugging),
# the cable in, "Allow" on the phone. A network that's there already gets
# its password updated. Work networks with their own sign-in (enterprise)
# can't be shared, so they aren't in the file.
#
# More than one phone connected: ANDROID_SERIAL=<serial from adb devices>.
set -euo pipefail

# --json anywhere among the arguments
JSON=0 ARGS=()
for a in "$@"; do
    if [[ $a == --json ]]; then JSON=1; else ARGS+=("$a"); fi
done
set -- "${ARGS[@]+"${ARGS[@]}"}"

PROGRESS=${XDG_RUNTIME_DIR:-/tmp}/auch-phone-wifi
if (( JSON )); then
    exec 3>&1 1>&2
    RED='' GREEN='' YELLOW='' CYAN='' BOLD='' RESET=''
else
    RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
    CYAN='\033[0;36m'; BOLD='\033[1m'; RESET='\033[0m'
fi
info()    { echo -e "${CYAN}[INFO]${RESET}  $*"; }
ok()      { echo -e "${GREEN}[OK]${RESET}    $*"; }
warn()    { echo -e "${YELLOW}[WARN]${RESET}  $*"; }
err()     { echo -e "${RED}[ERR]${RESET}   $*" >&2; }
section() { echo -e "\n${BOLD}━━━ $* ━━━${RESET}"; }
die()     { err "$*"; result false "$*"; exit 1; }

# --json: the outcome for the Phone page, and how far it is meanwhile
SAID=0
result() {   # true|false MESSAGE
    (( JSON )) || return 0
    SAID=1
    jq -cn --argjson ok "$1" --arg msg "$2" '{ok: $ok, msg: $msg}' >&3
}
progress() { (( JSON )) || return 0; printf '%s\n' "$*" >"$PROGRESS"; }

usage() { sed -n '2,/^[^#]/s/^# \{0,1\}//p' "$0" | sed '$d'; }

TMP=$(mktemp -d "${TMPDIR:-/tmp}/phone-wifi.XXXXXX")
# set -e can end it anywhere: the page still gets an answer
finish() {
    rm -rf -- "$TMP"
    (( JSON )) || return 0
    rm -f -- "$PROGRESS"
    (( SAID )) || result false "It stopped partway: run phone-wifi.sh in a terminal to see why."
}
trap finish EXIT

# ─── The phone ───────────────────────────────────────────────────────────────
need_phone() {
    command -v adb >/dev/null || die "adb isn't installed: sudo pacman -S android-tools"
    local state
    state=$(adb get-state 2>&1) || true
    case $state in
        device) ;;
        *unauthorized*) die "The phone hasn't allowed this computer yet: unlock it and tap \"Allow\" on the USB debugging question." ;;
        *"more than one"*) die "More than one phone is connected: run it again with ANDROID_SERIAL=<serial> (see adb devices)." ;;
        *) die "No phone found: plug it in with USB debugging on, and tap Allow on the phone." ;;
    esac
    PHONE="$(adb shell getprop ro.product.manufacturer | tr -d '\r') $(adb shell getprop ro.product.model | tr -d '\r')"
}

# a word for the phone's own shell: 'it'\''s' quoting
sq() { local s=${1//\'/\'\\\'\'}; printf "'%s'" "$s"; }

# The saved networks, one a line: name<TAB>security as add-network takes it
# (wpa2, wpa3, wep, owe, open; "skip" for the ones it can't take)
saved_networks() {
    adb shell cmd wifi list-networks | tr -d '\r' | python3 -I -c '
import re, sys
seen, order = {}, []
for line in sys.stdin:
    m = re.match(r"^(\d+)\s+(.*?)\s+(\S+)$", line.rstrip("\n"))
    if not m:
        continue
    nid, ssid, kind = m.group(1), m.group(2), m.group(3).rstrip("^")
    if nid not in seen:
        seen[nid] = (ssid, set())
        order.append(nid)
    seen[nid][1].add(kind)
names = set()
for nid in order:
    ssid, kinds = seen[nid]
    if ssid in names:
        continue
    names.add(ssid)
    if "wpa2-psk" in kinds:   sec = "wpa2"
    elif "wpa3-sae" in kinds: sec = "wpa3"
    elif "wep" in kinds:      sec = "wep"
    elif "owe" in kinds:      sec = "owe"
    elif "open" in kinds:     sec = "open"
    else:                     sec = "skip"
    print(ssid, sec, sep="\t")'
}

# What's on the phone's screen, asked one question (ui.py's modes below)
screen() {   # MODE [ARG]
    adb shell uiautomator dump /sdcard/phone-wifi-ui.xml >/dev/null 2>&1 || true
    adb pull -q /sdcard/phone-wifi-ui.xml "$TMP/ui.xml" >/dev/null 2>&1 || { rm -f "$TMP/ui.xml"; }
    adb shell rm -f /sdcard/phone-wifi-ui.xml >/dev/null 2>&1 || true
    [[ -s $TMP/ui.xml ]] || return 1
    python3 -I - "$TMP/ui.xml" "$@" <<'PY'
import re, sys
import xml.etree.ElementTree as ET

path, mode = sys.argv[1], sys.argv[2]
arg = sys.argv[3] if len(sys.argv) > 3 else ""
try:
    nodes = list(ET.parse(path).iter("node"))
except ET.ParseError:
    sys.exit(1)

def centre(n):
    x1, y1, x2, y2 = map(int, re.findall(r"\d+", n.get("bounds", "")))
    return f"{(x1 + x2) // 2} {(y1 + y2) // 2}"

def rid(n):
    return n.get("resource-id", "")

if mode == "list":          # the saved list is up: any network's name
    sys.exit(0 if any(rid(n) == "android:id/title" for n in nodes) else 1)
if mode == "title":         # where the network called ARG is in the list
    for n in nodes:
        if rid(n) == "android:id/title" and n.get("text") == arg:
            print(centre(n)); sys.exit(0)
    sys.exit(1)
if mode == "share":         # its page: ARG at the top, and where Share is
    if not any(rid(n).endswith(":id/entity_header_title") and n.get("text") == arg for n in nodes):
        sys.exit(1)
    for n in nodes:
        if rid(n) == "com.android.settings:id/button4" and n.get("text") == "Share":
            print(centre(n)); sys.exit(0)
    sys.exit(2)
if mode == "password":      # the Share page for ARG: the password under the QR code
    if not any(arg in (n.get("text") or "") and rid(n) == "android:id/summary" for n in nodes):
        sys.exit(1)
    for n in nodes:
        if rid(n) == "com.android.settings:id/password":
            text = n.get("text") or ""
            # "Wi-Fi password: <it>"
            sys.stdout.write(text.split(": ", 1)[1] if ": " in text else "")
            sys.exit(0)
    sys.exit(2)
sys.exit(1)
PY
}

wait_for() {   # SECONDS MODE [ARG]: screen MODE ARG until it answers; its output
    local until=$(( SECONDS + $1 )) out; shift
    while (( SECONDS < until )); do
        out=$(screen "$@") && { printf '%s' "$out"; return 0; }
        sleep 1
    done
    return 1
}

tap() { adb shell input tap $1 >/dev/null 2>&1; }   # "X Y" (nothing of it in what password_of prints)

unlocked() {
    adb shell input keyevent KEYCODE_WAKEUP >/dev/null 2>&1 || true
    [[ $(adb shell dumpsys window 2>/dev/null | tr -d '\r') != *"isKeyguardShowing=true"* ]]
}

# ─── export ──────────────────────────────────────────────────────────────────
password_of() {   # SSID: its password on stdout (and nothing else: what it says goes to stderr)
    local ssid=$1 at pass i
    adb shell am start --activity-clear-task -a android.settings.WIFI_SAVED_NETWORK_SETTINGS >/dev/null 2>&1
    wait_for 15 list >/dev/null || { err "$ssid: Settings' saved networks didn't open."; return 1; }
    # further down: scrolled to
    for (( i = 0; i < 8; i++ )); do
        at=$(screen title "$ssid") && break
        adb shell input swipe 540 1700 540 900 300 >/dev/null 2>&1
        sleep 1
    done
    [[ -n ${at:-} ]] || { err "$ssid: not in Settings' list of saved networks."; return 1; }
    tap "$at"
    at=$(wait_for 10 share "$ssid") || { err "$ssid: its page has no Share button (is the phone in English?)."; return 1; }
    tap "$at"
    # the fingerprint/PIN question may come first; it waits for you
    if ! pass=$(wait_for 4 password "$ssid"); then
        info "  If the phone asks: your fingerprint or PIN, to show $ssid's password." >&2
        progress "$ssid: if the phone asks, your fingerprint or PIN."
        pass=$(wait_for 90 password "$ssid") || { err "$ssid: the password didn't show (not unlocked in time?)."; return 1; }
    fi
    [[ -n $pass ]] || { err "$ssid: its Share page shows no password."; return 1; }
    printf '%s' "$pass"
}

do_export() {
    local file=${1:-$HOME/Documents/phone-wifi-$(date +%F).txt}
    need_phone
    section "Wi-Fi from $PHONE"
    unlocked || {
        info "Unlock the phone (it waits a minute)…"
        progress "Unlock the phone: it waits a minute."
        local i; for (( i = 0; i < 60; i++ )); do sleep 1; unlocked && break; done
        unlocked || die "The phone is still locked."
    }
    local list
    list=$(saved_networks)
    [[ -n $list ]] || die "The phone has no saved Wi-Fi networks."
    local total n=0
    total=$(wc -l <<<"$list")
    info "$total saved networks. It goes through Settings on the phone now: leave it be."

    mkdir -p "$(dirname -- "$file")"
    local out=$TMP/out ssid sec pass got=0 missed=()
    {
        echo "# Wi-Fi networks saved on $PHONE, $(date '+%-d %B %Y')"
        echo "# name<TAB>security<TAB>password. Back onto the phone: the Phone page, Wi-Fi, Put them back (or phone-wifi.sh import $file)"
    } >"$out"
    while IFS=$'\t' read -r ssid sec; do
        n=$((n + 1))
        progress "Saving Wi-Fi passwords, $n of $total: $ssid. Leave the phone be."
        case $sec in
            skip) warn "$ssid: a work network with its own sign-in, which can't be shared: left out."
                  missed+=("$ssid"); continue ;;
            open|owe) printf '%s\t%s\t\n' "$ssid" "$sec" >>"$out"; ok "$ssid (no password)"; got=$((got + 1)); continue ;;
        esac
        if pass=$(password_of "$ssid" </dev/null); then
            printf '%s\t%s\t%s\n' "$ssid" "$sec" "$pass" >>"$out"
            ok "$ssid"
            got=$((got + 1))
        else
            missed+=("$ssid")
        fi
    done <<<"$list"
    adb shell input keyevent KEYCODE_HOME >/dev/null 2>&1 || true

    (( got > 0 )) || die "No passwords came through: nothing written."
    install -m 600 -- "$out" "$file"
    section "Done"
    ok "$got networks in $file (only you can read it)."
    (( ${#missed[@]} == 0 )) || warn "Not in it: ${missed[*]}"
    echo "    After the reset, with USB debugging on again: phone-wifi.sh import $file"
    local short=${file/#$HOME\//}
    if (( ${#missed[@]} == 0 )); then
        result true "Saved $got Wi-Fi networks and their passwords to $short (only you can read it)."
    else
        result true "Saved $got Wi-Fi networks to $short (only you can read it). Not in it: ${missed[*]}."
    fi
}

# ─── import ──────────────────────────────────────────────────────────────────
do_import() {
    local file=${1:-}
    if [[ -z $file ]]; then
        file=$(ls -t "$HOME"/Documents/phone-wifi-*.txt 2>/dev/null | head -n1) ||
            true
        [[ -n $file ]] || die "No saved Wi-Fi passwords in Documents yet (phone-wifi-*.txt): save them first."
    fi
    [[ -r $file ]] || die "Can't read $file."
    need_phone
    section "Wi-Fi onto $PHONE, from ${file##*/}"
    adb shell cmd wifi set-wifi-enabled enabled >/dev/null 2>&1 || true

    local ssid sec pass cmd got=0 failed=() said
    while IFS=$'\t' read -r ssid sec pass; do
        [[ -z $ssid || $ssid == \#* ]] && continue
        progress "Putting Wi-Fi back: $ssid"
        case $sec in
            open|owe) cmd="cmd wifi add-network $(sq "$ssid") $sec" ;;
            wpa2|wpa3|wep) cmd="cmd wifi add-network $(sq "$ssid") $sec $(sq "$pass")" ;;
            *) warn "$ssid: \"$sec\" isn't a kind it knows: skipped."; failed+=("$ssid"); continue ;;
        esac
        if said=$(adb shell "$cmd" </dev/null 2>&1) && [[ $said != *[Ee]rror* && $said != *[Ff]ail* ]]; then
            ok "$ssid"
            got=$((got + 1))
        else
            err "$ssid: ${said//$'\r'/}"
            failed+=("$ssid")
        fi
    done <"$file"

    section "Done"
    ok "$got networks on the phone: it joins whichever is in range."
    (( ${#failed[@]} == 0 )) || warn "Not added: ${failed[*]}"
    echo "    The file still holds the passwords: rm $file once you don't need it."
    if (( got == 0 )); then
        result false "No network went back on the phone: ${failed[*]}."
    elif (( ${#failed[@]} == 0 )); then
        result true "$got Wi-Fi networks back on the phone, from ${file##*/}: it joins whichever is in range."
    else
        result true "$got Wi-Fi networks back on the phone. Not added: ${failed[*]}."
    fi
}

case ${1:-} in
    export) shift; do_export "$@" ;;
    import) shift; do_import "$@" ;;
    -h|--help|help|"") usage ;;
    *) err "Unknown command: $1"; usage; exit 1 ;;
esac
