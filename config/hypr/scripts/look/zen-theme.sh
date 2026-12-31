#!/usr/bin/env bash
# zen-theme.sh: Zen Browser in the desktop's colours (after lyne-dots' `lyne
# zen`, GPL-3.0; our own script): a stylesheet in each profile, no extension.
#
#   zen-theme.sh on       theme every Zen profile (Flatpak and native)
#   zen-theme.sh off      take it out again, leaving your own CSS
#   zen-theme.sh apply    write the current colours (wall-menu.sh runs it)
#   zen-theme.sh status   {"zen": bool, "on": bool, "profiles": n}
#
# Per profile: chrome/auch.css (matugen's ~/.local/state/auch/zen-colors.css,
# then chrome_rules: lyne-dots' .data/zen/userChrome.css, --lyne-* renamed
# --auch-*; Zen sets colours inline, hence !important), a marked @import in
# userChrome.css and a marked user.js block that enables it. Your own files are
# copied to <file>.auch-bak first; only marked lines are touched. Restart Zen
# to see it.

set -uo pipefail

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
        chrome_rules
        echo "}"
    } > "$dir/chrome/auch.css.tmp" && mv -f "$dir/chrome/auch.css.tmp" "$dir/chrome/auch.css"
}

# inside :root, after the --auch-* colours
chrome_rules() {
    cat <<'CSS'
color-scheme: var(--auch-scheme) !important;

/* Zen derives most of its colors from these */
--zen-primary-color: var(--auch-accent) !important;
--zen-branding-bg: var(--auch-background) !important;
--zen-branding-bg-reverse: var(--auch-text) !important;
--zen-colors-primary: var(--auch-surface1) !important;
--zen-colors-secondary: var(--auch-surface2) !important;
--zen-colors-tertiary: var(--auch-background) !important;
--zen-colors-hover-bg: var(--auch-surface1) !important;
--zen-colors-primary-foreground: var(--auch-accent) !important;
--zen-colors-border: var(--auch-surface1) !important;
--zen-colors-border-contrast: var(--auch-surface1) !important;
--zen-colors-input-bg: var(--auch-surface0) !important;
--zen-dialog-background: var(--auch-surface0) !important;
--zen-urlbar-background: var(--auch-surface0) !important;
/* Base under the background layers: transparent with transparency on, else the translucent layers paint twice */
--zen-themed-toolbar-bg-transparent: var(--auch-base) !important;
--zen-sidebar-themed-icon-fill: var(--auch-subtext) !important;
--zen-loading-progress-bar-color: var(--auch-accent) !important;

/* Window background (sidebar, top bar, the frame around pages) */
--zen-main-browser-background: var(--auch-window) !important;
--zen-main-browser-background-toolbar: var(--auch-window) !important;

/* The gradient is also inline on the background layers ("-old" is what it fades from on a workspace switch) */
& .zen-browser-generic-background {
  --zen-main-browser-background: var(--auch-window) !important;
  --zen-main-browser-background-toolbar: var(--auch-window) !important;
  --zen-main-browser-background-old: var(--auch-window) !important;
  --zen-main-browser-background-toolbar-old: var(--auch-window) !important;
}
/* ...and each workspace's tab list gets the gradient's text color */
& zen-workspace {
  color-scheme: var(--auch-scheme) !important;
  --toolbox-textcolor: var(--auch-text) !important;
  --zen-primary-color: var(--auch-accent) !important;
}
& .zen-browser-grain {
  display: none !important;
}

/* Text and toolbar */
--toolbox-textcolor: var(--auch-text) !important;
--toolbox-textcolor-inactive: var(--auch-text) !important;
--toolbar-color: var(--auch-text) !important;
--toolbar-color-scheme: var(--auch-scheme) !important;
--toolbar-field-color: var(--auch-text) !important;
--toolbar-field-background-color: var(--auch-surface0) !important;
--toolbar-field-focus-color: var(--auch-text) !important;
--toolbar-field-focus-background-color: var(--auch-surface0) !important;
--toolbar-field-focus-border-color: var(--auch-accent) !important;
--toolbarbutton-background-color-hover: color-mix(in srgb, var(--auch-text) 10%, transparent) !important;
--toolbarbutton-background-color-active: color-mix(in srgb, var(--auch-text) 16%, transparent) !important;
--zen-toolbar-element-bg: color-mix(in srgb, var(--auch-text) 8%, transparent) !important;
--zen-toolbar-element-bg-hover: color-mix(in srgb, var(--auch-text) 12%, transparent) !important;
--input-border-color: var(--auch-surface2) !important;
--zen-input-border-color: var(--auch-surface2) !important;
--focus-outline-color: var(--auch-accent) !important;

/* Tabs */
--tab-background-color-selected: color-mix(in srgb, var(--auch-text) 12%, transparent) !important;
--tab-selected-bgcolor: color-mix(in srgb, var(--auch-text) 12%, transparent) !important;
--tab-hover-background-color: color-mix(in srgb, var(--auch-text) 7%, transparent) !important;
--tab-background-color-hover: color-mix(in srgb, var(--auch-text) 7%, transparent) !important;
--tab-selected-textcolor: var(--auch-text) !important;
--tab-loading-fill: var(--auch-accent) !important;

/* Popups, menus and panels */
--arrowpanel-background: var(--auch-surface0) !important;
--arrowpanel-color: var(--auch-text) !important;
--arrowpanel-border-color: var(--auch-surface1) !important;
--arrowpanel-dimmed: color-mix(in srgb, var(--auch-text) 8%, transparent) !important;
--arrowpanel-dimmed-further: color-mix(in srgb, var(--auch-text) 14%, transparent) !important;
--panel-separator-color: var(--auch-surface2) !important;
--menuitem-separator-color: var(--auch-surface2) !important;
--menu-background-color: var(--auch-surface0) !important;
--menu-color: var(--auch-text) !important;
--menu-border-color: var(--auch-surface1) !important;
--menuitem-hover-background-color: var(--auch-surface1) !important;
--zen-sidebar-notification-bg: var(--auch-surface0) !important;

/* Buttons and links */
--button-background-color-primary: var(--auch-accent) !important;
--button-primary-hover-bgcolor: color-mix(in srgb, var(--auch-accent) 88%, var(--auch-text)) !important;
--button-primary-active-bgcolor: color-mix(in srgb, var(--auch-accent) 76%, var(--auch-text)) !important;
--button-primary-color: var(--auch-on-accent) !important;
--button-text-color-primary: var(--auch-on-accent) !important;
--in-content-primary-button-background: var(--auch-accent) !important;
--in-content-primary-button-background-hover: color-mix(in srgb, var(--auch-accent) 88%, var(--auch-text)) !important;
--in-content-primary-button-background-active: color-mix(in srgb, var(--auch-accent) 76%, var(--auch-text)) !important;
--in-content-primary-button-text-color: var(--auch-on-accent) !important;
--color-accent-primary: var(--auch-accent) !important;
--link-color: var(--auch-accent) !important;
--link-color-hover: color-mix(in srgb, var(--auch-accent) 80%, var(--auch-text)) !important;
--zen-accent-button-color: var(--auch-accent) !important;
--zen-accent-button-background: var(--auch-accent) !important;

/* Zen sets color-scheme from its own light/dark setting; the palette decides instead. Pages follow the system */
& :is(#browser, panel, menupopup, .zen-browser-generic-background, #urlbar[breakout-extend], #zen-toast-container) {
  color-scheme: var(--auch-scheme) !important;
}

/* Omnibox results */
& .urlbarView-row[selected] {
  background-color: color-mix(in srgb, var(--auch-accent) 30%, var(--auch-surface0)) !important;

  & *,
  & .urlbarView-title-separator::before {
    color: var(--auch-text) !important;
  }
}
& #urlbar[breakout-extend] #urlbar-background {
  background: var(--auch-surface0) !important;
  border-color: var(--auch-surface1) !important;
}
& .urlbarView-title,
& .urlbarView-action {
  color: var(--auch-text);
}
& .urlbarView-url {
  color: var(--auch-accent) !important;
}

/* Toasts ("Copied current URL!"): accent with the text that reads on it */
& #zen-toast-container .zen-toast {
  background: var(--auch-accent) !important;
  color: var(--auch-on-accent) !important;

  & button {
    color: var(--auch-on-accent) !important;
    background: color-mix(in srgb, var(--auch-on-accent) 15%, transparent) !important;
  }
}

/* What a page shows before it paints, and an empty tab */
& #tabbrowser-tabpanels browser[type="content"]:not([transparent="true"]) {
  background: var(--auch-background) !important;
}
& #tabbrowser-tabpanels .browserSidebarContainer {
  --zen-transparent-browser-background: var(--auch-surface0) !important;
}

/* Text selection */
& ::selection {
  background: color-mix(in srgb, var(--auch-accent) 35%, transparent);
  color: var(--auch-text);
}
CSS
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
