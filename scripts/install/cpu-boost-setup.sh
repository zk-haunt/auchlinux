#!/usr/bin/env bash
# Root side of the stats card's Boost row (off: cooler, quieter, longer on
# battery). power-profiles-daemon turns boost off only in Powersave, so this
# installs a switch of its own:
#   /usr/local/bin/auch-cpu-boost   from scripts/system/: root-owned, writes sysfs
#   /etc/polkit-1/rules.d/50-auchlinux-cpu-boost.rules   from assets/etc/: the
#                                   local, active wheel user runs it via pkexec
# The user side is config/hypr/scripts/system/cpu-boost.sh. Safe to re-run.
#
#   ./scripts/install/cpu-boost-setup.sh            install (as you; asks for sudo)
#   ./scripts/install/cpu-boost-setup.sh --remove   take both out
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
HELPER_SRC="$REPO_DIR/scripts/system/auch-cpu-boost"
RULE_SRC="$REPO_DIR/assets/etc/polkit-1/rules.d/50-auchlinux-cpu-boost.rules"
HELPER=/usr/local/bin/auch-cpu-boost
RULE=/etc/polkit-1/rules.d/50-auchlinux-cpu-boost.rules

if [[ $EUID -eq 0 ]]; then
    echo "Run it as yourself, not root: it asks for sudo." >&2
    exit 1
fi

if [[ ${1:-} == --remove ]]; then
    sudo rm -f "$HELPER" "$RULE"
    echo "Removed $HELPER and $RULE."
    exit 0
fi

if [[ ! -e /sys/devices/system/cpu/cpufreq/boost && ! -e /sys/devices/system/cpu/intel_pstate/no_turbo ]]; then
    echo "No boost switch on this CPU (no cpufreq/boost, no intel_pstate/no_turbo). Nothing to set up."
    exit 0
fi

for f in "$HELPER_SRC" "$RULE_SRC"; do
    [[ -f $f ]] || { echo "Missing $f: run this from a full copy of the repo." >&2; exit 1; }
done

# root-owned: the polkit rule trusts this path, so nobody else may write it
sudo install -Dm755 -o root -g root "$HELPER_SRC" "$HELPER"
sudo install -Dm644 -o root -g root "$RULE_SRC" "$RULE"
echo "Installed $HELPER and $RULE. Polkit picks the rule up by itself."
