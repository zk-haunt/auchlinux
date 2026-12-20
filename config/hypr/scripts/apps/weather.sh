#!/usr/bin/env bash
# Weather from wttr.in, for the Quickshell clock card.
# The location is Settings → Services → Weather's city (weatherCity in the
# shell's settings.json), or its coordinates when it asks for a point
# (weatherByPoint, weatherLat, weatherLon: "19.07,72.99" to wttr.in), or
# where the laptop is (weatherHere: "@here", below), else wttr.in's guess
# from your IP; WEATHER_LOCATION ("Delhi", "~Eiffel Tower", an airport code,
# "lat,lon", "@here"…) overrides them (the shell hands over what's just been
# typed this way).
#
# "@here": the Wi-Fi networks round the laptop (NetworkManager's last scan:
# each one's hardware address and strength, never its name) go to beaconDB
# (beacondb.net, an open Wi-Fi location service), which answers with a
# point, to a few dozen metres where it knows the networks, else from the IP
# alone (to some kilometres). Kept in ~/.cache/auch/weather-here.json and
# asked again only when the weather is (never in offline mode). Networks
# named with _nomap, and phone hotspots (locally given addresses), are left
# out, as such services ask.
#
#   weather.sh update   refresh ~/.cache/weather.json if it is over 15 minutes
#                       old; Quickshell reads that file (services/Weather.qml)
set -uo pipefail

# a point: two numbers, "lat,lon"
point_re='^(-?[0-9]+(\.[0-9]+)?),(-?[0-9]+(\.[0-9]+)?)$'

loc="${WEATHER_LOCATION:-$(jq -r 'if .weatherHere == true then "@here" elif .weatherByPoint == true then ((.weatherLat // "") + "," + (.weatherLon // "")) else (.weatherCity // "") end' "${XDG_STATE_HOME:-$HOME/.local/state}"/quickshell/by-shell/*/settings.json 2>/dev/null | head -n1 || true)}"
# a point must be two numbers; anything else of that shape is dropped
[[ $loc == "," ]] && loc=""
if [[ $loc == *,* && $loc =~ ^[-0-9.\ ]+,[-0-9.\ ]+$ ]]; then
    loc=${loc// /}
    [[ $loc =~ $point_re ]] || loc=""
fi
cache="${XDG_CACHE_HOME:-$HOME/.cache}/weather.json"
max_age=${WEATHER_MAX_AGE:-900}
[[ $max_age =~ ^[0-9]+$ ]] && (( max_age >= 300 )) || max_age=900
mkdir -p "$(dirname "$cache")"
offline="${XDG_STATE_HOME:-$HOME/.local/state}/auch/offline"

# Where the laptop is, from the Wi-Fi round it (see the top): writes
# $here_file, or leaves the last one.
here_file="${XDG_CACHE_HOME:-$HOME/.cache}/auch/weather-here.json"
locate() {
    local line bssid signal ssid first aps="" body
    command -v nmcli >/dev/null || return 1
    while IFS= read -r line; do
        # BSSID:SIGNAL:SSID, the colons inside a field escaped as \:
        line=${line//\\:/-}
        bssid=${line%%:*}; line=${line#*:}
        signal=${line%%:*}; ssid=${line#*:}
        bssid=${bssid//-/:}
        [[ $bssid =~ ^([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$ && $signal =~ ^[0-9]+$ ]] || continue
        [[ $ssid == *_nomap* ]] && continue
        # a locally given address (the second bit of the first byte): a
        # phone's hotspot or a random one, never in one place
        first=$((16#${bssid:0:2}))
        (( first & 2 )) && continue
        aps+="$bssid $(( signal / 2 - 100 ))"$'\n'
    done < <(nmcli -t -f BSSID,SIGNAL,SSID dev wifi list --rescan auto 2>/dev/null)
    body=$(printf '%s' "$aps" | jq -R -s -c '{considerIp: true, wifiAccessPoints: (split("\n") | map(select(length > 0) | split(" ") | {macAddress: .[0], signalStrength: (.[1] | tonumber)}))}') || return 1
    mkdir -p "$(dirname "$here_file")"
    if curl -fsS --max-time 10 -A "auchlinux-weather/1.0" -H 'Content-Type: application/json' -d "$body" \
        https://api.beacondb.net/v1/geolocate -o "$here_file.tmp" 2>/dev/null \
        && jq -e '.location.lat and .location.lng' "$here_file.tmp" >/dev/null 2>&1; then
        jq -c --argjson n "$(printf '%s' "$aps" | grep -c .)" '{lat: .location.lat, lng: .location.lng, accuracy: (.accuracy // 0), byIp: (.fallback == "ipf"), networks: $n}' \
            "$here_file.tmp" > "$here_file.new" && mv -f "$here_file.new" "$here_file"
    fi
    rm -f "$here_file.tmp" "$here_file.new"
}

if [[ $loc == "@here" ]]; then
    # asked again once it's as old as the weather may be, or never asked yet
    if [ ! -e "$offline" ] && [ "$(( $(date +%s) - $(stat -c %Y "$here_file" 2>/dev/null || echo 0) ))" -gt "$max_age" ]; then
        locate
    fi
    # to about 100 m: a point that moves a little between askings is the
    # same place (and the same weather) to wttr.in
    loc=$(jq -r '"\((.lat * 1000 | round) / 1000),\((.lng * 1000 | round) / 1000)"' "$here_file" 2>/dev/null) || loc=""
    [[ $loc =~ $point_re ]] || loc=""
fi

# Refresh the cache if missing, older than WEATHER_MAX_AGE seconds (15
# minutes unless Settings → Services → Weather says otherwise; so the shell
# doesn't hammer wttr.in), or for another place than asked now ($cache.loc).
# Offline mode (quick-toggles.sh offline): the cached weather, never a request.
if [ -e "$offline" ]; then :
elif [ ! -f "$cache" ] || [ "$(cat "$cache.loc" 2>/dev/null)" != "$loc" ] \
    || [ "$(( $(date +%s) - $(stat -c %Y "$cache" 2>/dev/null || echo 0) ))" -gt "$max_age" ]; then
    if curl -fsS --max-time 10 "https://wttr.in/${loc// /+}?format=j1" -o "$cache.tmp" 2>/dev/null \
        && jq -e .current_condition "$cache.tmp" >/dev/null 2>&1; then
        mv "$cache.tmp" "$cache"
        printf '%s' "$loc" > "$cache.loc"
    else
        rm -f "$cache.tmp"
    fi
fi

# The air quality for the same point (Open-Meteo's, free, no key): PM2.5 and
# PM10 now and each hour of the last day, and the US AQI, in
# ~/.cache/weather-air.json (services/Weather.qml makes India's AQI from
# them). Asked whenever the weather is new; not when Settings → Services →
# Weather → Air quality is off, never in offline mode.
air="${XDG_CACHE_HOME:-$HOME/.cache}/weather-air.json"
air_on=$(jq -r 'if .airQuality == false then "no" else "yes" end' "${XDG_STATE_HOME:-$HOME/.local/state}"/quickshell/by-shell/*/settings.json 2>/dev/null | head -n1)
if [ ! -e "$offline" ] && [ "${air_on:-yes}" != no ] && [ -f "$cache" ] && { [ ! -f "$air" ] || [ "$cache" -nt "$air" ]; }; then
    if [[ $loc =~ $point_re ]]; then
        point=$loc
    else
        point=$(jq -r '.nearest_area[0] | "\(.latitude),\(.longitude)"' "$cache" 2>/dev/null)
    fi
    if [[ $point =~ $point_re ]]; then
        if curl -fsS --max-time 10 "https://air-quality-api.open-meteo.com/v1/air-quality?latitude=${BASH_REMATCH[1]}&longitude=${BASH_REMATCH[3]}&current=pm2_5,pm10,us_aqi&hourly=pm2_5,pm10&past_days=1&forecast_days=1&timezone=auto" -o "$air.tmp" 2>/dev/null \
            && jq -e '.current.pm2_5 != null' "$air.tmp" >/dev/null 2>&1; then
            mv "$air.tmp" "$air"
        else
            rm -f "$air.tmp"
        fi
    fi
fi

# The browser's start page (config/startpage) reads the weather as a script,
# auch-weather.js beside it, made again whenever the cache is newer, or it
# still has another unit than °C (from when °F could be picked).
page="${XDG_CONFIG_HOME:-$HOME/.config}/startpage"
if [ -d "$page" ] && [ -f "$cache" ] && { [ "$cache" -nt "$page/auch-weather.js" ] || ! grep -qF '"unit":"°C"' "$page/auch-weather.js" 2>/dev/null; }; then
    jq -c '{temp: (.current_condition[0].temp_C | tonumber),
        unit: "°C", code: (.current_condition[0].weatherCode | tonumber),
        desc: (.current_condition[0].weatherDesc[0].value | gsub("^\\s+|\\s+$"; "")), place: (.nearest_area[0].areaName[0].value // "")}' "$cache" 2>/dev/null \
        | sed 's/^/window.AUCH_WEATHER = /; s/$/;/' > "$page/auch-weather.js.tmp" \
        && [ -s "$page/auch-weather.js.tmp" ] && mv -f "$page/auch-weather.js.tmp" "$page/auch-weather.js"
fi
