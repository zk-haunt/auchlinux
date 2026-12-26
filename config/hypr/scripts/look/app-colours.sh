#!/usr/bin/env bash
# app-colours.sh: apps that take the desktop colours from a file of their own. matugen writes the files to
# ~/.local/state/auch/apps/ (config/matugen/config.toml); this puts them where the apps read them and never
# touches the apps' own settings. wall-menu.sh runs `apply` after matugen.
#
#   app-colours.sh apply          put every file in place, for what's installed
#   app-colours.sh vscode on|off  VS Code (Code - OSS): on installs our theme extension (once) and picks
#                                 "Auch Wallpaper Dark" or "Light" by mode; off restores the old theme
#   app-colours.sh status         one line per app: here or not, in use or not
#
# VS Code: extension auchlinux.wallpaper-theme, its themes are watched (`_watch`), so it recolours at once.
# Discord: auch.theme.css goes into Vencord's/Vesktop's themes folders; enable it once in their Themes tab.
# Spotify: spicetify's Themes/Auch; run `spicetify config current_theme Auch && spicetify apply` once.
# Obsidian: each vault's .obsidian/snippets/auch.css; enable in Settings → Appearance → CSS snippets.
# Telegram: palette file ~/.local/state/auch/auch.tdesktop-palette (Settings → Chat Settings → Choose from file).
set -uo pipefail

src="${XDG_STATE_HOME:-$HOME/.local/state}/auch/apps"
state="${XDG_STATE_HOME:-$HOME/.local/state}/auch"
cfg="${XDG_CONFIG_HOME:-$HOME/.config}"
code_settings="$cfg/Code - OSS/User/settings.json"
code_ext_dir="$HOME/.vscode-oss/extensions"
ext_id="auchlinux.wallpaper-theme"
mode() { [[ $(cat "$state/theme-mode" 2>/dev/null) == light ]] && echo light || echo dark; }

# ── VS Code ─────────────────────────────────────────────────────────────
code_ext() { ls -d "$code_ext_dir/$ext_id"-* 2>/dev/null | sort -V | tail -n1; }
code_theme() { sed -n 's/^[[:space:]]*"workbench.colorTheme":[[:space:]]*"\([^"]*\)".*/\1/p' "$code_settings" 2>/dev/null | head -1; }
set_code_theme() {
    [[ -f $code_settings ]] || return 0
    if grep -q '"workbench.colorTheme"' "$code_settings"; then
        sed -i --follow-symlinks "s/^\([[:space:]]*\"workbench.colorTheme\":[[:space:]]*\)\"[^\"]*\"/\1\"$1\"/" "$code_settings"
    else
        # the first key of the object
        sed -i --follow-symlinks "0,/{/s//{\n    \"workbench.colorTheme\": \"$1\",/" "$code_settings"
    fi
}

# the theme files, from matugen's, in the mode in use
code_write() {
    local ext m
    ext=$(code_ext); [[ -n $ext && -f $src/vscode-theme.json ]] || return 0
    m=$(mode)
    sed "s/\"@@MODE@@\"/\"$m\"/; s/\"name\": \"Auch Wallpaper\"/\"name\": \"Auch Wallpaper ${m^}\"/" "$src/vscode-theme.json" >"$ext/themes/auch-$m.json.tmp" &&
        mv -f "$ext/themes/auch-$m.json.tmp" "$ext/themes/auch-$m.json"
    # in use: the mode's one
    case $(code_theme) in "Auch Wallpaper Dark"|"Auch Wallpaper Light") set_code_theme "Auch Wallpaper ${m^}" ;; esac
}

code_install() {
    command -v code-oss >/dev/null || { echo "Code - OSS isn't installed" >&2; return 1; }
    local tmp vsix
    tmp=$(mktemp -d) || return 1
    mkdir -p "$tmp/extension/themes"
    cat >"$tmp/extension/package.json" <<'JSON'
{
  "name": "wallpaper-theme",
  "displayName": "Auch Wallpaper",
  "description": "The auchlinux desktop's colours (its wallpaper's, or the scheme in use), written by the desktop on every change.",
  "version": "1.0.0",
  "publisher": "auchlinux",
  "license": "GPL-3.0",
  "engines": { "vscode": "^1.60.0" },
  "categories": ["Themes"],
  "contributes": {
    "themes": [
      { "label": "Auch Wallpaper Dark", "uiTheme": "vs-dark", "path": "./themes/auch-dark.json", "_watch": true },
      { "label": "Auch Wallpaper Light", "uiTheme": "vs", "path": "./themes/auch-light.json", "_watch": true }
    ]
  }
}
JSON
    for m in dark light; do
        printf '{ "name": "Auch Wallpaper %s", "type": "%s", "colors": {} }\n' "${m^}" "$m" >"$tmp/extension/themes/auch-$m.json"
    done
    cat >"$tmp/extension.vsixmanifest" <<'XML'
<?xml version="1.0" encoding="utf-8"?>
<PackageManifest Version="2.0.0" xmlns="http://schemas.microsoft.com/developer/vsx-schema/2011">
  <Metadata>
    <Identity Language="en-US" Id="wallpaper-theme" Version="1.0.0" Publisher="auchlinux" />
    <DisplayName>Auch Wallpaper</DisplayName>
    <Description xml:space="preserve">The auchlinux desktop's colours.</Description>
    <Categories>Themes</Categories>
    <Properties><Property Id="Microsoft.VisualStudio.Code.Engine" Value="^1.60.0" /></Properties>
  </Metadata>
  <Installation><InstallationTarget Id="Microsoft.VisualStudio.Code" /></Installation>
  <Dependencies />
  <Assets><Asset Type="Microsoft.VisualStudio.Code.Manifest" Path="extension/package.json" Addressable="true" /></Assets>
</PackageManifest>
XML
    cat >"$tmp/[Content_Types].xml" <<'XML'
<?xml version="1.0" encoding="utf-8"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension=".json" ContentType="application/json" /><Default Extension=".vsixmanifest" ContentType="text/xml" /></Types>
XML
    vsix="$tmp/auch-wallpaper-theme.vsix"
    (cd "$tmp" && python3 -I -c 'import sys, zipfile; z = zipfile.ZipFile(sys.argv[1], "w", zipfile.ZIP_DEFLATED); [z.write(f) for f in sys.argv[2:]]' "$vsix" "[Content_Types].xml" extension.vsixmanifest extension/package.json extension/themes/auch-dark.json extension/themes/auch-light.json)
    code-oss --install-extension "$vsix" --force >/dev/null 2>&1
    rm -rf -- "$tmp"
    [[ -n $(code_ext) ]] || { echo "VS Code didn't take the extension" >&2; return 1; }
}

code_on() {
    [[ -n $(code_ext) ]] || code_install || return 1
    local cur
    cur=$(code_theme)
    # the theme it had, for off
    case $cur in "Auch Wallpaper Dark"|"Auch Wallpaper Light") ;; *) [[ -n $cur ]] && printf '%s\n' "$cur" >"$state/code-theme-before" ;; esac
    local m; m=$(mode); set_code_theme "Auch Wallpaper ${m^}"
    # matugen's file, made now if missing (re-setting the mode recolours everything)
    if [[ ! -f $src/vscode-theme.json ]]; then
        "$(dirname -- "${BASH_SOURCE[0]}")/../wallpaper/wall-menu.sh" mode "$m" >/dev/null 2>&1
    fi
    code_write
}

code_off() {
    local before
    before=$(cat "$state/code-theme-before" 2>/dev/null)
    [[ -n $before ]] || before=$([[ $(mode) == light ]] && echo "Light Modern" || echo "Dark Modern")
    set_code_theme "$before"
}

# ── the others ──────────────────────────────────────────────────────────
discord_write() {
    local d
    [[ -f $src/auch.theme.css ]] || return 0
    for d in "$cfg/Vencord/themes" "$cfg/vesktop/themes" "$HOME/.var/app/dev.vencord.Vesktop/config/vesktop/themes"; do
        [[ -d ${d%/themes} ]] || continue
        mkdir -p "$d" && cp -f -- "$src/auch.theme.css" "$d/auch.theme.css"
    done
}

spicetify_write() {
    local d
    command -v spicetify >/dev/null && [[ -f $src/spicetify-color.ini ]] || return 0
    d="$cfg/spicetify/Themes/Auch"
    mkdir -p "$d" && cp -f -- "$src/spicetify-color.ini" "$d/color.ini" && touch "$d/user.css"
    # in use: Spotify takes the new colours
    if spicetify config current_theme 2>/dev/null | grep -qx Auch; then
        spicetify refresh -s >/dev/null 2>&1 || true
    fi
}

obsidian_write() {
    local list="$cfg/obsidian/obsidian.json" v
    [[ -f $list && -f $src/obsidian-auch.css ]] || return 0
    jq -r '.vaults[]?.path // empty' "$list" 2>/dev/null | while IFS= read -r v; do
        [[ -d $v/.obsidian ]] || continue
        mkdir -p "$v/.obsidian/snippets" && cp -f -- "$src/obsidian-auch.css" "$v/.obsidian/snippets/auch.css"
    done
}

status() {
    local e
    e=$(code_ext)
    # (nothing for VS Code when it isn't installed)
    command -v code-oss >/dev/null && echo "vscode: $([[ -n $e ]] && echo "installed" || echo "not installed")$(case $(code_theme) in "Auch Wallpaper"*) echo ", in use" ;; esac)"
    echo "discord: $([[ -d $cfg/Vencord || -d $cfg/vesktop ]] && echo "Vencord or Vesktop here" || echo "no Vencord or Vesktop")"
    echo "spotify: $(command -v spicetify >/dev/null && echo "spicetify here" || echo "no spicetify")"
    echo "obsidian: $([[ -f $cfg/obsidian/obsidian.json ]] && echo "vaults known" || echo "not here")"
}

case ${1:-} in
    apply)
        code_write; discord_write; spicetify_write; obsidian_write ;;
    vscode)
        case ${2:-} in on) code_on ;; off) code_off ;; *) echo "usage: app-colours.sh vscode on|off" >&2; exit 2 ;; esac ;;
    status)
        status ;;
    *)
        sed -n '2,/^set /s/^# \{0,1\}//p' "$0" | sed '$d' >&2
        exit 2 ;;
esac
