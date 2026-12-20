#!/usr/bin/env bash
# install-pac-nsetup.sh: every package, then the configs and the system setup.
# Run as yourself from the repo; it asks for sudo where needed.

set -euo pipefail

# from the repo's folder, wherever it was started
cd "$(dirname "$(readlink -f -- "${BASH_SOURCE[0]}")")" || { echo "Can't enter the repo's folder" >&2; exit 1; }

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
BLUE='\033[0;34m'
NC='\033[0m'

info() { echo -e "\n${BLUE}[+] $*${NC}\n"; }
warn() { echo -e "\n${YELLOW}[!] $*${NC}\n"; }
error() { echo -e "\n${RED}[✗] ERROR: $*${NC}\n" >&2; exit 1; }

usage() {
    cat <<'EOT'
Usage: ./install-pac-nsetup.sh [OPTIONS]

Everything comes from pacman, plus Flathub for the desktop apps Arch doesn't
package. Nothing comes from the AUR.

Options:
  --gaming      Set up gaming at the end without asking: native Steam with
                Proton, the 32-bit (multilib) repo, this GPU's Vulkan drivers,
                gamemode, MangoHud and gamescope (scripts/steam/steam.sh).
  --no-gaming   Skip it without asking. With neither, you're asked at the
                start (default: no).
  -h, --help    Show this help and exit.

Environment:
  GAMING=1 | GAMING=0   Same as --gaming / --no-gaming.
EOT
}

# Gaming (scripts/steam/steam.sh), opt-in: "" means ask at the start.
case "${GAMING:-}" in
    1|true|yes|on)  GAMING=1 ;;
    0|false|no|off) GAMING=0 ;;
    *)              GAMING="" ;;
esac

while [[ $# -gt 0 ]]; do
    case "$1" in
        --gaming)    GAMING=1 ;;
        --no-gaming) GAMING=0 ;;
        -h|--help) usage; exit 0 ;;
        *)         echo "Unknown option: $1" >&2; echo >&2; usage >&2; exit 1 ;;
    esac
    shift
done

# as you: Flatpaks, fonts and configs go into $HOME
if [[ $EUID -eq 0 ]]; then
    error "Do not run this script as root! Sudo permissions will be requested when needed."
fi

if [[ ! -f /etc/arch-release ]]; then
    error "This script is designed for Arch Linux only."
fi

# gaming: asked first so the rest runs unattended; set up last (step 13)
if [[ -z $GAMING ]]; then
    GAMING=0
    if [[ -t 0 ]]; then
        echo
        echo "  Gaming (optional): native Steam with Proton, the 32-bit (multilib)"
        echo "  repo, this GPU's Vulkan drivers, gamemode, MangoHud and gamescope."
        read -rp "  Set it up at the end? [y/N]: " reply
        [[ ${reply,,} == y* ]] && GAMING=1
    fi
fi

# 1. Update pacman databases
info "Updating Arch package databases..."
# -Syu, never -Sy (a partial upgrade can break the system). informant stops
# upgrades while Arch news is unread: check first, so the reason is clear.
if command -v informant &>/dev/null && ! sudo informant check >/dev/null 2>&1; then
    error "informant check failed: most likely unread Arch news, which blocks upgrades.
    Read it with: sudo informant read   (sudo informant check shows the reason)
    then re-run this script."
fi
sudo pacman -Syu --noconfirm

# 2. No AUR: pacman, plus Flathub for apps Arch doesn't package (step 5).
#    base-devel and git: for what's built from source later (hyprpm plugins).
sudo pacman -S --needed --noconfirm base-devel git

# 3. Official packages to install
OFFICIAL_PKGS=(
    # Compositor & Shell Environment
    hyprland
    quickshell      # the desktop shell (config/quickshell)
    qt6-shadertools # qsb: builds the shell's shaders (scripts/extras/build-shaders.sh)
    hypridle
    hyprshutdown    # session.sh: apps close before logout or power off
    hyprpicker
    awww
    uwsm
    
    # Core User Space Applications
    kitty
    dolphin
    ark
    keepassxc
    imv
    mpv
    mpv-mpris       # the bar's music pill sees mpv
    yt-dlp          # music-menu.sh: YouTube
    ffmpeg          # the cameras, recording, video wallpapers
    qt6-multimedia  # video wallpapers
    lua             # the prompt-look switcher (Super+Alt+T)
    libpulse        # pactl: the shell's mixer
    code
    neovim
    yazi
    chromium
    telegram-desktop
    discord
    
    # System Command Utilities
    fastfetch
    starship
    zsh
    btop
    jq
    rsync
    age             # the USB backup's encryption
    curl
    wget
    playerctl
    libnotify
    brightnessctl
    network-manager-applet
    flatpak
    pacman-contrib
    unzip
    fzf
    
    # Additional CLI Utilities (used by scripts & zsh configs)
    eza
    zoxide
    bat
    ripgrep
    fd
    duf
    wtype
    cliphist
    arch-audit
    hyprsunset
    wf-recorder
    pavucontrol
    power-profiles-daemon
    upower          # the shell's battery readout
    xdg-utils
    
    # Clipboard & Screenshot Stack
    grim
    slurp
    satty
    wl-clipboard
    tesseract
    tesseract-data-eng
    translate-shell # the translator
    showmethekey    # the keypress display (Super+Alt+K)
    zbar
    songrec         # Recognise music (Super+Shift+M)
    
    # Theme & Display managers
    adw-gtk-theme   # the GTK theme matugen recolours
    qt5ct
    qt6ct
    kvantum
    kvantum-qt5
    imagemagick
    xsettingsd
    papirus-icon-theme
    tela-circle-icon-theme-dracula  # the shell's and Qt apps' icons
    matugen
    libqalculate    # qalc: the calculator (Super+C)
    
    # Portal support (Screen sharing/file pickers)
    xdg-desktop-portal-hyprland
    xdg-desktop-portal-gtk
    
    # Audio server configuration
    wireplumber
    pipewire
    pipewire-alsa
    pipewire-pulse
    pipewire-jack
    pipewire-audio
    gst-plugin-pipewire

    # Bluetooth stack
    bluez
    bluez-utils
    blueman

    # VPN (WireGuard through NetworkManager)
    wireguard-tools

    # Security (set up by step 9)
    audit           # the kernel's audit log
    fwupd           # firmware updates
    lynis           # security audit
    clamav          # the Virus scan tool
    informant       # stops -Syu until Arch news is read (sudo informant read)

    ufw             # the firewall (set up by step 9)

    # The File shares tool (Windows/Samba shares)
    nmap
    smbclient

    zram-generator  # swap in RAM (step 11)

    # Fonts (the Nerd Fonts: one per prompt look)
    ttf-jetbrains-mono-nerd
    ttf-mononoki-nerd
    ttf-cascadia-code-nerd
    ttf-material-symbols-variable   # the aluminium style's icons
    inter-font
    noto-fonts
    noto-fonts-cjk
    noto-fonts-emoji

    # Cameras and the phone
    v4l-utils
    v4l2loopback-dkms      # the virtual cameras (step 8)
    linux-zen-headers      # to build v4l2loopback
    guvcview
    obs-studio
    scrcpy                 # phone mirroring, and its camera as a webcam
    android-udev           # so adb sees a plugged-in phone
    android-tools          # adb
    qrencode               # QR codes (the QR tool, phone pairing)

    # The shell's scripts (named so nothing removes them as orphans)
    python
    python-numpy           # the wallpaper's colours
    libheif                # .heic dynamic wallpapers
    libsecret              # secret-tool: keys in the keyring
)

# 4. Install them
info "Installing official packages via pacman..."
sudo pacman -S --needed --noconfirm "${OFFICIAL_PKGS[@]}"

# 5. Flatpak apps, all --user: one copy of the runtimes (~1.6 GB), no root to
#    update. Only apps here; their runtimes come with them.
FLATPAK_APPS=(
    com.brave.Browser            # the main browser (sandboxed: faces the internet)
    app.zen_browser.zen          # the second browser
    com.parsecgaming.parsec      # remote desktop (closed source, so sandboxed)
    com.spotify.Client           # one of the Quick apps (Super+R)
    org.localsend.localsend_app  # Wi-Fi file sharing (port 53317 in the firewall)
)

info "Configuring Flatpak and installing apps..."
flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo

# no prompts, so an unattended run can't stall; already there = nothing to do
for _app in "${FLATPAK_APPS[@]}"; do
    info "  flatpak: $_app"
    flatpak install --user --noninteractive -y flathub "$_app"
done

# Sandbox overrides, "<app-id> <flatpak override args>". Undo one app's:
#   flatpak override --user --reset <app-id>
FLATPAK_OVERRIDES=(
    # LocalSend: ~/Documents too, not only ~/Downloads (not the whole home)
    "org.localsend.localsend_app --filesystem=~/Documents"

    # Brave, trimmed: it could write app launchers (whose commands run outside
    # the sandbox), and read all of /etc, /tmp and ~/Desktop, none needed
    "com.brave.Browser --nofilesystem=~/.local/share/applications --nofilesystem=~/.local/share/icons --nofilesystem=host-etc --nofilesystem=/tmp --nofilesystem=xdg-desktop"
)

if ((${#FLATPAK_OVERRIDES[@]})); then
    info "Applying Flatpak sandbox overrides..."
    for _ovr in "${FLATPAK_OVERRIDES[@]}"; do
        # shellcheck disable=SC2086  # split on purpose: "<app-id> <args...>"
        set -- $_ovr
        _id="$1"; shift
        # a granted folder has to exist to count
        for _arg in "$@"; do
            case "$_arg" in
                --filesystem=~/*) mkdir -p "${HOME}/${_arg#--filesystem=~/}" ;;
            esac
        done
        info "  override: $_id $*"
        flatpak override --user "$@" "$_id"
    done
fi

# 6. The configs, into ~/.config
if [[ -f "./scripts/install/apply-config.sh" ]]; then
    info "Applying repository dotfiles/configs to ~/.config..."
    chmod +x ./scripts/install/apply-config.sh
    ./scripts/install/apply-config.sh
    # a fresh install needs none of the fix-ups for older ones (scripts/migrations)
    ./scripts/install/update.sh --mark-done
fi

# 7. Fonts and the dock's icons Arch doesn't package (assets/fonts, assets/icons)
info "Installing the desktop styles' fonts and icons..."
./scripts/install/install-fonts.sh || warn "Installing the bundled fonts failed; run ./scripts/install/install-fonts.sh again later."
./scripts/install/install-icons.sh || warn "Installing the icons failed; run ./scripts/install/install-icons.sh again later."

# 8. The virtual cameras: /dev/video10 "Phone Camera", /dev/video11 "Blurred Camera"
if pacman -Qq v4l2loopback-dkms &>/dev/null; then
    info "Configuring v4l2loopback virtual webcams (/dev/video10, /dev/video11)..."
    echo 'options v4l2loopback devices=2 video_nr=10,11 card_label="Phone Camera,Blurred Camera" exclusive_caps=1,1' \
        | sudo tee /etc/modprobe.d/v4l2loopback.conf >/dev/null
    echo 'v4l2loopback' | sudo tee /etc/modules-load.d/v4l2loopback.conf >/dev/null
    sudo modprobe v4l2loopback 2>/dev/null \
        && info "v4l2loopback loaded (virtual cam ready; persists across reboots)." \
        || warn "v4l2loopback will load on next reboot (module just built by dkms)."
fi

# 9. Hardening (scripts/install/harden-system.sh): firewall, kernel settings, audit, ClamAV
#    updates and more; re-run it alone after editing assets/etc/
if [[ -x ./scripts/install/harden-system.sh ]]; then
    ./scripts/install/harden-system.sh || warn "System hardening reported an error; re-run ./scripts/install/harden-system.sh to see it."
fi

# 10. Bluetooth: the radio stays off until you turn it on (AutoEnable=false for
#     boot, rfkill for resume; turning it on is remembered)
info "Configuring Bluetooth (radio off until toggled via blueman)..."
sudo systemctl enable bluetooth.service
sudo sed -i -E 's/^#?AutoEnable=.*/AutoEnable=false/' /etc/bluetooth/main.conf
sudo rfkill block bluetooth

# 11. Swap in RAM (zram); scripts/install/zram.sh says why
if [[ -x ./scripts/install/zram.sh ]]; then
    info "Setting up zram swap..."
    ./scripts/install/zram.sh || warn "zram setup failed; run ./scripts/install/zram.sh by hand."
fi

# 12. The CPU boost switch behind the stats card's Boost row
if [[ -x ./scripts/install/cpu-boost-setup.sh ]]; then
    info "Setting up the CPU boost switch..."
    ./scripts/install/cpu-boost-setup.sh || warn "CPU boost setup failed; run ./scripts/install/cpu-boost-setup.sh by hand."
fi

# 13. Gaming, if chosen at the start (scripts/steam/steam.sh; or run it later)
if [[ $GAMING -eq 1 ]]; then
    if [[ -x ./scripts/steam/steam.sh ]]; then
        info "Setting up gaming (scripts/steam/steam.sh)..."
        ./scripts/steam/steam.sh || warn "Gaming setup failed; run ./scripts/steam/steam.sh by hand."
    else
        warn "scripts/steam/steam.sh is missing: gaming not set up."
    fi
fi

info "Bootstrap complete! Reboot now to load into Hyprland."
cat <<'EOT'
  Optional setups are separate scripts; run them when you want them:
    ./scripts/steam/steam.sh                  Steam + Vulkan GPU drivers (if you said no to gaming)
    ./scripts/virt/vm.sh setup                QEMU/KVM + virt-manager (vm.sh uninstall undoes it)
    ./scripts/easyeffects/easyeffects.sh      EasyEffects audio EQ + presets
EOT
