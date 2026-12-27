#!/usr/bin/env bash
# Virus scan row of the hub dropdown (sec-picker.sh): scan a folder with ClamAV, then handle finds.
#
#   virus-menu.sh               the menu
#   virus-menu.sh --status      one JSON line for the hub row
#   virus-menu.sh scan PATH     (internal) run in the terminal: scan, keep results
#   virus-menu.sh --json        everything the Tools card's Virus scan page shows (read-only)
#   virus-menu.sh scan-start PATH | update | service | install
#                               page buttons that open kitty (scan, freshclam, daily timer, install)
#   virus-menu.sh quarantine FILE | delete FILE | lookup FILE
#                               act on a file from the last scan
#   virus-menu.sh restore DEST | purge DEST
#                               act on a quarantined file; each prints {"ok": bool, "msg": text}
#
# Meant for files passing through (downloads, USB, phone). Each find: look up on
# VirusTotal (only the SHA-256 leaves), quarantine (unreadable, restorable), or delete.

# no -e: bound to clicks (see menu-shim.sh)
set -uo pipefail
MENU_APP="Virus scan"; MENU_ICON="󰒃"
source "${BASH_SOURCE[0]%/*}/../lib/menu-lib.sh"

C="$AUCH_CACHE/virus"; mkdir -p "$C"
Q="${XDG_DATA_HOME:-$HOME/.local/share}/auch/quarantine"
SELF="$HOME/.config/hypr/scripts/security/virus-menu.sh"

have_clam() { command -v clamscan >/dev/null; }
# signatures update via the daily timer (this menu and harden-system.sh enable it) or the freshclam daemon
updating()  { systemctl is-enabled -q clamav-freshclam-once.timer 2>/dev/null || systemctl is-enabled -q clamav-freshclam.service 2>/dev/null; }
SERVICE_CMD="sudo freshclam; sudo systemctl enable --now clamav-freshclam-once.timer && systemctl list-timers clamav-freshclam-once.timer --no-pager"
# Days since the signatures were built, or -1.
sig_days() {
    local dated t
    IFS='/' read -r _ _ dated < <(clamscan --version 2>/dev/null)
    t=$(date -d "$dated" +%s 2>/dev/null) || { echo -1; return; }
    echo $(( ($(date +%s) - t) / 86400 ))
}
threats()   { sed -n 's/: \(.*\) FOUND$/|\1/p' "$C/last.log" 2>/dev/null; }   # "path|signature"

scan() {   # PATH: runs inside the terminal
    local path=$1
    echo "Scanning $path: infected files are listed as they're found."; echo
    clamscan -r -i --stdout "$path" | tee "$C/last.log.tmp"
    mv "$C/last.log.tmp" "$C/last.log"
    printf '%s\t%s\n' "$(date +%s)" "$path" >"$C/last.meta"
    # notify too: long scans finish unseen
    local n
    n=$(threats | grep -c .)
    qs ipc call bar refresh sec >/dev/null 2>&1
    if (( n )); then
        setsid -f "${BASH_SOURCE[0]%/*}/security-menu.sh" alert virus "󰒃  Virus scan: $n found" \
            "In ${path/#$HOME/\~}. Open to look each one up, quarantine or delete it." critical >/dev/null 2>&1
    else
        notify "Clean: ${path/#$HOME/\~}"
    fi
}

status() {
    local when path n days
    if ! have_clam; then
        emit "󰒃" missing "<b>Virus scan</b>
Needs ClamAV: open this row to install it." "needs ClamAV: tap to install"
        return
    fi
    # threats first, then old signatures
    n=$(threats | grep -c .)
    days=$(sig_days)
    if (( n == 0 && days > 14 )); then
        emit "󰒃" warning "<b>Virus scan · signatures $days days old</b>
ClamAV's list of known malware hasn't been updated in $days days, so a scan
misses what came out since. Open Virus scan and press Update daily
(asks the password once)." "signatures $days days old: tap to update"
        return
    fi
    if ! IFS=$'\t' read -r when path 2>/dev/null <"$C/last.meta"; then
        emit "󰒃" none "<b>Virus scan</b>
No scan yet." "no scan yet"
        return
    fi
    n=$(threats | grep -c .)
    if (( n )); then
        emit "󰒃 $n" warning "<b>Virus scan · $n found</b>
In ${path/#$HOME/\~}, $(age $(( $(date +%s) - when )))" "$n threat$( ((n == 1)) || echo s) found in ${path/#$HOME/\~} · $(age $(( $(date +%s) - when )))"
    else
        emit "󰒃" ok "<b>Virus scan · clean</b>
${path/#$HOME/\~}, $(age $(( $(date +%s) - when )))" "clean · ${path/#$HOME/\~} · $(age $(( $(date +%s) - when )))"
    fi
}

start_scan() {   # PATH
    [[ -d $1 || -f $1 ]] || { notify "Not found: $1"; return; }
    # %q keeps a quoted path one argument
    in_terminal "Virus scan" "$(printf '%q scan %q' "$SELF" "$1")"
}

quarantine() {   # FILE
    local dest
    mkdir -p "$Q"; chmod 700 "$Q"
    dest="$Q/$(date +%Y%m%d-%H%M%S)-$(basename "$1")"
    mv -- "$1" "$dest" && chmod 000 "$dest" && printf '%s\t%s\n' "$dest" "$1" >>"$Q/index.tsv" &&
        notify "Quarantined: $(basename "$1")"
}

threat_menu() {   # PATH SIGNATURE
    local i sum
    i=$(printf '%s\n' "󰖟  Look it up on VirusTotal · sends only its SHA-256" "󰀦  Move to quarantine · kept, unreadable, restorable" "󰆴  Delete it" "󰁍  Leave it" |
        pick "Threat" "$(printf '%s' "$2 in ${1/#$HOME/\~}" | esc)") || return
    case $i in
        0) sum=$(sha256sum -- "$1" | cut -d' ' -f1) && xdg-open "https://www.virustotal.com/gui/file/$sum" >/dev/null 2>&1 & ;;
        1) quarantine "$1" ;;
        2) confirm "Delete $(basename "$1" | esc) for good?" && rm -f -- "$1" && notify "Deleted $(basename "$1")" ;;
    esac
}

results() {
    local lines=() rows=() i p s
    mapfile -t lines < <(threats)
    for l in "${lines[@]}"; do IFS='|' read -r p s <<<"$l"; rows+=("$( [[ -e $p ]] && echo 󰀦 || echo 󰄬)  ${p/#$HOME/\~} · $s"); done
    i=$( { echo "󰁍  Back"; if (( ${#rows[@]} )); then printf '%s\n' "${rows[@]}"; fi; } |
         pick "Last scan" "${#rows[@]} found · 󰄬 = already moved or deleted") || return
    (( i == 0 )) && return
    IFS='|' read -r p s <<<"${lines[i-1]}"
    [[ -e $p ]] || { notify "Already gone: $p"; return; }
    threat_menu "$p" "$s"
}

quarantine_menu() {
    local rows=() entries=() i dest orig
    [[ -f $Q/index.tsv ]] && while IFS=$'\t' read -r dest orig; do [[ -e $dest ]] && { entries+=("$dest|$orig"); rows+=("󰀦  ${orig/#$HOME/\~}"); }; done <"$Q/index.tsv"
    (( ${#rows[@]} )) || { notify "Quarantine is empty"; return; }
    i=$(printf '%s\n' "${rows[@]}" | pick "Quarantine" "Pick a file to restore or delete it") || return
    IFS='|' read -r dest orig <<<"${entries[i]}"
    i=$(printf '%s\n' "󰑐  Restore to ${orig/#$HOME/\~}" "󰆴  Delete for good" | pick "Quarantine" "$(basename "$orig" | esc)") || return
    case $i in
        0) if [[ -e $orig ]]; then
               notify "Something is already at ${orig/#$HOME/\~}"
           elif confirm "Put it back? ClamAV flagged it."; then
               restore_to "$dest" "$orig" && notify "Restored ${orig/#$HOME/\~}"
           fi ;;
        1) confirm "Delete it for good?" && rm -f -- "$dest" && notify "Deleted" ;;
    esac
}

menu() {
    local i path when
    if ! have_clam; then
        i=$(printf '%s\n' "󰇚  Install ClamAV · in a terminal (then a ~200 MB signature download)" |
            pick "Virus scan" "Scanning needs ClamAV") || return
        in_terminal "Install ClamAV" "sudo pacman -S --needed clamav && sudo freshclam"; return
    fi
    while :; do
        i=$(printf '%s\n' "󰉍  Scan Downloads" "󰋜  Scan my home folder · slow" "󰉋  Scan a folder…" \
                "󰀦  Last results · $(threats | grep -c .) found ›" "󰒃  Quarantine ›" \
                "󰑐  Update signatures (freshclam)" "󰔟  Keep signatures updated · daily timer" |
            pick "Virus scan" "$(IFS=$'\t' read -r when path 2>/dev/null <"$C/last.meta" && echo "Last scan: ${path/#$HOME/\~}, $(age $(( $(date +%s) - when )))" || echo "No scan yet")") || return
        case $i in
            0) start_scan "$HOME/Downloads"; return ;;
            1) start_scan "$HOME"; return ;;
            2) path=$(ask "Folder" "Full path of a folder or file to scan" "$HOME/") || continue
               start_scan "${path/#\~/$HOME}"; return ;;
            3) results ;;
            4) quarantine_menu ;;
            5) in_terminal "freshclam" "sudo freshclam"; return ;;
            6) in_terminal "Daily signature updates" "$SERVICE_CMD"; return ;;
        esac
    done
}

# ── Tools card page ──
# DEST back to ORIG, readable again; unreadable again if it can't go
restore_to() {
    chmod 600 -- "$1" || return 1
    mv -n -- "$1" "$2" && [[ ! -e $1 ]] && return 0
    chmod 000 -- "$1"
    return 1
}

# Quarantined files that still exist, as "dest<TAB>original" lines.
quarantined() {
    local dest orig
    [[ -f $Q/index.tsv ]] || return 0
    while IFS=$'\t' read -r dest orig; do
        [[ -e $dest ]] && printf '%s\t%s\n' "$dest" "$orig"
    done <"$Q/index.tsv" | awk -F'\t' '!seen[$1]++'
}

# True when PATH was flagged by the last scan (buttons only touch such files).
is_threat() { threats | cut -d'|' -f1 | grep -qxF -- "$1"; }
# True when DEST is a file this menu put in quarantine.
is_quarantined() { quarantined | cut -f1 | grep -qxF -- "$1"; }

json_state() {
    local installed=false version="" sigdate=0 when=0 path="" scanning=false service=false
    local threat_rows quarantine_rows p s d o dated
    if have_clam; then
        installed=true
        # "ClamAV 1.5.4/28149/Sat Oct 10 11:54:04 2026": version, db number, date
        IFS='/' read -r version _ dated < <(clamscan --version 2>/dev/null)
        version=${version#ClamAV }
        sigdate=$(date -d "$dated" +%s 2>/dev/null || echo 0)
    fi
    IFS=$'\t' read -r when path 2>/dev/null <"$C/last.meta" || { when=0; path=""; }
    pgrep -u "$USER" -x clamscan >/dev/null && scanning=true
    updating && service=true
    # moved or deleted finds are marked, not live
    threat_rows=$(threats | while IFS='|' read -r p s; do
        printf '%s\t%s\t%s\n' "$p" "$s" "$([[ -e $p ]] && echo 1 || echo 0)"
    done | jq -R -s -c 'split("\n") | map(select(. != "") | split("\t") | {path: .[0], sig: .[1], exists: (.[2] == "1")})')
    quarantine_rows=$(quarantined | while IFS=$'\t' read -r d o; do
        printf '%s\t%s\t%s\n' "$d" "$o" "$(stat -c %s -- "$d" 2>/dev/null || echo 0)"
    done | jq -R -s -c 'split("\n") | map(select(. != "") | split("\t") | {dest: .[0], orig: .[1], size: (.[2] | tonumber)})')
    jq -cn --argjson installed "$installed" --arg version "$version" --argjson sigdate "$sigdate" \
        --argjson when "${when:-0}" --arg path "$path" --argjson scanning "$scanning" --argjson service "$service" \
        --argjson threats "${threat_rows:-[]}" --argjson quarantine "${quarantine_rows:-[]}" \
        --argjson now "$(date +%s)" --arg home "$HOME" \
        '{installed: $installed, version: $version, sigdate: $sigdate, when: $when, path: $path,
          scanning: $scanning, service: $service, threats: $threats, quarantine: $quarantine,
          now: $now, home: $home}'
}

term_job() {   # TITLE COMMAND: a terminal for the page's long jobs
    reply true "Opened a terminal"
    in_terminal "$1" "$2"
}

case ${1:-} in
    --json)  json_state; exit 0 ;;
    scan-start)
        p=${2:-}
        [[ -d $p || -f $p ]] || { reply false "Not found: $p"; exit 0; }
        have_clam || { reply false "ClamAV is not installed"; exit 0; }
        term_job "Virus scan" "$(printf '%q scan %q' "$SELF" "$p")"; exit 0 ;;
    update)  term_job "freshclam" "sudo freshclam"; exit 0 ;;
    service) term_job "Daily signature updates" "$SERVICE_CMD"; exit 0 ;;
    install) term_job "Install ClamAV" "sudo pacman -S --needed clamav && sudo freshclam"; exit 0 ;;
    quarantine)
        { is_threat "${2:-}" && [[ -e ${2:-} ]]; } || { reply false "Not a file from the last scan"; exit 0; }
        if quarantine "$2"; then reply true "Quarantined"; else reply false "Could not move it"; fi; exit 0 ;;
    delete)
        { is_threat "${2:-}" && [[ -e ${2:-} ]]; } || { reply false "Not a file from the last scan"; exit 0; }
        if rm -f -- "$2"; then reply true "Deleted"; else reply false "Could not delete it"; fi; exit 0 ;;
    lookup)
        { is_threat "${2:-}" && [[ -r ${2:-} ]]; } || { reply false "Cannot read that file"; exit 0; }
        sum=$(sha256sum -- "$2" | cut -d' ' -f1)
        setsid -f xdg-open "https://www.virustotal.com/gui/file/$sum" >/dev/null 2>&1
        reply true "Opened VirusTotal"; exit 0 ;;
    restore)
        is_quarantined "${2:-}" || { reply false "Not in quarantine"; exit 0; }
        orig=$(quarantined | awk -F'\t' -v d="$2" '$1 == d {print $2; exit}')
        [[ -e $orig ]] && { reply false "Something is already at the old place"; exit 0; }
        if restore_to "$2" "$orig"; then reply true "Restored"; else reply false "Could not restore it"; fi; exit 0 ;;
    purge)
        is_quarantined "${2:-}" || { reply false "Not in quarantine"; exit 0; }
        if rm -f -- "$2"; then reply true "Deleted"; else reply false "Could not delete it"; fi; exit 0 ;;
esac

case ${1:-} in
    --status) status ;;
    scan)     scan "${2:?path}" ;;
    *)        menu ;;
esac
