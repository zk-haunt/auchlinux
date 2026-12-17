#!/usr/bin/env bash
# sec-picker.sh: the menu version of the bar's tool hub (cards/ToolHub.qml)
# and its alert count: one row per tool with its status; a row opens that
# tool's menu. Only warnings and criticals count toward the alert number.
#
#   sec-picker.sh            the dropdown
#   sec-picker.sh --status   one JSON line: the count for the bar's tools button;
#                            `alerts` names the tools behind it ([{name, class}], in menu order)

# no -e: bound to clicks (see menu-shim.sh)
set -uo pipefail

source "$(dirname -- "${BASH_SOURCE[0]}")/../lib/menu-shim.sh"

S="$HOME/.config/hypr/scripts"

# name|status command|open command|extra search words
ENTRIES=(
    "Updates|$S/system/updates.sh --status|$S/system/updates.sh"
    "Music|$S/audio/music-menu.sh --status|$S/audio/music-menu.sh"
    "Notes|$S/apps/notes-menu.sh --status|$S/apps/notes-menu.sh"
    "Network|$S/network/net-menu.sh --status|$S/network/net-menu.sh|firewall"
    "AppArmor|$S/security/security-menu.sh --status apparmor|$S/security/security-menu.sh apparmor"
    "Lynis|$S/security/lynis-menu.sh --status|$S/security/lynis-menu.sh"
    "Logs|$S/security/security-menu.sh --status logs|$S/security/security-menu.sh logs"
    "Virus scan|$S/security/virus-menu.sh --status|$S/security/virus-menu.sh"
    "Clean-up|$S/system/system-menu.sh --status|$S/system/system-menu.sh"
    "Report IP/URL|$S/security/report-menu.sh --status|$S/security/report-menu.sh"
    "Phone|$S/phone/phone-menu.sh --status|$S/phone/phone-menu.sh"
    "File shares|$S/network/smb-shares.sh --status|$S/network/smb-shares.sh"
    "Wallpaper|$S/wallpaper/wall-menu.sh --status|$S/wallpaper/wall-menu.sh"
)
NAME_W=13      # characters: the longest name ("Report IP/URL"), so the summaries line up

esc()  { sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g'; }   # Pango
emit() { jq -cn --arg text "$1" --arg class "$2" --arg tooltip "$3" --argjson alerts "${4:-[]}" \
             '{text: $text, class: $class, alt: $class, tooltip: $tooltip, alerts: $alerts}'; }

# icon colour: green clean, yellow worth a look, red act on it, lavender
# running or present (music playing, a phone plugged in), grey idle or missing
colour() {
    case "$1:$2" in
        *:critical)                                              echo "#f38ba8" ;;
        *:warning|AppArmor:complain)                             echo "#f9e2af" ;;
        AppArmor:enforce|Network:ok|"Virus scan:ok")             echo "#a6e3a1" ;;
        *:active|*:connected|*:some)                             echo "#b4befe" ;;
        *:none|*:missing|AppArmor:off|AppArmor:idle)             echo "#7f849c" ;;
        *)                                                       echo "#cdd6f4" ;;
    esac
}

# NAME[i] CLASS[i] ICON[i] SUMMARY[i] for every entry; the status commands run
# in parallel (one after another is felt on a click)
gather() {
    local tmp i name cmd
    tmp=$(mktemp -d) || return 1
    for i in "${!ENTRIES[@]}"; do
        IFS='|' read -r name cmd _ <<<"${ENTRIES[i]}"
        NAME[i]=$name
        bash -c "$cmd" >"$tmp/$i" 2>/dev/null &
    done
    wait
    for i in "${!ENTRIES[@]}"; do
        # \x1f, not a tab: bash collapses empty tab-separated fields.
        IFS=$'\x1f' read -r "CLASS[i]" "ICON[i]" "SUMMARY[i]" < <(
            jq -r '[.class // "", ((.text // "") | split(" ")[0]), .summary // ""] | join("\u001f")' "$tmp/$i" 2>/dev/null)
    done
    rm -rf "$tmp"
}

status() {
    local NAME=() CLASS=() ICON=() SUMMARY=() i n=0 worst=ok tip="" flagged=() alerts
    gather
    for i in "${!ENTRIES[@]}"; do
        case ${CLASS[i]} in
            critical) n=$((n + 1)); worst=critical; flagged+=("${NAME[i]}" critical) ;;
            warning)  n=$((n + 1)); [[ $worst == critical ]] || worst=warning; flagged+=("${NAME[i]}" warning) ;;
        esac
        tip+="<span foreground='$(colour "${NAME[i]}" "${CLASS[i]}")'>${ICON[i]}</span>  <b>${NAME[i]}</b> · $(printf '%s' "${SUMMARY[i]}" | esc)"$'\n'
    done
    tip+=$'\n'"<i>Click: open one · Right-click: log viewer</i>"
    # which tools the number counts, so the tools card can mark them (ToolHub.qml)
    alerts=$(jq -cn '$ARGS.positional as $a | [range(0; $a | length; 2) as $i | {name: $a[$i], class: $a[$i + 1]}]' \
                 --args "${flagged[@]}" 2>/dev/null) || alerts='[]'
    if (( n )); then emit "󰻌 $n" "$worst" "$tip" "$alerts"; else emit "󰕥" ok "$tip" "$alerts"; fi
}

dropdown() {
    local NAME=() CLASS=() ICON=() SUMMARY=() rows=() plain=() i open name
    gather
    for i in "${!ENTRIES[@]}"; do
        # what typing searches: the name (word starts), its extra words and a
        # hyphen-free copy ("Cleanup"); escaped, as rofi reads it as markup
        IFS='|' read -r _ _ _ extra <<<"${ENTRIES[i]}"
        plain+=("$(printf '%s' "${NAME[i]} ${extra} ${NAME[i]//-/}" | esc)")
        # padded names line the summaries up; the icon in the fixed-width Nerd
        # Font (the theme's Propo one gives each icon its own width)
        printf -v name "%-${NAME_W}s" "${NAME[i]}"
        rows+=("<span font_family='JetBrainsMono Nerd Font' foreground='$(colour "${NAME[i]}" "${CLASS[i]}")'>${ICON[i]:-󰘥}</span>   <b>$name</b>  <span foreground='#a6adc8'>$(printf '%s' "${SUMMARY[i]:-no status}" | esc)</span>")
    done
    # the menu searches each row's plain text and shows its markup ("display")
    i=$(for i in "${!rows[@]}"; do printf '%s\0display\x1f%s\n' "${plain[i]}" "${rows[i]}"; done |
        rofi -dmenu -i -no-custom -markup-rows -matching prefix -format i -p "") || exit 0
    [[ $i =~ ^[0-9]+$ ]] || exit 0
    IFS='|' read -r _ _ open _ <<<"${ENTRIES[i]}"
    exec bash -c "$open"
}

# ── main ────────────────────────────────────────────────────────────────────
[[ ${1:-} == --status ]] && { status; exit 0; }

# a second click closes the dropdown instead of stacking another
if pgrep -u "$USER" -x rofi >/dev/null; then
    pkill -u "$USER" -x rofi
    exit 0
fi
dropdown
