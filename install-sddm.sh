#!/usr/bin/env bash
# =============================================================================
#  The login screen: SDDM, a theme to fall back on, then the onmeds theme on top.
#  ./install-sddm.sh (as yourself; asks for sudo)
#  Later, for the onmeds theme: sudo ./scripts/extras/update-sddm-theme.sh update
# =============================================================================
set -euo pipefail

REPO="$(cd "$(dirname "$(readlink -f -- "${BASH_SOURCE[0]}")")" && pwd)"
THEMES=/usr/share/sddm/themes
CONF_DIR=/etc/sddm.conf.d

case "${1:-}" in
    "") ;;
    -h|--help) sed -n '3,5p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "Unknown option: $1 (try --help)" >&2; exit 1 ;;
esac

# as you: the theme step reads from sudo whose wallpaper and colours to use
if [[ $EUID -eq 0 ]]; then
    echo "Run it as yourself, not with sudo: it asks for sudo where it needs it." >&2
    exit 1
fi

step() { printf '\n==> %s\n' "$*"; }

step "1/5  SDDM and the Qt parts its themes need"
PACKAGES=(
    sddm qt6-declarative qt6-svg qt6-virtualkeyboard qt6-5compat
    qt6-multimedia qt6-multimedia-ffmpeg       # Winter's video background
    qt5-quickcontrols2 qt5-graphicaleffects    # the Qt5 themes (Corners, Candy)
)
sudo pacman -S --needed --noconfirm "${PACKAGES[@]}"

step "2/5  Other login managers off, SDDM on at boot"
units=$(systemctl list-unit-files --type=service --no-legend 2>/dev/null | awk '{print $1}')
for dm in lightdm gdm gdm3 lxdm lxdm-gtk3; do
    if grep -qx "$dm.service" <<<"$units"; then
        echo "  turning $dm off"
        sudo systemctl disable --now "$dm" || true
    fi
done
sudo systemctl enable sddm

step "3/5  A theme to fall back on, if the onmeds theme is ever removed"
echo "  1) Corners   2) Candy   3) Winter (a snowy video, 17 MB)"
echo "  4) Simple SDDM 2 (from GitHub)   5) none (SDDM's own)"
read -rp "  Choice [1-5, default 1]: " choice </dev/tty || choice=1
theme="" src=""
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
case "${choice:-1}" in
    1) theme=Corners; src=$("$REPO/scripts/install/install-themes.sh" fetch Sddm_Corners) || src="" ;;
    2) theme=Candy;   src=$("$REPO/scripts/install/install-themes.sh" fetch Sddm_Candy) || src="" ;;
    3) theme=winter;  src=$("$REPO/scripts/install/install-themes.sh" fetch-dir Sddm_Winter) || src="" ;;
    4) theme=simple_sddm_2
       git clone --depth=1 https://github.com/JaKooLit/simple-sddm-2.git "$tmp/$theme" && src="$tmp/$theme" ;;
    *) echo "  none: SDDM's own theme is the fallback" ;;
esac
if [[ -n $theme ]]; then
    [[ -e $src ]] || { echo "Couldn't get the $theme theme: see above." >&2; exit 1; }
    sudo mkdir -p "$THEMES" "$CONF_DIR"
    if [[ -f $src ]]; then
        # an archive holding the theme's folder; not your uid on the files
        sudo tar -xzf "$src" -C "$THEMES" --no-same-owner
    else
        sudo rm -rf -- "${THEMES:?}/$theme"
        sudo cp -r --no-preserve=ownership "$src" "$THEMES/$theme"
    fi
    # the greeter runs this QML: root's, never writable by you
    sudo chown -R root:root "$THEMES/$theme"
    sudo chmod -R go-w "$THEMES/$theme"
    printf '[Theme]\nCurrent=%s\n' "$theme" | sudo tee "$CONF_DIR/the_theme.conf" >/dev/null
    echo "  fallback theme: $theme"
fi

step "4/5  Your picture on the login screen (~/.face.icon)"
if [[ -f $HOME/.face.icon && ! -L $HOME/.face.icon ]]; then
    sudo install -D -m 644 "$HOME/.face.icon" "/usr/share/sddm/faces/$USER.face.icon"
    echo "  done"
else
    echo "  no ~/.face.icon: skipped"
fi

step "5/5  The onmeds theme on top (scripts/extras/update-sddm-theme.sh install)"
if ! sudo "$REPO/scripts/extras/update-sddm-theme.sh" install; then
    echo "The onmeds theme didn't go on; SDDM works with the fallback theme." >&2
    echo "Try it again with: sudo ./scripts/extras/update-sddm-theme.sh install" >&2
    exit 1
fi

echo
echo "Done: reboot, and you log in on SDDM with the onmeds theme."
