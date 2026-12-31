#!/usr/bin/env bash
# =============================================================================
#  The login screen: greetd with the auch greeter (config/greeter), a
#  Quickshell login screen in a Hyprland of its own. No Xorg needed.
#
#  ./install-greeter.sh              install it and make it the login screen at
#                                    the next boot (SDDM off, kept installed)
#  ./install-greeter.sh update       its files again (after a git pull)
#  ./install-greeter.sh preview [LOOK]  the login screen in a window (signing
#                                    in does nothing; it takes the keyboard)
#  ./install-greeter.sh look [NAME]  the look it has: onmeds (the default),
#                                    corners, candy or winter; none: which one
#  ./install-greeter.sh back         SDDM again at the next boot
#  ./install-greeter.sh drop-sddm    once you've signed in through greetd:
#                                    remove SDDM and what only it needed
#                                    (Xorg), pacman asks first
#  ./install-greeter.sh status       which login manager boots, and from where
#                                    this session was started
#
#  Run it as yourself; it asks for sudo where it needs it. If the login screen
#  ever fails, Ctrl+Alt+F2 gives a text login, and `./install-greeter.sh back`
#  from there brings SDDM back.
# =============================================================================
set -euo pipefail

REPO="$(cd "$(dirname "$(readlink -f -- "${BASH_SOURCE[0]}")")" && pwd)"
SRC="$REPO/config/greeter"
DEST=/etc/greetd/auch
DATA=/var/lib/auch-greeter
SYNC="$REPO/config/hypr/scripts/look/login-screen-sync.sh"
FILES=(shell.qml Login.qml LoginScreen.qml PasswordShape.qml ThemeBridge.qml hyprland.lua start-session.sh)
# shipped before, now inside ThemeBridge.qml: taken out of $DEST on update
GONE=(ThemeUsers.qml ThemeSessions.qml)
LOOKS=(onmeds corners candy winter)

say() { printf '%s\n' "$*"; }
step() { printf '\n==> %s\n' "$*"; }
die() { printf 'install-greeter: %s\n' "$*" >&2; exit 1; }

[[ $EUID -ne 0 ]] || die "run it as yourself, not with sudo: it asks for sudo where it needs it"

# where this session came from: greetd, sddm, or a text login
session_service() {
    loginctl show-session "${XDG_SESSION_ID:-}" -p Service --value 2>/dev/null || true
}

install_files() {
    local f mode
    for f in "${FILES[@]}" config.toml; do [[ -f $SRC/$f ]] || die "missing $SRC/$f"; done
    sudo install -d -m 755 -o root -g root "$DEST"
    for f in "${FILES[@]}"; do
        # the session script runs, the rest is read
        [[ $f == *.sh ]] && mode=755 || mode=644
        sudo install -m "$mode" -o root -g root "$SRC/$f" "$DEST/$f"
    done
    for f in "${GONE[@]}"; do sudo rm -f -- "$DEST/$f"; done
    # the SDDM looks (themes/), whole; the look picked stays as it was
    sudo rsync -rlt --delete --chown=root:root --chmod=D755,F644 "$SRC/themes/" "$DEST/themes/"
    # greetd's own config: the one it came with is kept once, beside it
    if [[ -f /etc/greetd/config.toml && ! -f /etc/greetd/config.toml.orig ]] &&
        ! grep -q '/etc/greetd/auch/' /etc/greetd/config.toml; then
        sudo cp -a /etc/greetd/config.toml /etc/greetd/config.toml.orig
    fi
    sudo install -m 644 -o root -g root "$SRC/config.toml" /etc/greetd/config.toml
    # a home for the greeter (its user's is /): Hyprland's and Quickshell's caches
    sudo install -d -m 700 -o greeter -g greeter /var/cache/auch-greeter
    # the wallpaper and colours, yours to update (wall-menu.sh does after each change)
    sudo install -d -m 755 -o "$USER" -g "$(id -gn)" "$DATA"
    "$SYNC" "$DATA" || true
}

case ${1:-} in
    "")
        step "1/3  greetd"
        sudo pacman -S --needed --noconfirm greetd
        getent passwd greeter >/dev/null || die "greetd's greeter user is missing (reinstall greetd)"

        step "2/3  the auch login screen into $DEST"
        install_files

        step "3/3  greetd at the next boot (SDDM, if there, off but still installed)"
        sudo systemctl disable sddm.service 2>/dev/null || true
        sudo systemctl enable greetd.service
        say ""
        say "Done. Reboot to see it. If it doesn't come up: Ctrl+Alt+F2, sign in, and run"
        say "  ~/auchlinux/install-greeter.sh back"
        say "Once you've signed in through it, remove SDDM and Xorg with:"
        say "  ./install-greeter.sh drop-sddm"
        ;;
    update)
        install_files
        say "Updated; it shows at the next login screen."
        ;;
    preview)
        say "The login screen in a window; close it to stop."
        AUCH_GREETER_PREVIEW=1 AUCH_GREETER_LOOK="${2:-}" exec qs -p "$SRC"
        ;;
    look)
        if [[ -z ${2:-} ]]; then
            say "look: $(cat "$DEST/look" 2>/dev/null || echo onmeds)  (of: ${LOOKS[*]})"
            exit 0
        fi
        printf '%s\n' "${LOOKS[@]}" | grep -qxF -- "$2" || die "no look called '$2' (${LOOKS[*]})"
        [[ -d $DEST ]] || die "install it first: ./install-greeter.sh"
        printf '%s\n' "$2" | sudo tee "$DEST/look" >/dev/null
        say "The login screen is $2 from the next time it shows (sudo systemctl restart greetd to see it now, from another tty)."
        ;;
    back)
        pacman -Q sddm >/dev/null 2>&1 || die "SDDM isn't installed any more (sudo pacman -S sddm first)"
        sudo systemctl disable greetd.service 2>/dev/null || true
        sudo systemctl enable sddm.service
        say "SDDM again at the next boot."
        ;;
    drop-sddm)
        [[ $(systemctl is-enabled greetd.service 2>/dev/null) == enabled ]] || die "greetd isn't the login manager yet: run ./install-greeter.sh first"
        [[ $(session_service) == greetd ]] || die "sign in through greetd first (this session came from '$(session_service)'), so you know it works"
        pacman -Q sddm >/dev/null 2>&1 || { say "SDDM isn't installed."; exit 0; }
        # -s takes what only SDDM needed along: xorg-server, its input driver,
        # xauth (xorg-server-common stays: Xwayland needs it); pacman lists
        # them and asks first
        step "SDDM, and what only it needed"
        sudo pacman -Rns sddm
        ;;
    status)
        for u in greetd sddm; do
            printf '%-7s %s\n' "$u:" "$(systemctl is-enabled "$u.service" 2>/dev/null || true)"
        done
        say "this session came from: $(session_service)"
        ;;
    -h | --help)
        sed -n '3,22p' "$0" | sed 's/^# \{0,1\}//'
        ;;
    *)
        die "unknown option: $1 (try --help)"
        ;;
esac
