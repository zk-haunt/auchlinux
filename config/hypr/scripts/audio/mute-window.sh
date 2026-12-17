#!/usr/bin/env bash
# mute-window.sh PID CLASS TITLE: mutes or unmutes the window in front
# (Super+Ctrl+M; luafunctions.lua passes the window). Its streams are the ones
# from its process or a child of it, else the ones whose app name matches its
# class; of those, the ones whose title matches the window's when any do.
# A script, not Lua in the bind: Lua waits on Hyprland, so hyprctl would hang.
# no -e: bound to keys (see menu-shim.sh)
set -uo pipefail

pid=${1:-}
class=${2:-}
class=${class,,}
title=${3:-}

note() { notify-send -a "Mute Window" -u low -i "$1" "$2" "$3"; }

[[ $pid =~ ^[0-9]+$ ]] || { note audio-volume-muted "Mute Window" "No window in front"; exit 0; }

# the window's process and all below it
declare -A tree=([$pid]=1)
while read -r p; do tree[$p]=1; done < <(pstree -p "$pid" 2>/dev/null | grep -o '([0-9]\+)' | tr -d '()')

# every playing stream: id, process, app name, media name, muted; split by
# the unit separator, as `read` would merge empty fields split by tabs
mapfile -t streams < <(pactl list sink-inputs 2>/dev/null | awk '
    function out() { if (id != "") printf "%s\037%s\037%s\037%s\037%s\n", id, p, app, media, mute }
    /^Sink Input #/ { out(); id = substr($3, 2); p = ""; app = ""; media = ""; mute = "" }
    /^\tMute:/ { mute = $2 }
    /application.process.id = / { v = $0; sub(/^.*= "/, "", v); sub(/"$/, "", v); p = v }
    /application.name = / { v = $0; sub(/^.*= "/, "", v); sub(/"$/, "", v); app = tolower(v) }
    /media.name = / { v = $0; sub(/^.*= "/, "", v); sub(/"$/, "", v); media = v }
    END { out() }')

ids=() muted=() picked=()
for s in "${streams[@]}"; do
    IFS=$'\x1f' read -r id p app media mute <<<"$s"
    hit=0
    [[ -n $p && -n ${tree[$p]:-} ]] && hit=1
    if (( !hit )) && [[ -n $class && -n $app ]] && [[ $app == "$class" || $class == *"$app"* || $app == *"$class"* ]]; then
        hit=1
    fi
    (( hit )) || continue
    ids+=("$id"); muted+=("$mute")
    # one whose media name and the window's title contain each other
    if [[ -n $title && -n $media ]]; then
        lt=${title,,} lm=${media,,}
        [[ $lt == *"$lm"* || $lm == *"$lt"* ]] && picked+=("$id")
    fi
done

(( ${#ids[@]} )) || { note audio-volume-muted "Mute Window" "No sound from the window in front"; exit 0; }
(( ${#picked[@]} )) || picked=("${ids[@]}")

# the first picked stream decides the way: muted → all on, else all off
way=yes
for i in "${!ids[@]}"; do
    [[ ${ids[i]} == "${picked[0]}" && ${muted[i]} == yes ]] && way=no
done
for id in "${picked[@]}"; do pactl set-sink-input-mute "$id" "$way"; done

shown=${title:0:30}
shown=${shown:-Window in front}
shown=${shown//&/"&amp;"}; shown=${shown//</"&lt;"}; shown=${shown//>/"&gt;"}
if [[ $way == yes ]]; then note audio-volume-muted "Muted window audio" "$shown"
else note audio-volume-high "Unmuted window audio" "$shown"; fi
