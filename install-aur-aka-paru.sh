#!/usr/bin/env bash
# =============================================================================
#  paru (AUR helper). Optional: auchlinux itself uses nothing from the AUR.
#
#     ./install-aur-aka-paru.sh            install paru
#     ./install-aur-aka-paru.sh --status   what's there
#     ./install-aur-aka-paru.sh --remove   take paru off
#
#  Built from source, not paru-bin (which breaks when pacman updates).
#  Rust comes from rustup, not the 'rust' package (the two conflict).
#  Read each PKGBUILD paru shows you before saying yes.
# =============================================================================
set -euo pipefail

CYAN='\033[0;36m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; RED='\033[0;31m'; RESET='\033[0m'; BOLD='\033[1m'
info()    { echo -e "${CYAN}[INFO]${RESET}  $*"; }
ok()      { echo -e "${GREEN}[OK]${RESET}    $*"; }
warn()    { echo -e "${YELLOW}[WARN]${RESET}  $*"; }
die()     { echo -e "${RED}[ERR]${RESET}   $*" >&2; exit 1; }
section() { echo -e "\n${BOLD}━━━ $* ━━━${RESET}"; }

[[ $EUID -eq 0 ]] && die "Run this as your normal user (makepkg refuses root; sudo is asked for where needed)."
[[ -f /etc/arch-release ]] || die "This is for Arch Linux."

# run it: an old paru can exist yet fail after a pacman update
paru_works() { paru --version &>/dev/null; }

case "${1:-}" in
    --status)
        section "paru"
        if paru_works; then ok "$(paru --version | head -1)"
        elif command -v paru &>/dev/null; then warn "installed, but it doesn't run (built against an older pacman): run this script again"
        else info "not installed"; fi
        n=$(pacman -Qmq 2>/dev/null | grep -c . || true)
        info "installed from outside the repos (the AUR and the like): $n"
        exit 0
        ;;
    --remove)
        section "Removing paru"
        pacman -Q paru &>/dev/null || pacman -Q paru-bin &>/dev/null || { ok "paru isn't installed."; exit 0; }
        n=$(pacman -Qmq 2>/dev/null | grep -vxE 'paru(-bin|-debug)?' | grep -c . || true)
        (( n )) && warn "$n other package(s) came from outside the repos; they stay, but nothing updates them without paru: pacman -Qm lists them"
        sudo pacman -Rns $(pacman -Qq paru paru-bin paru-debug 2>/dev/null)
        rm -rf -- "${XDG_CACHE_HOME:-$HOME/.cache}/paru"
        ok "paru removed, and its build cache."
        exit 0
        ;;
    "") ;;
    -h|--help) sed -n '3,11p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) die "Unknown option: $1 (try --help)" ;;
esac

section "paru"
if paru_works; then
    ok "already installed: $(paru --version | head -1)"
    exit 0
fi
command -v paru &>/dev/null && warn "paru is installed but doesn't run (built against an older pacman): building it again."

section "What the build needs"
sudo pacman -S --needed --noconfirm base-devel git
if ! command -v cargo &>/dev/null; then
    info "No Rust yet: rustup from pacman."
    sudo pacman -S --needed --noconfirm rustup
fi
if command -v rustup &>/dev/null && ! rustup default &>/dev/null; then
    info "rustup has no toolchain picked: stable."
    rustup default stable
fi
ok "base-devel, git and Rust are there."

section "Building paru from its source"
build=$(mktemp -d)
trap 'rm -rf -- "$build"' EXIT
git clone --depth 1 https://aur.archlinux.org/paru.git "$build/paru"
cd "$build/paru"
# -s: build deps, -i: install the result (sources are checksum-checked)
makepkg -si --noconfirm

paru_works || die "paru was built but doesn't run: see the output above."
ok "$(paru --version | head -1)"
echo
info "Install from the AUR with: paru -S NAME  (it shows the PKGBUILD first: read it)"
info "paru -Syu upgrades the repos and the AUR together; the bar's update button uses it now."
