#!/usr/bin/env bash
# Security menu: the log viewer and popups behind the AppArmor and Logs
# tiles of the bar's tool hub (config/quickshell/cards/ToolHub.qml).
#
#   security-menu.sh [logs]                  the log viewer menu
#   security-menu.sh firewall | apparmor     that popup
#   security-menu.sh --status logs|firewall|apparmor
#                                            one JSON line for the tool hub
#   security-menu.sh --json apparmor|logs|firewall
#                                            everything that tool's page in the
#                                            Tools card shows, one JSON line
#   security-menu.sh fw VERB [ARGS]          the Firewall page's buttons (changes
#                                            ufw through pkexec), one JSON line:
#                                            enable | disable | reload |
#                                            logging off|low|medium |
#                                            allow PORT tcp|udp|both FROM [COMMENT] |
#                                            delete ACTION PORT tcp|udp|any|both FROM
#   security-menu.sh term KIND [ARG]         open a log in a terminal, print
#                                            {"ok":true} (the page's buttons)
#   security-menu.sh seen apparmor           AppArmor's reports so far are seen:
#                                            the bar stops counting them
#   security-menu.sh alert PAGE TITLE BODY [URGENCY]
#                                            a notification whose Open shows
#                                            that page of the tools card
#                                            (services/SecurityWatch.qml)
#
# Everything runs as you and reads only what needs no password: the journal,
# /etc/ufw, /proc and /sys. Only `fw` changes anything, and it asks for the
# password through polkit (pkexec). Root-only views (the audit log, AppArmor's
# loaded rules, ufw's live rules) open in a terminal that asks for sudo there.

# no -e: bound to clicks (see menu-shim.sh)
set -uo pipefail

# the menus are drawn by the shell (menu-shim.sh)
source "$(dirname -- "${BASH_SOURCE[0]}")/../lib/menu-shim.sh"

# Error lines every boot of this laptop logs that mean nothing: the firmware's
# ACPI bugs, the kernel noting this AMD CPU has no Intel TDX, gnome-keyring's
# PAM hook, the Wi-Fi driver's multicast notice, the watchdog line at
# shutdown, and the two lines a sudo prompt logs when it's closed unanswered
# (a wrong password logs "authentication failure", which the failed sign-ins
# count). The log viewer still lists them; they don't count on the bar.
# Extended regex: add to it as needed.
NOISE='ACPI (BIOS )?Error|virt/tdx: TDX not supported|gkr-pam: unable to locate daemon control file|multicast RX registrations are not supported|watchdog did not stop|pam_unix\(sudo:auth\): (conversation failed|auth could not identify password)'

# Keys of the watches in assets/etc/audit/rules.d/50-auchlinux.rules.
AUDIT_KEYS=(identity sudoers preload systemd-units pacman-hooks modules)

# Where AppArmor's reports are. Once auditd runs (a second after boot), the
# kernel hands them to it alone: they go to the root-only audit log and no
# longer to the kernel log. journald keeps its own copy of the audit records
# when its audit socket is on (harden-system.sh), so both are read; the two
# only overlap at boot, before auditd starts, and the reader drops the copies.
AA_SOURCES=(_TRANSPORT=kernel _TRANSPORT=audit)
AA_REPORTS='apparmor="(DENIED|ALLOWED|KILLED)"'
# When the reports were last looked at (the AppArmor page, its menu, the
# notification's Open): only newer ones count on the bar.
AA_SEEN="${XDG_STATE_HOME:-$HOME/.local/state}/auch/apparmor-seen"

# ── helpers ─────────────────────────────────────────────────────────────────
j()      { journalctl -q --no-pager "$@" 2>/dev/null; }
# "Oct 09 20:02:39 gf kernel: msg" -> "Oct 09 20:02:39  kernel: msg"
tidy()   { sed -E '/^-- /d; s/^([A-Z][a-z]{2} +[0-9]+ [0-9:]{8}) [^ ]+ /\1  /'; }
esc()    { sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g'; }   # Pango
notify() { notify-send -a "Security" -u low -t 1500 "󰒃  Security" "$1"; }
# "summary": the line the tool hub (and sec-picker.sh) shows under the name.
emit()   { jq -cn --arg text "$1" --arg class "$2" --arg tooltip "$3" --arg summary "${4:-}" \
               '{text: $text, class: $class, alt: $class, tooltip: $tooltip, summary: $summary}'; }

# pick PROMPT MESSAGE: rows on stdin; prints the index of the chosen row, or
# nothing (and fails) on Esc.
pick() { rofi -dmenu -i -no-custom -format i -p "$1" -mesg "$2"; }

# in_terminal TITLE COMMAND: run COMMAND (bash) in a new kitty, close the menu.
# Output goes through `less` without -F, so a short result doesn't flash shut.
# Anything needing root runs `sudo -v` first, so the password prompt doesn't
# fight `less` for the terminal.
in_terminal() {
    setsid -f kitty --title "$1" bash -c "$2" >/dev/null 2>&1
    exit 0
}

# ── data ────────────────────────────────────────────────────────────────────
count_errors() {   # BOOT-OFFSET -> "NEW NOISE"
    local lines all new
    lines=$(j -b "${1:-0}" -p err -o cat)
    [[ -z $lines ]] && { echo "0 0"; return; }
    all=$(printf '%s\n' "$lines" | wc -l)
    new=$(printf '%s\n' "$lines" | grep -cvE "$NOISE")
    echo "$new $((all - new))"
}

failed_units() {
    systemctl --failed --no-legend --plain 2>/dev/null | awk '{print $1}'
    systemctl --user --failed --no-legend --plain 2>/dev/null | awk '{print $1 " (user)"}'
}

# pam_unix logs one "authentication failure" per wrong password: sudo, the
# lock screen, the login screen. Facility 10 (authpriv) first, so the journal
# can use its index instead of grepping a week of everything.
auth_failures() { j SYSLOG_FACILITY=10 --since -7d -g 'authentication failure' "$@"; }

ufw_on() { grep -qx 'ENABLED=yes' /etc/ufw/ufw.conf 2>/dev/null && systemctl is-active -q ufw; }
ufw_policy() { sed -n 's/^DEFAULT_INPUT_POLICY="\(.*\)"/\1/p' /etc/default/ufw 2>/dev/null; }
# "53317/tcp" per allow rule: from ufw's own rule files, which are world-readable.
ufw_allowed() {
    sed -nE 's#^\#\#\# tuple \#\#\# (allow|limit) (tcp|udp|any) ([^ ]+) .* in(_[^ ]+)?$#\3/\2#p' \
        /etc/ufw/user.rules /etc/ufw/user6.rules 2>/dev/null | sort -u
}

# "PROTO ADDRESS:PORT PROCESS" for every socket reachable from the network,
# i.e. not bound to loopback. The process name shows for your own programs only.
listeners() {
    ss -tulnpH 2>/dev/null | awk '{
        addr = $5
        if (addr ~ /^(127\.|\[::1\]|\[::ffff:127\.)/ || addr ~ /%lo:/) next
        proc = "-"
        if (match($0, /users:\(\("[^"]+"/)) proc = substr($0, RSTART + 9, RLENGTH - 10)
        print $1, addr, proc
    }' | sort -u
}

# open_port PROTO PORT: 0 if a ufw allow rule lets it in from the network.
open_port() {
    local rule
    while IFS= read -r rule; do
        [[ $rule == "$2/$1" || $rule == "$2/any" || $rule == "any/any" || $rule == "any/$1" ]] && return 0
    done < <(ufw_allowed)
    return 1
}

aa_on()       { [[ $(cat /sys/module/apparmor/parameters/enabled 2>/dev/null) == Y ]]; }
aa_loaded()   { systemctl is-active -q apparmor; }
# The live mode (/sys/module/apparmor/parameters/mode) is root-only, so this
# reads what the boot line set. A later `printf complain | sudo tee …` isn't seen.
aa_bootmode() { grep -qw 'apparmor.mode=complain' /proc/cmdline && echo complain || echo enforce; }
# True when AppArmor's reports can't be read without a password: auditd takes
# them and journald isn't copying the audit records.
aa_blind() { systemctl is-active -q auditd && ! systemctl is-active -q systemd-journald-audit.socket; }
# How many reports came since they were last looked at, this boot.
aa_new() {
    local since=0
    [[ -r $AA_SEEN ]] && read -r since <"$AA_SEEN"
    [[ $since =~ ^[0-9]+$ ]] || since=0
    j -b "${AA_SOURCES[@]}" --since "@$((since + 1))" -g "$AA_REPORTS" -o cat | wc -l
}
aa_seen() { mkdir -p "${AA_SEEN%/*}" && date +%s >"$AA_SEEN"; }
aa_programs() {   # "LABEL  COMMAND  (pid N)" for every process a rule is attached to
    local pid label
    while read -r pid label; do
        [[ $label == unconfined ]] && continue
        printf '%s  %s  (pid %s)\n' "$label" "$(cat "/proc/$pid/comm" 2>/dev/null)" "$pid"
    done < <(ps -eo pid=,label=)
}

# ── Status ─────────────────────────────────────────────────────────────────
status_logs() {
    local new noise failed=() fails latest tip text cls summary
    read -r new noise < <(count_errors 0)
    mapfile -t failed < <(failed_units)
    fails=$(auth_failures -o cat | wc -l)
    latest=$(j -b -p err -r -n 200 -o short | tidy | grep -vE "$NOISE" | head -n 5 | cut -c1-90 | esc)

    text="󰺮"; cls=ok
    (( new )) && { text="󱪗 $new"; cls=warning; }
    (( ${#failed[@]} )) && { [[ $text == "󰺮" ]] && text="󱪗"; cls=critical; }

    tip="<b>Logs · this boot</b>
Errors: $new new, $noise known noise
Failed services: $( (( ${#failed[@]} )) && printf '%s ' "${failed[@]}" || echo none)
Failed sign-ins, last 7 days: $fails"
    [[ -n $latest ]] && tip+="

<b>Latest errors</b>
$latest"
    tip+="

<i>Click: log viewer · Right-click: errors in a terminal</i>"
    if (( ${#failed[@]} )); then summary="${#failed[@]} failed service$( (( ${#failed[@]} > 1 )) && echo s)"
    elif (( new )); then summary="$new new error$( (( new > 1 )) && echo s) this boot"
    else summary="nothing new this boot"; fi
    emit "$text" "$cls" "$tip" "$summary"
}

status_firewall() {
    local allowed lst=() l proto addr proc n_open=0 tip
    allowed=$(ufw_allowed | paste -sd, - | sed 's/,/, /g')
    mapfile -t lst < <(listeners)
    for l in "${lst[@]}"; do
        read -r proto addr proc <<<"$l"
        open_port "$proto" "${addr##*:}" && n_open=$((n_open + 1))
    done
    if ufw_on; then
        tip="<b>Firewall · on</b> (ufw)
Incoming: blocked unless allowed ($(ufw_policy))
Allowed in: ${allowed:-nothing}
Listening on the network: ${#lst[@]}, open through the firewall: $n_open

<i>Click: ports and connections</i>"
        emit "󱨑" ok "$tip" "on · $( (( n_open )) && echo "$n_open open to the network" || echo "nothing open to the network")"
    else
        tip="<b>Firewall · OFF</b>
ufw isn't enabled: everything listening is reachable.
Turn it back on: sudo ufw enable

<i>Click: ports and connections</i>"
        emit "󰦞" critical "$tip" "OFF: everything listening is reachable"
    fi
}

status_apparmor() {
    local n mode tip new summary
    n=$(ps -eo label= | grep -cE '\((enforce|complain|kill)\)$')
    if ! aa_on; then
        emit "󰦞" off "<b>AppArmor · off</b>
Not switched on in this boot. The \"AppArmor test\" boot entry turns it on:
make it the default in /boot/loader/loader.conf so every boot does.

<i>Click: details</i>" "off this boot"
        return
    fi
    if ! aa_loaded; then
        emit "󰞀" idle "<b>AppArmor · on, no rules loaded</b>
apparmor.service isn't running, so nothing is checked.

<i>Click: details</i>" "on, no rules loaded"
        return
    fi
    mode=$(aa_bootmode)
    new=$(aa_new)
    if (( new > 0 )); then
        if [[ $mode == complain ]]; then
            tip="<b>AppArmor · $new new report$( ((new == 1)) || echo s)</b>
A rule would have blocked something (log-only: nothing was blocked)."
            summary="$new would-block report$( ((new == 1)) || echo s) since you last looked"
        else
            tip="<b>AppArmor · $new new report$( ((new == 1)) || echo s)</b>
A rule blocked something."
            summary="blocked something $new time$( ((new == 1)) || echo s) since you last looked"
        fi
        emit "󰞀 $new" warning "$tip
Open the AppArmor page to see what, and the count resets.

<i>Click: details</i>" "$summary"
        return
    fi
    if [[ $mode == complain ]]; then
        tip="<b>AppArmor · log-only</b> (complain)
Rules are loaded and log what they would block; nothing is blocked."
        emit "󰞀" complain "$tip
Programs under a blocking/logging rule now: $n
<small>Mode as set at boot.</small>

<i>Click: details</i>" "log-only: rules log, nothing is blocked"
    else
        tip="<b>AppArmor · enforcing</b>
Rules are loaded and block what they don't allow."
        emit "󰕥" enforce "$tip
Programs under a blocking/logging rule now: $n
<small>Mode as set at boot: a later switch via /sys isn't visible here.</small>

<i>Click: details</i>" "enforcing"
    fi
}

# ── views ───────────────────────────────────────────────────────────────────
# detail LINE: the full entry, with Copy.
detail() {
    local i
    i=$(printf '%s\n' "󰆏  Copy" "󰁍  Back" | pick "Entry" "$(printf '%s' "$1" | esc)") || return
    [[ $i == 0 ]] && { printf '%s' "$1" | wl-copy; notify "Copied to the clipboard"; }
}

# show_rows TITLE TERMINAL-COMMAND: rows on stdin, newest first. Feed it with
# `< <(…)`, never a pipe: a pipe runs it in a subshell, where in_terminal's
# `exit` only ends the subshell and the menu pops back up.
show_rows() {
    local title=$1 tcmd=$2 rows=() i
    mapfile -t rows
    while :; do
        i=$( { printf '%s\n' "󰏌  Open the full log in a terminal" "󰁍  Back"
               if (( ${#rows[@]} )); then printf '%s\n' "${rows[@]}"; fi; } |
             pick "$title" "${#rows[@]} entries, newest first: pick one to read it whole") || return
        case $i in
            0) in_terminal "$title" "$tcmd" ;;
            1) return ;;
            *) detail "${rows[i-2]}" ;;
        esac
    done
}

view_journal() {   # TITLE JOURNALCTL-ARGS...
    local title=$1; shift
    show_rows "$title" "journalctl $(printf '%q ' "$@")--no-pager -o short | less -R +G" \
        < <(j "$@" -r -n 500 -o short | tidy)
}

view_failed() {
    local rows=() i unit cmd
    mapfile -t rows < <(failed_units)
    i=$( { printf '%s\n' "󰁍  Back"; if (( ${#rows[@]} )); then printf '%s\n' "${rows[@]}"; fi; } |
         pick "Failed services" "${#rows[@]} failed: pick one to open its status and log") || return
    (( i == 0 )) && return
    unit=${rows[i-1]}
    if [[ $unit == *" (user)" ]]; then
        unit=${unit% (user)}
        cmd="{ systemctl --user status $(printf %q "$unit") --no-pager -l; echo; journalctl --user -b -u $(printf %q "$unit") --no-pager; } 2>&1 | less -R"
    else
        cmd="{ systemctl status $(printf %q "$unit") --no-pager -l; echo; journalctl -b -u $(printf %q "$unit") --no-pager; } 2>&1 | less -R"
    fi
    in_terminal "$unit" "$cmd"
}

view_signins() {
    show_rows "Sign-ins" "last -F | less -R" \
        < <(last -n 50 2>/dev/null | sed '/^$/d; /^wtmp begins/d')
}

menu_audit() {
    local i rows=("󰁍  Back" "󰦝  Summary: events per watch")
    local k; for k in "${AUDIT_KEYS[@]}"; do rows+=("󰈈  $k"); done
    i=$(printf '%s\n' "${rows[@]}" |
        pick "Audit" "Changes to the files auditd watches. Opens a terminal: asks for your password.") || return
    case $i in
        0) return ;;
        1) in_terminal "Audit summary" "sudo -v && sudo aureport --key --summary -i 2>&1 | less -R" ;;
        *) k=${AUDIT_KEYS[i-2]}
           in_terminal "Audit: $k" "sudo -v && sudo ausearch -i -k $k 2>&1 | less -R +G" ;;
    esac
}

menu_apparmor() {
    local i state n mesg
    n=$(aa_programs | grep -cE '\((enforce|complain|kill)\)')
    if ! aa_on; then state="off in this boot"
    elif ! aa_loaded; then state="on, no rules loaded"
    else state="on, rules loaded · mode at boot: $(aa_bootmode)"; fi
    mesg="AppArmor: $state"
    while :; do
        i=$(printf '%s\n' "󰁍  Back" \
                "󰈈  Programs a rule is attached to · $n blocking/logging" \
                "󰒘  Events: would-block (ALLOWED) and blocked (DENIED) · asks password" \
                "󰦝  Loaded rules (aa-status) · asks password" |
            pick "AppArmor" "$mesg") || return
        case $i in
            0) return ;;
            1) show_rows "AppArmor programs" "ps -eo pid,label,comm | grep -v ' unconfined ' | less -R" \
                   < <(aa_programs | sort) ;;
            2) aa_seen
               in_terminal "AppArmor events" \
                 'sudo -v && { sudo ausearch -m AVC -i 2>/dev/null | grep -E "apparmor=\"?(DENIED|ALLOWED)" || echo "No AppArmor events: nothing would have been blocked."; } | less -R +G' ;;
            3) in_terminal "AppArmor rules" "sudo -v && sudo aa-status 2>&1 | less -R" ;;
        esac
    done
}

menu_firewall() {
    local i rows=() lst=() l proto addr proc where mesg conns
    mapfile -t lst < <(listeners)
    for l in "${lst[@]}"; do
        read -r proto addr proc <<<"$l"
        if open_port "$proto" "${addr##*:}"; then where="OPEN to the network"; else where="blocked by the firewall"; fi
        rows+=("$(printf '%-4s %-22s %-16s %s' "$proto" "$addr" "$proc" "$where")")
    done
    conns=$(ss -tunH state established 2>/dev/null | grep -cvE '(127\.0\.0\.|\[::1\])')
    if ufw_on; then mesg="Firewall on · incoming $(ufw_policy) unless allowed · allowed in: $(ufw_allowed | paste -sd' ' -)"
    else mesg="<b>Firewall OFF</b>: everything listening below is reachable"; fi
    while :; do
        i=$( { printf '%s\n' "󰁍  Back" "󰌘  Active connections · $conns" "󰏌  Full ufw status · asks password"
               if (( ${#rows[@]} )); then printf '%s\n' "${rows[@]}"; fi; } |
             pick "Firewall" "$mesg") || return
        case $i in
            0) return ;;
            1) show_rows "Connections" "ss -tunp state established | less -R" \
                   < <(ss -tunpH state established 2>/dev/null | grep -vE '(127\.0\.0\.|\[::1\])' |
                       awk '{ proc = "-"; if (match($0, /users:\(\("[^"]+"/)) proc = substr($0, RSTART + 9, RLENGTH - 10)
                              printf "%-4s %-26s → %-26s %s\n", $1, $4, $5, proc }') ;;
            2) in_terminal "ufw status" "sudo -v && sudo ufw status verbose 2>&1 | less -R" ;;
            *) detail "${rows[i-3]}" ;;
        esac
    done
}

menu_logs() {
    local i new noise pnew pnoise nfailed nkern nfails
    while :; do
        read -r new noise < <(count_errors 0)
        read -r pnew pnoise < <(count_errors -1)
        nfailed=$(failed_units | wc -l)
        nkern=$(j -b -k -p warning -o cat | wc -l)
        nfails=$(auth_failures -o cat | wc -l)
        i=$(printf '%s\n' \
                "󰀨  Errors this boot · $new new, $noise known noise" \
                "󰅙  Failed services · $nfailed" \
                "󰘚  Kernel warnings this boot · $nkern" \
                "󰋚  Errors in the previous boot · $pnew new, $pnoise known noise" \
                "󰍂  Sign-ins" \
                "󰣮  Failed sign-ins, last 7 days · $nfails" \
                "󰒘  AppArmor ›" \
                "󰦝  Audit: watched files ›" \
                "󱨑  Firewall and open ports ›" |
            pick "Logs" "Read-only. Entries needing a password open in a terminal.") || return
        case $i in
            0) view_journal "Errors this boot" -b -p err ;;
            1) view_failed ;;
            2) view_journal "Kernel warnings" -b -k -p warning ;;
            3) view_journal "Errors, previous boot" -b -1 -p err ;;
            4) view_signins ;;
            5) view_journal "Failed sign-ins" SYSLOG_FACILITY=10 --since -7d -g "authentication failure" ;;
            6) menu_apparmor ;;
            7) menu_audit ;;
            8) menu_firewall ;;
        esac
    done
}

# ── JSON for the Tools card's pages ─────────────────────────────────────────
# These are read-only and need no password. The page asks every few seconds
# while it shows, so they stay to a few journal and /proc reads.

# The journal's AppArmor lines this boot as one JSON array, newest first:
# kind (DENIED, ALLOWED, AUDIT), time in seconds, profile, operation, the
# thing touched, and the program. Rule loads at boot (STATUS) are not events.
aa_events() {
    { j -b "${AA_SOURCES[@]}" -g 'apparmor="(DENIED|ALLOWED|AUDIT|KILLED)"' -o json -r -n 200; true; } | jq -cs '
        map(select(.MESSAGE | type == "string")
            | . as $e
            | ($e.MESSAGE) as $m
            | {t: (($e.__REALTIME_TIMESTAMP | tonumber) / 1000000 | floor),
               # the audit serial: the same report seen twice at boot
               id: ($e._AUDIT_ID // ($m | (capture("audit\\([0-9.]+:(?<i>[0-9]+)\\)") // {i: ""}).i)),
               kind: ($m | capture("apparmor=\"(?<k>[A-Z]+)\"").k),
               profile: ($m | (capture("profile=\"(?<v>[^\"]*)\"") // {v: ""}).v),
               op: ($m | (capture("operation=\"(?<v>[^\"]*)\"") // {v: ""}).v),
               name: ($m | (capture(" name=\"(?<v>[^\"]*)\"") // {v: ""}).v),
               comm: ($m | (capture("comm=\"(?<v>[^\"]*)\"") // {v: ""}).v)}
            | select(.kind != "STATUS"))
        | (map(select(.id == "")) + (map(select(.id != "")) | unique_by(.id)))
        | sort_by(-.t) | map(del(.id))' 2>/dev/null
}

json_apparmor() {
    local on=false loaded=false blind=false mode=enforce files loads progs events
    aa_on && on=true
    aa_loaded && loaded=true
    aa_blind && blind=true
    mode=$(aa_bootmode)
    files=$(find /etc/apparmor.d -maxdepth 1 -type f 2>/dev/null | wc -l)
    # Profiles the boot loaded: each logs a profile_load line.
    loads=$(j -b "${AA_SOURCES[@]}" -g 'operation="profile_load"' -o cat | grep -o ' name="[^"]*"' | sort -u | wc -l)
    # Programs a rule is attached to now: "LABEL (mode)" from ps.
    progs=$(ps -eo pid=,label=,comm= | awk '
        match($0, /\((enforce|complain|kill)\)/) {
            m = substr($0, RSTART + 1, RLENGTH - 2)
            pid = $1; label = $2; comm = $NF
            print pid "\t" label "\t" m "\t" comm }' |
        jq -Rcs 'split("\n") | map(select(. != "") | split("\t")
                 | {pid: .[0], profile: .[1], mode: .[2], comm: .[3]})')
    events=$(aa_events)
    jq -cn --argjson on "$on" --argjson loaded "$loaded" --arg mode "$mode" \
        --argjson files "${files:-0}" --argjson loads "${loads:-0}" \
        --argjson progs "${progs:-[]}" --argjson events "${events:-[]}" --argjson blind "$blind" '
        {on: $on, loaded: $loaded, blind: $blind, mode: $mode, profileFiles: $files, loadedThisBoot: $loads,
         programs: $progs,
         enforcing: ($progs | map(select(.mode == "enforce")) | length),
         complaining: ($progs | map(select(.mode == "complain")) | length),
         events: $events,
         denied: ($events | map(select(.kind == "DENIED")) | length),
         allowed: ($events | map(select(.kind == "ALLOWED")) | length)}'
}

json_logs() {
    local new noise pnew pnoise failed kern fails errs nonoise
    read -r new noise < <(count_errors 0)
    read -r pnew pnoise < <(count_errors -1)
    failed=$(failed_units | jq -Rcs 'split("\n") | map(select(. != ""))')
    kern=$(j -b -k -p warning -o cat | wc -l)
    fails=$(auth_failures -o cat | wc -l)
    # Errors this boot, newest first, each marked when it matches the noise list.
    errs=$({ j -b -p err -r -n 300 -o json; true; } | jq -cs --arg noise "$NOISE" '
        map(select(.MESSAGE | type == "string")
            | {t: ((.__REALTIME_TIMESTAMP | tonumber) / 1000000 | floor),
               unit: ((._SYSTEMD_UNIT // .SYSLOG_IDENTIFIER // "kernel") | sub("\\.service$"; "")),
               prio: (.PRIORITY | tonumber),
               msg: .MESSAGE,
               noise: (.MESSAGE | test($noise))})' 2>/dev/null)
    jq -cn --argjson new "${new:-0}" --argjson noise "${noise:-0}" \
        --argjson pnew "${pnew:-0}" --argjson pnoise "${pnoise:-0}" \
        --argjson failed "${failed:-[]}" --argjson kernel "${kern:-0}" \
        --argjson signins "${fails:-0}" --argjson errors "${errs:-[]}" '
        {new: $new, noise: $noise, prevNew: $pnew, prevNoise: $pnoise,
         failed: $failed, kernel: $kernel, failedSignins: $signins, errors: $errors,
         byUnit: ($errors | map(select(.noise | not)) | group_by(.unit)
                  | map({unit: .[0].unit, count: length, last: (map(.t) | max)})
                  | sort_by(-.count))}'
}

# ── The Firewall page ───────────────────────────────────────────────────────
# ufw's rules as one JSON array, from its world-readable rule files. A rule
# kept for IPv4 and IPv6 is one entry, and a tcp and a udp rule that differ in
# nothing else are one entry with proto "tcp+udp". "simple" says the page can
# remove it with a plain command (any destination, no interface, one port or
# a range); the others are left to a terminal.
fw_rules() {
    { sed -n 's/^### tuple ### /4 /p' /etc/ufw/user.rules 2>/dev/null
      sed -n 's/^### tuple ### /6 /p' /etc/ufw/user6.rules 2>/dev/null; true; } | jq -Rcs '
        def hexd: [scan("..") | ascii_downcase | explode
                   | map(if . >= 97 then . - 87 else . - 48 end) | .[0] * 16 + .[1]
                   | select(. >= 32 and . < 127)] | implode;
        def anyaddr: . == "0.0.0.0/0" or . == "::/0";
        split("\n") | map(select(. != "")
            | capture("^(?<fam>[46]) (?<body>.*?)( comment=(?<hex>[0-9a-fA-F]*))?$")
            | (.body | split(" ")) as $f
            | {fam, action: $f[0], proto: $f[1], port: $f[2],
               to: (($f[3] // "") | if anyaddr then "any" else . end),
               sport: $f[4],
               from: (($f[5] // "") | if anyaddr then "any" else . end),
               dir: ($f[6] // ""), n: ($f | length),
               comment: ((.hex // "") | hexd)})
        | map(. + {simple: (.n == 7 and .dir == "in" and .to == "any" and .sport == "any"
                            and (.action | IN("allow", "deny", "reject", "limit"))
                            and (.port | test("^[0-9]+(:[0-9]+)?$")))})
        | group_by([.action, .proto, .port, .from, .to, .dir, .comment])
        | map(.[0] + {v4: any(.[]; .fam == "4"), v6: any(.[]; .fam == "6")} | del(.fam, .n, .sport))
        | group_by([.action, .port, .from, .to, .dir, .comment, .simple])
        | map(if length == 2 and (map(.proto) | sort) == ["tcp", "udp"]
              then .[0] + {proto: "tcp+udp", v4: any(.[]; .v4), v6: any(.[]; .v6)}
              else .[] end)
        | sort_by([(.port | split(":")[0] | tonumber? // 0), .proto])' 2>/dev/null
}

# Every socket reachable from the network as a JSON array, once per
# protocol, port and program: proto, addr (the first one seen), port, proc.
fw_listeners() {
    ss -tulnpH 2>/dev/null | awk '{
        addr = $5
        if (addr ~ /^(127\.|\[::1\]|\[::ffff:127\.)/ || addr ~ /%lo:/) next
        port = addr; sub(/^.*:/, "", port)
        host = addr; sub(/:[0-9]+$/, "", host); sub(/%[^:]*$/, "", host)
        proc = ""
        if (match($0, /users:\(\("[^"]+"/)) proc = substr($0, RSTART + 9, RLENGTH - 10)
        print $1 "\t" host "\t" port "\t" proc
    }' | jq -Rcs 'split("\n") | map(select(. != "") | split("\t")
            | {proto: .[0], addr: .[1], port: (.[2] | tonumber), proc: .[3]})
        | group_by([.proto, .port, .proc]) | map(.[0])
        | group_by([.proto, .port]) | map(if any(.[]; .proc != "") then map(select(.proc != "")) else . end) | add // []
        | sort_by([.port, .proto])'
}

# Connections that leave the machine (not to loopback), one per line.
fw_connections() {
    ss -tunpH state established 2>/dev/null | awk '{
        peer = $5
        if (peer ~ /^(127\.|\[::1\]|\[::ffff:127\.)/) next
        port = peer; sub(/^.*:/, "", port)
        host = peer; sub(/:[0-9]+$/, "", host); sub(/%[^:]*$/, "", host); gsub(/[][]/, "", host)
        proc = ""
        if (match($0, /users:\(\("[^"]+"/)) proc = substr($0, RSTART + 9, RLENGTH - 10)
        print $1 "\t" host "\t" port "\t" proc
    }' | jq -Rcs 'split("\n") | map(select(. != "") | split("\t")
            | {proto: .[0], remote: .[1], port: (.[2] | tonumber), proc: .[3]})
        | unique_by([.proto, .remote, .port, .proc]) | sort_by([.proc, .remote])'
}

# What the firewall dropped this boot, from the kernel log (ufw logs
# "[UFW BLOCK]" lines when logging is on). "readable" is false when the
# journal won't show kernel lines to this user.
fw_blocked() {
    local readable=false level=$1
    j -b -k -n 1 -o cat | grep -q . && readable=true
    { j -b -k -g 'UFW BLOCK' -o json; true; } | jq -cs --argjson readable "$readable" --arg level "$level" '
        map(select(.MESSAGE | type == "string")
            | . as $e | $e.MESSAGE as $m
            | {t: (($e.__REALTIME_TIMESTAMP | tonumber) / 1000000 | floor),
               src: ($m | (capture("SRC=(?<v>[^ ]+)") // {v: ""}).v),
               proto: ($m | (capture("PROTO=(?<v>[^ ]+)") // {v: ""}).v | ascii_downcase),
               port: ($m | (capture("DPT=(?<v>[0-9]+)") // {v: "0"}).v | tonumber),
               dev: ($m | (capture("IN=(?<v>[^ ]*)") // {v: ""}).v)}) as $b
        | {readable: $readable, logging: ($level != "off"), count: ($b | length),
           sources: ($b | group_by(.src) | map({ip: .[0].src, count: length}) | sort_by(-.count) | .[:5]),
           ports: ($b | group_by([.proto, .port]) | map({proto: .[0].proto, port: .[0].port, count: length})
                   | sort_by(-.count) | .[:5]),
           last: ($b | sort_by(-.t) | .[:6])}' 2>/dev/null
}

json_firewall() {
    local on=false enabled=false inp out fwd level dev lan='' rules lst conns blocked pk=false
    ufw_on && on=true
    grep -qx 'ENABLED=yes' /etc/ufw/ufw.conf 2>/dev/null && enabled=true
    # ufw's words for the policies: DROP is "deny".
    inp=$(sed -n 's/^DEFAULT_INPUT_POLICY="\(.*\)"/\1/p' /etc/default/ufw 2>/dev/null)
    out=$(sed -n 's/^DEFAULT_OUTPUT_POLICY="\(.*\)"/\1/p' /etc/default/ufw 2>/dev/null)
    fwd=$(sed -n 's/^DEFAULT_FORWARD_POLICY="\(.*\)"/\1/p' /etc/default/ufw 2>/dev/null)
    level=$(sed -n 's/^LOGLEVEL=//p' /etc/ufw/ufw.conf 2>/dev/null)
    # The local network of the default route's interface, for "only from here".
    dev=$(ip -o route show default 2>/dev/null | awk '{for (i = 1; i < NF; i++) if ($i == "dev") {print $(i + 1); exit}}')
    [[ -n $dev ]] && lan=$(ip -o -4 route show dev "$dev" scope link proto kernel 2>/dev/null | awk '{print $1; exit}')
    command -v pkexec >/dev/null 2>&1 && [[ -x /usr/bin/ufw ]] && pk=true
    rules=$(fw_rules); lst=$(fw_listeners); conns=$(fw_connections); blocked=$(fw_blocked "${level:-off}")
    jq -cn --argjson on "$on" --argjson enabled "$enabled" --argjson pkexec "$pk" \
        --arg inp "$inp" --arg out "$out" --arg fwd "$fwd" --arg level "${level:-off}" \
        --arg lan "$lan" --arg dev "$dev" --argjson installed "$([[ -x /usr/bin/ufw ]] && echo true || echo false)" \
        --argjson rules "${rules:-[]}" --argjson lst "${lst:-[]}" --argjson conns "${conns:-[]}" \
        --argjson blocked "${blocked:-null}" '
        def word: {DROP: "deny", REJECT: "reject", ACCEPT: "allow"}[.] // (. | ascii_downcase);
        def inrange($p): split(":") | if length == 1 then $p == (.[0] | tonumber)
                         else $p >= (.[0] | tonumber) and $p <= (.[1] | tonumber) end;
        # ufw lets these in before any rule (before.rules): DHCP replies, mDNS and SSDP multicast.
        def builtin: .proto == "udp" and (.port | IN(68, 5353, 1900));
        ($lst | map(. as $l
            | ([$rules[] | select(.dir == "in" and .to == "any" and (.action == "allow" or .action == "limit"))
               | select(.proto == "any" or .proto == $l.proto or (.proto == "tcp+udp"))
               | select(.port == "any" or (.port | split(",") | any(inrange($l.port))))]) as $m
            | . + {state: (if $on | not then "exposed"
                           elif builtin then "builtin"
                           elif ($m | any(.from == "any")) then "open"
                           elif ($m | length) > 0 then "lan"
                           else "blocked" end),
                   via: ($m | map(.from) | unique | join(", "))})) as $ls
        | {installed: $installed, on: $on, enabled: $enabled, pkexec: $pkexec,
           incoming: ($inp | word), outgoing: ($out | word), routed: ($fwd | word),
           logging: $level, lan: $lan, lanDev: $dev,
           rules: $rules, listeners: $ls,
           exposed: ($ls | map(select(.state | IN("exposed", "open"))) | length),
           connections: $conns, blocked: $blocked}'
}

# ── Firewall changes ────────────────────────────────────────────────────────
# One root-side script for every rule the page adds or removes, run as
# `bash -c "$FW_RULE_SCRIPT" bash VERB ACTION FROM PORT COMMENT PROTOCOLS`.
# It is a constant: what the page sends arrives as arguments, checked first
# (fw_port_ok, fw_from_ok, the comment pattern), and the protocol list is one
# of three fixed words. VERB is empty to add or "delete".
FW_RULE_SCRIPT='verb=$1; act=$2; from=$3; port=$4; cmt=$5
for p in $6; do
    a=(--force)
    [ -n "$verb" ] && a+=("$verb")
    a+=("$act")
    [ "$p" != any ] && a+=(proto "$p")
    a+=(from "$from" to any port "$port")
    [ -n "$cmt" ] && a+=(comment "$cmt")
    /usr/bin/ufw "${a[@]}" || exit 1
done'

# A port 1-65535 or a range A:B with A below B.
fw_port_ok() {
    local a b
    if [[ $1 =~ ^[1-9][0-9]{0,4}$ ]]; then
        (( $1 <= 65535 )); return
    elif [[ $1 =~ ^([1-9][0-9]{0,4}):([1-9][0-9]{0,4})$ ]]; then
        a=${BASH_REMATCH[1]}; b=${BASH_REMATCH[2]}
        (( a < b && b <= 65535 )); return
    fi
    return 1
}

# "any", or an IPv4 or IPv6 network with its prefix length.
fw_from_ok() {
    local ip len o g n=0 gaps
    [[ $1 == any ]] && return 0
    if [[ $1 =~ ^([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})/([0-9]{1,2})$ ]]; then
        for o in 1 2 3 4; do (( 10#${BASH_REMATCH[o]} <= 255 )) || return 1; done
        (( 10#${BASH_REMATCH[5]} <= 32 )); return
    fi
    if [[ $1 =~ ^([0-9a-fA-F:]+)/([0-9]{1,3})$ ]]; then
        ip=${BASH_REMATCH[1]}; len=${BASH_REMATCH[2]}
        (( 10#$len <= 128 )) || return 1
        [[ $ip == *:* && $ip != *:::* && ${ip/::/} != *::* ]] || return 1
        gaps=${ip//[!:]/}; gaps=${#gaps}
        local IFS=:
        for g in $ip; do
            [[ ${#g} -le 4 ]] || return 1
            n=$((n + 1))
        done
        [[ $ip == *::* ]] && (( n <= 7 )) || (( n == 8 && gaps == 7 ))
        return
    fi
    return 1
}

# fw_exec ARGV...: run a command as root. pkexec shows the shell's own
# password dialog; without pkexec the same command opens in a terminal that
# asks for sudo. Prints the page's JSON line.
fw_exec() {
    local out rc line
    if ! command -v pkexec >/dev/null 2>&1; then
        jq -cn '{ok: true, terminal: true, msg: "Opened a terminal: it asks for your password"}'
        in_terminal "ufw" "sudo -v && sudo $(printf '%q ' "$@"); echo; read -rsn1 -p 'Press any key to close'"
    fi
    out=$(pkexec "$@" 2>&1); rc=$?
    line=$(printf '%s\n' "$out" | sed '/^$/d' | tail -n 1 | cut -c1-120)
    case $rc in
        0)       jq -cn --arg m "${line:-Done}" '{ok: true, msg: $m}' ;;
        126|127) jq -cn '{ok: false, cancelled: true, msg: "Cancelled: no password given"}' ;;
        *)       jq -cn --arg m "${line:-ufw refused}" '{ok: false, msg: $m}' ;;
    esac
    return "$rc"
}

fw_bad() { jq -cn --arg m "$1" '{ok: false, msg: $m}'; return 2; }

# fw VERB [ARGS]: every ufw change the page offers; see the usage up top.
fw_action() {
    local verb=${1:-} act port proto from cmt protos
    [[ -x /usr/bin/ufw ]] || { fw_bad "ufw is not installed"; return 2; }
    case $verb in
        enable)  fw_exec /usr/bin/ufw --force enable ;;
        disable) fw_exec /usr/bin/ufw disable ;;
        reload)  fw_exec /usr/bin/ufw reload ;;
        logging)
            [[ ${2:-} =~ ^(off|low|medium)$ ]] || { fw_bad "logging is off, low or medium"; return 2; }
            fw_exec /usr/bin/ufw logging "$2" ;;
        allow)
            port=${2:-}; proto=${3:-}; from=${4:-any}; cmt=${5:-}
            fw_port_ok "$port" || { fw_bad "not a port (1-65535) or range (a:b, a below b)"; return 2; }
            [[ $proto =~ ^(tcp|udp|both)$ ]] || { fw_bad "protocol is tcp, udp or both"; return 2; }
            fw_from_ok "$from" || { fw_bad "not a network like 192.168.1.0/24"; return 2; }
            [[ -z $cmt || $cmt =~ ^[A-Za-z0-9][A-Za-z0-9\ ._-]{0,39}$ ]] || { fw_bad "comment: letters, digits, space . _ - only"; return 2; }
            [[ $proto == both ]] && protos="tcp udp" || protos=$proto
            fw_exec /usr/bin/bash -c "$FW_RULE_SCRIPT" bash "" allow "$from" "$port" "$cmt" "$protos" ;;
        delete)
            act=${2:-}; port=${3:-}; proto=${4:-}; from=${5:-any}
            [[ $act =~ ^(allow|deny|reject|limit)$ ]] || { fw_bad "unknown rule action"; return 2; }
            fw_port_ok "$port" || { fw_bad "not a port or range"; return 2; }
            [[ $proto =~ ^(tcp|udp|any|both)$ ]] || { fw_bad "protocol is tcp, udp, any or both"; return 2; }
            [[ $proto == any && $port == *:* ]] && { fw_bad "a range needs a protocol"; return 2; }
            fw_from_ok "$from" || { fw_bad "not a network like 192.168.1.0/24"; return 2; }
            [[ $proto == both ]] && protos="tcp udp" || protos=$proto
            fw_exec /usr/bin/bash -c "$FW_RULE_SCRIPT" bash delete "$act" "$from" "$port" "" "$protos" ;;
        *) fw_bad "usage: fw enable|disable|reload|logging LEVEL|allow PORT PROTO FROM [COMMENT]|delete ACTION PORT PROTO FROM"; return 2 ;;
    esac
}

# term KIND [ARG]: the page's buttons open a log in a terminal (the same views
# as the menu), then print {"ok":true}. Anything needing root asks for sudo there.
term_open() {
    local kind=${1:-} arg=${2:-}
    case $kind in
        errors)     jq -cn '{ok:true}'; in_terminal "Errors this boot" "journalctl -b -p err --no-pager -o short | less -R +G" ;;
        kernel)     jq -cn '{ok:true}'; in_terminal "Kernel warnings" "journalctl -b -k -p warning --no-pager -o short | less -R +G" ;;
        previous)   jq -cn '{ok:true}'; in_terminal "Errors, previous boot" "journalctl -b -1 -p err --no-pager -o short | less -R +G" ;;
        signins)    jq -cn '{ok:true}'; in_terminal "Sign-ins" "last -F | less -R" ;;
        signfails)  jq -cn '{ok:true}'; in_terminal "Failed sign-ins" "journalctl SYSLOG_FACILITY=10 --since -7d -g 'authentication failure' --no-pager -o short | less -R +G" ;;
        unit)       [[ $arg =~ ^[A-Za-z0-9@:._-]+$ ]] || { jq -cn '{ok:false}'; return 1; }
                    jq -cn '{ok:true}'
                    in_terminal "$arg" "{ systemctl status $(printf %q "$arg") --no-pager -l; echo; journalctl -b -u $(printf %q "$arg") --no-pager; } 2>&1 | less -R" ;;
        user-unit)  [[ $arg =~ ^[A-Za-z0-9@:._-]+$ ]] || { jq -cn '{ok:false}'; return 1; }
                    jq -cn '{ok:true}'
                    in_terminal "$arg" "{ systemctl --user status $(printf %q "$arg") --no-pager -l; echo; journalctl --user -b -u $(printf %q "$arg") --no-pager; } 2>&1 | less -R" ;;
        aa-events)  jq -cn '{ok:true}'; aa_seen
                    in_terminal "AppArmor events" \
                      'sudo -v && { sudo ausearch -m AVC -i 2>/dev/null | grep -E "apparmor=\"?(DENIED|ALLOWED)" || echo "No AppArmor events: nothing would have been blocked."; } | less -R +G' ;;
        aa-rules)   jq -cn '{ok:true}'; in_terminal "AppArmor rules" "sudo -v && sudo aa-status 2>&1 | less -R" ;;
        ufw-status) jq -cn '{ok:true}'; in_terminal "ufw status" "sudo -v && sudo ufw status verbose 2>&1 | less -R" ;;
        ufw-blocked) jq -cn '{ok:true}'; in_terminal "Blocked by the firewall" "journalctl -b -k -g 'UFW BLOCK' --no-pager -o short | less -R +G" ;;
        audit)      jq -cn '{ok:true}'; in_terminal "Audit summary" "sudo -v && sudo aureport --key --summary -i 2>&1 | less -R" ;;
        *) jq -cn '{ok:false}'; return 2 ;;
    esac
}

# ── main ────────────────────────────────────────────────────────────────────
if [[ ${1:-} == --status ]]; then
    case ${2:-} in
        logs)     status_logs ;;
        firewall) status_firewall ;;
        apparmor) status_apparmor ;;
        *) echo "usage: ${0##*/} --status logs|firewall|apparmor" >&2; exit 2 ;;
    esac
    exit 0
fi

if [[ ${1:-} == --json ]]; then
    case ${2:-} in
        apparmor) json_apparmor ;;
        logs)     json_logs ;;
        firewall) json_firewall ;;
        *) echo "usage: ${0##*/} --json apparmor|logs|firewall" >&2; exit 2 ;;
    esac
    exit 0
fi

[[ ${1:-} == term ]] && { term_open "${2:-}" "${3:-}"; exit $?; }
[[ ${1:-} == seen ]] && { aa_seen && jq -cn '{ok:true}'; exit 0; }
if [[ ${1:-} == alert ]]; then
    # PAGE TITLE BODY [URGENCY]: waits for the notification's answer, so the
    # caller starts it detached
    choice=$(notify-send -a "Security" -u "${5:-normal}" -A open=Open "${3:-Security}" "$(printf '%s' "${4:-}" | esc)" 2>/dev/null)
    [[ $choice == open && ${2:-} =~ ^[a-z]+$ ]] && qs ipc call bar tool "$2" >/dev/null 2>&1
    exit 0
fi
[[ ${1:-} == fw ]] && { fw_action "${@:2}"; exit $?; }

# without the shell (rofi): a second click closes the menu instead of stacking another
if pgrep -u "$USER" -x rofi >/dev/null; then
    pkill -u "$USER" -x rofi
    exit 0
fi

case ${1:-logs} in
    logs)     menu_logs ;;
    firewall) menu_firewall ;;
    apparmor) menu_apparmor ;;
    -h|--help) sed -n '2,30p' "$0" | sed 's/^# \{0,1\}//' ;;
    *) echo "usage: ${0##*/} [logs|firewall|apparmor] | --status logs|firewall|apparmor" >&2; exit 2 ;;
esac
