#!/usr/bin/env bash
# updates.sh: pending pacman, AUR (paru or yay) and Flatpak updates, security
# fixes waiting to be installed, and how long since the last full upgrade. The
# bar's update icon, the Controls tile, the planner's Updates tab and the hub row.
#
#   updates.sh            the menu
#   updates.sh --status   one JSON line for the bar, Controls and the hub
#   updates.sh refresh    re-check now (touches the network)
#   updates.sh upgrade    the full upgrade in a terminal (Super+U, the bar)
#
# Checks are cached (updates an hour, advisories six) and redone at once after
# anything is installed. --status only reads the cache and refreshes in the
# background when it's stale, so nothing waits on a mirror.

# no -e: bound to clicks (see menu-shim.sh)
set -uo pipefail
MENU_APP="Updates"; MENU_ICON="󰚰"
source "${BASH_SOURCE[0]%/*}/../lib/menu-lib.sh"

C="$AUCH_CACHE/updates"; mkdir -p "$C"
STALE_DAYS=7      # yellow when the last full upgrade is older than this
SELF="$HOME/.config/hypr/scripts/system/updates.sh"
AUR=""; for h in paru yay; do command -v "$h" >/dev/null && { AUR=$h; break; }; done
OFFLINE="${XDG_STATE_HOME:-$HOME/.local/state}/auch/offline"   # quick-toggles.sh offline

last_upgrade() {   # epoch of the last "starting full system upgrade"
    local d
    d=$(grep 'starting full system upgrade' /var/log/pacman.log 2>/dev/null | tail -n1 | grep -oE '^\[[^]]+\]' | tr -d '[]')
    [[ -n $d ]] && date -d "$d" +%s 2>/dev/null
}

# installed anything since the last check? (pacman's database, Flatpak's .changed)
changed_since_check() {
    local f
    for f in /var/lib/pacman/local /var/lib/flatpak/.changed "${XDG_DATA_HOME:-$HOME/.local/share}/flatpak/.changed"; do
        [[ $f -nt $C/checked ]] && return 0
    done
    return 1
}

# a failed re-check: the old list minus what is installed now
prune_installed() {
    local -A inst=()
    local name old arrow new v
    [[ -s $C/pacman ]] || return 0
    while read -r name v; do inst[$name]=$v; done < <(pacman -Q $(awk '{ print $1 }' "$C/pacman") 2>/dev/null)
    while read -r name old arrow new; do
        [[ -n ${inst[$name]:-} ]] && (( $(vercmp "${inst[$name]}" "$new") < 0 )) && printf '%s %s %s %s\n' "$name" "$old" "$arrow" "$new"
    done <"$C/pacman" >"$C/pacman.tmp"
    mv "$C/pacman.tmp" "$C/pacman"
}

# a subshell, so the lock goes with it; fails when a forced check can't run
refresh() (
    local rc
    exec 9>"$C/.lock"
    if [[ ${1:-} == force ]]; then flock -w 300 9 || return 1
    else flock -n 9 || return 0; fi            # one refresh at a time
    # offline: no request, only what got installed comes off the list
    if [[ -e $OFFLINE ]]; then
        prune_installed; touch "$C/checked"; return 0
    fi
    # checkupdates: 0 updates, 2 none, else it failed and the old list stays
    timeout 120 checkupdates >"$C/pacman.tmp" 2>/dev/null; rc=$?
    if (( rc == 0 || rc == 2 )); then mv "$C/pacman.tmp" "$C/pacman"; else rm -f "$C/pacman.tmp"; prune_installed; fi
    if [[ -n $AUR ]]; then
        # -Qua: 0 updates, 1 none; anything on stderr is a failed check
        timeout 120 "$AUR" -Qua >"$C/aur.tmp" 2>"$C/aur.err"; rc=$?
        if (( rc <= 1 )) && [[ ! -s $C/aur.err ]]; then mv "$C/aur.tmp" "$C/aur"; else rm -f "$C/aur.tmp"; fi
        rm -f "$C/aur.err"
    else
        rm -f "$C/aur"
    fi
    if command -v flatpak >/dev/null; then
        timeout 120 flatpak remote-ls --updates --columns=application >"$C/flatpak.tmp" 2>/dev/null \
            && mv "$C/flatpak.tmp" "$C/flatpak" || rm -f "$C/flatpak.tmp"
    fi
    # advisories: every six hours, and after anything was installed
    if [[ ${1:-} == force || /var/lib/pacman/local -nt $C/advisories ]] || ! fresh "$C/advisories" 21600; then
        timeout 120 arch-audit -u >"$C/advisories.tmp" 2>/dev/null \
            && mv "$C/advisories.tmp" "$C/advisories" || rm -f "$C/advisories.tmp"
    fi
    touch "$C/checked"
    # the shield's and the bar's counts, now
    "$HOME/.config/hypr/scripts/shell/auch-shell.sh" refresh sec >/dev/null 2>&1 || true
    "$HOME/.config/hypr/scripts/shell/auch-shell.sh" refresh updates >/dev/null 2>&1 || true
)

# pacman (and the AUR through paru or yay), then Flatpak, in a terminal;
# re-checked once it's closed
upgrade() {
    local cmd=""
    # one at a time; the terminal keeps the lock while it's open
    exec 8>"$C/.upgrade"
    flock -n 8 || { notify "An upgrade is already open"; return 0; }
    # informant's pacman hook refuses an upgrade while Arch news is unread
    command -v informant >/dev/null &&
        cmd+="if ! informant check >/dev/null 2>&1; then printf '󰎕 Unread Arch news: read it before upgrading:\\n\\n'; sudo informant read; printf '\\n'; fi; "
    if [[ -n $AUR ]]; then cmd+="if $AUR -Syu; then ok=1; else ok=0; fi; "
    else cmd+="if sudo pacman -Syu; then ok=1; else ok=0; fi; "; fi
    command -v flatpak >/dev/null && cmd+="printf '\\n󰏓 Flatpak\\n'; flatpak update; "
    cmd+="if [ \"\$ok\" = 1 ]; then printf '\\n󰄬 Upgrade finished. Press any key to close...'; "
    cmd+="else printf '\\n󰅙 Package upgrade did NOT complete: see the output above. Press any key to close...'; fi; "
    cmd+="read -n 1"
    kitty --title systemupdate bash -c "$cmd"
    refresh force
}

status() {
    local np nu nf na n le days=0 cls text summary when changed=0
    if changed_since_check; then
        changed=1; setsid -f "$SELF" refresh >/dev/null 2>&1   # the cached counts predate it
    elif ! fresh "$C/checked" 3600; then
        setsid -f "$SELF" refresh >/dev/null 2>&1
    fi
    np=$(count_lines "$C/pacman"); nu=$(count_lines "$C/aur"); nf=$(count_lines "$C/flatpak"); na=$(count_lines "$C/advisories")
    n=$((np + nu + nf))
    le=$(last_upgrade)
    if [[ -n $le ]]; then days=$(( ($(date +%s) - le) / 86400 )); when="upgraded $(age $(( $(date +%s) - le )))"
    else when="no full upgrade logged"; fi

    cls=ok
    (( na )) && cls=warning
    (( days >= STALE_DAYS )) && cls=warning
    (( days >= 30 )) && cls=critical
    text="󰚰"; (( n && ! changed )) && text="󰚰 $n"

    if [[ -f $C/checked ]] && (( ! changed )); then
        summary="$n update$( ((n == 1)) || echo s)"
        (( na )) && summary+=" · $na security fix$( ((na == 1)) || echo es)"
        summary+=" · $when"
    else
        summary="checking… · $when"
    fi
    emit "$text" "$cls" "<b>Updates</b>
$( ((changed)) && echo "Re-checking: something was installed since the last check" || echo "pacman: $np${AUR:+ · AUR: $nu} · Flatpak: $nf · security fixes waiting: $na")
Last full upgrade: $when
Checked: $( [[ -f $C/checked ]] && age $(( $(date +%s) - $(stat -c %Y "$C/checked") )) || echo not yet)" "$summary"
}

menu() {
    local i np nu nf na le checked
    while :; do
        np=$(count_lines "$C/pacman"); nu=$(count_lines "$C/aur"); nf=$(count_lines "$C/flatpak"); na=$(count_lines "$C/advisories")
        le=$(last_upgrade)
        checked=$( [[ -f $C/checked ]] && age $(( $(date +%s) - $(stat -c %Y "$C/checked") )) || echo "not yet")
        i=$(printf '%s\n' \
                "󰚰  Update now · ${AUR:-pacman}, then Flatpak, in a terminal" \
                "󰏗  Pending packages · $np ›" \
                "󰣇  AUR updates · $( [[ -n $AUR ]] && echo "$nu ›" || echo "no paru or yay")" \
                "󰒃  Security fixes waiting · $na ›" \
                "󰏓  Flatpak updates · $nf ›" \
                "󰑐  Check again now" \
                "󰈙  Arch news" |
            pick "Updates" "Last full upgrade: $( [[ -n $le ]] && date -d "@$le" '+%F %H:%M' || echo unknown) · checked $checked") || return
        case $i in
            0) setsid -f "$SELF" upgrade >/dev/null 2>&1
               exit 0 ;;
            1) list_rows "Pending" "pacman updates: name, installed → new" < <(cat "$C/pacman" 2>/dev/null) ;;
            2) [[ -n $AUR ]] && list_rows "AUR" "AUR updates ($AUR): name, installed → new" < <(cat "$C/aur" 2>/dev/null) ;;
            3) list_rows "Security fixes" "Advisories whose fix is already packaged: updating installs it" < <(cat "$C/advisories" 2>/dev/null) ;;
            4) list_rows "Flatpak" "Flatpak apps with an update" < <(cat "$C/flatpak" 2>/dev/null) ;;
            5) if [[ -e $OFFLINE ]]; then notify "Offline mode is on: nothing was checked"; continue; fi
               notify "Checking mirrors${AUR:+, the AUR}, Flatpak and the security tracker…"
               if refresh force; then
                   notify "Done: $(count_lines "$C/pacman") pacman${AUR:+, $(count_lines "$C/aur") AUR}, $(count_lines "$C/flatpak") Flatpak, $(count_lines "$C/advisories") security"
               else
                   notify "Another check is still running: try again in a minute"
               fi ;;
            6) in_pager "Arch news" "informant list 2>/dev/null || echo 'informant is not installed'" ;;
        esac
    done
}

case ${1:-} in
    --status) status ;;
    refresh)  refresh "${2:-}" ;;
    upgrade)  upgrade ;;
    *)        menu ;;
esac
