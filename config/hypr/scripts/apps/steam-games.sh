#!/usr/bin/env bash
# steam-games.sh (Super+Ctrl+G): the Steam games installed here, by
# name; a pick starts it through Steam. Reads every library Steam knows
# (libraryfolders.vdf), native or Flatpak, and leaves out Proton, the
# runtimes and soundtracks.

# no -e: bound to keys (see menu-shim.sh)
set -uo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/../lib/menu-shim.sh"

FLATPAK_ID=com.valvesoftware.Steam
note() {   # the body is markup: a game's name is escaped
    local t=${1//&/"&amp;"}; t=${t//</"&lt;"}
    notify-send -a "Steam" -u low "Steam games" "${t//>/"&gt;"}"
}

if command -v steam >/dev/null; then
    run=(steam)
elif command -v flatpak >/dev/null && flatpak info "$FLATPAK_ID" >/dev/null 2>&1; then
    run=(flatpak run "$FLATPAK_ID")
else
    note "Steam isn't installed"
    exit 0
fi

libs=()
for root in "$HOME/.local/share/Steam" "$HOME/.var/app/$FLATPAK_ID/.local/share/Steam"; do
    [[ -d $root/steamapps ]] || continue
    libs+=("$root/steamapps")
    while IFS= read -r line; do
        [[ $line =~ \"path\"[[:space:]]+\"([^\"]+)\" && -d ${BASH_REMATCH[1]}/steamapps ]] && libs+=("${BASH_REMATCH[1]}/steamapps")
    done < "$root/steamapps/libraryfolders.vdf" 2>/dev/null
done
(( ${#libs[@]} )) && mapfile -t libs < <(printf '%s\n' "${libs[@]}" | sort -u)

declare -A ids=()
shopt -s nullglob
for lib in "${libs[@]}"; do
    for acf in "$lib"/appmanifest_*.acf; do
        appid="" name=""
        while IFS= read -r line; do
            [[ -z $appid && $line =~ ^[[:space:]]*\"appid\"[[:space:]]+\"([0-9]+)\" ]] && appid=${BASH_REMATCH[1]}
            [[ -z $name && $line =~ ^[[:space:]]*\"name\"[[:space:]]+\"(.*)\"[[:space:]]*$ ]] && name=${BASH_REMATCH[1]}
        done < "$acf"
        [[ -n $appid && -n $name ]] || continue
        [[ $name =~ Proton|Steam\ Linux\ Runtime|SteamVR|Steamworks|Common\ Redistributables|Soundtrack ]] && continue
        ids[$name]=$appid
    done
done
shopt -u nullglob

(( ${#ids[@]} )) || { note "No games are installed"; exit 0; }

pick=$(printf '%s\n' "${!ids[@]}" | sort -f | rofi -dmenu -i -no-custom -p "Steam games")
[[ -n $pick && -n ${ids[$pick]:-} ]] || exit 0
note "Starting $pick"
setsid -f "${run[@]}" "steam://rungameid/${ids[$pick]}" >/dev/null 2>&1 </dev/null
