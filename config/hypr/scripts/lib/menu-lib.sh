# shellcheck shell=bash
# menu-lib.sh: sourced, not run. What every hub menu needs (the rows of
# sec-picker.sh's dropdown), so each of those scripts is only its own logic.
#
# Set before sourcing:   MENU_APP   name for notifications, e.g. "Updates"
#                        MENU_ICON  glyph for notifications

# shellcheck disable=SC2034
# Menus are drawn by Quickshell while it runs (menu-shim.sh); rofi otherwise.
source "$(dirname -- "${BASH_SOURCE[0]}")/menu-shim.sh"

AUCH_CACHE="${XDG_CACHE_HOME:-$HOME/.cache}/auch"
[[ -d $AUCH_CACHE ]] || mkdir -p "$AUCH_CACHE"

esc()    { sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g'; }   # Pango
human()  { numfmt --to=iec "${1:-0}"; }                                # bytes -> 8.6G
# count_lines FILE: non-empty lines; 0 when empty or missing (grep -c prints 0
# and fails on no match, so not `|| echo 0`)
count_lines() { local n; n=$(grep -c . "$1" 2>/dev/null); echo "${n:-0}"; }
# the body escaped: callers pass outside text (titles, a web API's error)
notify() { notify-send -a "${MENU_APP:-Menu}" -u low -t 3000 "${MENU_ICON:-}  ${MENU_APP:-}" "$(printf '%s' "$1" | esc)"; }

# emit TEXT CLASS TOOLTIP [SUMMARY]: one JSON line for the tool hub / sec-picker.sh.
emit() {
    jq -cn --arg text "$1" --arg class "$2" --arg tooltip "$3" --arg summary "${4:-}" \
        '{text: $text, class: $class, alt: $class, tooltip: $tooltip, summary: $summary}'
}

# reply OK MESSAGE: the one JSON line a Tools card button's script prints.
reply() { jq -cn --argjson ok "$1" --arg msg "$2" '{ok: $ok, msg: $msg}'; }

# pick PROMPT MESSAGE: rows on stdin; prints the chosen row's index, or
# nothing (and fails) on Esc. pick_markup: the same, rows are Pango markup.
pick() {
    rofi -dmenu -i -no-custom -format i -p "$1" -mesg "$2"
}
pick_markup() {
    rofi -dmenu -i -no-custom -markup-rows -format i -p "$1" -mesg "$2"
}

# ask PROMPT MESSAGE [PREFILL] [password]: one line of free text, or fail on Esc.
ask() {
    local extra=()
    [[ ${4:-} == password ]] && extra=(-password)
    rofi -dmenu -p "$1" -mesg "$2" -filter "${3:-}" "${extra[@]}" </dev/null
}

# confirm QUESTION: 0 only on an explicit yes.
confirm() {
    local i
    i=$(printf '%s\n' "󰁍  No, back" "󰗩  Yes" | pick "Sure?" "$1") || return 1
    [[ $i == 1 ]]
}

# in_terminal TITLE COMMAND: run COMMAND (bash) in kitty; the window stays
# until Enter. Anything needing root runs `sudo -v` first itself.
in_terminal() {
    setsid -f kitty --title "$1" bash -c "$2; echo; read -rp 'Done: press Enter to close. '" >/dev/null 2>&1
}
# in_pager TITLE COMMAND: the same, output through less (no -F, so a short result
# doesn't flash shut).
in_pager() {
    setsid -f kitty --title "$1" bash -c "{ $2; } 2>&1 | less -R" >/dev/null 2>&1
}

# list_rows TITLE MESSAGE: rows on stdin; Back on top, a pick copies the row.
# Rows go in with `if`, never `(( n )) && printf`: with no rows that fails the
# group, and pipefail then fails the pick although a row was chosen.
list_rows() {
    local title=$1 mesg=$2 rows=() i
    mapfile -t rows
    while :; do
        i=$( { echo "󰁍  Back"; if (( ${#rows[@]} )); then printf '%s\n' "${rows[@]}"; fi; } | pick "$title" "$mesg") || return
        (( i == 0 )) && return
        printf '%s' "${rows[i-1]}" | wl-copy && notify "Copied to the clipboard"
    done
}

# age SECONDS-AGO -> "5 min ago" / "3 h ago" / "2 days ago"
age() {
    local s=${1:-0}
    if   (( s < 90 ));     then echo "just now"
    elif (( s < 3600 ));   then echo "$((s / 60)) min ago"
    elif (( s < 86400 ));  then echo "$((s / 3600)) h ago"
    elif (( s < 172800 )); then echo "1 day ago"
    else                        echo "$((s / 86400)) days ago"; fi
}

# fresh FILE MAX-SECONDS: 0 if FILE exists and is younger than MAX-SECONDS.
fresh() { [[ -f $1 ]] && (( EPOCHSECONDS - $(stat -c %Y "$1") < $2 )); }
