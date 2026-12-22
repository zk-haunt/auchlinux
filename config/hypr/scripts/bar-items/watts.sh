#!/usr/bin/env bash
# A bar item (Your own items, every 5 s): watts drawn from the battery, or
# going in while charging. Nothing without a battery.
b=$(ls -d /sys/class/power_supply/BAT* 2>/dev/null | head -n1)
[[ -n $b ]] || { echo '{"hide": true}'; exit 0; }
status=$(<"$b/status")
if [[ -r $b/power_now ]]; then
    uw=$(<"$b/power_now")
elif [[ -r $b/current_now && -r $b/voltage_now ]]; then
    uw=$(( $(<"$b/current_now") * $(<"$b/voltage_now") / 1000000 ))
else
    echo '{"hide": true}'; exit 0
fi
w=$(awk -v u="$uw" 'BEGIN { printf "%.1f", u / 1000000 }')
case $status in
    Charging) printf '{"icon": "󰂄", "text": "%s W", "tooltip": "Charging at %s W"}\n' "$w" "$w" ;;
    Discharging) printf '{"icon": "󱐋", "text": "%s W", "tooltip": "Drawing %s W from the battery"}\n' "$w" "$w" ;;
    *) echo '{"hide": true}' ;;
esac
