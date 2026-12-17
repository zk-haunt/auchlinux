#!/usr/bin/env bash
# update.sh: bring an installed desktop up to the repo: get the newest repo
# (--pull), apply it (apply-config.sh), then run each new fix-up in
# scripts/migrations/ once, in order (recorded in ~/.local/state/auch/migrations).
#
#   update.sh              apply what's here, run new migrations
#   update.sh --pull       first get the newest repo (fast-forward only)
#   update.sh --status     migrations not run yet
#   update.sh --list       every migration, and which ran
#   update.sh --mark-done  record all as run, running none (a fresh install)
#
# A migration runs as you and must be safe to run twice; a failing one stops
# the rest. The shell restarts at the end if it was running, never while locked.
set -uo pipefail

REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
MIGRATIONS="$REPO/scripts/migrations"
STATE="${XDG_STATE_HOME:-$HOME/.local/state}/auch/migrations"
mkdir -p "$(dirname "$STATE")"
touch "$STATE"

all() { find "$MIGRATIONS" -maxdepth 1 -name '[0-9][0-9][0-9]-*.sh' -printf '%f\n' 2> /dev/null | sort; }
done_() { grep -qxF "$1" "$STATE"; }
pending() { all | while IFS= read -r m; do done_ "$m" || echo "$m"; done; }

pull() {
    command -v git > /dev/null && [[ -d $REPO/.git ]] || { echo "update: not a checkout I can update; applying what's here"; return 0; }
    if [[ -n $(git -C "$REPO" status --porcelain --untracked-files=no) ]]; then
        echo "update: the repo has changes of yours: not pulling (apply only)." >&2
        return 0
    fi
    git -C "$REPO" pull --ff-only || { echo "update: couldn't fast-forward: left as it is." >&2; return 1; }
}

migrate() {
    local m n=0
    while IFS= read -r m; do
        echo "==> migration $m"
        if REPO="$REPO" bash "$MIGRATIONS/$m"; then
            echo "$m" >> "$STATE"
            n=$((n + 1))
        else
            echo "update: migration $m failed: the rest wait. Fix it and run update.sh again." >&2
            return 1
        fi
    done < <(pending)
    ((n)) && echo "update: $n migration(s) run." || echo "update: no migrations waiting."
}

restart_shell() {
    systemctl --user is-active --quiet quickshell.service || return 0
    local st
    st=$(qs -c auch ipc call lock status 2> /dev/null)
    if [[ $st == locked ]] || pgrep -x hyprlock > /dev/null || [[ $(cat "${XDG_RUNTIME_DIR:-/tmp}/auch-lock.state" 2> /dev/null) == locked ]]; then
        echo "update: the screen is locked: restart the shell later (auch-shell.sh restart)."
        return 0
    fi
    "$HOME/.config/hypr/scripts/shell/auch-shell.sh" restart || true
    echo "update: shell restarted."
}

case ${1:-} in
    --status)
        p=$(pending)
        [[ -n $p ]] && { echo "Migrations waiting:"; sed 's/^/  /' <<< "$p"; } || echo "No migrations waiting."
        ;;
    --list)
        all | while IFS= read -r m; do printf '  %s %s\n' "$(done_ "$m" && echo '✓' || echo '·')" "$m"; done
        ;;
    --mark-done)
        all | while IFS= read -r m; do done_ "$m" || echo "$m" >> "$STATE"; done
        echo "update: every migration recorded as run."
        ;;
    --pull | "")
        [[ ${1:-} == --pull ]] && { pull || exit 1; }
        "$REPO/scripts/install/apply-config.sh" || { echo "update: apply-config.sh failed: migrations not run." >&2; exit 1; }
        migrate || exit 1
        restart_shell
        ;;
    -h | --help) sed -n '2,/^set /p' "$0" | grep '^#' | sed 's/^# \{0,1\}//' ;;
    *) sed -n '2,/^set /p' "$0" | grep '^#' | sed 's/^# \{0,1\}//' >&2; exit 2 ;;
esac
