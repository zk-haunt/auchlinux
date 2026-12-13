#!/usr/bin/env bash
# Steam with Proton, everything from pacman (multilib on): this GPU's Vulkan
# stack (AMD, Intel, NVIDIA, both of a hybrid laptop), Steam, gamemode,
# MangoHud and gamescope. install-pac-nsetup.sh runs it when you choose gaming.
#
#   ./scripts/steam/steam.sh      as yourself; asks for sudo
set -euo pipefail

if [[ $EUID -eq 0 ]]; then
    echo "Run it as yourself, not root: it asks for sudo." >&2
    exit 1
fi

echo "==> 1/6  The multilib repository (32-bit libraries)"
if grep -q '^\[multilib\]' /etc/pacman.conf; then
    echo "Already on."
else
    sudo sed -i '/^#\[multilib\]/,/^#Include/s/^#//' /etc/pacman.conf
    echo "Turned on."
fi

echo
echo "==> 2/6  Updating the system"
sudo pacman -Syu --noconfirm

# every GPU line, so a hybrid laptop (AMD or Intel + NVIDIA) gets both stacks
echo
echo "==> 3/6  Vulkan and graphics drivers"
command -v lspci >/dev/null 2>&1 || sudo pacman -S --needed --noconfirm pciutils
GPU_INFO=$(lspci | grep -Ei 'vga|3d|display' || true)
echo "$GPU_INFO"

GPU_PKGS=(vulkan-icd-loader lib32-vulkan-icd-loader vulkan-tools vulkan-mesa-layers lib32-vulkan-mesa-layers)
GPU_FOUND=0
if grep -qi 'nvidia' <<<"$GPU_INFO"; then
    GPU_FOUND=1
    echo "-> NVIDIA"
    # nvidia-open-dkms builds for every installed kernel, so their headers too
    GPU_PKGS+=(nvidia-open-dkms nvidia-utils lib32-nvidia-utils)
    pacman -Q linux     >/dev/null 2>&1 && GPU_PKGS+=(linux-headers)
    pacman -Q linux-zen >/dev/null 2>&1 && GPU_PKGS+=(linux-zen-headers)
    pacman -Q linux-lts >/dev/null 2>&1 && GPU_PKGS+=(linux-lts-headers)
fi
# whole words: "ati" alone would match "Corporation" on every Intel or NVIDIA line
if grep -Eqi '\b(amd|ati|radeon)\b' <<<"$GPU_INFO"; then
    GPU_FOUND=1
    echo "-> AMD"
    GPU_PKGS+=(mesa lib32-mesa vulkan-radeon lib32-vulkan-radeon mesa-demos)
fi
if grep -qi 'intel' <<<"$GPU_INFO"; then
    GPU_FOUND=1
    echo "-> Intel"
    GPU_PKGS+=(mesa lib32-mesa vulkan-intel lib32-vulkan-intel)
fi
if [[ $GPU_FOUND -eq 0 ]]; then
    echo "-> Not recognised: the generic Mesa stack"
    GPU_PKGS+=(mesa lib32-mesa)
fi
sudo pacman -S --needed --noconfirm "${GPU_PKGS[@]}"

# with the fonts and 32-bit audio it most often misses
echo
echo "==> 4/6  Steam"
sudo pacman -S --needed --noconfirm steam ttf-liberation lib32-pipewire

echo
echo "==> 5/6  gamemode, MangoHud, gamescope"
sudo pacman -S --needed --noconfirm gamemode lib32-gamemode mangohud lib32-mangohud gamescope
# the gamemode group may change the CPU governor without a password (next login)
if getent group gamemode >/dev/null && ! id -nG "$USER" | tr ' ' '\n' | grep -qx gamemode; then
    sudo usermod -aG gamemode "$USER" && echo "Added $USER to the gamemode group (log in again for it to count)."
fi

# only this script installs it, and never over a config you already have
echo
echo "==> 6/6  MangoHud's default config"
SRC_CONF="$(cd "$(dirname "$0")" && pwd)/MangoHud/MangoHud.conf"
if [[ ! -f $SRC_CONF ]]; then
    echo "No $SRC_CONF: skipped."
elif [[ -e $HOME/.config/MangoHud/MangoHud.conf ]]; then
    echo "~/.config/MangoHud/MangoHud.conf is there already: left alone."
else
    mkdir -p "$HOME/.config/MangoHud"
    cp "$SRC_CONF" "$HOME/.config/MangoHud/"
    echo "Installed to ~/.config/MangoHud/."
fi

cat <<'EOT'

Done. Next:
  1. Open Steam and sign in.
  2. Steam > Settings > Compatibility: turn on Steam Play for all titles,
     with Proton Experimental (or the newest Proton).

Launch options worth trying (a game's Properties > Launch Options):
  gamemoderun %command%                    CPU governor up while it runs
  mangohud gamemoderun %command%           plus the overlay (Shift_R+F12)
  SDL_VIDEODRIVER=wayland %command%        native Wayland, where the game supports it
  gamescope -W 1280 -H 720 -F fsr -- %command%   render low, upscale with FSR
The first runs may stutter while shaders compile.
EOT
