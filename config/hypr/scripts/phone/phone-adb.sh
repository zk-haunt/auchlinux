#!/usr/bin/env bash
# The ADB tab of the Tools card's Phone page (config/quickshell/auch/tools/PhoneAdb.qml):
# handy adb tools for the connected phone. Called as
#
#   phone-adb.sh SERIAL ACTION [ARGS...]
#
# SERIAL is the phone's adb serial (a cable's, IP:port, or the name Wireless
# debugging gives it) and every adb call goes through `adb -s SERIAL`. Like
# phone-menu.sh's page subcommands, each action prints ONE JSON line,
# {"ok": bool, "msg": "..."} plus whatever the page needs, and never opens a
# prompt. The page only calls it while it shows a phone, so adb is up already.
#
#   apks                    the .apk files in ~/Downloads, newest first
#   install PATH            adb install -r, and why adb said no in plain words
#   shot                    a screenshot, into ~/Pictures/Screenshots
#   copy-image PATH         one of those screenshots onto the clipboard
#   open-file PATH          one of those screenshots, or a recording, opened
#   rec-start               a screen recording into ~/Videos/Phone: scrcpy when
#                           it can record without a window, else the phone's own
#                           screenrecord (3 minutes at most). It runs on its own,
#                           so the page can close and come back to it
#   rec-status | rec-stop   how it is going / finish it (the file is saved)
#   type TEXT               typed on the phone, as a keyboard would
#   key NAME                back | home | recents | power | volup | voldown | enter | delete
#   link URL                an http(s) link opened on the phone
#   logs                    the phone's recent errors (logcat), newest first
#   logcat-live | shell     adb logcat, or adb shell, in a terminal window
#   dev                     the developer switches and port forwards as they are now
#   anim 1|0.5|0            animation speed (the three scales together)
#   touches 0|1             show taps
#   awake 0|1               keep the screen on while charging
#   reverse-add PHONE [LAPTOP] | reverse-remove PHONE | reverse-clear
#                           port forwarding: the phone's localhost to this laptop's
#   busy                    (no serial) is a recording, an install or a terminal of
#                           ours using adb right now? Exit status 0 if so, 1 if
#                           not: for the step that stops adb's server once nothing
#                           needs it
#
# Test hooks, as phone-menu.sh has its own: PHONE_ADB_STATE (where a recording
# keeps its state) and PHONE_ADB_DOWNLOADS (the folder the apks are listed from).

# no -e: bound to buttons (see menu-shim.sh)
set -uo pipefail

SELF=$(readlink -f -- "$0")
if [[ -n ${PHONE_ADB_STATE:-} ]]; then STATE=$PHONE_ADB_STATE
elif [[ -n ${XDG_RUNTIME_DIR:-} ]]; then STATE="$XDG_RUNTIME_DIR/auch-phone-adb"
else STATE="/tmp/auch-phone-adb-$UID"; fi
DOWNLOADS="${PHONE_ADB_DOWNLOADS:-$HOME/Downloads}"
RECFILE="$STATE/rec"
PIDFILE=/data/local/tmp/auch-rec.pid   # on the phone: the pid of the screenrecord we started

# say OK MESSAGE [EXTRA-JSON-OBJECT]: the one line every action prints.
say() {
    local extra=${3:-}
    [[ -n $extra ]] || extra='{}'
    jq -cn --argjson ok "$1" --arg msg "$2" --argjson extra "$extra" '{ok: $ok, msg: $msg} + $extra'
}

# shq TEXT: quoted for the phone's shell, every character literal. A single
# quote ends the quoting, is written as \' and starts it again.
shq() {
    local q="'"
    printf "'%s'" "${1//$q/$q\\$q$q}"
}

need_adb() { command -v adb >/dev/null && return 0; say false "adb isn't installed (android-tools)"; return 1; }

# adb for this phone only, and the one way this script calls adb. Every call has
# a time limit, so a link that went dead can't hold the page; one that runs out
# of time says so on stderr, for the callers that read the answer (see trouble):
# adbt SECONDS ARGS...
adbt() {
    local t=$1 rc
    shift
    timeout "$t" adb -s "$SERIAL" "$@"
    rc=$?
    (( rc == 124 )) && echo "adb: timed out after ${t}s" >&2
    return "$rc"
}

# phone_sh COMMAND [SECONDS]: run it on the phone (one string, for the phone's
# own shell) and print what it said, without the carriage returns. Fails as adb does.
phone_sh() { adbt "${2:-25}" shell "$1" 2>&1 </dev/null | tr -d '\r'; }

# adb's own complaints in plain words; nothing for any other text.
trouble() {
    case $1 in
        *unauthorized*)                              echo "The phone hasn't allowed this laptop: unlock it and tap Allow" ;;
        *"device offline"*|*"device is offline"*)    echo "The phone is offline: replug it, or reconnect over Wi-Fi" ;;
        *"device '"*"not found"*|*"no devices"*)     echo "The phone isn't connected any more" ;;
        *"timed out"*)                               echo "The phone didn't answer in time" ;;
        *closed*|*"Broken pipe"*|*"protocol fault"*) echo "The link to the phone dropped" ;;
    esac
}

last_line() { printf '%s\n' "$1" | grep -v '^[[:space:]]*$' | tail -n1 | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//' | cut -c1-200; }

# why OUTPUT OPENING: what went wrong, in words: adb's complaint when it is a
# known one, else OPENING and the last line of OUTPUT.
why() {
    local t l
    t=$(trouble "$1"); l=$(last_line "$1")
    if [[ -n $t ]]; then printf '%s\n'  "$t"
    elif [[ -n $l ]]; then printf '%s: %s\n' "$2" "$l"
    else printf '%s\n' "$2"; fi
}

# A call went wrong when adb says so, or when the phone's tool prints an error
# (at the start of a line: a link that has "error:" in it is no error).
failed() {   # RC OUTPUT
    (( $1 != 0 )) || grep -qE '^(Error|Exception|java\.[A-Za-z.]*(Exception|Error)|error:|adb: error)' <<<"$2"
}

# ── install ─────────────────────────────────────────────────────────────────
apks_json() {
    # find -printf: this is the laptop's find, not the phone's. A name with a
    # line break would split its row, so those are left out.
    find "$DOWNLOADS" -maxdepth 1 -type f -iname '*.apk' ! -name $'*\n*' -printf '%T@\t%s\t%f\n' 2>/dev/null | sort -rn | head -n 60 |
        jq -Rnc --arg dir "$DOWNLOADS" '
            [inputs | split("\t") | select(length >= 3)
             | (.[2:] | join("\t")) as $name
             | {name: $name, path: ($dir + "/" + $name), size: (.[1] | tonumber), mtime: (.[0] | tonumber | floor)}] as $f
            | {ok: true, msg: "", dir: $dir, files: $f}'
}

# Why adb refused an install, in plain words: CODE
install_why() {
    case $1 in
        INSTALL_FAILED_VERSION_DOWNGRADE)
            echo "The phone has a newer version of this app, and Android won't go back to an older one. Uninstall the app first (that deletes its data), or install a newer file." ;;
        INSTALL_FAILED_UPDATE_INCOMPATIBLE|INSTALL_FAILED_SHARED_USER_INCOMPATIBLE)
            echo "The app on the phone was signed with a different key, so this file can't replace it. Uninstall the app first (that deletes its data), or use the file it came from." ;;
        INSTALL_FAILED_INSUFFICIENT_STORAGE)
            echo "The phone is out of storage space." ;;
        INSTALL_FAILED_ALREADY_EXISTS|INSTALL_FAILED_DUPLICATE_PACKAGE)
            echo "That app is installed already." ;;
        INSTALL_PARSE_FAILED_NO_CERTIFICATES|INSTALL_FAILED_NO_CERTIFICATES)
            echo "The file isn't signed, so Android won't install it." ;;
        INSTALL_FAILED_INVALID_APK|INSTALL_PARSE_FAILED_*|INSTALL_FAILED_CONTAINER_ERROR)
            echo "The file isn't a working app: it is damaged, cut short, or not an apk." ;;
        INSTALL_FAILED_OLDER_SDK)
            echo "The app needs a newer Android than this phone has." ;;
        INSTALL_FAILED_NEWER_SDK)
            echo "The app is for an older Android than this phone has." ;;
        INSTALL_FAILED_DEPRECATED_SDK_VERSION)
            echo "The app is built for a very old Android, and this phone refuses those." ;;
        INSTALL_FAILED_NO_MATCHING_ABIS)
            echo "The app has no build for this phone's processor." ;;
        INSTALL_FAILED_USER_RESTRICTED)
            echo "The phone blocked it. Switch on Install via USB in Developer options, and answer any prompt on the phone." ;;
        INSTALL_FAILED_ABORTED)
            echo "The install was cancelled on the phone." ;;
        INSTALL_FAILED_VERIFICATION_FAILURE|INSTALL_FAILED_VERIFICATION_TIMEOUT)
            echo "The phone's app check (Play Protect) stopped it. Allow the install on the phone when it asks." ;;
        INSTALL_FAILED_TEST_ONLY)
            echo "That is a test build, which the phone only takes with adb install -t." ;;
        INSTALL_FAILED_DUPLICATE_PERMISSION|INSTALL_FAILED_CONFLICTING_PROVIDER)
            echo "It clashes with an app that is installed already (the same permission or provider)." ;;
        INSTALL_FAILED_MISSING_SHARED_LIBRARY)
            echo "It needs a library this phone doesn't have." ;;
        INSTALL_FAILED_SESSION_INVALID|INSTALL_FAILED_INTERNAL_ERROR)
            echo "The phone's installer failed: try again." ;;
        *)  echo "The phone refused it ($1)." ;;
    esac
}

install_apk() {   # PATH: absolute, ~/..., or the name of a file in ~/Downloads
    local f=${1:-} name out rc code
    [[ $f == "~/"* ]] && f="$HOME/${f#\~/}"
    [[ $f == /* ]] || f="$DOWNLOADS/$f"
    [[ $f != *[[:cntrl:]]* && ${f,,} == *.apk ]] || { say false "Only .apk files can be installed here"; return; }
    [[ -f $f && -r $f ]] || { say false "There is no such file: $f"; return; }
    name=${f##*/}
    # An apk can be big and the link slow: it gets as long as it needs.
    out=$(adbt 900 install -r "$f" 2>&1 </dev/null | tr -d '\r'); rc=$?
    if (( rc == 0 )) && grep -qx 'Success' <<<"$out"; then
        say true "Installed $name" "$(jq -cn --arg name "$name" '{name: $name}')"
        return
    fi
    (( rc == 124 )) && { say false "The install took too long and was stopped"; return; }
    code=$(grep -oE 'INSTALL_[A-Z_]+' <<<"$out" | head -n1)
    if [[ -n $code ]]; then
        say false "$(install_why "$code")" "$(jq -cn --arg code "$code" '{code: $code}')"
        return
    fi
    # without adb's "failed to install /long/path.apk:" in front: the strip is narrow
    say false "$(why "$(sed -E 's/^adb: failed to install .*\.apk: //I' <<<"$out")" "Couldn't install it")"
}

# ── screenshot ──────────────────────────────────────────────────────────────
# Where screenshots go: the folder chosen in Settings, Services, Save paths
# (as screenshot.sh reads it), else ~/Pictures/Screenshots.
shots_dir() {
    local d
    d=$(jq -r '.screenshotDir // empty' "${XDG_STATE_HOME:-$HOME/.local/state}"/quickshell/by-shell/*/settings.json 2>/dev/null | head -n1 || true)
    printf '%s\n' "${d:-${XDG_PICTURES_DIR:-$HOME/Pictures}/Screenshots}"
}
rec_dir() { printf '%s\n' "${XDG_VIDEOS_DIR:-$HOME/Videos}/Phone"; }

# A name nothing else has taken: DIR EXTENSION -> DIR/Phone_2026-10-29_22-58-01.EXT
new_name() {
    local base n=1 f
    base="$1/Phone_$(date +%F_%H-%M-%S)"
    f="$base.$2"
    while [[ -e $f ]]; do n=$((n + 1)); f="$base-$n.$2"; done
    printf '%s\n' "$f"
}

shot() {
    local dir f tmp err w h
    dir=$(shots_dir)
    mkdir -p -- "$dir" 2>/dev/null || { say false "Can't write to $dir"; return; }
    f=$(new_name "$dir" png); tmp="$f.part"
    # exec-out hands the picture over untouched (no line-ending changes)
    if ! adbt 30 exec-out screencap -p >"$tmp" 2>"$tmp.err" </dev/null; then
        # exec-out mixes the phone's own complaint into the stream: it is in the file
        err="$(<"$tmp.err") $(head -c 300 -- "$tmp" | LC_ALL=C tr -d '\000\200-\377')"
        rm -f -- "$tmp" "$tmp.err"
        say false "$(why "$err" "The phone gave no picture")"
        return
    fi
    rm -f -- "$tmp.err"
    # a PNG starts with the byte 0x89 and "PNG"
    if [[ $(head -c 4 "$tmp" | tail -c 3) != PNG ]]; then
        rm -f -- "$tmp"
        say false "The phone gave no picture. Is its screen on and unlocked?"
        return
    fi
    mv -f -- "$tmp" "$f"
    # width and height are the PNG's first two numbers, 16 bytes in
    read -r w h < <(od -An -tu4 --endian=big -j16 -N8 -- "$f" 2>/dev/null)
    say true "Saved ${f##*/}" "$(jq -cn --arg path "$f" --arg name "${f##*/}" --argjson size "$(stat -c %s -- "$f")" \
        --argjson w "${w:-0}" --argjson h "${h:-0}" '{path: $path, name: $name, size: $size, width: $w, height: $h}')"
}

# One of the pictures or recordings made here, and nothing else.
own_file() {
    local f=${1:-}
    [[ $f == /* && $f != *..* && $f != *[[:cntrl:]]* && -f $f && ! -L $f ]] || return 1
    [[ ${f##*/} =~ ^Phone_[0-9]{4}-[0-9]{2}-[0-9]{2}_[0-9]{2}-[0-9]{2}-[0-9]{2}(-[0-9]+)?\.(png|mp4)$ ]] || return 1
    [[ ${f%/*} == "$(shots_dir)" || ${f%/*} == "${XDG_PICTURES_DIR:-$HOME/Pictures}/Screenshots" || ${f%/*} == "$(rec_dir)" ]]
}

copy_image() {
    local f=${1:-}
    own_file "$f" && [[ $f == *.png ]] || { say false "That isn't one of the phone's screenshots"; return; }
    command -v wl-copy >/dev/null || { say false "Needs wl-clipboard: sudo pacman -S wl-clipboard"; return; }
    # wl-copy stays behind to serve the clipboard: it must not hold our output open
    if wl-copy --type image/png <"$f" >/dev/null 2>&1; then say true "Copied the picture"; else say false "Couldn't copy it"; fi
}

open_file() {
    local f=${1:-}
    own_file "$f" || { say false "That isn't one of the phone's pictures or recordings"; return; }
    setsid -f xdg-open "$f" >/dev/null 2>&1 </dev/null
    say true "Opening ${f##*/}"
}

# ── screen recording ────────────────────────────────────────────────────────
# One recording at a time, kept in $STATE/rec as KEY=VALUE lines: phase
# (starting, recording, saving, done, failed), method, serial, file, start,
# end, limit, runner (a pid), child (a pid), msg. rec-start starts a detached
# runner (rec-run) that records and then saves, so the page can close, or the
# shell restart, without losing it; rec-status only reads the file.
declare -A R=()
METHOD=""; FILE=""; T_START=0; T_END=0; LIMIT=0; CHILD=0
SCRCPY_FLAGS=()

# The state folder is private and ours (it may be in /tmp when there is no runtime folder).
state_init() {
    [[ -d $STATE ]] || ( umask 077; mkdir -p -- "$STATE" )
    [[ -O $STATE && ! -L $STATE ]]
}

rec_read() {
    local k v
    R=()
    [[ -r $RECFILE ]] || return 1
    while IFS='=' read -r k v; do [[ -n $k ]] && R[$k]=$v; done <"$RECFILE"
    [[ -n ${R[phase]:-} ]]
}

# rec_save PHASE [MESSAGE]: the runner's variables as the state file (atomically)
rec_save() {
    local tmp="$RECFILE.$$"
    ( umask 077
      printf '%s=%s\n' phase "$1" method "$METHOD" serial "$SERIAL" file "$FILE" start "$T_START" end "$T_END" \
          limit "$LIMIT" runner "$$" child "$CHILD" msg "${2:-}" >"$tmp" ) && mv -f -- "$tmp" "$RECFILE"
}

# A process of ours that is still there (a pid that was reused is not it).
proc_is() {   # PID TEXT-IN-ITS-COMMAND-LINE
    local pid=${1:-0}
    [[ $pid =~ ^[0-9]+$ ]] && (( pid > 1 )) && kill -0 "$pid" 2>/dev/null && [[ $(tr '\0' ' ' <"/proc/$pid/cmdline" 2>/dev/null) == *"$2"* ]]
}

rec_busy() { rec_read && [[ ${R[phase]} =~ ^(starting|recording|saving)$ ]] && proc_is "${R[runner]:-0}" phone-adb; }

# The help text has the option (not just an option that starts like it).
help_has() {   # HELP OPTION
    grep -qE -- "(^|[[:space:],])$2([[:space:]=,]|\$)" <<<"$1"
}

# Which flags make this scrcpy record with no window, read from its own help
# (versions differ: --no-playback and --no-window are newer than --no-display).
# Fills SCRCPY_FLAGS and LIMIT; fails when it can't be done.
scrcpy_flags() {
    local help
    SCRCPY_FLAGS=(); LIMIT=0
    command -v scrcpy >/dev/null || return 1
    help=$(scrcpy --help 2>&1 </dev/null)
    help_has "$help" --record || return 1
    if help_has "$help" --no-window; then
        SCRCPY_FLAGS+=(--no-window)
        help_has "$help" --no-playback && SCRCPY_FLAGS+=(--no-playback)   # and no sound out of the speakers
    elif help_has "$help" --no-playback; then SCRCPY_FLAGS+=(--no-playback)
    elif help_has "$help" --no-display;  then SCRCPY_FLAGS+=(--no-display)
    else return 1; fi
    help_has "$help" --no-control && SCRCPY_FLAGS+=(--no-control)
    if help_has "$help" --time-limit; then SCRCPY_FLAGS+=(--time-limit=1800); LIMIT=1800; fi
    return 0
}

# What a recorder that gave up said, in plain words.
rec_why() {   # LOG TOOL
    local t e
    t=$(tail -n 12 -- "$1" 2>/dev/null | tr -d '\r' | sed -E 's/\x1b\[[0-9;]*m//g; s/^(ERROR|WARN|INFO): *//')
    # the line that says what went wrong, if there is one; else the last
    e=$(grep -iE 'error|fail|denied|refused|not found|unable|could not|unauthorized|offline' <<<"$t" | tail -n1)
    t=$(why "${e:-$t}" "$2 stopped")
    printf '%s\n' "${t:-$2 stopped at once, without saying why}"
}

notify() { notify-send -a "Phone" -u low -t 7000 "󰄜  Phone" "$(printf '%s' "$1" | sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g')"; }

# The recording is over, one way or the other. With no page looking, say so.
rec_end() {   # PHASE [MESSAGE]
    T_END=$(date +%s)
    rec_save "$@"
    command -v notify-send >/dev/null || return 0
    (( T_END - $(stat -c %Y -- "$STATE/rec.seen" 2>/dev/null || echo 0) > 6 )) || return 0
    # the body is markup to the notification server, and the reason comes from outside
    if [[ $1 == done ]]; then notify "Recording saved: ${FILE##*/}"
    else notify "The recording failed: ${2:-}"; fi
}

rec_start() {
    local method f dir i phase
    state_init || { say false "Can't keep the recording's state in $STATE"; return; }
    rec_busy && { say false "A recording is on already"; return; }
    if scrcpy_flags; then method=scrcpy; else method=screenrecord; fi
    dir=$(rec_dir)
    mkdir -p -- "$dir" 2>/dev/null || { say false "Can't write to $dir"; return; }
    f=$(new_name "$dir" mp4)
    rm -f -- "$RECFILE" "$STATE/rec.stop"
    : >"$STATE/rec.seen"   # the page is looking: the answer below is enough, no notification
    setsid -f "$SELF" "$SERIAL" rec-run "$method" "$f" >/dev/null 2>&1 </dev/null
    # A recorder that is going to fail does so in the first seconds: wait for
    # that, so the answer is the real one.
    phase=starting
    for ((i = 0; i < 100; i++)); do
        sleep 0.1
        rec_read && phase=${R[phase]}
        [[ $phase == starting ]] || break
    done
    case $phase in
        failed) say false "${R[msg]:-The recording did not start}" ;;
        *)      say true "Recording with $method" "$(jq -cn --arg method "$method" --arg path "$f" '{method: $method, path: $path}')" ;;
    esac
}

# The runner: records until it is stopped (or the time limit), then saves.
rec_run() {   # METHOD FILE
    local method=${1:-} file=${2:-} log="$STATE/rec.log" remote="" i stop_at=0 saved=0
    [[ $method == scrcpy || $method == screenrecord ]] || return
    [[ $file == "$(rec_dir)"/Phone_*.mp4 && $file != *..* && $file != *[[:cntrl:]]* ]] || return
    state_init || return
    METHOD=$method; FILE=$file; T_START=$(date +%s); T_END=0; CHILD=0; LIMIT=0
    rm -f -- "$STATE/rec.stop"
    rec_save starting
    # Job control: a plain background job of a script starts with SIGINT ignored,
    # and then scrcpy never hears the Ctrl+C that finishes its file.
    set -m
    case $method in
        scrcpy)
            scrcpy_flags || { rec_end failed "This scrcpy can't record without a window"; return; }
            scrcpy -s "$SERIAL" "${SCRCPY_FLAGS[@]}" --record="$file" >"$log" 2>&1 </dev/null &
            ;;
        screenrecord)
            LIMIT=180
            remote="/data/local/tmp/auch-rec-$$.mp4"
            # exec keeps the shell's pid for screenrecord, and that pid is written down so Stop can find it
            adb -s "$SERIAL" shell "echo \$\$ >$PIDFILE; exec screenrecord --bit-rate 8000000 --time-limit 180 $remote" >"$log" 2>&1 </dev/null &
            ;;
    esac
    CHILD=$!
    for i in 1 2 3 4 5 6; do
        sleep 0.5
        kill -0 "$CHILD" 2>/dev/null || break
    done
    if ! kill -0 "$CHILD" 2>/dev/null; then
        wait "$CHILD" 2>/dev/null
        rec_end failed "$(rec_why "$log" "$method")"
        return
    fi
    rec_save recording
    # Until it ends. After a Stop that it ignores: TERM at 10 s, KILL at 20 s.
    while kill -0 "$CHILD" 2>/dev/null; do
        sleep 0.5
        if [[ -e $STATE/rec.stop ]]; then
            (( stop_at )) || stop_at=$SECONDS
            if (( SECONDS - stop_at >= 20 )); then kill -KILL "$CHILD" 2>/dev/null
            elif (( SECONDS - stop_at >= 10 )); then kill -TERM "$CHILD" 2>/dev/null; fi
        fi
    done
    wait "$CHILD" 2>/dev/null
    T_END=$(date +%s)
    if [[ $method == screenrecord ]]; then
        rec_save saving
        adbt 900 pull "$remote" "$file" >>"$log" 2>&1 </dev/null && saved=1
        adbt 20 shell "rm -f $remote $PIDFILE" >/dev/null 2>&1 </dev/null
        (( saved )) || rm -f -- "$file"
    fi
    if [[ -s $file ]]; then rec_end done
    else rec_end failed "$(rec_why "$log" "$method")"; fi
}

rec_status_json() {
    local phase now secs size=0 can
    state_init || { say false "Can't read the recording's state in $STATE"; return; }
    : >"$STATE/rec.seen"   # a page is looking: no desktop notification needed
    now=$(date +%s)
    phase=idle
    if rec_read && [[ ${R[serial]:-} == "$SERIAL" ]]; then
        phase=${R[phase]}
        if [[ $phase =~ ^(starting|recording|saving)$ ]] && ! proc_is "${R[runner]:-0}" phone-adb; then
            # the runner is gone without a word (a restart, a kill): say so, and keep saying it
            METHOD=${R[method]}; FILE=${R[file]}; T_START=${R[start]:-0}; LIMIT=${R[limit]:-0}; CHILD=0
            # a scrcpy it left behind would go on recording unseen: it is told to finish its file
            proc_is "${R[child]:-0}" "--record=${R[file]}" && kill -INT "${R[child]}" 2>/dev/null
            rec_end failed "The recording stopped unexpectedly"
            rec_read; phase=${R[phase]}
        fi
        if [[ $phase =~ ^(done|failed)$ ]] && (( now - ${R[end]:-0} > 120 )); then
            rm -f -- "$RECFILE"; phase=idle
        fi
    fi
    if [[ $phase == idle ]]; then
        can='["screenrecord"]'
        scrcpy_flags && can='["scrcpy", "screenrecord"]'
        say true "" "$(jq -cn --argjson can "$can" '{state: "idle", can: $can}')"
        return
    fi
    case $phase in
        starting|recording) secs=$(( now - ${R[start]:-$now} )) ;;
        *)                  secs=$(( ${R[end]:-0} - ${R[start]:-0} )) ;;
    esac
    (( secs >= 0 )) || secs=0
    [[ $phase == done && -f ${R[file]} ]] && size=$(stat -c %s -- "${R[file]}")
    say true "${R[msg]:-}" "$(jq -cn --arg state "$phase" --arg method "${R[method]}" --arg path "${R[file]}" --arg name "${R[file]##*/}" \
        --argjson start "${R[start]:-0}" --argjson secs "$secs" --argjson limit "${R[limit]:-0}" --argjson size "$size" \
        '{state: $state, method: $method, path: $path, name: $name, start: $start, secs: $secs, limit: $limit, size: $size}')"
}

rec_stop() {
    state_init || { say false "Can't read the recording's state in $STATE"; return; }
    if ! { rec_busy && [[ ${R[serial]} == "$SERIAL" && ${R[phase]} == recording ]]; }; then
        say false "Nothing is being recorded"
        return
    fi
    : >"$STATE/rec.stop"
    case ${R[method]} in
        scrcpy)
            # SIGINT is scrcpy's own way to finish the file
            proc_is "${R[child]}" scrcpy && kill -INT "${R[child]}" 2>/dev/null ;;
        screenrecord)
            adbt 15 shell "kill -2 \$(cat $PIDFILE) 2>/dev/null" >/dev/null 2>&1 </dev/null ;;
    esac
    say true "Finishing the recording…"
}

# ── typing, keys, links ─────────────────────────────────────────────────────
# `input text` takes one word: a space is spelled %s, and a literal "%s" can't
# be told from that. A key press needs a name.
type_text() {
    local text=${1-} len odd ctl enc="" c i cmd="" ch out rc
    local -a chunks=()
    [[ -n $text ]] || { say false "Type something first"; return; }
    len=${#text}
    (( len <= 1000 )) || { say false "That is long: type at most 1000 characters at a time"; return; }
    # Only what has a key on a keyboard can be typed: the printable ASCII.
    odd=$(printf '%s' "$text" | jq -Rrs 'explode | map(select(. > 127)) | unique | .[0:8] | implode')
    ctl=$(printf '%s' "$text" | jq -Rrs 'explode | map(select(. < 32 or . == 127)) | length')
    if [[ -n $odd ]]; then
        say false "Can't type $odd: only letters, digits and plain punctuation go through adb (no accents, emoji or other scripts)"
        return
    fi
    if (( ctl > 0 )); then
        say false "A tab or line break can't be typed: use the Enter key for a new line"
        return
    fi
    for ((i = 0; i < len; i++)); do
        c=${text:i:1}
        # a literal "%" meeting an "s" would be read as a space: cut between them
        # (a chunk that was cut just before is empty already: nothing to send)
        if (( i > 0 )) && [[ $c == s && ${text:i-1:1} == % ]]; then [[ -z $enc ]] || chunks+=("$enc"); enc=""; fi
        if [[ $c == " " ]]; then enc+="%s"; else enc+=$c; fi
        if (( ${#enc} >= 100 )); then chunks+=("$enc"); enc=""; fi
    done
    [[ -z $enc ]] || chunks+=("$enc")
    for ch in "${chunks[@]}"; do cmd+="input text $(shq "$ch"); "; done
    out=$(phone_sh "$cmd" 90); rc=$?
    if failed "$rc" "$out"; then say false "$(why "$out" "The phone refused it")"; return; fi
    say true "Typed $len characters. They go to whatever has focus on the phone." "$(jq -cn --argjson n "$len" '{count: $n}')"
}

press_key() {
    local code label out rc
    case ${1:-} in
        back)    code=KEYCODE_BACK;        label="Back" ;;
        home)    code=KEYCODE_HOME;        label="Home" ;;
        recents) code=KEYCODE_APP_SWITCH;  label="Recent apps" ;;
        power)   code=KEYCODE_POWER;       label="Power: the screen switches on or off" ;;
        volup)   code=KEYCODE_VOLUME_UP;   label="Volume up" ;;
        voldown) code=KEYCODE_VOLUME_DOWN; label="Volume down" ;;
        enter)   code=KEYCODE_ENTER;       label="Enter" ;;
        delete)  code=KEYCODE_DEL;         label="Delete" ;;
        *) say false "Unknown key"; return ;;
    esac
    out=$(phone_sh "input keyevent $code"); rc=$?
    if failed "$rc" "$out"; then say false "$(why "$out" "The phone refused it")"; return; fi
    say true "$label"
}

open_link() {
    local url=${1-} out rc
    [[ ${url,,} =~ ^https?://[^[:space:][:cntrl:]]+$ ]] || { say false "Only http:// and https:// links, with no spaces"; return; }
    (( ${#url} <= 2000 )) || { say false "That link is too long"; return; }
    out=$(phone_sh "am start -a android.intent.action.VIEW -d $(shq "$url")"); rc=$?
    if grep -q 'unable to resolve Intent' <<<"$out"; then
        say false "No app on the phone can open that link"
    elif failed "$rc" "$out"; then
        say false "$(why "$out" "The phone refused it")"
    else
        say true "Sent to the phone. Unlock it if you don't see the page."
    fi
}

# ── logs and terminals ──────────────────────────────────────────────────────
# The phone's recent errors, newest first. logcat's -t counts lines before the
# filter, so it is asked for plenty, and only the newest 400 entries are kept.
# An entry is a run of lines from one thread and tag within the same second (a
# crash prints its whole stack that way): one row, its first line on top, the
# whole of it behind a click.
logs_json() {
    local raw rc
    raw=$(adbt 30 shell "logcat -d -v threadtime -t 3000 '*:E'" 2>&1 </dev/null | tr -d '\r'); rc=$?
    if (( rc != 0 )); then say false "$(why "$raw" "Couldn't read the log")"; return; fi
    printf '%s\n' "$raw" | jq -Rnc '
        def clean: sub("^\\s+"; "");
        [inputs | capture("^(?<d>[0-9]{2}-[0-9]{2}) (?<t>[0-9:.]+) +(?<pid>[0-9]+) +(?<tid>[0-9]+) (?<lv>[VDIWEFS]) (?<tag>.*?) *: (?<msg>.*)$")?] as $e
        | ($e | reduce .[] as $x ([];
              if length > 0 and (.[-1] | .pid == $x.pid and .tid == $x.tid and .tag == $x.tag and .d == $x.d and .t[0:8] == $x.t[0:8])
              then .[-1].lines += [$x.msg]
              else . + [$x + {lines: [$x.msg]}] end)) as $g
        | ($g | reverse | .[0:400]) as $rows
        | ($rows[0].d // "") as $newest
        | {ok: true, msg: "", count: ($rows | length), lines: ($e | length),
           rows: [$rows[] | {
               when: ((if .d == $newest then "" else .d + " " end) + .t[0:8]),
               tag: .tag, level: .lv, pid: (.pid | tonumber),
               msg: (.lines[0] | clean | .[0:300]),
               more: ((.lines | length) - 1),
               text: ((.d + " " + .t + "  " + .tag + ": " + (.lines | map(sub("^\\t"; "    ")) | join("\n"))) | .[0:1500])}]}'
}

# A floating terminal, detached, like the Phone monitor's (the sysmon-float rule).
terminal() {   # TITLE SCRIPT: the script runs with the serial as $1
    command -v kitty >/dev/null || return 1
    setsid -f kitty --class sysmon-float --title "$1" bash -c "$2" _ "$SERIAL" >/dev/null 2>&1 </dev/null
}

# ── developer switches and port forwarding ──────────────────────────────────
# 1 for what the phone has never set, and 0.5 whether it says 0.5 or .50
scale() { awk -v v="${1:-}" 'BEGIN { if (v == "" || v == "null") v = 1; printf "%g", v + 0 }'; }

# The Developer section as one JSON object. When the phone doesn't answer: what
# it said instead, and a failure.
dev_state() {
    local out w t a touches awake raw ports
    out=$(phone_sh "settings get global window_animation_scale; settings get global transition_animation_scale; settings get global animator_duration_scale; settings get system show_touches; settings get global stay_on_while_plugged_in")
    { read -r w; read -r t; read -r a; read -r touches; read -r awake; } <<<"$out"
    # a number, or null for what was never set; anything else is an error text
    [[ $w =~ ^(null|[0-9]*\.?[0-9]+)$ && $t =~ ^(null|[0-9]*\.?[0-9]+)$ && $a =~ ^(null|[0-9]*\.?[0-9]+)$ ]] || { printf '%s\n' "$out"; return 1; }
    w=$(scale "$w"); t=$(scale "$t"); a=$(scale "$a")
    [[ $touches =~ ^[0-9]+$ ]] || touches=0
    [[ $awake =~ ^[0-9]+$ ]] || awake=0
    raw=$(adbt 15 reverse --list 2>/dev/null </dev/null | tr -d '\r')
    # "UsbFfs tcp:8080 tcp:3000": the phone's side, then the laptop's
    ports=$(awk 'NF >= 3 { print $(NF - 1) "\t" $NF }' <<<"$raw" | jq -Rnc '
        [inputs | split("\t") | {phone: .[0], laptop: .[1],
            phonePort: ((.[0] | ltrimstr("tcp:") | tonumber?) // null),
            laptopPort: ((.[1] | ltrimstr("tcp:") | tonumber?) // null)}]')
    jq -cn --arg w "$w" --arg t "$t" --arg a "$a" --argjson touches "$touches" --argjson awake "$awake" --argjson ports "${ports:-[]}" '
        {anim: {window: ($w | tonumber), transition: ($t | tonumber), animator: ($a | tonumber),
                mode: (if $w == $t and $t == $a and ($w == "1" or $w == "0.5" or $w == "0") then $w else "custom" end)},
         touches: ($touches != 0), awake: ($awake != 0), awakeValue: $awake, ports: $ports}'
}

dev_json() {
    local st
    st=$(dev_state) || { say false "$(why "$st" "Couldn't read the phone's settings")"; return; }
    say true "" "$st"
}

# The answer to a change, with the new state in it so the page needs no second call.
dev_answer() {   # OK MESSAGE
    local st
    st=$(dev_state) || st=""
    if [[ -n $st ]]; then say "$1" "$2" "$(jq -cn --argjson dev "$st" '{dev: $dev}')"; else say "$1" "$2"; fi
}

dev_set() {   # COMMAND DONE-MESSAGE
    local out rc
    out=$(phone_sh "$1"); rc=$?
    if failed "$rc" "$out"; then dev_answer false "$(why "$out" "The phone refused it")"; return; fi
    dev_answer true "$2"
}

dev_anim() {
    local v=${1:-} cmd="" k
    case $v in
        1|0.5|0) ;;
        *) say false "Pick 1x, 0.5x or off"; return ;;
    esac
    for k in window_animation_scale transition_animation_scale animator_duration_scale; do cmd+="settings put global $k $v; "; done
    case $v in
        1)   dev_set "$cmd" "Animations are at normal speed" ;;
        0.5) dev_set "$cmd" "Animations run twice as fast. 1x puts them back." ;;
        0)   dev_set "$cmd" "Animations are off. 1x puts them back." ;;
    esac
}

dev_touches() {
    case ${1:-} in
        1) dev_set "settings put system show_touches 1" "Taps show as dots. Off puts it back." ;;
        0) dev_set "settings put system show_touches 0" "Taps are not shown" ;;
        *) say false "Pick on or off" ;;
    esac
}

dev_awake() {
    case ${1:-} in
        1) dev_set "settings put global stay_on_while_plugged_in 7" "The screen stays on while charging. Off puts it back." ;;
        0) dev_set "settings put global stay_on_while_plugged_in 0" "The screen can turn off while charging" ;;
        *) say false "Pick on or off" ;;
    esac
}

# A port number from 1 to 65535 (10# so a leading zero isn't octal).
port_ok() { [[ ${1:-} =~ ^[0-9]{1,5}$ ]] && (( 10#$1 >= 1 && 10#$1 <= 65535 )); }

reverse_add() {   # PHONE-PORT [LAPTOP-PORT]
    local p=${1:-} l=${2:-} out rc
    [[ -n $l ]] || l=$p
    port_ok "$p" && port_ok "$l" || { say false "Ports are numbers from 1 to 65535"; return; }
    p=$((10#$p)); l=$((10#$l))
    out=$(adbt 15 reverse "tcp:$p" "tcp:$l" 2>&1 </dev/null | tr -d '\r'); rc=$?
    if (( rc != 0 )); then
        if [[ -z $(trouble "$out") ]] && grep -qiE 'bind|permission|denied|in use' <<<"$out"; then
            if (( p < 1024 )); then dev_answer false "The phone won't open port $p: ports under 1024 are reserved. Pick a higher one."
            else dev_answer false "The phone couldn't open port $p: another app may be using it."; fi
        else
            dev_answer false "$(why "$out" "Couldn't forward it")"
        fi
        return
    fi
    dev_answer true "On the phone, localhost:$p now reaches port $l on this laptop"
}

reverse_remove() {   # PHONE-PORT
    local p=${1:-} out rc
    port_ok "$p" || { say false "Ports are numbers from 1 to 65535"; return; }
    p=$((10#$p))
    out=$(adbt 15 reverse --remove "tcp:$p" 2>&1 </dev/null | tr -d '\r'); rc=$?
    if (( rc != 0 )); then
        if [[ -n $(trouble "$out") ]]; then dev_answer false "$(trouble "$out")"; else dev_answer false "Port $p wasn't forwarded"; fi
        return
    fi
    dev_answer true "Port $p isn't forwarded any more"
}

reverse_clear() {
    local out rc
    out=$(adbt 15 reverse --remove-all 2>&1 </dev/null | tr -d '\r'); rc=$?
    if (( rc != 0 )); then dev_answer false "$(why "$out" "Couldn't clear them")"; return; fi
    dev_answer true "No ports are forwarded now"
}

# ── is adb in use ───────────────────────────────────────────────────────────
# A recording that runs on its own, an install on its way, and the terminals
# with adb logcat and adb shell, all die with adb's server: whoever stops that
# server asks first.
adb_busy() {
    local what=""
    if state_init && rec_busy; then what="a screen recording"
    elif pgrep -f -- 'phone-adb\.sh [A-Za-z0-9._:-]+ install ' >/dev/null; then what="an app install"
    elif pgrep -f -- '--title Phone (logcat|shell)( |$)' >/dev/null; then what="a terminal window"; fi
    if [[ -n $what ]]; then say true "Busy: $what" '{"busy": true}'; return 0; fi
    say true "" '{"busy": false}'
    return 1
}

# ── main ────────────────────────────────────────────────────────────────────
[[ ${1:-} == busy && $# -eq 1 ]] && { adb_busy; exit $?; }
SERIAL=${1:-}
ACTION=${2:-}
if (( $# >= 2 )); then shift 2; else shift $#; fi

[[ $SERIAL =~ ^[A-Za-z0-9._:][A-Za-z0-9._:-]*$ ]] || { say false "That isn't a phone's serial"; exit 0; }

case $ACTION in
    apks)           apks_json ;;
    install)        need_adb && install_apk "${1:-}" ;;
    shot)           need_adb && shot ;;
    copy-image)     copy_image "${1:-}" ;;
    open-file)      open_file "${1:-}" ;;
    rec-start)      need_adb && rec_start ;;
    rec-status)     rec_status_json ;;
    rec-stop)       rec_stop ;;
    rec-run)        rec_run "${1:-}" "${2:-}"; say true "" ;;
    type)           need_adb && type_text "${1-}" ;;
    key)            need_adb && press_key "${1:-}" ;;
    link)           need_adb && open_link "${1-}" ;;
    logs)           need_adb && logs_json ;;
    logcat-live)    if terminal "Phone logcat" 'adb -s "$1" logcat -v color; echo; read -rp "Logcat ended: press Enter to close. "'
                    then say true "Live logcat is open in a terminal"; else say false "kitty isn't installed"; fi ;;
    shell)          if terminal "Phone shell" 'adb -s "$1" shell || { echo; read -rp "adb shell failed: press Enter to close. "; }'
                    then say true "A shell on the phone is open in a terminal"; else say false "kitty isn't installed"; fi ;;
    dev)            need_adb && dev_json ;;
    anim)           need_adb && dev_anim "${1:-}" ;;
    touches)        need_adb && dev_touches "${1:-}" ;;
    awake)          need_adb && dev_awake "${1:-}" ;;
    reverse-add)    need_adb && reverse_add "${1:-}" "${2:-}" ;;
    reverse-remove) need_adb && reverse_remove "${1:-}" ;;
    reverse-clear)  need_adb && reverse_clear ;;
    *)              say false "Unknown action" ;;
esac
exit 0
