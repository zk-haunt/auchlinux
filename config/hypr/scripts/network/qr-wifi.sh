#!/usr/bin/env bash
# qr-wifi.sh [SSID]: current (or saved) Wi-Fi as a join code for tools/QrPage.qml
# and the Wi-Fi card's share button. Prints two lines: name, then
#   WIFI:T:WPA;S:<name>;P:<password>;;   (; , : " \ escaped, H:true; if hidden)
# Password from nmcli -s. Off Wi-Fi or on 802.1X: reason on stderr, exit 1.
set -uo pipefail

esc() { sed 's/[\\;,:"]/\\&/g' <<< "$1"; }

want=${1:-}
# the active Wi-Fi connection, or with SSID the saved one for it (name can differ);
# nmcli -t escapes ':' as '\:'
name=""
active=(--active)
[[ -n $want ]] && active=()
while IFS= read -r line; do
    if [[ $line == 802-11-wireless:* ]]; then
        cand=${line#802-11-wireless:}
        cand=${cand//\\:/:}
        if [[ -z $want || $(nmcli -g 802-11-wireless.ssid connection show "$cand" 2> /dev/null) == "$want" ]]; then
            name=$cand
            break
        fi
    fi
done < <(nmcli -t -f TYPE,NAME connection show "${active[@]}" 2> /dev/null)
if [[ -z $name ]]; then
    [[ -n $want ]] && echo "No saved network called $want" >&2 || echo "Not on Wi-Fi" >&2
    exit 1
fi

get() { nmcli "$@" connection show "$name" 2> /dev/null; }
ssid=$(get -g 802-11-wireless.ssid)
mgmt=$(get -g 802-11-wireless-security.key-mgmt)
hidden=$(get -g 802-11-wireless.hidden)

case $mgmt in
    wpa-psk | sae) type=WPA; key=$(get -s -g 802-11-wireless-security.psk) ;;
    none)          type=WEP; key=$(get -s -g 802-11-wireless-security.wep-key0) ;;
    "")            type=nopass; key="" ;;
    *)             echo "This network signs in with an account, not a password" >&2; exit 1 ;;
esac
if [[ $type != nopass && -z $key ]]; then
    echo "NetworkManager didn't give the password" >&2
    exit 1
fi

printf '%s\n' "$ssid"
printf 'WIFI:T:%s;S:%s;' "$type" "$(esc "$ssid")"
[[ $type != nopass ]] && printf 'P:%s;' "$(esc "$key")"
[[ $hidden == yes ]] && printf 'H:true;'
printf ';\n'
