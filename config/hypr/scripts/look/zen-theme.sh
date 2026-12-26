#!/usr/bin/env bash
# zen-theme.sh: Zen Browser in the desktop's colours (after lyne-dots' `lyne
# zen`, GPL-3.0; our own script): a stylesheet in each profile, no extension.
#
#   zen-theme.sh on       theme every Zen profile (Flatpak and native)
#   zen-theme.sh off      take it out again, leaving your own CSS
#   zen-theme.sh apply    write the current colours (wall-menu.sh runs it)
#   zen-theme.sh status   {"zen": bool, "on": bool, "profiles": n}
#
# Per profile: chrome/auch.css (data/zen-chrome.css with matugen's
# ~/.local/state/auch/zen-colors.css), a marked @import in userChrome.css and a
# marked user.js block that enables it. Your own userChrome.css and user.js are
# copied to <file>.auch-bak first; only marked lines are touched. Zen reads it
# at startup, so open windows change after a restart.

set -uo pipefail

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
CHROME="$HERE/data/zen-chrome.css"
COLOURS="${XDG_STATE_HOME:-$HOME/.local/state}/auch/zen-colors.css"
MODE_FILE="${XDG_STATE_HOME:-$HOME/.local/state}/auch/theme-mode"
MARK='/* auch: zen-theme.sh */'
JS_BEGIN='// auch: begin (zen-theme.sh; edits between these lines are lost)'
JS_END='// auch: end'

# the profile folders: every root Zen may use (Flatpak, ~/.zen, XDG)
profiles() {
    local root
    for root in "$HOME/.var/app/app.zen_browser.zen/.zen" "$HOME/.zen" "${XDG_CONFIG_HOME:-$HOME/.config}/zen"; do
        [[ -f $root/profiles.ini ]] || continue
        awk -F= -v root="$root" '
            /^\[/ { if (path != "") print (rel ? root "/" path : path); path = ""; rel = 1; inprof = ($0 ~ /^\[Profile[0-9]+\]/); next }
            inprof && $1 == "Path" { path = substr($0, 6) }
            inprof && $1 == "IsRelative" { rel = ($2 == "1") }
            END { if (path != "") print (rel ? root "/" path : path) }
        ' "$root/profiles.ini"
    done | while IFS= read -r d; do [[ -d $d ]] && printf '%s\n' "$d"; done
}

themed() { grep -qF "$MARK" "$1/chrome/userChrome.css" 2>/dev/null; }

# the stylesheet: the colours, then the rules, in one :root
write_css() {
    local dir=$1 scheme
    scheme=$(cat "$MODE_FILE" 2>/dev/null)
    [[ $scheme == light ]] || scheme=dark
    [[ -f $COLOURS ]] || { echo "zen-theme: no colours yet ($COLOURS): change the wallpaper or the mode once" >&2; return 1; }
    mkdir -p "$dir/chrome"
    {
        echo "/* Written by hypr/scripts/look/zen-theme.sh: edits here are lost. */"
        echo ":root {"
        echo "--auch-scheme: $scheme;"
        grep -E '^--auch-[a-z0-9-]+: *#[0-9a-fA-F]{6};$' "$COLOURS"
        cat "$CHROME"
        echo "}"
    } > "$dir/chrome/auch.css.tmp" && mv -f "$dir/chrome/auch.css.tmp" "$dir/chrome/auch.css"
}

enable() {
    local dir=$1 uc="$1/chrome/userChrome.css" js="$1/user.js"
    write_css "$dir" || return 1
    if ! themed "$dir"; then
        [[ -f $uc && ! -f $uc.auch-bak ]] && cp -p "$uc" "$uc.auch-bak"
        # @import must come before every other rule
        { echo "@import \"auch.css\"; $MARK"; cat "$uc" 2>/dev/null; } > "$uc.tmp" && mv -f "$uc.tmp" "$uc"
    fi
    if ! grep -qF "$JS_BEGIN" "$js" 2>/dev/null; then
        [[ -f $js && ! -f $js.auch-bak ]] && cp -p "$js" "$js.auch-bak"
        printf '%s\nuser_pref("toolkit.legacyUserProfileCustomizations.stylesheets", true);\n%s\n' "$JS_BEGIN" "$JS_END" >> "$js"
    fi
}

disable() {
    local dir=$1 uc="$1/chrome/userChrome.css" js="$1/user.js"
    if [[ -f $uc ]]; then
        grep -vF "$MARK" "$uc" > "$uc.tmp"; mv -f "$uc.tmp" "$uc"
        [[ -s $uc ]] || rm -f "$uc"
    fi
    if [[ -f $js ]]; then
        awk -v b="$JS_BEGIN" -v e="$JS_END" '$0 == b { skip = 1; next } $0 == e { skip = 0; next } !skip' "$js" > "$js.tmp"
        mv -f "$js.tmp" "$js"
        [[ -s $js ]] || rm -f "$js"
        # the pref stays set in prefs.js until Zen next starts; harmless with no userChrome
    fi
    rm -f "$dir/chrome/auch.css"
}

case ${1:-} in
    on)
        n=0
        while IFS= read -r d; do enable "$d" && n=$((n + 1)); done < <(profiles)
        ((n)) && echo "Themed $n Zen profile(s): restart Zen to see it." || { echo "No Zen profile found (start Zen once first)." >&2; exit 1; }
        ;;
    off)
        while IFS= read -r d; do disable "$d"; done < <(profiles)
        echo "Zen's own look is back after a restart."
        ;;
    apply)
        while IFS= read -r d; do themed "$d" && write_css "$d"; done < <(profiles)
        ;;
    status)
        all=0 on=0
        while IFS= read -r d; do all=$((all + 1)); themed "$d" && on=$((on + 1)); done < <(profiles)
        printf '{"zen": %s, "on": %s, "profiles": %d}\n' "$( ((all)) && echo true || echo false)" "$( ((on)) && echo true || echo false)" "$all"
        ;;
    *) sed -n '2,8p' "$0" | sed 's/^# \{0,1\}//'; exit 1 ;;
esac
