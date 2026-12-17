#!/usr/bin/env bash
# update-sddm-theme.sh: the onmeds login theme (assets/themes/onmedsddm) with
# the desktop's wallpaper and colours. install-sddm.sh runs `install`.
#
#   update-sddm-theme.sh preview         try it in a window (nothing installed)
#   sudo update-sddm-theme.sh install    into /usr/share/sddm/themes/onmeds, its
#                                        wallpaper folder /var/lib/onmeds-sddm
#                                        (yours), picked by zz-onmeds-theme.conf
#   sudo update-sddm-theme.sh update     the same: the repo's theme again
#   sudo update-sddm-theme.sh remove     back to the theme before
#   update-sddm-theme.sh status          installed or not, and the theme in use
#
# Afterwards wall-menu.sh keeps its wallpaper and colours in step (no password).
# If a theme breaks, SDDM falls back to its own; Ctrl+Alt+F3 always logs in.
set -uo pipefail

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
SRC="$HERE/../../assets/themes/onmedsddm"
SYNC="$HERE/../../config/hypr/scripts/look/login-screen-sync.sh"
THEME=/usr/share/sddm/themes/onmeds
DATA=/var/lib/onmeds-sddm
CONF=/etc/sddm.conf.d/zz-onmeds-theme.conf
FILES=(Main.qml PasswordShape.qml metadata.desktop theme.conf)

say() { printf '%s\n' "$*"; }
die() { printf 'update-sddm-theme: %s\n' "$*" >&2; exit 1; }

need_root() { [[ $(id -u) -eq 0 ]] || die "run it with sudo: sudo $0 $1"; }
greeter() { command -v sddm-greeter-qt6 || command -v sddm-greeter; }

preview() {
    [[ $(id -u) -ne 0 ]] || die "preview as yourself, not with sudo"
    local g stage
    g=$(greeter) || die "SDDM's greeter isn't installed (sudo pacman -S sddm)"
    stage="${XDG_CACHE_HOME:-$HOME/.cache}/auch/sddm-preview"
    mkdir -p "$stage/onmeds" "$stage/data"
    for f in "${FILES[@]}"; do cp -f -- "$SRC/$f" "$stage/onmeds/$f"; done
    # the preview reads its own copy
    sed -i "s|^dataDir=.*|dataDir=$stage/data|" "$stage/onmeds/theme.conf"
    "$SYNC" "$stage/data"
    say "The login screen in a window (test mode: signing in does nothing)."
    exec "$g" --test-mode --theme "$stage/onmeds"
}

install_theme() {
    need_root install
    local user=${SUDO_USER:-} home f
    [[ -n $user && $user != root ]] || die "run it with sudo from your own account"
    home=$(getent passwd "$user" | cut -d: -f6)
    [[ -d /etc/sddm.conf.d || -d /usr/lib/sddm ]] || die "SDDM isn't installed"
    for f in "${FILES[@]}"; do [[ -f $SRC/$f ]] || die "missing $SRC/$f"; done

    # the old "auch" install goes
    rm -f -- /etc/sddm.conf.d/zz-auch-theme.conf
    rm -rf -- /usr/share/sddm/themes/auch /var/lib/auch-sddm
    install -d -m 755 -o root -g root "$THEME"
    for f in "${FILES[@]}"; do install -m 644 -o root -g root "$SRC/$f" "$THEME/$f"; done
    install -d -m 755 -o "$user" -g "$(id -gn "$user")" "$DATA"

    # a file of its own: the theme before comes back when it's removed
    install -d -m 755 /etc/sddm.conf.d
    printf '# the login screen in the shell'"'"'s look (auchlinux scripts/extras/update-sddm-theme.sh;\n# remove this file, or run remove, for the theme before)\n[Theme]\nCurrent=onmeds\n' > "$CONF"
    chmod 644 "$CONF"

    # its wallpaper and colours, once, as you
    runuser -u "$user" -- env HOME="$home" XDG_STATE_HOME="$home/.local/state" "$SYNC" "$DATA"
    say "Installed: the login screen is the onmeds theme from the next login."
    say "Its wallpaper and colours follow the desktop's from now on (wall-menu.sh)."
}

remove_theme() {
    need_root remove
    rm -f -- /etc/sddm.conf.d/zz-onmeds-theme.conf
    rm -rf -- /usr/share/sddm/themes/onmeds /var/lib/onmeds-sddm
    say "Removed: SDDM uses the theme it had before ($(awk -F= '/^Current=/{v=$2} END{print v}' /etc/sddm.conf.d/*.conf 2>/dev/null))."
}

status() {
    local now
    now=$(cat /usr/lib/sddm/sddm.conf.d/*.conf /etc/sddm.conf.d/*.conf /etc/sddm.conf 2>/dev/null | awk -F= '/^\[Theme\]/{t=1;next} /^\[/{t=0} t && $1=="Current"{v=$2} END{print v}')
    [[ -n $now ]] || now="the default (SDDM's own)"
    say "theme in use: $now"
    if [[ -d $THEME ]]; then say "installed: $THEME"; else say "not installed"; fi
    [[ -f $DATA/palette.png ]] && say "wallpaper and colours: $DATA (last $(stat -c %y "$DATA/palette.png" | cut -d. -f1))"
    return 0
}

case ${1:-} in
    preview) preview ;;
    install|update) install_theme ;;
    remove) remove_theme ;;
    status) status ;;
    *) sed -n '2,/^set -uo/p' "${BASH_SOURCE[0]}" | grep '^#' | sed 's/^# \{0,1\}//'; exit 2 ;;
esac
