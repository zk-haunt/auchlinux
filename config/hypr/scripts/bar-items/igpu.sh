#!/usr/bin/env bash
# A bar item (Your own items, every 3 s): how busy the AMD graphics are,
# with a level bar, warning past 90 %. Nothing without the counter.
f=$(ls /sys/class/drm/card*/device/gpu_busy_percent 2>/dev/null | head -n1)
[[ -r $f ]] || { echo '{"hide": true}'; exit 0; }
p=$(<"$f")
alert=false; (( p >= 90 )) && alert=true
printf '{"icon": "󰢮", "text": "%s%%", "level": %s, "alert": %s, "tooltip": "Graphics busy: %s%%"}\n' "$p" "$p" "$alert" "$p"
