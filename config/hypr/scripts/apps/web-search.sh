#!/usr/bin/env bash
# web-search.sh (Super+Alt+D): search the web. Type the words, then pick
# an engine; or start with a prefix to skip the pick ("!yt lofi", or just
# "!gh" to be asked for the words):
#   !g Google  !d DuckDuckGo  !b Brave  !y YouTube  !gh GitHub  !a ArchWiki
# With "Ask which each time" off (Settings → Services → Search) the words go
# straight to the chosen engine. The engines are the launcher's
# (quickshell/launcher/engines.js), with the same ids.

# no -e: bound to keys (see menu-shim.sh)
set -uo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/../lib/menu-shim.sh"

declare -A URL=(
    [google]="https://www.google.com/search?q="
    [duckduckgo]="https://duckduckgo.com/?q="
    [brave]="https://search.brave.com/search?q="
    [youtube]="https://www.youtube.com/results?search_query="
    [github]="https://github.com/search?q="
    [archwiki]="https://wiki.archlinux.org/index.php?search="
)

search() {   # ENGINE WORDS; an unknown engine is Google, as in the launcher
    local url=${URL[$1]:-${URL[google]}}
    xdg-open "$url$(printf '%s' "$2" | jq -sRr @uri)" >/dev/null 2>&1 &
}

query=$(rofi -dmenu -p "󰖟 Web")
[[ -n ${query//[[:space:]]/} ]] || exit 0

read -r first rest <<<"$query"
engine=""
case $first in
    '!g'|'!google')          engine=google ;;
    '!d'|'!ddg'|'!duckduckgo') engine=duckduckgo ;;
    '!b'|'!brave')           engine=brave ;;
    '!y'|'!yt'|'!youtube')   engine=youtube ;;
    '!gh'|'!github')         engine=github ;;
    '!a'|'!aw'|'!archwiki')  engine=archwiki ;;
esac
if [[ -n $engine ]]; then
    if [[ -z $rest ]]; then
        rest=$(rofi -dmenu -p "󰖟 $engine")
        [[ -n ${rest//[[:space:]]/} ]] || exit 0
    fi
    search "$engine" "$rest"
    exit 0
fi

settings=("${XDG_STATE_HOME:-$HOME/.local/state}"/quickshell/by-shell/*/settings.json)
if [[ $(jq -r '.searchAsk' "${settings[@]}" 2>/dev/null | head -n1) == false ]]; then
    search "$(jq -r '.searchEngine // "google"' "${settings[@]}" 2>/dev/null | head -n1)" "$query"
    exit 0
fi

choice=$(printf '%s\n' "󰊭  Google" "󰇥  DuckDuckGo" "󰖟  Brave Search" "󰗃  YouTube" "󰊤  GitHub" "󰣇  ArchWiki" |
    rofi -dmenu -i -no-custom -p "Search on")
case $choice in
    *Google*)     search google "$query" ;;
    *DuckDuckGo*) search duckduckgo "$query" ;;
    *Brave*)      search brave "$query" ;;
    *YouTube*)    search youtube "$query" ;;
    *GitHub*)     search github "$query" ;;
    *ArchWiki*)   search archwiki "$query" ;;
esac
