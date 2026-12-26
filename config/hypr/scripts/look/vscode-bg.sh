#!/usr/bin/env bash
# vscode-bg.sh: pictures in VS Code's editor (Code - OSS): a faded big one behind the code, a small one bottom-right. Settings → Apps → VS Code pictures.
#
#   vscode-bg.sh --json            { app, ready, back, corner, fade, cornerFade, pictures }
#   vscode-bg.sh back PICTURE|off  the big one (a cut-out PNG looks best)
#   vscode-bg.sh corner PICTURE|off
#   vscode-bg.sh back|corner on    that one again (its last picture, else the first)
#   vscode-bg.sh fade PERCENT      strength of the big one (1-100, 15 at first)
#   vscode-bg.sh cornerfade PERCENT strength of the corner one (1-100, 15 at first)
#   vscode-bg.sh add FILE          copy a picture into the list
#   vscode-bg.sh setup | remove    (a terminal, asks the password) put the stylesheet into VS Code, or take it out
#
# Every command prints one JSON line {ok, msg}, except --json.
#
# VS Code has no setting for this: `setup` adds a stylesheet to workbench.html (and the new checksum to product.json)
# and a pacman hook that redoes it after each `code` update. Only that needs root; the stylesheet points at two
# pictures in ~/.local/state/auch/vscode/ that this script makes without a password.
# A change shows in a new window or after Ctrl+Shift+P → Reload Window. `pacman -Qkk code` lists the two files as changed while set up.

set -uo pipefail

APP_DIR=/usr/lib/code/out/vs/code/electron-browser/workbench
HELPER=/usr/local/lib/auch/vscode-pictures
STATE="${XDG_STATE_HOME:-$HOME/.local/state}/auch/vscode"
PICS="${XDG_DATA_HOME:-$HOME/.local/share}/auch/vscode-pictures"
SAVED="$STATE/settings"        # back=, corner=, fade=, cornerfade= lines
SELF="$(readlink -f "${BASH_SOURCE[0]}")"
mkdir -p "$STATE" "$PICS"

reply() { jq -cn --argjson ok "$1" --arg msg "$2" '{ok: $ok, msg: $msg}'; }
saved() { local v; v=$(sed -n "s/^$1=//p" "$SAVED" 2>/dev/null | tail -n1); printf '%s' "${v:-$2}"; }
save()  { { grep -v "^$1=" "$SAVED" 2>/dev/null; printf '%s=%s\n' "$1" "$2"; } >"$SAVED.new" && mv "$SAVED.new" "$SAVED"; }
ready() { [[ -f $APP_DIR/auch-pictures.css ]] && grep -q 'auch-pictures.css' "$APP_DIR/workbench.html" 2>/dev/null; }

# the big one, faded into its own transparency (the picture can change without root, the stylesheet can't)
make_back() {   # SOURCE
    local fade
    fade=$(saved fade 15)
    magick -limit memory 256MiB -limit map 512MiB "$1[0]" -auto-orient -resize '1600x1600>' \
        -alpha set -channel A -evaluate multiply "$(awk -v f="$fade" 'BEGIN { printf "%.2f", f / 100 }')" +channel \
        -strip "PNG32:$STATE/back.png.new" 2>/dev/null && mv "$STATE/back.png.new" "$STATE/back.png"
}

# the corner one, at its own strength: it lies over whatever is in that corner
make_corner() {   # SOURCE
    local fade
    fade=$(saved cornerfade 15)
    magick -limit memory 256MiB -limit map 512MiB "$1[0]" -auto-orient -resize '700x700>' \
        -alpha set -channel A -evaluate multiply "$(awk -v f="$fade" 'BEGIN { printf "%.2f", f / 100 }')" +channel \
        -strip "PNG32:$STATE/corner.png.new" 2>/dev/null && mv "$STATE/corner.png.new" "$STATE/corner.png"
}

# what setup installs: the root helper, the stylesheet and the pacman hook
write_parts() {   # DIR
    cat >"$1/vscode-pictures" <<'EOF'
#!/bin/bash
# auchlinux: puts its picture stylesheet into VS Code (code), or takes it out.
# Run by the pacman hook 90-auch-vscode-pictures.hook after code is updated,
# and by ~/.config/hypr/scripts/look/vscode-bg.sh setup / remove.
set -euo pipefail
APP=/usr/lib/code
DIR=$APP/out/vs/code/electron-browser/workbench
[[ -f $DIR/workbench.html ]] || exit 0
case ${1:-patch} in
    patch)
        install -m644 /usr/local/lib/auch/vscode-pictures.css "$DIR/auch-pictures.css"
        grep -q 'auch-pictures.css' "$DIR/workbench.html" ||
            sed -i 's|^\(\s*\)<link rel="stylesheet" href="../../../workbench/workbench.desktop.main.css">|&\n\1<link rel="stylesheet" href="./auch-pictures.css">|' "$DIR/workbench.html" ;;
    remove)
        rm -f "$DIR/auch-pictures.css"
        sed -i '/auch-pictures\.css/d' "$DIR/workbench.html" ;;
    *) exit 2 ;;
esac
# VS Code checks its own files against product.json and calls itself corrupt
# when one differs: give it the new checksum
sum=$(openssl dgst -sha256 -binary "$DIR/workbench.html" | base64 | tr -d '=')
sed -i -E "s|(\"vs/code/electron-browser/workbench/workbench\.html\": *\")[^\"]*\"|\1$sum\"|" "$APP/product.json"
EOF
    cat >"$1/vscode-pictures.css" <<EOF
/* auchlinux: two pictures in VS Code's editor (~/.config/hypr/scripts/look/vscode-bg.sh).
   They are files in $HOME; a missing one draws nothing. */
.monaco-workbench .part.editor > .content { position: relative; }
.monaco-workbench .part.editor > .content::after {
    content: ""; position: absolute; inset: 0; z-index: 40; pointer-events: none;
    background: url("vscode-file://vscode-app$STATE/back.png") center / auto 94% no-repeat;
}
.monaco-workbench .part.editor > .content::before {
    content: ""; position: absolute; right: 16px; bottom: 4px; width: min(32%, 320px); height: min(30%, 220px);
    z-index: 41; pointer-events: none;
    background: url("vscode-file://vscode-app$STATE/corner.png") right bottom / contain no-repeat;
}
EOF
    cat >"$1/90-auch-vscode-pictures.hook" <<'EOF'
# auchlinux: VS Code's update puts back its own window files; this puts the
# picture stylesheet in again (~/.config/hypr/scripts/look/vscode-bg.sh).
[Trigger]
Operation = Install
Operation = Upgrade
Type = Package
Target = code

[Action]
Description = Putting the pictures back into VS Code...
When = PostTransaction
Exec = /usr/local/lib/auch/vscode-pictures patch
EOF
}

term() {   # TITLE COMMAND
    setsid -f kitty --title "$1" bash -c "$2; echo; read -rp 'Done: press Enter to close. '" >/dev/null 2>&1
}

case ${1:-} in
    --json)
        app=false; [[ -f $APP_DIR/workbench.html ]] && app=true
        r=false; ready && r=true
        jq -cn --argjson app "$app" --argjson ready "$r" \
            --arg back "$( [[ -f $STATE/back.png ]] && saved back '')" \
            --arg corner "$( [[ -f $STATE/corner.png ]] && saved corner '')" \
            --argjson fade "$(saved fade 15)" \
            --argjson cornerFade "$(saved cornerfade 15)" \
            --argjson pictures "$(find "$PICS" -maxdepth 1 -type f \( -iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.webp' \) | sort | jq -R . | jq -s .)" \
            '{app: $app, ready: $ready, back: $back, corner: $corner, fade: $fade, cornerFade: $cornerFade, pictures: $pictures}' ;;
    back|corner)
        what=$1 src=${2:-}
        if [[ $src == off ]]; then
            rm -f "$STATE/$what.png"
            reply true "No $what picture"
            exit 0
        fi
        # on again: the picture it had last, else the first in the list
        if [[ $src == on ]]; then
            src=$(saved "$what" '')
            if [[ ! -r $src ]]; then
                src=$(find "$PICS" -maxdepth 1 -type f \( -iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.webp' \) | sort | head -n1)
            fi
            [[ -n $src ]] || { reply false "No pictures yet: add one first"; exit 0; }
        fi
        [[ -r $src ]] || { reply false "Can't read $(basename -- "$src")"; exit 0; }
        if "make_$what" "$src"; then
            save "$what" "$src"
            reply true "$(ready && echo "Reload VS Code's window to see it" || echo "Set up first (asks the password once)")"
        else
            reply false "Couldn't use that picture"
        fi ;;
    fade)
        [[ ${2:-} =~ ^[0-9]+$ ]] && (( 10#$2 >= 1 && 10#$2 <= 100 )) || { reply false "The strength is 1 to 100"; exit 0; }
        save fade "$((10#$2))"
        src=$(saved back '')
        [[ -f $STATE/back.png && -r $src ]] && make_back "$src"
        reply true "Strength: $((10#$2))%" ;;
    cornerfade)
        [[ ${2:-} =~ ^[0-9]+$ ]] && (( 10#$2 >= 1 && 10#$2 <= 100 )) || { reply false "The strength is 1 to 100"; exit 0; }
        save cornerfade "$((10#$2))"
        src=$(saved corner '')
        [[ -f $STATE/corner.png && -r $src ]] && make_corner "$src"
        reply true "Corner: $((10#$2))%" ;;
    add)
        [[ -r ${2:-} ]] || { reply false "Can't read ${2:-that}"; exit 0; }
        magick identify "${2}[0]" >/dev/null 2>&1 || { reply false "Not a picture"; exit 0; }
        cp -n -- "$2" "$PICS/" && reply true "Added $(basename -- "$2")" || reply false "Couldn't copy it" ;;
    setup|remove)
        [[ -f $APP_DIR/workbench.html ]] || { reply false "VS Code (the code package) isn't installed"; exit 0; }
        tmp=$(mktemp -d)
        write_parts "$tmp"
        if [[ $1 == setup ]]; then
            cmd="echo 'Adding the pictures stylesheet to VS Code (and a pacman hook for its updates):'; sudo install -Dm755 '$tmp/vscode-pictures' $HELPER && sudo install -Dm644 '$tmp/vscode-pictures.css' $HELPER.css && sudo install -Dm644 '$tmp/90-auch-vscode-pictures.hook' /etc/pacman.d/hooks/90-auch-vscode-pictures.hook && sudo $HELPER patch && echo 'Done: open a new VS Code window, or Reload Window.'; rm -rf '$tmp'"
        else
            cmd="sudo $HELPER remove 2>/dev/null; sudo rm -f $HELPER $HELPER.css /etc/pacman.d/hooks/90-auch-vscode-pictures.hook && echo 'Taken out: VS Code is as it came.'; rm -rf '$tmp'"
        fi
        term "VS Code pictures" "$cmd"
        reply true "Opened a terminal" ;;
    *)
        sed -n '2,13p' "$SELF" | sed 's/^# \{0,1\}//'
        exit 2 ;;
esac
