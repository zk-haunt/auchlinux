#!/usr/bin/env bash
# The terminal's own settings (Settings → Terminal → Prompt and Window): the
# prompt style, and kitty's font, size, see-through, padding and cursor.
#
#   term-config.sh --json            { style, styles, set, style_values, fonts }
#   term-config.sh style NAME        the prompt style (zsh-theme.lua: onmeds,
#                                    eclipse, prompt, dash, cypher); its kitty look comes with it
#   term-config.sh set KEY VALUE     font_family, font_size, background_opacity,
#                                    window_padding_width, cursor_shape,
#                                    cursor_trail, cursor_trail_decay
#   term-config.sh unset KEY         back to the prompt style's own value
#
# A prompt style brings its own kitty file (kitty_<style>.conf, copied to kitty_theme.conf); settings here go in
# ~/.local/state/auch/kitty-user.conf, read after it, so they win and survive style switches and deploys.
# Open kitties reload (SIGUSR1). Every command except --json prints one JSON line {ok, msg}.

set -uo pipefail

STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/auch"
USER_CONF="$STATE_DIR/kitty-user.conf"
THEME_CONF="$HOME/.config/kitty/kitty_theme.conf"
MODE="$HOME/.config/zsh/zsh_theme_mode"
SWITCH="$(dirname -- "$(readlink -f "${BASH_SOURCE[0]}")")/zsh-theme.lua"
KEYS=(font_family font_size background_opacity window_padding_width cursor_shape cursor_trail cursor_trail_decay)
mkdir -p "$STATE_DIR"
[[ -e $USER_CONF ]] || printf '# term-config.sh writes this (Settings → Terminal → Window)\n' >"$USER_CONF"

reply() { jq -cn --argjson ok "$1" --arg msg "$2" '{ok: $ok, msg: $msg}'; }

# KEY FILE: the value a kitty file sets (the last line wins, as in kitty)
value_in() { awk -v k="$1" '$1 == k { $1 = ""; sub(/^ +/, ""); v = $0 } END { print v }' "$2" 2>/dev/null; }

# the monospaced Nerd Fonts installed (icons in the prompt need one)
fonts() { fc-list : family 2>/dev/null | tr ',' '\n' | grep -E 'Nerd Font Mono$' | sort -u; }

valid() {   # KEY VALUE
    case $1 in
        font_family) fonts | grep -qxF -- "$2" ;;
        font_size) [[ $2 =~ ^[0-9]+(\.[05])?$ ]] && awk -v v="$2" 'BEGIN { exit !(v >= 8 && v <= 24) }' ;;
        background_opacity) [[ $2 =~ ^(0\.[0-9]+|1(\.0+)?)$ ]] && awk -v v="$2" 'BEGIN { exit !(v >= 0.5 && v <= 1) }' ;;
        window_padding_width) [[ $2 =~ ^[0-9]+$ ]] && (( $2 <= 40 )) ;;
        cursor_shape) [[ $2 =~ ^(block|beam|underline)$ ]] ;;
        cursor_trail) [[ $2 =~ ^(0|1|3)$ ]] ;;
        # how fast the trail catches up: fastest and slowest, in seconds
        cursor_trail_decay) [[ $2 =~ ^0?\.[0-9]+\ 0?\.[0-9]+$ ]] ;;
        *) return 1 ;;
    esac
}

write() {   # KEY VALUE (VALUE empty: unset)
    {
        grep -v "^$1 " "$USER_CONF"
        if [[ -n $2 ]]; then printf '%-24s%s\n' "$1" "$2"; fi
        true
    } >"$USER_CONF.new" && mv "$USER_CONF.new" "$USER_CONF"
    pkill -USR1 -x kitty 2>/dev/null || true
}

case ${1:-} in
    --json)
        set_json=$(for k in "${KEYS[@]}"; do v=$(value_in "$k" "$USER_CONF"); [[ -n $v ]] && printf '%s\t%s\n' "$k" "$v"; done |
            jq -Rs 'split("\n") | map(select(. != "") | split("\t") | {(.[0]): .[1]}) | add // {}')
        style_json=$(for k in "${KEYS[@]}"; do printf '%s\t%s\n' "$k" "$(value_in "$k" "$THEME_CONF")"; done |
            jq -Rs 'split("\n") | map(select(. != "") | split("\t") | {(.[0]): (.[1] // "")}) | add // {}')
        jq -cn --arg style "$(tr -d '[:space:]' <"$MODE" 2>/dev/null)" --argjson set "$set_json" \
            --argjson style_values "$style_json" --argjson fonts "$(fonts | jq -Rs 'split("\n") | map(select(. != ""))')" \
            '{style: $style,
              styles: [{name: "onmeds", label: "onmeds", about: "Pipes and powerline arrows (the default; the onmeds style)"},
                       {name: "eclipse", label: "eclipse", about: "Two lines, rounded pills"},
                       {name: "prompt", label: "prompt", about: "One line, no boxes"},
                       {name: "dash", label: "dash", about: "Everything on the first line (the Aluminium style)"},
                       {name: "cypher", label: "cypher", about: "Brackets in red and cyan (the Cypher style)"}],
              set: $set, style_values: $style_values, fonts: $fonts}' ;;
    style)
        [[ ${2:-} =~ ^(onmeds|eclipse|prompt|dash|cypher)$ ]] || { reply false "No prompt style called ${2:-that}"; exit 0; }
        if lua "$SWITCH" "$2" >/dev/null 2>&1; then
            reply true "Prompt style: $2 (new terminals; open ones from their next prompt)"
        else
            reply false "Couldn't switch to $2"
        fi ;;
    set)
        valid "${2:-}" "${3:-}" || { reply false "Not a value for ${2:-that}: ${3:-}"; exit 0; }
        write "$2" "$3"
        reply true "Terminal: ${2//_/ } ${3}" ;;
    unset)
        [[ " ${KEYS[*]} " == *" ${2:-} "* ]] || { reply false "Unknown setting ${2:-}"; exit 0; }
        write "$2" ""
        reply true "Terminal: ${2//_/ } as the prompt style has it" ;;
    *)
        sed -n '2,15p' "$0" | sed 's/^# \{0,1\}//'
        exit 2 ;;
esac
