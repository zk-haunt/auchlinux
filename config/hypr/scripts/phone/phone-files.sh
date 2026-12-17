#!/usr/bin/env bash
# Phone files: the Files tab of the Tools card's Phone page
# (config/quickshell/auch/tools/PhoneFiles.qml). Browse the phone's shared storage
# and a folder of this laptop, copy between them, rename, delete, make a
# folder, open a phone file here, and fetch the new camera photos.
#
#   phone-files.sh SERIAL ACTION [ARGS...]
#
# SERIAL is the phone's adb serial (checked, and always passed as `adb -s`);
# the actions for the laptop's side take it too, so the page calls everything
# one way. Every action prints ONE JSON line {"ok": bool, "msg": "...", ...}.
#
# Quick (answer at once):
#   places                       the quick places of both sides
#   list-phone PATH              what is in a folder of the phone's storage
#   list-laptop PATH             what is in a folder under the home folder
#   mkdir-phone DIR NAME         a new folder      (mkdir-laptop the same)
#   rename-phone DIR OLD NEW     rename one entry  (rename-laptop the same)
#   photos-scan                  how many camera photos are new
# Long (a detached worker does it and the action returns at once; the page
# asks "status" every moment and shows the progress):
#   copy-to-laptop DEST DIR NAME...   phone folder DIR -> laptop folder DEST
#   send-to-phone DEST DIR NAME...    laptop folder DIR -> phone folder DEST
#   delete-phone DIR NAME...          gone for good (the phone has no trash)
#   delete-laptop DIR NAME...         into the Trash (gio trash)
#   photos                       the new camera photos -> ~/Pictures/Phone
#   open DIR NAME                one phone file -> a cache folder -> xdg-open
#   status                       the running (or last) job: state, progress
#   cancel                       stop the running job
#   ack                          forget a finished job once it was shown
#   busy                         {"busy": true, "kind", "label"} while a job runs (adb must stay up:
#                                no release, Disconnect or Forget then); {"busy": false} otherwise
#
# Paths: only /sdcard (or /storage/emulated/0) on the phone and only the home
# folder on the laptop; no "..", no control characters, and everything that
# goes to the phone's shell is single-quoted. Names the page sends are single
# path components of a folder, and the paths built from them are absolute, so
# nothing can reach a command as an option. Delete and rename leave the
# standard folders alone (the phone's storage root, DCIM, Download, Camera...;
# the laptop's home folder, Downloads...); send leaves out links that lead out
# of the home folder; open does not open what the desktop would run.
#
# Android's toybox has `stat -c` but no find -printf, and `ls -la` dates are
# minute-only, so the listing is one `stat -c '%F|%s|%Y|%n'` over the folder.

set -uo pipefail

SELF=$(readlink -f -- "$0")
SERIAL=${1:-}
ACTION=${2:-}
shift $(( $# < 2 ? $# : 2 ))

AUCH_CACHE="${XDG_CACHE_HOME:-$HOME/.cache}/auch"
STATE="${XDG_RUNTIME_DIR:-/tmp}/auch-phone-files"   # the running job, private
JOB="$STATE/job.json"
HOME_REAL=$(realpath -m -- "$HOME")
CAMERA=/sdcard/DCIM/Camera
PHOTOS_DIR="$HOME_REAL/Pictures/Phone"              # where the new photos land
OPEN_DIR="$AUCH_CACHE/phone/open"                   # phone files opened here
MEDIA_RE='\.(jpe?g|png|webp|heic|heif|avif|gif|bmp|dng|arw|cr2|nef|raw|mp4|mov|mkv|webm|3gp|m4v|avi|mpg|mpeg)$'

# say OK MESSAGE [EXTRA-JSON-OBJECT]: the one line every action prints.
say() {
    local extra=${3:-}
    [[ -n $extra ]] || extra='{}'
    jq -cn --argjson ok "$1" --arg msg "$2" --argjson extra "$extra" '{ok: $ok, msg: $msg} + $extra'
}
GONE="The phone isn't answering: is it connected and unlocked?"

# ── small helpers ───────────────────────────────────────────────────────────
# q TEXT: TEXT as one word for the phone's shell (single quotes, ' escaped).
q() {
    local s=${1//\'/\'\\\'\'}
    printf "'%s'" "$s"
}
plural() {   # 3 "file" -> 3 files; 3 "photo or video" "photos and videos" -> 3 photos and videos
    if (( $1 == 1 )); then printf '1 %s' "$2"; else printf '%s %s' "$1" "${3:-${2}s}"; fi
}
hsize() {   # bytes -> "340 KB", "1.2 GB" (1024s, as the page writes them)
    awk -v b="${1:-0}" 'BEGIN { split("B KB MB GB TB", u, " "); i = 1; while (b >= 1024 && i < 5) { b /= 1024; i++ }
        f = (i > 1 && b < 10) ? "%.1f %s" : "%d %s"; printf f, b, u[i] }'
}
tilde() { printf '%s\n' "${1/#"$HOME_REAL"/\~}"; }   # /home/me/Downloads -> ~/Downloads
now() { printf '%(%s)T' -1; }
clip() { local s=$1 n=${2:-48}; (( ${#s} > n )) && s="${s:0:n-1}…"; printf '%s' "$s"; }   # a long name, cut

# A path on the phone's shared storage, written /sdcard/...: /storage/emulated/0
# is the same place. Fails for anything else, for "..", ".", empty parts and
# control characters.
phone_path() {
    local p=${1:-}
    [[ $p == /storage/emulated/0 || $p == /storage/emulated/0/* ]] && p=/sdcard${p#/storage/emulated/0}
    p=${p%/}
    [[ $p == /sdcard || $p == /sdcard/* ]] || return 1
    [[ $p =~ [[:cntrl:]] ]] && return 1
    case $p/ in */../*|*/./*|*//*) return 1 ;; esac
    printf '%s\n' "$p"
}
# A path under the home folder, symlinks resolved (a link that leaves the home
# folder does not count as inside it). The folder need not exist yet.
local_path() {
    local p=${1:-} r
    p=${p%/}
    [[ $p == /* && ! $p =~ [[:cntrl:]] ]] || return 1
    case $p/ in */../*|*/./*|*//*) return 1 ;; esac
    r=$(realpath -m -- "$p") || return 1
    [[ $r == "$HOME_REAL" || $r == "$HOME_REAL"/* ]] || return 1
    printf '%s\n' "$r"
}
# One name inside a folder: no slash, not . or .., no control characters.
ok_name() { [[ -n ${1:-} && $1 != . && $1 != .. && $1 != */* && ! $1 =~ [[:cntrl:]] && ${#1} -le 255 ]]; }
# A name somebody typed for a new entry: also not hidden, no leading dash.
ok_new_name() { ok_name "${1:-}" && [[ $1 != .* && $1 != -* && $1 != ' '* ]]; }
all_names_ok() { local n; for n in "$@"; do ok_name "$n" || return 1; done; (( $# > 0 )); }
BAD_NAME="That isn't a name it can have (no slash, and it can't start with a dot or a dash)"

# The folder the user's own list gives for KEY (XDG_DOWNLOAD_DIR=...), else HOME/DEFAULT.
user_dir() {
    local f="${XDG_CONFIG_HOME:-$HOME/.config}/user-dirs.dirs" line v
    if line=$(grep -m1 "^XDG_$1_DIR=" "$f" 2>/dev/null); then
        v=${line#*=}; v=${v//\"/}; v=${v/#\$HOME/$HOME}
        [[ $v == /* ]] && { printf '%s\n' "$v"; return; }
    fi
    printf '%s\n' "$HOME/$2"
}

# ── the phone ───────────────────────────────────────────────────────────────
# on_phone CMD [SECONDS]: CMD in the phone's shell, no stdin, no stderr, no CRs.
on_phone() {
    timeout "${2:-30}" adb -s "$SERIAL" shell "$1" </dev/null 2>/dev/null | tr -d '\r'
}
# phone_run CMD [SECONDS]: CMD with its errors folded into its output. PR_OUT
# is the output, PR_RC the exit status (255 when the phone did not answer).
phone_run() {
    local raw
    raw=$(on_phone "{ $1; } 2>&1; echo \"@@rc=\$?\"" "${2:-30}")
    PR_RC=255; PR_OUT=$raw
    if [[ $raw == *@@rc=* ]]; then PR_RC=${raw##*@@rc=}; PR_OUT=${raw%@@rc=*}; fi
    PR_RC=${PR_RC//[^0-9]/}; PR_RC=${PR_RC:-255}
    PR_OUT=${PR_OUT%$'\n'}
}
# Is the phone there? (before a long job starts: a clear answer at once)
need_phone() {
    command -v adb >/dev/null || { say false "adb isn't installed"; return 1; }
    [[ $(timeout 8 adb -s "$SERIAL" get-state 2>/dev/null) == device ]] || { say false "$GONE"; return 1; }
}

# The stat lines of a phone folder or of some names in it (one line per entry,
# "TYPE|SIZE|MTIME|./NAME": what `stat -c` prints) become JSON [{n, d, s, t}]
# (name, folder?, bytes, mtime in seconds): `stat_entries` reads them on stdin
# (jq -Rn). Only regular files and folders count (the type word is "regular
# file", "regular empty file" or "directory"; anything starting so is taken), and
# hidden names and names with control characters are left out. So is a name that
# spans lines: a line that does not look like a record is the rest of the one
# before it, and @@end closes the list.
read -r -d '' JQ_STAT <<'EOF'
def startsrec: . == "@@end" or test("^[^|]+\\|[0-9]+\\|[0-9]+\\|\\./");
def stat_entries:
  [inputs] as $L
  | [range(0; $L | length) as $i
     | $L[$i]
     | capture("^(?<ty>[^|]+)\\|(?<s>[0-9]+)\\|(?<t>[0-9]+)\\|\\./(?<n>.*)$")?
     | select(. != null and (.ty | startswith("regular") or startswith("directory")))
     | select($i + 1 >= ($L | length) or ($L[$i + 1] | startsrec))
     | select(.n | test("^\\.") or test("[\u0001-\u001f\u007f]") | not)
     | {n: .n, d: (.ty | startswith("directory")), s: (.s | tonumber), t: (.t | tonumber)}];
EOF
# The same shape for a laptop folder: NUL-ended "TYPE TAB SIZE TAB MTIME TAB NAME" on stdin (jq -Rs).
read -r -d '' JQ_LOCAL <<'EOF'
def local_entries:
  split("\u0000") | map(select(. != "") | split("\t")
    | {n: (.[3:] | join("\t")), d: (.[0] == "d"), s: (.[1] | tonumber? // 0), t: (.[2] | tonumber? // 0 | floor)}
    | select(.n | test("^\\.") or test("[\u0001-\u001f\u007f]") | not));
EOF
# JSON entries on stdin -> NUL-ended "d|f TAB size TAB mtime TAB name" records for a bash loop
entries_nul() { jq -j '.[] | "\(if .d then "d" else "f" end)\t\(.s)\t\(.t)\t\(.n)\u0000"'; }

# phone_raw_ls DIR: the stat lines of a phone folder, then @@end; or @@missing (no such
# folder), @@denied (it is there, but this shell may not read it) or @@toomany. A
# folder of tens of thousands of names can overflow one command line (stat then
# does not even start: status 126): it is read again 400 names at a time.
phone_raw_ls() {
    on_phone "[ -d $(q "$1") ] || { echo @@missing; exit 0; }; cd $(q "$1") 2>/dev/null || { echo @@denied; exit 0; }; set -- ./*; if [ -e \"\$1\" ] || [ -L \"\$1\" ]; then stat -c '%F|%s|%Y|%n' \"\$@\" 2>/dev/null; rc=\$?; if [ \$rc -ge 126 ]; then printf '%s\\0' ./* | xargs -0 -n 400 stat -c '%F|%s|%Y|%n' 2>/dev/null; rc=\$?; [ \$rc -ge 126 ] && { echo @@toomany; exit 0; }; fi; fi; echo @@end" 120
}
# phone_raw_stat DIR NAME...: the same for some names of a folder (100 a call:
# the phone's shell takes one command of about 128 KB).
phone_raw_stat() {
    local dir=$1 c n; shift
    while (( $# )); do
        c="cd $(q "$dir") 2>/dev/null || exit 0; stat -c '%F|%s|%Y|%n'"
        for n in "${@:1:100}"; do c+=" $(q "./$n")"; done
        shift $(( $# < 100 ? $# : 100 ))
        on_phone "$c 2>/dev/null" 60
    done
    echo @@end
}

# What is in a folder, by name, for the loops of a transfer: type (d | f),
# bytes, mtime. I* is what is read, P* the destination folder on the phone.
declare -A IT=() IS=() IM=() PT=() PS=() PM=()
fill_from_raw() {   # I|P: the stat lines on stdin go to the I* or the P* arrays
    local rec t s m n
    while IFS= read -r -d '' rec; do
        t=${rec%%$'\t'*}; rec=${rec#*$'\t'}; s=${rec%%$'\t'*}; rec=${rec#*$'\t'}; m=${rec%%$'\t'*}; n=${rec#*$'\t'}
        if [[ $1 == I ]]; then IT[$n]=$t; IS[$n]=$s; IM[$n]=$m; else PT[$n]=$t; PS[$n]=$s; PM[$n]=$m; fi
    done < <(jq -R -n -c "$JQ_STAT stat_entries" | entries_nul)
}
# phone_dir_sizes DIR NAME...: IS gets the size of each folder (the bar only
# wants a guess; 0 when the phone won't say)
phone_dir_sizes() {
    local dir=$1 c n line; shift
    (( $# )) || return 0
    c="cd $(q "$dir") 2>/dev/null || exit 0"
    for n in "$@"; do c+="; du -sk $(q "./$n") 2>/dev/null"; done
    while IFS= read -r line; do
        [[ $line =~ ^([0-9]+)[[:space:]]+\./(.*)$ ]] && IS[${BASH_REMATCH[2]}]=$(( BASH_REMATCH[1] * 1024 ))
    done < <(on_phone "$c" 120)
}

# ── places and lists ────────────────────────────────────────────────────────
places_json() {
    local raw d shot pj lj start="" lstart lp
    local -a pl=() ll=()
    if command -v adb >/dev/null; then
        # one round trip: which of the usual folders exist, and which of the
        # screenshot folders (Android has used each of these) changed last
        raw=$(on_phone 'for d in Download DCIM/Camera Pictures Documents Music Movies; do [ -d "/sdcard/$d" ] && echo "D $d"; done; for p in /sdcard/Pictures/Screenshots /sdcard/DCIM/Screenshots /sdcard/Screenshots; do [ -d "$p" ] && echo "S $(stat -c %Y "$p") $p"; done' 20)
        has() { grep -qxF "D $1" <<<"$raw"; }
        has Download && { pl+=("Download"$'\t'"/sdcard/Download"); start=/sdcard/Download; }
        has DCIM/Camera && pl+=("Camera"$'\t'"$CAMERA")
        shot=$(sed -n 's/^S \([0-9]*\) \(.*\)$/\1\t\2/p' <<<"$raw" | sort -s -t$'\t' -k1,1nr | head -n1 | cut -f2)
        [[ -n $shot ]] && pl+=("Screenshots"$'\t'"$shot")
        for d in Pictures Documents Music Movies; do has "$d" && pl+=("$d"$'\t'"/sdcard/$d"); done
    fi
    pj=$(printf '%s\n' "${pl[@]}" | jq -Rn '[inputs | split("\t") | select(length == 2) | {name: .[0], path: .[1]}]')
    # this laptop: the user's own folders that exist (Downloads is where it starts)
    mkdir -p -- "$HOME_REAL/Downloads" 2>/dev/null
    for d in "Downloads DOWNLOAD Downloads" "Documents DOCUMENTS Documents" "Pictures PICTURES Pictures" "Music MUSIC Music" "Videos VIDEOS Videos" "Desktop DESKTOP Desktop"; do
        set -- $d
        lp=$(local_path "$(user_dir "$2" "$3")") || continue
        [[ -d $lp && $lp != "$HOME_REAL" ]] && ll+=("$1"$'\t'"$lp")
    done
    [[ -d $PHOTOS_DIR ]] && ll+=("Phone photos"$'\t'"$PHOTOS_DIR")
    lj=$(printf '%s\n' "${ll[@]}" | jq -Rn '[inputs | split("\t") | select(length == 2) | {name: .[0], path: .[1]}]')
    lstart=$(local_path "$(user_dir DOWNLOAD Downloads)") && [[ -d $lstart ]] || lstart=$HOME_REAL
    jq -cn --argjson p "$pj" --argjson l "$lj" --arg home "$HOME_REAL" --arg lstart "$lstart" --arg pstart "${start:-/sdcard}" \
        '{ok: true, msg: "", phone: {root: "/sdcard", start: $pstart, places: $p}, laptop: {root: $home, start: $lstart, places: $l}}'
}

list_phone() {
    local dir raw
    dir=$(phone_path "${1:-}") || { say false "That folder isn't on the phone's storage"; return; }
    command -v adb >/dev/null || { say false "adb isn't installed"; return; }
    raw=$(phone_raw_ls "$dir")
    [[ $raw == @@missing* ]] && { say false "That folder isn't on the phone" '{"missing": true}'; return; }
    [[ $raw == @@denied* ]] && { say false "Android keeps this folder private: the phone won't let it be read from here"; return; }
    [[ $(tail -n1 <<<"$raw") == @@toomany ]] && { say false "That folder holds too many things for the phone to list at once"; return; }
    [[ $(tail -n1 <<<"$raw") == @@end ]] || { say false "$GONE"; return; }
    printf '%s\n' "$raw" | jq -cRn --arg path "$dir" "$JQ_STAT"' stat_entries as $e | {ok: true, msg: "", side: "phone", root: "/sdcard", path: $path, entries: $e}'
}

list_laptop() {
    local dir l r
    local -a hide=()
    dir=$(local_path "${1:-}") || { say false "That folder is outside your home folder"; return; }
    # the Downloads folder is where the tab starts: made when it is not there yet
    if [[ ! -d $dir && $dir == "$(local_path "$(user_dir DOWNLOAD Downloads)")" ]]; then mkdir -p -- "$dir" 2>/dev/null; fi
    [[ -d $dir ]] || { say false "That folder isn't there" '{"missing": true}'; return; }
    # a link that leads out of the home folder is left out: a click could not open it
    while IFS= read -r -d '' l; do
        r=$(realpath -m -- "$l")
        [[ $r == "$HOME_REAL" || $r == "$HOME_REAL"/* ]] || hide+=("${l##*/}")
    done < <(find "$dir" -mindepth 1 -maxdepth 1 -type l -print0 2>/dev/null)
    find -L "$dir" -mindepth 1 -maxdepth 1 \( -type d -o -type f \) -printf '%y\t%s\t%T@\t%f\0' 2>/dev/null |
        jq -cRs --arg path "$dir" --arg root "$HOME_REAL" --argjson hide "$(printf '%s\n' "${hide[@]}" | jq -Rn '[inputs]')" \
            "$JQ_LOCAL"' local_entries | map(select(.n as $n | $hide | index($n) | not)) as $e | {ok: true, msg: "", side: "laptop", root: $root, path: $path, entries: $e}'
}

# ── small changes ───────────────────────────────────────────────────────────
mkdir_phone() {
    local dir name=${2:-}
    dir=$(phone_path "${1:-}") || { say false "That folder isn't on the phone's storage"; return; }
    ok_new_name "$name" || { say false "$BAD_NAME"; return; }
    phone_run "if [ -e $(q "$dir/$name") ]; then echo @@exists; else mkdir $(q "$dir/$name"); fi"
    case $PR_OUT in *@@exists*) say false "\"$(clip "$name")\" is there already"; return ;; esac
    (( PR_RC == 255 )) && { say false "$GONE"; return; }
    (( PR_RC == 0 )) && say true "Made the folder \"$(clip "$name")\"" || say false "The phone refused to make it${PR_OUT:+ ($(clip "$PR_OUT" 80))}"
}
mkdir_laptop() {
    local dir name=${2:-}
    dir=$(local_path "${1:-}") || { say false "That folder is outside your home folder"; return; }
    ok_new_name "$name" || { say false "$BAD_NAME"; return; }
    [[ -e $dir/$name || -L $dir/$name ]] && { say false "\"$(clip "$name")\" is there already"; return; }
    mkdir -- "$dir/$name" 2>/dev/null && say true "Made the folder \"$(clip "$name")\"" || say false "Couldn't make that folder here"
}

# The phone's media database does not hear about a rename or a new file by
# itself: ask it to look (best effort; the answer is ignored).
uri_of() { jq -rn --arg p "$1" '"file://" + ($p | split("/") | map(@uri) | join("/"))'; }
scan_cmd() {   # PATH...: the phone-shell commands that ask for each to be scanned
    local p c=""
    for p in "$@"; do c+="am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d $(q "$(uri_of "$p")") >/dev/null 2>&1; "; done
    printf '%s' "$c"
}

rename_phone() {
    local dir old=${2:-} new=${3:-}
    dir=$(phone_path "${1:-}") || { say false "That folder isn't on the phone's storage"; return; }
    ok_name "$old" || { say false "That isn't a name on the phone"; return; }
    ok_new_name "$new" || { say false "$BAD_NAME"; return; }
    phone_protected "$dir/$old" && { say false "\"$(clip "$old")\" is one of the phone's own folders: it keeps its name"; return; }
    phone_run "if [ -e $(q "$dir/$new") ]; then echo @@exists; elif [ ! -e $(q "$dir/$old") ]; then echo @@gone; else mv $(q "$dir/$old") $(q "$dir/$new") && { $(scan_cmd "$dir/$old" "$dir/$new") true; }; fi"
    case $PR_OUT in
        *@@exists*) say false "\"$(clip "$new")\" is there already"; return ;;
        *@@gone*) say false "\"$(clip "$old")\" isn't on the phone any more"; return ;;
    esac
    (( PR_RC == 255 )) && { say false "$GONE"; return; }
    (( PR_RC == 0 )) && say true "Renamed to \"$(clip "$new")\"" || say false "The phone refused the new name${PR_OUT:+ ($(clip "$PR_OUT" 80))}"
}
rename_laptop() {
    local dir old=${2:-} new=${3:-}
    dir=$(local_path "${1:-}") || { say false "That folder is outside your home folder"; return; }
    ok_name "$old" || { say false "That isn't a name here"; return; }
    ok_new_name "$new" || { say false "$BAD_NAME"; return; }
    local_protected "$dir/$old" && { say false "\"$(clip "$old")\" is one of your standard folders: it keeps its name"; return; }
    [[ -e $dir/$old || -L $dir/$old ]] || { say false "\"$(clip "$old")\" isn't there any more"; return; }
    [[ -e $dir/$new || -L $dir/$new ]] && { say false "\"$(clip "$new")\" is there already"; return; }
    mv -- "$dir/$old" "$dir/$new" 2>/dev/null && say true "Renamed to \"$(clip "$new")\"" || say false "Couldn't rename it"
}

# The standard folders of the phone's storage and the ones that hold its
# photos: deleting or renaming one of THESE (not what is in them) is refused.
# The phone's storage does not tell "download" from "Download": neither do we.
phone_protected() {   # PATH: succeeds for a path that must stay
    local p=${1#/sdcard}
    case ${p,,} in
        ""|/alarms|/android|/audiobooks|/dcim|/documents|/download|/movies|/music|/notifications|/pictures|/podcasts|/recordings|/ringtones) return 0 ;;
        /android/data|/android/obb|/android/media|/dcim/camera|/dcim/screenshots|/pictures/screenshots) return 0 ;;
    esac
    return 1
}
# ... and on the laptop: the home folder, the user's own standard folders, the photos folder.
local_protected() {
    local p=$1 e d
    [[ $p == "$HOME_REAL" || $p == "$PHOTOS_DIR" ]] && return 0
    for e in "DOWNLOAD Downloads" "DOCUMENTS Documents" "PICTURES Pictures" "MUSIC Music" "VIDEOS Videos" "DESKTOP Desktop" "TEMPLATES Templates" "PUBLICSHARE Public"; do
        set -- $e
        d=$(realpath -m -- "$(user_dir "$1" "$2")")
        [[ $p == "$d" ]] && return 0
    done
    return 1
}

# ── the new photos ──────────────────────────────────────────────────────────
# One mark per phone: the newest modification time (seconds) such that every
# camera file up to it was copied, kept under the phone's own serial number (the
# adb serial of a Wi-Fi link changes). Without a mark everything is new.
hw_key() {
    local k
    k=$(on_phone 'getprop ro.serialno' 10 | head -n1)
    k=${k//[^A-Za-z0-9._-]/_}
    printf '%s\n' "${k:-unknown}"
}
mark_file() { printf '%s/phone/photos-%s.mark\n' "$AUCH_CACHE" "$1"; }

# photos_pick: PICK = the camera photos and videos to fetch, oldest first (newer
# than the mark, or all without one) and not on the laptop already (same size
# and time). Fills I*. P_FIRST=1 without a mark. Returns 2 for no camera
# folder, 3 when the phone did not answer.
photos_pick() {
    local raw f rec t s m n
    local -a rows=()
    PICK=(); P_FIRST=0; P_MARK=0
    f=$(mark_file "$(hw_key)")
    if [[ -r $f ]] && read -r P_MARK <"$f" && [[ $P_MARK =~ ^[0-9]+$ ]]; then :; else P_MARK=0; P_FIRST=1; fi
    raw=$(phone_raw_ls "$CAMERA")
    [[ $raw == @@missing* || $raw == @@denied* ]] && return 2
    [[ $(tail -n1 <<<"$raw") == @@end ]] || return 3
    IT=(); IS=(); IM=()
    while IFS= read -r -d '' rec; do
        t=${rec%%$'\t'*}; rec=${rec#*$'\t'}; s=${rec%%$'\t'*}; rec=${rec#*$'\t'}; m=${rec%%$'\t'*}; n=${rec#*$'\t'}
        [[ $t == f && ${n,,} =~ $MEDIA_RE ]] || continue
        (( P_FIRST )) || (( m > P_MARK )) || continue
        if [[ -f $PHOTOS_DIR/$n && $(stat -c '%s %Y' -- "$PHOTOS_DIR/$n") == "$s $m" ]]; then continue; fi
        IT[$n]=f; IS[$n]=$s; IM[$n]=$m
        rows+=("$m"$'\t'"$n")
    done < <(printf '%s\n' "$raw" | jq -R -n -c "$JQ_STAT stat_entries" | entries_nul)
    if (( ${#rows[@]} )); then mapfile -t PICK < <(printf '%s\n' "${rows[@]}" | sort -s -t$'\t' -k1,1n | cut -f2-); fi
    return 0
}

photos_scan() {
    local rc bytes=0 name
    command -v adb >/dev/null || { say false "adb isn't installed"; return; }
    photos_pick; rc=$?
    (( rc == 2 )) && { say false "This phone has no Camera folder (DCIM/Camera)"; return; }
    (( rc == 0 )) || { say false "$GONE"; return; }
    for name in "${PICK[@]}"; do bytes=$((bytes + ${IS[$name]:-0})); done
    jq -cn --argjson n "${#PICK[@]}" --argjson bytes "$bytes" --argjson first "$([[ $P_FIRST == 1 ]] && echo true || echo false)" \
        --argjson mark "$P_MARK" --arg dest "$(tilde "$PHOTOS_DIR")" \
        '{ok: true, msg: "", count: $n, bytes: $bytes, first: $first, mark: $mark, dest: $dest}'
}

# ── the running job ─────────────────────────────────────────────────────────
# The state lives in one JSON file the worker rewrites as it goes (atomically);
# J_* hold it while the worker runs.
J_STATE=idle; J_KIND=""; J_LABEL=""; J_NAME=""; J_MSG=""; J_OK=true
J_DONE=0; J_TOTAL=0; J_BYTES=0; J_TOTALB=0; J_SKIP=0; J_FAIL=0; J_PID=0; J_DEST=""
J_LAST=0
job_save() {   # [force]: writes the state; saves that come too quickly after one are dropped
    local nowus=${EPOCHREALTIME/./}
    if [[ ${1:-} != force ]] && (( nowus - J_LAST < 150000 )); then return; fi
    J_LAST=$nowus
    jq -cn --arg state "$J_STATE" --arg kind "$J_KIND" --arg label "$J_LABEL" --arg name "$J_NAME" --arg msg "$J_MSG" --arg dest "$J_DEST" \
        --argjson ok "$J_OK" --argjson done "$J_DONE" --argjson total "$J_TOTAL" --argjson bytes "$J_BYTES" --argjson totalBytes "$J_TOTALB" \
        --argjson skipped "$J_SKIP" --argjson failed "$J_FAIL" --argjson pid "$J_PID" --argjson t "$(now)" \
        '{ok: $ok, state: $state, kind: $kind, label: $label, name: $name, msg: $msg, dest: $dest, done: $done, total: $total,
          bytes: $bytes, totalBytes: $totalBytes, skipped: $skipped, failed: $failed, pid: $pid, t: $t}' >"$JOB.tmp" &&
        mv -f -- "$JOB.tmp" "$JOB"
}
# The lock folder says "a worker is running". The worker lets it go BEFORE it
# writes its last state, so a job started the moment this one ends can never
# have its own lock taken away by this worker's exit.
LOCKED=0
release_lock() { (( LOCKED )) && rmdir "$STATE/lock" 2>/dev/null; LOCKED=0; }
job_finish() { release_lock; J_STATE=done; job_save force; }
job_fail() { release_lock; J_STATE=failed; J_OK=false; J_MSG=$1; job_save force; }

# Is a worker still at it? (a job just starting has no pid yet: give it 15 s)
job_alive() {
    local state pid t
    [[ -r $JOB ]] || return 1
    read -r state pid t < <(jq -r '[.state, (.pid // 0), (.t // 0)] | @tsv' "$JOB" 2>/dev/null) || return 1
    [[ $state == running ]] || return 1
    if (( pid > 0 )); then kill -0 "$pid" 2>/dev/null; else (( $(now) - t < 15 )); fi
}

status_json() {
    if [[ ! -r $JOB ]]; then say true "" '{"state": "idle"}'; return; fi
    # a worker that is gone without a last word (killed, or the machine restarted).
    # The state is read AGAIN once the worker looks gone: a worker that has just
    # finished is "not running" too, and its last word must not be overwritten.
    if [[ $(jq -r '.state' "$JOB" 2>/dev/null) == running ]] && ! job_alive && [[ $(jq -r '.state' "$JOB" 2>/dev/null) == running ]]; then
        rm -rf -- "$STATE/lock"
        jq -c '.state = "failed" | .ok = false | .msg = "The transfer stopped before it finished (a half-copied file may be left behind)"' "$JOB" >"$JOB.tmp" && mv -f -- "$JOB.tmp" "$JOB"
    fi
    jq -c 'del(.pid)' "$JOB" 2>/dev/null || say true "" '{"state": "idle"}'
}
cancel_job() {
    local pid=0 i
    job_alive || { say true "Nothing is running"; return; }
    # a job that has only just started has no pid yet: give it a moment
    for i in 1 2 3 4 5 6 7 8 9 10; do
        pid=$(jq -r '.pid // 0' "$JOB" 2>/dev/null); pid=${pid//[^0-9]/}; pid=${pid:-0}
        (( pid > 0 )) && break
        sleep 0.1
    done
    # the worker leads its own group (setsid), so this stops its adb too
    if (( pid > 0 )); then kill -TERM -- "-$pid" 2>/dev/null || kill -TERM "$pid" 2>/dev/null; fi
    say true "Stopping…"
}
busy_json() {   # for phone-menu.sh's release, Disconnect and Forget: is a transfer going on (then adb must stay)
    local what
    if job_alive; then
        what=$(jq -c '{busy: true, kind: .kind, label: .label}' "$JOB" 2>/dev/null)
        [[ -n $what ]] || what='{"busy": true}'
        say true "" "$what"
    else
        say true "" '{"busy": false}'
    fi
}
ack_job() {
    job_alive && { say true "" '{"state": "running"}'; return; }
    rm -f -- "$JOB"
    rm -rf -- "$STATE/lock"
    say true "" '{"state": "idle"}'
}

# start_job KIND ARGS...: the lock, the first state, and the detached worker.
start_job() {
    local kind=$1; shift
    mkdir -p -- "$STATE" 2>/dev/null && chmod 700 "$STATE" 2>/dev/null
    [[ -d $STATE && -O $STATE ]] || { say false "There's no private folder to keep the transfer's progress in"; return; }
    job_alive && { say false "Another transfer is still running: wait for it, or stop it first"; return; }
    rm -rf -- "$STATE/lock"
    rm -f -- "$STATE"/err.* 2>/dev/null
    mkdir -- "$STATE/lock" 2>/dev/null || { say false "Another transfer is just starting"; return; }
    J_STATE=running; J_KIND=$kind; J_LABEL="Starting"; J_PID=0; J_OK=true
    job_save force
    setsid -f "$SELF" "$SERIAL" _work "$kind" "$@" </dev/null >/dev/null 2>&1
    say true "Started" '{"started": true}'
}

# ── what the worker does ────────────────────────────────────────────────────
CUR=""; CUR_SIDE=""   # the target being written (and on which side), removed again on a stop
WHY=""                # why the last transfer failed
FAILS=(); PUSHED=(); PICK=()
ERRF=""

on_cancel() {
    trap '' TERM INT HUP
    if [[ -n $CUR ]]; then
        if [[ $CUR_SIDE == phone ]]; then on_phone "rm -rf $(q "$CUR")" 10 >/dev/null; else rm -rf -- "$CUR"; fi
    fi
    release_lock
    J_STATE=cancelled; J_OK=false
    J_MSG="Stopped: $J_DONE of $J_TOTAL done"
    job_save force
    exit 0
}

# why_of FILE: adb's complaint in a few words
why_of() {
    local w
    w=$(sed -e 's/^adb: error: //' -e 's/^adb: //' "$1" 2>/dev/null | grep -v '^$' | tail -n1)
    w=${w##*\': }   # "failed to copy 'A' to 'B': Permission denied" -> the part after the paths
    printf '%s' "$(clip "${w:-the phone refused}" 70)"
}

# A name for a new entry in DEST that does not take another's place: NAME, or
# "stem (2).ext". TAKEN is the function that knows what is there.
taken_local() { [[ -e $1/$2 || -L $1/$2 ]]; }
taken_phone() { [[ -n ${PT[$2]+x} ]]; }
free_name() {   # TAKEN DEST NAME
    local taken=$1 dest=$2 name=$3 stem ext n=2
    if ! "$taken" "$dest" "$name"; then printf '%s\n' "$name"; return; fi
    if [[ $name =~ ^(.+)(\.tar\.[A-Za-z0-9]+)$ || $name =~ ^(.+)(\.[A-Za-z0-9]{1,8})$ ]]; then stem=${BASH_REMATCH[1]}; ext=${BASH_REMATCH[2]}; else stem=$name; ext=""; fi
    while "$taken" "$dest" "$stem ($n)$ext"; do n=$((n + 1)); done
    printf '%s\n' "$stem ($n)$ext"
}

# xfer pull|push SRC TARGET KIND SIZE: one adb transfer. Small files just run;
# bigger ones are watched as they grow so the bar moves (the size of what is
# being written, on the side it is written). Sets WHY on failure and returns
# adb's status.
xfer() {
    local way=$1 src=$2 target=$3 kind=$4 size=$5 apid rc cur last=-1 still=0 tick=0 base=$J_BYTES watch=1
    WHY=""
    : >"$ERRF"
    [[ $way == push && $kind == d ]] && watch=0   # nothing to measure while a folder goes up
    if [[ $kind == f ]] && (( size < 1048576 )); then
        # nothing to watch for a small file, so a link that hangs is cut after two minutes
        # (--foreground: it stays in the worker's group, so Stop reaches it as well)
        timeout --foreground 120 adb -s "$SERIAL" "$way" "$src" "$target" </dev/null >/dev/null 2>"$ERRF"; rc=$?
        (( rc == 124 )) && WHY="the phone stopped answering"
    else
        adb -s "$SERIAL" "$way" "$src" "$target" </dev/null >/dev/null 2>"$ERRF" &
        apid=$!
        while kill -0 "$apid" 2>/dev/null; do
            sleep 0.05
            tick=$((tick + 1)); (( tick % 8 == 0 )) || continue
            cur=0
            if [[ $way == pull ]]; then
                if [[ $kind == d ]]; then cur=$(du -sb -- "$target" 2>/dev/null | cut -f1); else cur=$(stat -c %s -- "$target" 2>/dev/null); fi
            elif [[ $kind == f ]]; then
                cur=$(on_phone "stat -c %s $(q "$target") 2>/dev/null" 8 | head -n1)
            fi
            cur=${cur//[^0-9]/}; cur=${cur:-0}
            if (( cur != last )); then still=0; last=$cur; else still=$((still + 1)); fi
            J_BYTES=$((base + cur)); job_save
            # no new byte for 90 s: the link is stuck
            if (( watch && still > 225 )); then kill "$apid" 2>/dev/null; WHY="the phone stopped sending"; break; fi
        done
        wait "$apid"; rc=$?
    fi
    (( rc != 0 )) && [[ -z $WHY ]] && WHY=$(why_of "$ERRF")
    return "$rc"
}

# The shared loop of a copy, a send and the photos: WAY (pull | push), DEST
# (where it goes), SRC (where it comes from), the NAMES in SRC, oldest first
# where that matters. The caller filled I* with what each name is (type,
# bytes, mtime) and, for a push, P* with what DEST holds. A name already there
# with the same size and time counts as done; another thing of the same name
# gets "name (2)". The caller sets X_VERB (Copying), X_DEST (shown), X_ITEM and
# X_ITEMS (the nouns) and X_DO / X_DONE / X_TO (copy, Copied, to) and then
# saves the finished job. SAFE_MTIME ends up as the newest time up to which
# everything went through (a failure holds it back).
transfer_list() {
    local way=$1 dest=$2 src=$3; shift 3
    local -a names=("$@")
    local n=${#names[@]} i name tname kind size mtime totalb=0 copied=0 bytes=0 target before fail_at=0 t sum
    local -A handled=()
    SAFE_MTIME=0; FAILS=(); J_SKIP=0; J_FAIL=0; PUSHED=()
    for name in "${names[@]}"; do totalb=$((totalb + ${IS[$name]:-0})); done
    J_STATE=running; J_TOTAL=$n; J_TOTALB=$totalb; J_BYTES=0; J_DEST=$X_DEST; J_DONE=0; J_OK=true
    job_save force
    for (( i = 0; i < n; i++ )); do
        name=${names[i]}; kind=${IT[$name]:-}; size=${IS[$name]:-0}; mtime=${IM[$name]:-0}
        J_DONE=$i; J_NAME=$name; J_LABEL="$X_VERB $((i + 1)) of $n"; job_save
        if [[ -z $kind ]]; then
            J_FAIL=$((J_FAIL + 1)); FAILS+=("$(clip "$name"): it isn't there any more"); (( fail_at )) || fail_at=1; continue
        fi
        if [[ $way == pull ]]; then
            if taken_local "$dest" "$name"; then
                if [[ $kind == f && -f $dest/$name && $(stat -c '%s %Y' -- "$dest/$name") == "$size $mtime" ]]; then
                    J_SKIP=$((J_SKIP + 1)); J_BYTES=$((J_BYTES + size)); handled[$mtime]=1; continue
                fi
                tname=$(free_name taken_local "$dest" "$name")
            else
                tname=$name
            fi
            CUR_SIDE=laptop
        else
            if taken_phone "$dest" "$name"; then
                if [[ $kind == f && ${PT[$name]} == f && ${PS[$name]} == "$size" && ${PM[$name]} == "$mtime" ]]; then
                    J_SKIP=$((J_SKIP + 1)); J_BYTES=$((J_BYTES + size)); handled[$mtime]=1; continue
                fi
                tname=$(free_name taken_phone "$dest" "$name")
            else
                tname=$name
            fi
            PT[$tname]=$kind; PS[$tname]=$size; PM[$tname]=$mtime   # taken from now on
            CUR_SIDE=phone
        fi
        target=$dest/$tname; CUR=$target; before=$J_BYTES
        if xfer "$way" "$src/$name" "$target" "$kind" "$size"; then
            # adb pull gives the file the time of the copy: put back the one it had (push keeps it)
            [[ $way == pull ]] && touch -d "@$mtime" -- "$target" 2>/dev/null
            # an empty folder may arrive as nothing at all: make sure it is there
            if [[ $kind == d ]]; then
                if [[ $way == pull ]]; then mkdir -p -- "$target"; else on_phone "mkdir -p $(q "$target")" 10 >/dev/null; fi
            fi
            copied=$((copied + 1)); bytes=$((bytes + size)); J_BYTES=$((before + size)); handled[$mtime]=1
            [[ $way == push ]] && PUSHED+=("$target")
        else
            J_FAIL=$((J_FAIL + 1)); FAILS+=("$(clip "$name"): $WHY"); J_BYTES=$before; (( fail_at )) || fail_at=$(( mtime > 0 ? mtime : 1 ))
            if [[ $way == pull ]]; then rm -rf -- "$target"; else on_phone "rm -rf $(q "$target")" 10 >/dev/null; fi
        fi
        CUR=""
    done
    J_DONE=$n
    for t in "${!handled[@]}"; do (( fail_at == 0 || t < fail_at )) && (( t > SAFE_MTIME )) && SAFE_MTIME=$t; done
    if (( J_FAIL > 0 )); then
        J_OK=false
        if (( J_FAIL == 1 )); then sum="Couldn't $X_DO ${FAILS[0]}"; else sum="Couldn't $X_DO $J_FAIL of $n, the first ${FAILS[0]}"; fi
        (( copied > 0 )) && sum+=". $X_DONE $copied"
    elif (( copied == 0 )); then
        sum="Everything is in $X_DEST already"
    else
        sum="$X_DONE $(plural "$copied" "$X_ITEM" "$X_ITEMS") ($(hsize "$bytes")) $X_TO $X_DEST"
        (( J_SKIP > 0 )) && sum+=", $J_SKIP already there"
    fi
    J_MSG=$sum
}

work_copy_to_laptop() {   # DEST SRCDIR NAME...
    local dest src name raw
    local -a dirs=()
    dest=$(local_path "${1:-}") && src=$(phone_path "${2:-}") && shift 2 && all_names_ok "$@" || { job_fail "Those folders or names aren't allowed"; return; }
    mkdir -p -- "$dest" 2>/dev/null || { job_fail "Couldn't make that folder here"; return; }
    J_LABEL="Asking the phone"; job_save force
    raw=$(phone_raw_stat "$src" "$@")
    [[ $(tail -n1 <<<"$raw") == @@end ]] || { job_fail "$GONE"; return; }
    IT=(); IS=(); IM=()
    fill_from_raw I <<<"$raw"
    for name in "$@"; do [[ ${IT[$name]:-} == d ]] && dirs+=("$name"); done
    phone_dir_sizes "$src" "${dirs[@]}"
    X_VERB=Copying; X_DEST=$(tilde "$dest"); X_ITEM=item; X_ITEMS=items; X_DO=copy; X_DONE=Copied; X_TO=to
    transfer_list pull "$dest" "$src" "$@"
    job_finish
}

work_send_to_phone() {   # DEST SRCDIR NAME...
    local dest src name raw st
    local -a batch
    dest=$(phone_path "${1:-}") && src=$(local_path "${2:-}") && shift 2 && all_names_ok "$@" || { job_fail "Those folders or names aren't allowed"; return; }
    J_LABEL="Asking the phone"; job_save force
    # what the phone's folder holds already, so nothing is overwritten
    PT=(); PS=(); PM=()
    raw=$(phone_raw_ls "$dest")
    [[ $raw == @@missing* || $raw == @@denied* ]] && { job_fail "That folder isn't on the phone any more, or Android keeps it private"; return; }
    [[ $(tail -n1 <<<"$raw") == @@end ]] || { job_fail "$GONE"; return; }
    fill_from_raw P <<<"$raw"
    IT=(); IS=(); IM=()
    for name in "$@"; do
        st=$(stat -L -c '%F|%s|%Y' -- "$src/$name" 2>/dev/null) || continue
        case $st in directory*) IT[$name]=d ;; *) IT[$name]=f ;; esac
        st=${st#*|}; IS[$name]=${st%%|*}; IM[$name]=${st##*|}
        # a folder's own size is the file system's, not its contents'
        [[ ${IT[$name]} == d ]] && IS[$name]=$(du -sb -- "$src/$name" 2>/dev/null | cut -f1)
    done
    if [[ $dest == /sdcard ]]; then X_DEST="the phone's storage"; else X_DEST=$(clip "${dest#/sdcard/}" 40); fi
    X_VERB=Sending; X_ITEM=item; X_ITEMS=items; X_DO=send; X_DONE=Sent; X_TO=to
    transfer_list push "$dest" "$src" "$@"
    # ask the phone to look at what arrived, so it shows in its gallery
    while (( ${#PUSHED[@]} )); do
        batch=("${PUSHED[@]:0:20}"); PUSHED=("${PUSHED[@]:20}")
        on_phone "$(scan_cmd "${batch[@]}") true" 30 >/dev/null
    done
    job_finish
}

work_photos() {
    local rc key
    J_LABEL="Looking for new photos"; job_save force
    photos_pick; rc=$?
    (( rc == 2 )) && { job_fail "This phone has no Camera folder (DCIM/Camera)"; return; }
    (( rc == 0 )) || { job_fail "$GONE"; return; }
    if (( ${#PICK[@]} == 0 )); then
        J_MSG="No new photos since the last time"; J_TOTAL=0; job_finish; return
    fi
    mkdir -p -- "$PHOTOS_DIR" 2>/dev/null || { job_fail "Couldn't make ~/Pictures/Phone"; return; }
    X_VERB="Copying new photos"; X_DEST=$(tilde "$PHOTOS_DIR"); X_ITEM="photo or video"; X_ITEMS="photos and videos"; X_DO=copy; X_DONE=Copied; X_TO=to
    transfer_list pull "$PHOTOS_DIR" "$CAMERA" "${PICK[@]}"
    # the mark moves up to the newest time before the first failure (and not at all on a stop)
    if (( SAFE_MTIME > 0 )); then
        key=$(hw_key)
        mkdir -p -- "$(dirname -- "$(mark_file "$key")")"
        printf '%s\n' "$SAFE_MTIME" >"$(mark_file "$key")"
    fi
    job_finish
}

work_open() {   # DIR NAME
    local src name raw dir target
    src=$(phone_path "${1:-}") && name=${2:-} && ok_name "$name" || { job_fail "That file isn't allowed"; return; }
    # what the phone holds is not trusted: a file the desktop would RUN when it
    # is opened (a launcher, a Java archive, a Windows program...) is not opened
    case ${name,,} in
        *.desktop|*.jar|*.jnlp|*.appimage|*.run|*.exe|*.msi|*.bat|*.cmd|*.com|*.scr|*.pif|*.lnk|*.vbs|*.hta|*.ps1|*.reg)
            job_fail "A .${name##*.} file can start a program: not opening it here (Copy puts it in a folder instead)"; return ;;
    esac
    J_LABEL="Asking the phone"; job_save force
    raw=$(phone_raw_stat "$src" "$name")
    IT=(); IS=(); IM=()
    fill_from_raw I <<<"$raw"
    [[ ${IT[$name]:-} == f ]] || { job_fail "That isn't a file on the phone any more"; return; }
    mkdir -p -- "$OPEN_DIR" 2>/dev/null
    # an earlier day's copies go; this one gets a folder of its own, so a name never clashes
    find "$OPEN_DIR" -mindepth 1 -maxdepth 1 -mtime +0 -exec rm -rf -- {} + 2>/dev/null
    dir=$(mktemp -d -- "$OPEN_DIR/XXXXXX") || { job_fail "Couldn't make a cache folder"; return; }
    target=$dir/$name
    X_VERB="Copying to open"; X_DEST=$(tilde "$dir"); X_ITEM=file; X_ITEMS=files; X_DO=open; X_DONE=Opened; X_TO=in
    transfer_list pull "$dir" "$src" "$name"
    [[ $J_OK == true && -f $target ]] || rm -rf -- "$dir"
    if [[ $J_OK == true && -f $target ]]; then
        if command -v xdg-open >/dev/null; then
            setsid -f xdg-open "$target" </dev/null >/dev/null 2>&1
            J_MSG="Opened $(clip "$name") on this laptop"
        else
            J_MSG="Copied to $(tilde "$target"), but xdg-open isn't installed to open it"
        fi
    fi
    job_finish
}

work_delete_phone() {   # DIR NAME...
    local dir n i name c p gone failed=0 why="" bad
    local -a names batch all=()
    dir=$(phone_path "${1:-}") && shift && all_names_ok "$@" || { job_fail "That folder or those names aren't allowed"; return; }
    names=("$@"); n=${#names[@]}
    J_STATE=running; J_TOTAL=$n; J_DONE=0; J_DEST=""; J_TOTALB=0; J_LABEL="Deleting 1 of $n"; job_save force
    for (( i = 0; i < n; i += 25 )); do
        batch=("${names[@]:i:25}")
        c="rm -rf"; p=""
        for name in "${batch[@]}"; do c+=" $(q "$dir/$name")"; p+=" $(q "$dir/$name")"; done
        J_DONE=$i; J_NAME=${batch[0]}; J_LABEL="Deleting $((i + 1)) of $n"; job_save force
        # what is still there afterwards did not go
        phone_run "$c; for f in$p; do [ -e \"\$f\" ] && echo \"@@left \$f\"; done; true" 120
        if (( PR_RC == 255 )); then failed=$((failed + ${#batch[@]})); why="the phone stopped answering"
        else bad=$(grep -c '^@@left ' <<<"$PR_OUT"); failed=$((failed + bad)); (( bad > 0 )) && why="the phone refused"; fi
    done
    gone=$((n - failed))
    # tell the phone's gallery: each path when there are few, else the folder once
    if (( gone > 0 )); then
        if (( n <= 40 )); then
            for name in "${names[@]}"; do all+=("$dir/$name"); done
            on_phone "$(scan_cmd "${all[@]}") true" 30 >/dev/null
        else
            on_phone "$(scan_cmd "$dir") true" 30 >/dev/null
        fi
    fi
    J_DONE=$n; J_FAIL=$failed
    if (( failed > 0 )); then
        J_OK=false; J_MSG="Couldn't delete $(plural "$failed" item): $why"; (( gone > 0 )) && J_MSG+=". Deleted $gone"
    else
        J_MSG="Deleted $(plural "$gone" item) from the phone"
    fi
    job_finish
}

work_delete_laptop() {   # DIR NAME...
    local dir n name i=0 gone=0 failed=0
    dir=$(local_path "${1:-}") && shift && all_names_ok "$@" || { job_fail "That folder or those names aren't allowed"; return; }
    command -v gio >/dev/null || { job_fail "Needs gio to use the Trash: nothing was deleted"; return; }
    n=$#
    J_STATE=running; J_TOTAL=$n; J_DONE=0; J_DEST=""; J_TOTALB=0; job_save force
    for name in "$@"; do
        J_DONE=$i; J_NAME=$name; J_LABEL="Moving $((i + 1)) of $n to the Trash"; job_save
        if [[ -e $dir/$name || -L $dir/$name ]] && gio trash -- "$dir/$name" 2>/dev/null; then gone=$((gone + 1)); else failed=$((failed + 1)); fi
        i=$((i + 1))
    done
    J_DONE=$n; J_FAIL=$failed
    if (( failed > 0 )); then
        J_OK=false; J_MSG="Couldn't move $(plural "$failed" item) to the Trash"; (( gone > 0 )) && J_MSG+=". Moved $gone"
    else
        J_MSG="Moved $(plural "$gone" item) to the Trash"
    fi
    job_finish
}

worker() {   # KIND ARGS... (the detached process)
    local kind=$1; shift
    J_PID=$$; J_KIND=$kind; J_STATE=running; J_OK=true
    ERRF="$STATE/err.$$"
    LOCKED=1
    trap on_cancel TERM INT HUP
    trap 'rm -f -- "$ERRF" "$JOB.tmp"; release_lock' EXIT
    job_save force
    case $kind in
        copy-to-laptop) work_copy_to_laptop "$@" ;;
        send-to-phone)  work_send_to_phone "$@" ;;
        delete-phone)   work_delete_phone "$@" ;;
        delete-laptop)  work_delete_laptop "$@" ;;
        photos)         work_photos ;;
        open)           work_open "$@" ;;
        *)              job_fail "Unknown job" ;;
    esac
}

# ── starting a job (checked here, so a mistake answers at once) ─────────────
start_copy() {   # DEST DIR NAME...
    local dest src
    dest=$(local_path "${1:-}") || { say false "That laptop folder is outside your home folder"; return; }
    src=$(phone_path "${2:-}") || { say false "That folder isn't on the phone's storage"; return; }
    shift 2
    all_names_ok "$@" || { say false "Pick something to copy first"; return; }
    need_phone >/dev/null || { say false "$GONE"; return; }
    start_job copy-to-laptop "$dest" "$src" "$@"
}
start_send() {   # DEST DIR NAME...
    local dest src name
    dest=$(phone_path "${1:-}") || { say false "That folder isn't on the phone's storage"; return; }
    src=$(local_path "${2:-}") || { say false "That laptop folder is outside your home folder"; return; }
    shift 2
    all_names_ok "$@" || { say false "Pick something to send first"; return; }
    for name in "$@"; do
        [[ -e $src/$name ]] || { say false "\"$(clip "$name")\" isn't in that folder"; return; }
        # a link that leads out of the home folder would send what it points at
        local_path "$src/$name" >/dev/null || { say false "\"$(clip "$name")\" leads out of your home folder: it isn't sent"; return; }
    done
    need_phone >/dev/null || { say false "$GONE"; return; }
    start_job send-to-phone "$dest" "$src" "$@"
}
start_delete_phone() {   # DIR NAME...
    local dir name
    dir=$(phone_path "${1:-}") || { say false "That folder isn't on the phone's storage"; return; }
    shift
    all_names_ok "$@" || { say false "Pick something to delete first"; return; }
    for name in "$@"; do
        phone_protected "$dir/$name" && { say false "\"$(clip "$name")\" is one of the phone's own folders: it stays"; return; }
    done
    need_phone >/dev/null || { say false "$GONE"; return; }
    start_job delete-phone "$dir" "$@"
}
start_delete_laptop() {   # DIR NAME...
    local dir name
    dir=$(local_path "${1:-}") || { say false "That folder is outside your home folder"; return; }
    shift
    all_names_ok "$@" || { say false "Pick something to delete first"; return; }
    command -v gio >/dev/null || { say false "Needs gio to use the Trash: nothing was deleted"; return; }
    for name in "$@"; do
        local_protected "$dir/$name" && { say false "\"$(clip "$name")\" is one of your standard folders: it stays"; return; }
    done
    start_job delete-laptop "$dir" "$@"
}
start_photos() {
    need_phone >/dev/null || { say false "$GONE"; return; }
    start_job photos
}
start_open() {   # DIR NAME
    local dir name=${2:-}
    dir=$(phone_path "${1:-}") || { say false "That folder isn't on the phone's storage"; return; }
    ok_name "$name" || { say false "That isn't a file name"; return; }
    need_phone >/dev/null || { say false "$GONE"; return; }
    start_job open "$dir" "$name"
}

# ── main ────────────────────────────────────────────────────────────────────
[[ $SERIAL =~ ^[A-Za-z0-9._:-]+$ ]] || { say false "That doesn't look like a phone's serial"; exit 0; }

case $ACTION in
    places)         places_json ;;
    list-phone)     list_phone "${1:-}" ;;
    list-laptop)    list_laptop "${1:-}" ;;
    mkdir-phone)    mkdir_phone "${1:-}" "${2:-}" ;;
    mkdir-laptop)   mkdir_laptop "${1:-}" "${2:-}" ;;
    rename-phone)   rename_phone "${1:-}" "${2:-}" "${3:-}" ;;
    rename-laptop)  rename_laptop "${1:-}" "${2:-}" "${3:-}" ;;
    photos-scan)    photos_scan ;;
    copy-to-laptop) start_copy "$@" ;;
    send-to-phone)  start_send "$@" ;;
    delete-phone)   start_delete_phone "$@" ;;
    delete-laptop)  start_delete_laptop "$@" ;;
    photos)         start_photos ;;
    open)           start_open "${1:-}" "${2:-}" ;;
    status)         status_json ;;
    busy)           busy_json ;;
    cancel)         cancel_job ;;
    ack)            ack_job ;;
    _work)          [[ -d $STATE/lock ]] && worker "$@" ;;
    *)              say false "Unknown action" ;;
esac
exit 0
