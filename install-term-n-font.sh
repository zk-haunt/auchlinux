#!/usr/bin/env bash
# =============================================================================
#  The terminal: zsh, oh-my-zsh and its plugins, Starship, Nerd Fonts, fzf, eza,
#  fastfetch, and the prompt looks (Super+Alt+T).   ./install-term-n-font.sh
# =============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_DIR="$SCRIPT_DIR"   # this script lives at the repo root
ZDOTDIR="$HOME/.config/zsh"
OMZ_DIR="$HOME/.config/zsh/ohmyzsh"

# ─── Color helpers ────────────────────────────────────────────────────────────
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
CYAN='\033[0;36m'; BOLD='\033[1m'; RESET='\033[0m'
info()    { echo -e "${CYAN}[INFO]${RESET}  $*"; }
ok()      { echo -e "${GREEN}[OK]${RESET}    $*"; }
warn()    { echo -e "${YELLOW}[WARN]${RESET}  $*"; }
section() { echo -e "\n${BOLD}━━━ $* ━━━${RESET}"; }

# ─── 1. Required packages ─────────────────────────────────────────────────────
section "Checking / Installing required packages"

# the last three: the prompt looks' Nerd Fonts
PACMAN_PKGS=(
    zsh starship eza fzf fastfetch zoxide bat ripgrep fd git curl rsync
    ttf-jetbrains-mono-nerd ttf-mononoki-nerd ttf-cascadia-code-nerd
)

info "Checking pacman packages..."
MISSING_PACMAN=()
for pkg in "${PACMAN_PKGS[@]}"; do
    pacman -Q "$pkg" &>/dev/null || MISSING_PACMAN+=("$pkg")
done
if [[ ${#MISSING_PACMAN[@]} -gt 0 ]]; then
    info "Installing missing: ${MISSING_PACMAN[*]}"
    sudo pacman -S --needed --noconfirm "${MISSING_PACMAN[@]}"
else
    ok "All pacman packages already installed"
fi

# ─── 2. Default shell → Zsh ──────────────────────────────────────────────────
section "Setting default shell to Zsh"
CURRENT_SHELL="$(getent passwd "$USER" | cut -d: -f7)"
if [[ "$CURRENT_SHELL" != "/bin/zsh" && "$CURRENT_SHELL" != "/usr/bin/zsh" ]]; then
    chsh -s "$(command -v zsh)" "$USER"
    ok "Default shell changed to zsh: re-login to apply"
else
    ok "Default shell is already zsh ($CURRENT_SHELL)"
fi

# ─── 3. ZDOTDIR in ~/.zshenv ─────────────────────────────────────────────────
section "Configuring ZDOTDIR"
if ! grep -q 'ZDOTDIR' "$HOME/.zshenv" 2>/dev/null; then
    echo 'export ZDOTDIR="$HOME/.config/zsh"' >> "$HOME/.zshenv"
    ok "Added ZDOTDIR export to ~/.zshenv"
else
    ok "ZDOTDIR already configured in ~/.zshenv"
fi
# zsh reads only one .zshenv: when it starts without ZDOTDIR (a session from
# greetd, a text login) it reads this one, so this one loads $ZDOTDIR's too
# (the env, the prompt, the history settings)
if ! grep -q 'ZDOTDIR/.zshenv' "$HOME/.zshenv" 2>/dev/null; then
    echo '[[ -r $ZDOTDIR/.zshenv ]] && . "$ZDOTDIR/.zshenv"' >> "$HOME/.zshenv"
    ok "~/.zshenv now loads \$ZDOTDIR/.zshenv too"
fi

# ─── 4. Deploy dotfiles from repo ────────────────────────────────────────────
section "Deploying config files from repo"
info "Running apply-config.sh for zsh, starship, kitty..."
"$REPO_DIR/scripts/install/apply-config.sh" zsh starship kitty
ok "Config files deployed"

# ─── 5. Install oh-my-zsh ────────────────────────────────────────────────────
section "Installing oh-my-zsh"
if [[ -f "$OMZ_DIR/oh-my-zsh.sh" ]]; then
    ok "oh-my-zsh already installed at $OMZ_DIR"
else
    info "Installing oh-my-zsh (no chsh, no .zshrc override)..."
    # to a file first, so a failed download can't pass as success; the installer
    # is pinned to a commit and checked against its sha256 before it runs
    omz_commit="76ac9fcddc4e93c15dc778b4c6234755ad714e5a"
    omz_sha256="5574b96e94dbcb769f0d1592fa83aeb6ca2caf41c6ae5d76fcc7f04c524b4f55"
    omz_installer="$(mktemp)"
    trap 'rm -f "$omz_installer"' EXIT
    if ! curl -fsSL --max-time 60 \
            "https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/$omz_commit/tools/install.sh" \
            -o "$omz_installer"; then
        warn "Could not download the oh-my-zsh installer (network?)."
        warn "Re-run this script once you're online: everything else is unaffected."
        exit 1
    fi
    [[ -s "$omz_installer" ]] || { warn "Downloaded oh-my-zsh installer is empty."; exit 1; }
    printf '%s  %s\n' "$omz_sha256" "$omz_installer" | sha256sum -c --quiet - ||
        { warn "The oh-my-zsh installer isn't the pinned one (checksum mismatch), not running it."; exit 1; }

    ZSH="$OMZ_DIR" sh "$omz_installer" "" --unattended --keep-zshrc || true

    # check what's there, not what the installer said
    if [[ ! -f "$OMZ_DIR/oh-my-zsh.sh" ]]; then
        warn "oh-my-zsh install did not produce $OMZ_DIR/oh-my-zsh.sh"
        warn "Without it, zsh starts bare and prints 'No plugin system found'."
        exit 1
    fi
    ok "oh-my-zsh installed"
fi

# ~/.oh-my-zsh: where the plugin loader looks
if [[ ! -e "$HOME/.oh-my-zsh" ]]; then
    ln -sf "$OMZ_DIR" "$HOME/.oh-my-zsh"
    ok "Symlinked ~/.oh-my-zsh → $OMZ_DIR"
elif [[ -L "$HOME/.oh-my-zsh" ]]; then
    ok "~/.oh-my-zsh symlink already exists"
else
    warn "~/.oh-my-zsh is a real dir: leaving it. OMZ may already be installed elsewhere."
fi

# ─── 6. Install zsh plugins ──────────────────────────────────────────────────
section "Installing zsh plugins"
CUSTOM_PLUGINS="$OMZ_DIR/custom/plugins"
mkdir -p "$CUSTOM_PLUGINS"

install_plugin() {
    local name="$1" url="$2"
    if [[ -d "$CUSTOM_PLUGINS/$name/.git" ]]; then
        info "Updating plugin: $name"
        git -C "$CUSTOM_PLUGINS/$name" pull --quiet || warn "Failed to update $name"
        ok "$name up to date"
    else
        [[ -d "$CUSTOM_PLUGINS/$name" ]] && rm -rf "${CUSTOM_PLUGINS:?}/${name:?}"
        info "Cloning plugin: $name"
        git clone --depth=1 "$url" "$CUSTOM_PLUGINS/$name"
        ok "$name installed"
    fi
}

install_plugin "zsh-autosuggestions"      "https://github.com/zsh-users/zsh-autosuggestions"
install_plugin "zsh-syntax-highlighting"  "https://github.com/zsh-users/zsh-syntax-highlighting"
install_plugin "zsh-256color"             "https://github.com/chrissicool/zsh-256color"

# ─── 7. Ensure zsh dirs exist ────────────────────────────────────────────────
section "Setting up zsh support directories"
mkdir -p "$ZDOTDIR/functions"
mkdir -p "$ZDOTDIR/completions"
ok "functions/ and completions/ ready"

# ─── 8. Theme mode file ──────────────────────────────────────────────────────
section "Setting default theme (onmeds)"
THEME_FILE="$ZDOTDIR/zsh_theme_mode"
if [[ ! -f "$THEME_FILE" ]]; then
    echo "onmeds" > "$THEME_FILE"
    ok "Theme mode set to: onmeds"
else
    ok "Theme mode already set to: $(cat "$THEME_FILE")"
fi

# ─── 9. Starship config symlink ──────────────────────────────────────────────
section "Linking Starship config"
CURRENT_MODE="$(cat "$THEME_FILE" 2>/dev/null || echo onmeds)"
STARSHIP_SRC="$HOME/.config/starship/starship_${CURRENT_MODE}.toml"
STARSHIP_LINK="$HOME/.config/starship/starship.toml"

if [[ -f "$STARSHIP_SRC" ]]; then
    ln -sf "$STARSHIP_SRC" "$STARSHIP_LINK"
    ok "Starship → starship_${CURRENT_MODE}.toml"
else
    ln -sf "$HOME/.config/starship/starship_onmeds.toml" "$STARSHIP_LINK"
    warn "starship_${CURRENT_MODE}.toml not found: fell back to onmeds"
fi

# ─── 9a. Linking Fastfetch config ──────────────────────────────────────────
section "Linking Fastfetch config"
FASTFETCH_SRC="$HOME/.config/fastfetch/config_${CURRENT_MODE}.jsonc"
FASTFETCH_LINK="$HOME/.config/fastfetch/config.jsonc"

if [[ -f "$FASTFETCH_SRC" ]]; then
    ln -sf "$FASTFETCH_SRC" "$FASTFETCH_LINK"
    ok "Fastfetch → config_${CURRENT_MODE}.jsonc"
else
    ln -sf "$HOME/.config/fastfetch/config_onmeds.jsonc" "$FASTFETCH_LINK"
    warn "config_${CURRENT_MODE}.jsonc not found: fell back to onmeds"
fi

# ─── 9b. Sync pacman file database (needed for command_not_found_handler)
section "Syncing pacman file database"
if sudo pacman -Fy --noconfirm 2>/dev/null; then
    ok "pacman file database synced (enables package search on unknown commands)"
else
    warn "Could not sync pacman -F database. Run: sudo pacman -Fy"
fi

# ─── 10. Clear stale completion cache ────────────────────────────────────────
section "Clearing zsh completion cache"
rm -f "$ZDOTDIR"/.zcompdump* 2>/dev/null || true
ok "Cache cleared (rebuilds automatically on next start)"

# ─── 11. Verify ──────────────────────────────────────────────────────────────
section "Verification"
echo ""
check() { command -v "$1" &>/dev/null && echo "✓" || echo "✗"; }
chk_dir() { [[ -d "$1" ]] && echo "✓" || echo "✗"; }

printf "  %-34s %s\n" "Default shell"               "$(getent passwd "$USER" | cut -d: -f7)"
printf "  %-34s %s\n" "oh-my-zsh"                   "$([[ -f "$OMZ_DIR/oh-my-zsh.sh" ]] && echo "✓ $OMZ_DIR" || echo "✗ MISSING")"
printf "  %-34s %s\n" "zsh-autosuggestions"          "$(chk_dir "$CUSTOM_PLUGINS/zsh-autosuggestions")"
printf "  %-34s %s\n" "zsh-syntax-highlighting"      "$(chk_dir "$CUSTOM_PLUGINS/zsh-syntax-highlighting")"
printf "  %-34s %s\n" "zsh-256color"                 "$(chk_dir "$CUSTOM_PLUGINS/zsh-256color")"
printf "  %-34s %s\n" "starship"                     "$(check starship) $(starship --version 2>/dev/null | head -1 || echo)"
printf "  %-34s %s\n" "eza"                           "$(check eza)"
printf "  %-34s %s\n" "fzf"                           "$(check fzf) $(fzf --version 2>/dev/null || echo)"
printf "  %-34s %s\n" "fastfetch"                    "$(check fastfetch)"
printf "  %-34s %s\n" "Active theme"                 "$(cat "$THEME_FILE" 2>/dev/null || echo onmeds)"
printf "  %-34s %s\n" "Starship config linked"        "$([[ -L "$STARSHIP_LINK" ]] && readlink "$STARSHIP_LINK" | xargs basename || echo "✗ NOT linked")"
echo ""

section "All done!"
echo -e "${GREEN}Zsh is fully configured!${RESET} Open a new terminal to see it."
echo ""
echo "  ╔══════════════════════════════════════════════════════╗"
echo "  ║               Theme Switcher Reference               ║"
echo "  ╠══════════════════════════════════════════════════════╣"
echo "  ║  Keybind: Super + Alt + T                            ║"
echo "  ║  Cycles:  onmeds → eclipse → prompt → dash →         ║"
echo "  ║           cypher → onmeds                            ║"
echo "  ╠══════════════════════════════════════════════════════╣"
echo "  ║  onmeds    │ pipes, powerline arrows   + fastfetch   ║"
echo "  ║  eclipse   │ two lines, rounded pills  + fastfetch   ║"
echo "  ║  prompt    │ one line, no boxes        + fastfetch   ║"
echo "  ║  dash      │ everything on one line    + fastfetch   ║"
echo "  ║  cypher    │ brackets, red and cyan    + fastfetch   ║"
echo "  ║  Each desktop style brings its own: onmeds, Pacman:  ║"
echo "  ║  onmeds; Cypher: cypher; Aluminium, Spyms: dash;     ║"
echo "  ║  Eclipse: eclipse; Tahoe: prompt (unless you picked  ║"
echo "  ║  another while on it).                               ║"
echo "  ╚══════════════════════════════════════════════════════╝"
echo ""
