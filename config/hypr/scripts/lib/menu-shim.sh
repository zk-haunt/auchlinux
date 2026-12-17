# shellcheck shell=bash
# Sourced, not run: a `rofi` function, so the scripts' `rofi -dmenu` menus are
# drawn by the shell (through qs-dmenu) without changing a line of them. Other
# rofi modes run rofi itself. Exported, so child scripts get it too.
#
# The house rule for these scripts ("see menu-shim.sh"): `set -uo pipefail`,
# not -e. They're bound to keys, and -e breaks the `cmd || fallback` idiom,
# turning a small bug into a dead key.

# Next to this file: the repo's copy when a script runs from the repo.
QS_DMENU="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/qs-dmenu"
export QS_DMENU

rofi() {
    local a
    for a in "$@"; do
        if [[ $a == -dmenu ]]; then
            "$QS_DMENU" "$@"
            return
        fi
    done
    command rofi "$@"
}
export -f rofi
