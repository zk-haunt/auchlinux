#!/usr/bin/env bash
# Music: YouTube audio in mpv, with playlists. Drives the Tools card's Music
# page; with no argument, a menu.
#
#   music-menu.sh            the menu
#   music-menu.sh --status   one JSON line for the tools
#   music-menu.sh --json     the Music page's state
#   music-menu.sh ACTION…    the page's buttons (see act); one JSON line each
#
# Only our mpv (its socket) is ever stopped. Needs yt-dlp. Playlists:
# ~/Music/playlists/NAME.m3u; history: ~/Music/recently-played.m3u.

# no -e (see menu-shim.sh)
set -uo pipefail
MENU_APP="Music"; MENU_ICON="󰎈"
source "${BASH_SOURCE[0]%/*}/../lib/menu-lib.sh"

SOCK="${XDG_RUNTIME_DIR:-/tmp}/auch-music.sock"
# mpv's warnings and errors since it started, to say why nothing played
LOG="${XDG_RUNTIME_DIR:-/tmp}/auch-music.log"
MUSIC_DIR="${AUCH_MUSIC_DIR:-$HOME/Music}"
HIST="$MUSIC_DIR/recently-played.m3u"
SEP=$'\x1f'
PL_DIR="$MUSIC_DIR/playlists"
NOW="$AUCH_CACHE/music-playlist"     # name of the playlist playing, if one is

# HLS audio first: YouTube 403s mpv's plain-file fetch
FORMAT='bestaudio[protocol^=m3u8]/bestaudio/best'

have_ytdlp() { command -v yt-dlp >/dev/null; }
our_pid()    { pgrep -a -x mpv | grep -F -- "--input-ipc-server=$SOCK" | cut -d' ' -f1 | head -n1; }
playing()    { [[ -n $(our_pid) && -S $SOCK ]]; }

# one command to our mpv; prints its reply
ipc() {
    python3 - "$SOCK" "$1" <<'PY' 2>/dev/null
import json, socket, sys
s = socket.socket(socket.AF_UNIX)
s.settimeout(1.5)
s.connect(sys.argv[1])
s.sendall((json.dumps({"command": json.loads(sys.argv[2]), "request_id": 7}) + "\n").encode())
buf = b""
while True:
    chunk = s.recv(65536)
    if not chunk:
        break
    buf += chunk
    *lines, buf = buf.split(b"\n")
    for line in lines:
        try:
            m = json.loads(line)
        except ValueError:
            continue
        if m.get("request_id") == 7:          # events can arrive first; skip them
            print(json.dumps(m))
            sys.exit(0)
PY
}
prop() { ipc "[\"get_property\", \"$1\"]" | jq -r 'if .data == null then empty else .data end'; }
# several properties over one connection, a line each
props() {
    python3 - "$SOCK" "$@" <<'PY' 2>/dev/null
import json, socket, sys
names = sys.argv[2:]
s = socket.socket(socket.AF_UNIX)
s.settimeout(1.5)
s.connect(sys.argv[1])
s.sendall("".join(json.dumps({"command": ["get_property", n], "request_id": i + 1}) + "\n"
                  for i, n in enumerate(names)).encode())
got, buf = {}, b""
while len(got) < len(names):
    chunk = s.recv(65536)
    if not chunk:
        break
    buf += chunk
    *lines, buf = buf.split(b"\n")
    for line in lines:
        try:
            m = json.loads(line)
        except ValueError:
            continue
        rid = m.get("request_id")
        if isinstance(rid, int) and 1 <= rid <= len(names):
            d = m.get("data")
            got[rid] = "" if d is None else "true" if d is True else "false" if d is False else str(d)
for i in range(1, len(names) + 1):
    print(got.get(i, "").replace("\n", " "))
PY
}
clock() { local s=${1%.*}; [[ $s =~ ^[0-9]+$ ]] && printf '%d:%02d' $((s / 60)) $((s % 60)); }
vid_of() { sed -nE 's/.*[?&]v=([A-Za-z0-9_-]{11}).*/\1/p; s/.*youtu\.be\/([A-Za-z0-9_-]{11}).*/\1/p' <<<"$1" | head -n1; }

remember() {   # TITLE ID: to the top of recently-played.m3u, the last 30 kept
    local url="https://www.youtube.com/watch?v=$2"
    { printf '%s%s%s\n' "${1//$'\n'/ }" "$SEP" "$url"; pl_tracks "$HIST" | grep -v -F -- "$SEP$url"; } |
        head -n 30 | pl_write "$HIST"
}

# how mpv-mpris loads: auto (/etc/mpv/scripts), lib, or nothing
MPRIS_LIB=/usr/lib/mpv-mpris/mpris.so
mpris_how() {
    if [[ -e /etc/mpv/scripts/mpris.so || -e $HOME/.config/mpv/scripts/mpris.so ]]; then echo auto
    elif [[ -e $MPRIS_LIB ]]; then echo lib; fi
}
# YouTube resolves (else mpv just quits)
OFFLINE="No internet: YouTube can't be reached"
online() { timeout 4 getent ahosts www.youtube.com >/dev/null 2>&1; }

# our player: no window, on its socket, logging to $LOG; a watcher reports
# an early quit
start_mpv() {
    local plugin=()
    [[ $(mpris_how) == lib ]] && plugin=(--script="$MPRIS_LIB")
    setsid -f mpv --no-video --input-terminal=no --quiet --msg-module --msg-level=all=warn,cplayer=info \
        --idle=no --volume=70 --input-ipc-server="$SOCK" \
        --ytdl-format="$FORMAT" "${plugin[@]}" "$@" </dev/null >"$LOG" 2>&1
    watch_start </dev/null >/dev/null 2>&1 &
    disown
}

# why the last start played nothing ("" if it played)
failure() {
    local e
    [[ -s $LOG ]] || return 0
    grep -aqE 'cplayer: AO: |Exiting\.\.\. \(Quit\)' "$LOG" && return 0
    if grep -aqiE 'name resolution|Name or service not known|Failed to resolve|Host not found|Network is unreachable|getaddrinfo' "$LOG"; then
        echo "$OFFLINE"
    elif grep -aq '403 Forbidden' "$LOG"; then
        echo "YouTube refused the stream. yt-dlp may need updating: sudo pacman -Syu yt-dlp"
    elif e=$(grep -a -m1 -oE 'ERROR: .*' "$LOG"); then
        e=${e#ERROR: }
        echo "YouTube says: $(sed -E 's/^\[[a-z:]+\] [A-Za-z0-9_-]+: //' <<<"${e:0:160}")"
    else
        echo "mpv couldn't open it"
    fi
}

# until a sound comes (or 25 s), report an early quit
watch_start() {
    local i why
    sleep 1
    for (( i = 0; i < 48; i++ )); do
        grep -aq 'cplayer: AO: ' "$LOG" 2>/dev/null && return
        [[ -n $(our_pid) ]] || break
        sleep 0.5
    done
    [[ -n $(our_pid) ]] && return
    why=$(failure)
    [[ -n $why ]] && notify "Couldn't play it. $why"
}

stop() { local p; rm -f "$NOW"; p=$(our_pid); [[ -n $p ]] && { ipc '["quit"]' >/dev/null || kill "$p"; }; }

play() {   # URL TITLE [ID]
    online || { notify "$OFFLINE"; return 1; }
    stop
    sleep 0.3
    start_mpv --force-media-title="$2" -- "$1"
    [[ -n ${3:-} ]] && remember "$2" "$3"
    notify "Playing: $2"
}

status() {
    local v=() t p pos dur k n pl npl where=""
    if ! have_ytdlp; then
        emit "󰎈" missing "<b>Music</b>
Needs yt-dlp: open this row to install it." "needs yt-dlp: tap to install"
        return
    fi
    if playing; then
        mapfile -t v < <(props media-title pause time-pos duration playlist-pos-1 playlist-count)
        t=${v[0]:-}; p=${v[1]:-}; pos=${v[2]:-}; dur=${v[3]:-}; k=${v[4]:-}; n=${v[5]:-1}
        pl=$(head -n1 "$NOW" 2>/dev/null)
        [[ $n =~ ^[0-9]+$ ]] && (( n > 1 )) && where=" · ${pl:+$pl }$k/$n"
        emit "󰎈" active "<b>Music · $( [[ $p == true ]] && echo paused || echo playing)</b>
$(printf '%s' "${t:-?}" | esc)
$(clock "$pos") / $(clock "$dur")$(printf '%s' "$where" | esc)" "$( [[ $p == true ]] && echo "⏸" || echo "▶") ${t:-playing}$where"
    else
        npl=$(pl_names | grep -c .)
        emit "󰎈" none "<b>Music</b>
Search YouTube and play the audio.$( ((npl)) && echo " Playlists: $npl")" \
            "search YouTube and play$( ((npl)) && echo " · $npl playlist$( ((npl == 1)) || echo s)")"
    fi
}

# ten results: title<US>channel<US>duration<US>id
yt_search() {
    yt-dlp --flat-playlist --no-warnings --print "%(title)s${SEP}%(channel)s${SEP}%(duration_string)s${SEP}%(id)s" \
        "ytsearch10:$1" 2>/dev/null
}

# a playlist's songs: playlist title<US>title<US>id
yt_playlist() {
    yt-dlp --flat-playlist --yes-playlist --no-warnings \
        --print "%(playlist_title)s${SEP}%(title)s${SEP}%(id)s" -- "$1" 2>/dev/null |
        awk -F"$SEP" '$3 != "" && $3 != "NA"'
}

# the queue as title<US>link (watch?v= links)
queue_tracks() {
    prop playlist | jq -r --arg sep "$SEP" '.[] | "\(.title // "" | gsub("[\n\u001f]"; " "))\($sep)\(.filename
        | sub("^https?://youtu\\.be/(?<id>[A-Za-z0-9_-]{11}).*"; "https://www.youtube.com/watch?v=\(.id)"))"'
}

search() {   # [FILE]. no FILE: play the pick; a playlist FILE: add picks to it
    local into=${1:-} q rows=() ids=() titles=() added=() i j title chan dur id what
    what="YouTube search: plays the audio only"
    [[ -n $into ]] && what="YouTube search: the songs you pick go into \"$(basename "$into" .m3u)\""
    q=$(ask "Search" "$what" "") || return
    [[ -n ${q//[[:space:]]/} ]] || return
    notify "Searching YouTube for \"$q\"…"
    while IFS="$SEP" read -r title chan dur id; do
        [[ -n $id ]] || continue
        titles+=("$title"); ids+=("$id")
        rows+=("󰎈  $title · ${chan:-?} · ${dur:-live}")
    done < <(yt_search "$q")
    (( ${#rows[@]} )) || { notify "Nothing found (or YouTube didn't answer)"; return; }
    if [[ -z $into ]]; then
        i=$(printf '%s\n' "${rows[@]}" | pick "Results" "$q") || return
        play "https://www.youtube.com/watch?v=${ids[i]}" "${titles[i]}" "${ids[i]}"
        return
    fi
    while :; do
        i=$(for j in "${!rows[@]}"; do
                if [[ -n ${added[j]:-} ]]; then printf '󰄬  %s\n' "${rows[j]#*  }"; else printf '%s\n' "${rows[j]}"; fi
            done | pick "Add to $(basename "$into" .m3u)" "$q · pick songs to add · Esc when done") || return
        if pl_add "$into" "${titles[i]}" "https://www.youtube.com/watch?v=${ids[i]}"; then notify "Added: ${titles[i]}"
        else notify "Already in it: ${titles[i]}"; fi
        added[i]=1
    done
}

recent() {
    local rows=() titles=() urls=() i title url
    while IFS="$SEP" read -r title url; do
        titles+=("${title:-$url}"); urls+=("$url"); rows+=("󰋚  ${title:-$url}")
    done < <(pl_tracks "$HIST")
    (( ${#rows[@]} )) || { notify "Nothing played yet"; return; }
    i=$(printf '%s\n' "${rows[@]}" | pick "Recently played" "Pick one to play it again") || return
    play "${urls[i]}" "${titles[i]}" "$(vid_of "${urls[i]}")"
}

mix() {   # ID TITLE: YouTube's radio mix starting from that track
    play "https://www.youtube.com/watch?v=$1&list=RD$1" "Mix: $2"
}

# ── playlists ───────────────────────────────────────────────────────────────
pl_file()  { printf '%s/%s.m3u' "$PL_DIR" "$1"; }
pl_names() { find "$PL_DIR" -maxdepth 1 -name '*.m3u' -printf '%T@\t%f\n' 2>/dev/null | sort -rn | cut -f2- | sed 's/\.m3u$//'; }
# FILE → title<US>link per song
pl_tracks() {
    awk -v sep="$SEP" '/^#EXTINF:/ { sub(/^#EXTINF:[^,]*,/, ""); t = $0; next }
                       /^#/ || /^[[:space:]]*$/ { next }
                       { print t sep $0; t = "" }' "$1" 2>/dev/null
}
pl_count() { pl_tracks "$1" | grep -c .; }
songs()    { printf '%d song%s' "$1" "$( (($1 == 1)) || echo s)"; }   # 1 song, 2 songs
# title<US>link lines on stdin → FILE
pl_write() {
    local t u tmp
    mkdir -p "${1%/*}"; tmp=$(mktemp "${1%/*}/.new.XXXXXX") || return 1   # beside it: mv stays atomic
    { echo "#EXTM3U"
      while IFS="$SEP" read -r t u; do [[ -n $u ]] && printf '#EXTINF:-1,%s\n%s\n' "${t:-$u}" "$u"; done
    } >"$tmp" && chmod 644 "$tmp" && mv "$tmp" "$1"   # mktemp makes it private; playlists aren't
}
# fails if the link is already in
pl_add() {
    pl_tracks "$1" | cut -d"$SEP" -f2- | grep -qxF -- "$3" && return 1
    { pl_tracks "$1"; printf '%s%s%s\n' "${2//$'\n'/ }" "$SEP" "$3"; } | pl_write "$1"
}
# a safe file name
clean_name() {
    local n=${1//\//-}
    n=${n#"${n%%[![:space:].]*}"}; n=${n%"${n##*[![:space:]]}"}
    printf '%s' "$n"
}

new_playlist() {   # prints the new playlist's name
    local n
    n=$(ask "Name" "A name for the new playlist" "") || return 1
    n=$(clean_name "$n"); [[ -n $n ]] || return 1
    if [[ -e $(pl_file "$n") ]]; then notify "\"$n\" exists already: opening it"
    else printf '' | pl_write "$(pl_file "$n")"; fi
    printf '%s' "$n"
}

choose_playlist() {   # prints the file of the playlist picked (or just made)
    local names=() i n
    mapfile -t names < <(pl_names)
    i=$( { echo "󰐕  New playlist…"; if (( ${#names[@]} )); then printf '󰲸  %s\n' "${names[@]}"; fi; } |
         pick "Add to" "Pick a playlist") || return 1
    if (( i == 0 )); then n=$(new_playlist) || return 1; else n=${names[i-1]}; fi
    pl_file "$n"
}

# the song playing: title<US>link
current_song() {
    local v=() id link
    mapfile -t v < <(props media-title path)
    link=${v[1]:-}; [[ -n $link ]] || return 1
    id=$(vid_of "$link"); [[ -n $id ]] && link="https://www.youtube.com/watch?v=$id"
    printf '%s%s%s\n' "${v[0]:-$link}" "$SEP" "$link"
}
add_current() {   # FILE
    local song t u
    song=$(current_song) || { notify "Nothing playing"; return; }
    IFS="$SEP" read -r t u <<<"$song"
    if pl_add "$1" "$t" "$u"; then notify "Added to $(basename "$1" .m3u): $t"
    else notify "Already in $(basename "$1" .m3u)"; fi
}

save_queue() {   # everything queued in the player: a similar-songs mix, say
    local n f
    n=$(ask "Name" "Save the $(prop playlist-count) songs queued now as a playlist" "$(head -n1 "$NOW" 2>/dev/null)") || return
    n=$(clean_name "$n"); [[ -n $n ]] || return
    f=$(pl_file "$n")
    [[ -e $f ]] && { confirm "\"$n\" exists: replace it?" || return; }
    queue_tracks | pl_write "$f"
    notify "Saved \"$n\" · $(songs "$(pl_count "$f")")"
}

pl_import() {   # a YouTube playlist (or mix) link -> a playlist here
    local url clip lines=() first name f
    clip=$(wl-paste -n 2>/dev/null | head -c 300); [[ $clip == *youtu*list=* ]] || clip=""
    url=$(ask "Link" "A YouTube playlist link (it has list=…): its songs become a playlist here" "$clip") || return
    [[ $url == *list=* ]] || { notify "That's not a playlist link: it needs list=…"; return; }
    notify "Reading the playlist…"
    mapfile -t lines < <(yt_playlist "$url")
    (( ${#lines[@]} )) || { notify "Couldn't read it: private, or YouTube didn't answer"; return; }
    first=${lines[0]%%"$SEP"*}; [[ $first == NA ]] && first=""
    name=$(ask "Name" "$(songs ${#lines[@]}): a name for the playlist" "$first") || return
    name=$(clean_name "$name"); [[ -n $name ]] || return
    f=$(pl_file "$name")
    [[ -e $f ]] && { confirm "\"$name\" exists: replace it?" || return; }
    printf '%s\n' "${lines[@]}" | awk -F"$SEP" -v sep="$SEP" '{ print $2 sep "https://www.youtube.com/watch?v=" $3 }' | pl_write "$f"
    notify "Saved \"$name\" · $(songs "$(pl_count "$f")")"
    playlist_menu "$name"
}

play_list() {   # NAME [shuffle | START-INDEX]
    local f extra=()
    f=$(pl_file "$1")
    (( $(pl_count "$f") )) || { notify "\"$1\" is empty: add songs first"; return 1; }
    [[ ${2:-} == shuffle ]] && extra=(--shuffle)
    [[ ${2:-} =~ ^[0-9]+$ ]] && extra=(--playlist-start="$2")
    online || { notify "$OFFLINE"; return 1; }
    stop
    sleep 0.3
    # --playlist so shuffle and start see every song (our files only)
    start_mpv "${extra[@]}" --playlist="$f"
    printf '%s\n' "$1" >"$NOW"
    notify "Playing \"$1\"$( [[ ${2:-} == shuffle ]] && echo ", shuffled")"
}

songs_menu() {   # NAME: pick a song to play from it or take it out
    local name=$1 f i j t u titles=()
    f=$(pl_file "$name")
    while :; do
        titles=()
        while IFS="$SEP" read -r t u; do titles+=("${t:-$u}"); done < <(pl_tracks "$f")
        (( ${#titles[@]} )) || return
        i=$(for j in "${!titles[@]}"; do printf '󰎈  %d. %s\n' $((j + 1)) "${titles[j]}"; done |
            pick "$name" "$(songs ${#titles[@]}) · pick one to play from there or take it out") || return
        j=$(printf '%s\n' "󰐊  Play from here" "󰆴  Take it out of the playlist" "󰁍  Back" |
            pick "Song $((i + 1))" "$(printf '%s' "${titles[i]}" | esc)") || continue
        case $j in
            0) play_list "$name" "$i"; exit 0 ;;
            1) pl_tracks "$f" | awk -v n=$((i + 1)) 'NR != n' | pl_write "$f"; notify "Taken out: ${titles[i]}" ;;
        esac
    done
}

playlist_menu() {   # NAME
    local name=$1 f n i new rows=() acts=()
    while :; do
        f=$(pl_file "$name"); [[ -f $f ]] || return
        n=$(pl_count "$f"); rows=(); acts=()
        if (( n )); then rows+=("󰐊  Play" "󰒝  Shuffle"); acts+=(play shuffle); fi
        rows+=("󰍉  Add songs: search YouTube…"); acts+=(search)
        if playing; then rows+=("󰐒  Add the song playing now"); acts+=(addnow); fi
        if (( n )); then rows+=("󰲸  Songs · $n ›"); acts+=(songs); fi
        rows+=("󰑕  Rename…" "󰆴  Delete the playlist"); acts+=(rename delete)
        i=$(printf '%s\n' "${rows[@]}" | pick "$name" "$(songs "$n") · ${f/#$HOME/\~}") || return
        case ${acts[i]:-} in
            play)    play_list "$name" && exit 0 ;;
            shuffle) play_list "$name" shuffle && exit 0 ;;
            search)  search "$f" ;;
            addnow)  add_current "$f" ;;
            songs)   songs_menu "$name" ;;
            rename)  new=$(ask "Rename" "A new name for \"$name\"" "$name") || continue
                     new=$(clean_name "$new"); [[ -n $new && $new != "$name" ]] || continue
                     [[ -e $(pl_file "$new") ]] && { notify "\"$new\" exists already"; continue; }
                     mv "$f" "$(pl_file "$new")" || continue
                     [[ $(head -n1 "$NOW" 2>/dev/null) == "$name" ]] && printf '%s\n' "$new" >"$NOW"
                     name=$new ;;
            delete)  confirm "Delete the playlist \"$name\"? It goes to the trash." && gio trash "$f" &&
                         { notify "Deleted \"$name\""; return; } ;;
        esac
    done
}

playlists_menu() {
    local names=() rows=() i n
    while :; do
        mapfile -t names < <(pl_names)
        rows=("󰐕  New playlist…" "󰗃  Import a YouTube playlist link…")
        for n in "${names[@]}"; do rows+=("󰲸  $n · $(songs "$(pl_count "$(pl_file "$n")")")"); done
        i=$(printf '%s\n' "${rows[@]}" |
            pick "Playlists" "${#names[@]} in ${PL_DIR/#$HOME/\~} · plain .m3u files, any player opens them") || return
        case $i in
            0) n=$(new_playlist) && playlist_menu "$n" ;;
            1) pl_import ;;
            *) playlist_menu "${names[i-2]}" ;;
        esac
    done
}

menu() {
    local i v=() t p vol pos dur path id k n pl f last_t last_id rows=() acts=()
    if ! have_ytdlp; then
        i=$(printf '%s\n' "󰇚  Install yt-dlp · in a terminal" | pick "Music" "Playing from YouTube needs yt-dlp (mpv is already installed)") || return
        in_terminal "Install yt-dlp" "sudo pacman -S --needed yt-dlp"; return
    fi
    while :; do
        if playing; then
            mapfile -t v < <(props media-title pause volume time-pos duration path playlist-pos-1 playlist-count)
            t=${v[0]:-}; p=${v[1]:-}; vol=${v[2]:-}; pos=${v[3]:-}; dur=${v[4]:-}; path=${v[5]:-}; k=${v[6]:-}; n=${v[7]:-1}
            [[ $n =~ ^[0-9]+$ ]] || n=1
            id=$(vid_of "$path"); pl=$(head -n1 "$NOW" 2>/dev/null)
            rows=("$( [[ $p == true ]] && echo "󰐊  Resume" || echo "󰏤  Pause")" "󰒭  Next" "󰒮  Previous" "󰝝  Louder" "󰝞  Quieter"
                  "󰕾  Similar songs · a YouTube mix from this one" "󰐒  Add this song to a playlist ›")
            acts=(pause next prev up down mix addto)
            if (( n > 1 )); then rows+=("󰲸  Save the queue as a playlist · $n songs…"); acts+=(savequeue); fi
            rows+=("󰲸  Playlists ›" "󰍉  Search…" "󰋚  Recently played ›" "󰓛  Stop"); acts+=(playlists search recent stop)
            i=$(printf '%s\n' "${rows[@]}" |
                pick "Music" "$(printf '%s' "${t:-?}" | esc) · $(clock "$pos") / $(clock "$dur")$( ((n > 1)) && printf ' · %s' "${pl:+$pl }$k/$n" | esc) · volume ${vol%.*}%") || return
            case ${acts[i]:-} in
                pause)     ipc '["cycle", "pause"]' >/dev/null ;;
                next)      ipc '["playlist-next", "weak"]' >/dev/null ;;
                prev)      ipc '["playlist-prev", "weak"]' >/dev/null ;;
                up)        ipc '["add", "volume", 10]' >/dev/null ;;
                down)      ipc '["add", "volume", -10]' >/dev/null ;;
                mix)       if [[ -n $id ]]; then mix "$id" "$t"; return; else notify "This track has no YouTube id to build a mix from"; fi ;;
                addto)     f=$(choose_playlist) && add_current "$f" ;;
                savequeue) save_queue ;;
                playlists) playlists_menu ;;
                search)    search; return ;;
                recent)    recent; return ;;
                stop)      stop; notify "Stopped"; return ;;
            esac
        else
            last_t=""; last_id=""
            IFS="$SEP" read -r last_t last_id < <(pl_tracks "$HIST" | head -n1); last_id=$(vid_of "$last_id")
            rows=("󰍉  Search YouTube…" "󰲸  Playlists ›" "󰋚  Recently played ›"); acts=(search playlists recent)
            if [[ -n $last_id ]]; then rows+=("󰕾  Similar songs · a mix from \"$last_t\""); acts+=(mix); fi
            i=$(printf '%s\n' "${rows[@]}" | pick "Music" "Nothing playing") || return
            case ${acts[i]:-} in
                search)    search; return ;;
                playlists) playlists_menu ;;
                recent)    recent; return ;;
                mix)       mix "$last_id" "$last_t"; return ;;
            esac
        fi
    done
}

# ── the Music page ─────────────────────────────────────────────────────
# reply OK MESSAGE [NAME]
reply() { jq -cn --argjson ok "$1" --arg msg "${2:-}" --arg name "${3:-}" '{ok: $ok, msg: $msg} + (if $name == "" then {} else {name: $name} end)'; }

# a page's playlist name, safe and existing
known_list() {
    local n; n=$(clean_name "$1")
    [[ -n $n && -f $(pl_file "$n") ]] && printf '%s' "$n"
}

# newest .m3u in Downloads, for Import
newest_m3u() {
    local f
    f=$(ls -t -- "$HOME"/Downloads/*.[mM]3[uU] "$HOME"/Downloads/*.[mM]3[uU]8 2>/dev/null | head -n1)
    [[ -f $f ]] && printf '%s' "$f"
}

# --json: player, recent, playlists
json_state() {
    local v=() recent lists
    mapfile -t v < <(playing && props media-title pause volume time-pos duration path playlist-pos-1 playlist-count shuffle loop-playlist loop-file)
    recent=$(pl_tracks "$HIST" | jq -cRn --arg sep "$SEP" '[inputs | split($sep) | {title: .[0], url: (.[1] // "")}]')
    lists=$(while IFS= read -r name; do
                [[ -n $name ]] && printf '%s\t%s\n' "$(pl_count "$(pl_file "$name")")" "$name"
            done < <(pl_names) | jq -cRn '[inputs | split("\t") | {name: .[1], count: (.[0] | tonumber)}]')
    jq -cn --argjson ytdlp "$(have_ytdlp && echo true || echo false)" --argjson playing "$( ((${#v[@]})) && echo true || echo false)" \
        --arg title "${v[0]:-}" --arg paused "${v[1]:-}" --arg volume "${v[2]:-}" --arg pos "${v[3]:-}" --arg dur "${v[4]:-}" \
        --arg path "${v[5]:-}" --arg index "${v[6]:-}" --arg count "${v[7]:-}" --arg list "$(head -n1 "$NOW" 2>/dev/null)" \
        --arg shuffle "${v[8]:-}" --arg loopl "${v[9]:-}" --arg loopf "${v[10]:-}" \
        --arg dir "${PL_DIR/#$HOME/\~}" --arg mpris "$(mpris_how)" --arg importable "$(newest_m3u)" \
        --argjson recent "$recent" --argjson playlists "$lists" \
        '{ytdlp: $ytdlp, playing: $playing, title: $title, paused: ($paused == "true"), volume: ($volume | tonumber? // 0),
          pos: ($pos | tonumber? // 0), duration: ($dur | tonumber? // 0), id: ($path | capture("(?:[?&]v=|youtu\\.be/)(?<i>[A-Za-z0-9_-]{11})").i? // ""),
          index: ($index | tonumber? // 0), count: ($count | tonumber? // 0), playlist: $list, dir: $dir,
          shuffle: ($shuffle == "true"),
          repeat: (if ($loopf == "inf" or $loopf == "yes" or $loopf == "true") then "song"
                   elif ($loopl == "inf" or $loopl == "force" or $loopl == "yes" or $loopl == "true") then "playlist" else "off" end),
          mpris: ($mpris != ""), importable: $importable,
          recent: $recent, playlists: $playlists}'
}

# queue: { items: [{ index, title, current }] }
queue_json() {
    local cur
    playing || { echo '{"items":[]}'; return; }
    cur=$(prop media-title)
    prop playlist | jq -c --arg cur "$cur" '{items: [to_entries[] | {index: .key, current: (.value.current // false),
        title: (if (.value.current // false) and $cur != "" then $cur else (.value.title // .value.filename | tostring) end)}]}' ||
        echo '{"items":[]}'
}

# ten results as JSON
search_json() {
    have_ytdlp || { echo '[]'; return; }
    yt_search "$1" |
        jq -cRn --arg sep "$SEP" '[inputs | split($sep) | select(.[3] != null and .[3] != "") | {title: .[0], channel: .[1], duration: .[2], id: .[3]}]'
}

# ── lyrics ─────────────────────────────────────────────────────────────
# lyrics TITLE DURATION ID: LRCLIB lyrics as one JSON line
# { ok, found, synced, name, lines: [{ t, text, words? }] }; cached in
# ~/.cache/auch/lyrics (misses too, not failures)
lyrics() {
    python3 -I - "$1" "${2:-0}" "${3:-}" "$AUCH_CACHE/lyrics" <<'PY'
import hashlib, json, os, re, subprocess, sys, time
raw, dur, vid, cache = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4]
try:
    dur = int(float(dur))
except ValueError:
    dur = 0
API = "https://lrclib.net/api/"
NOISE = re.compile(r"official|video|audio|lyric|visuali[sz]er|\bhd\b|\bhq\b|\b4k\b|1080p|remaster|\bmv\b|m/v|explicit|full song|topic|\bclip\b|slowed|sped up|reverb|\bprod\b", re.I)

def clean(t):
    t = t.replace("“", '"').replace("”", '"')
    t = re.sub(r"[\(\[\{][^\)\]\}]*[\)\]\}]", lambda m: "" if NOISE.search(m.group(0)) else m.group(0), t)
    t = re.split(r"\s[|｜]\s|\s[|｜]|[|｜]\s", t)[0]
    t = re.sub(r"\s*-\s*Topic\b|\bVEVO\b", "", t, flags=re.I)
    t = re.sub(r"\s*[-\u2013~]\s*(official|lyrics?|audio|video)\b.*$", "", t, flags=re.I)
    return re.sub(r"\s+", " ", t).strip(" -\u2013\"'")

def nofeat(t):
    return re.sub(r"\s*[\(\[]\s*(feat|ft|featuring)\.?[^\)\]]*[\)\]]", "", t, flags=re.I).strip()

title = clean(raw)
artist, track = "", title
m = re.match(r"^(.+?)\s+[-\u2013~]\s+(.+)$", title)
if m:
    artist, track = m.group(1).strip(), m.group(2).strip()
track = nofeat(track)
name = (artist + " - " if artist else "") + track

key = vid if re.fullmatch(r"[A-Za-z0-9_-]{11}", vid or "") else hashlib.sha1(name.lower().encode()).hexdigest()[:16]
path = os.path.join(cache, key + ".json")

def out(d):
    print(json.dumps(d, ensure_ascii=False))
    sys.exit(0)

try:
    with open(path) as f:
        c = json.load(f)
    if c.get("found") or time.time() - c.get("at", 0) < 3 * 86400:
        out(c)
except (OSError, ValueError):
    pass

def fetch(endpoint, params):
    """(status, parsed json); status 0 means no answer."""
    # offline mode: no request
    if os.path.exists(os.path.join(os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state"), "auch/offline")):
        return 0, None
    cmd = ["curl", "-sS", "-m", "6", "-A", "auch-music (personal desktop shell)", "-G", "-w", "\n%{http_code}", API + endpoint]
    for k, v in params.items():
        cmd += ["--data-urlencode", k + "=" + str(v)]
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=9)
    except (OSError, subprocess.TimeoutExpired):
        return 0, None
    body, _, code = r.stdout.rpartition("\n")
    if r.returncode != 0 or not code.isdigit():
        return 0, None
    try:
        return int(code), json.loads(body)
    except ValueError:
        return int(code), None

def usable(d):
    return isinstance(d, dict) and (d.get("syncedLyrics") or d.get("plainLyrics") or d.get("instrumental"))

hit, answered = None, False
if artist and track:
    p = {"artist_name": artist, "track_name": track}
    if dur > 0:
        p["duration"] = dur
    code, d = fetch("get", p)
    answered = answered or code > 0
    if code == 200 and usable(d):
        hit = d
if hit is None:
    for q in ([artist + " " + track] if artist else []) + [track]:
        code, d = fetch("search", {"q": q})
        answered = answered or code > 0
        if code == 200 and isinstance(d, list):
            rows = [x for x in d if usable(x)]
            if dur > 0:
                near = [x for x in rows if abs((x.get("duration") or 0) - dur) <= 8]
                rows = near
            else:
                # no length to check: names must match
                same = lambda a, b: re.sub(r"\W+", "", a.casefold()) == re.sub(r"\W+", "", b.casefold())
                rows = [x for x in rows if same(x.get("trackName") or "", track)
                        and (not artist or same(x.get("artistName") or "", artist))]
            rows.sort(key=lambda x: (not x.get("syncedLyrics"), abs((x.get("duration") or 0) - dur)))
            if rows:
                hit = rows[0]
                break
if hit is None and not answered:
    out({"ok": False, "found": False, "msg": "Couldn't reach lrclib.net", "lines": []})

res = {"ok": True, "found": False, "synced": False, "name": name, "lines": [], "at": int(time.time())}
if hit:
    lines = []
    for ln in (hit.get("syncedLyrics") or "").splitlines():
        stamps = re.findall(r"\[(\d+):(\d+(?:\.\d+)?)\]", ln)
        body = re.sub(r"^(\s*\[[^\]]*\])+\s*", "", ln)
        if not stamps and re.match(r"^\[[a-z]+:", ln):
            continue
        words = []
        for wm, ws, wt in re.findall(r"<(\d+):(\d+(?:\.\d+)?)>([^<]*)", body):
            if wt.strip():
                words.append({"t": round(int(wm) * 60 + float(ws), 2), "text": wt.strip()})
        text = re.sub(r"\s+", " ", re.sub(r"<\d+:\d+(?:\.\d+)?>", "", body)).strip()
        for mm, ss in stamps:
            entry = {"t": round(int(mm) * 60 + float(ss), 2), "text": text}
            if words:
                entry["words"] = words
            lines.append(entry)
    lines.sort(key=lambda x: x["t"])
    if lines:
        res.update(found=True, synced=True, lines=lines)
    elif hit.get("plainLyrics"):
        res.update(found=True, lines=[{"t": -1, "text": x.strip()} for x in hit["plainLyrics"].splitlines()])
    elif hit.get("instrumental"):
        res.update(found=True, lines=[{"t": -1, "text": "Instrumental"}])
try:
    os.makedirs(cache, exist_ok=True)
    tmp = path + ".tmp"
    with open(tmp, "w") as f:
        json.dump(res, f, ensure_ascii=False)
    os.replace(tmp, path)
except OSError:
    pass
out(res)
PY
}

# ── importing ───────────────────────────────────────────────────────────────
# 0 for a YouTube playlist link
yt_list() {
    [[ $1 =~ ^https://((www|m|music)\.)?youtube\.com/[^[:space:]]*[?\&]list=[A-Za-z0-9_-]+ ||
       $1 =~ ^https://youtu\.be/[A-Za-z0-9_-]{11}\?[^[:space:]]*list=[A-Za-z0-9_-]+ ]]
}

# another player's M3U as title<US>link (missing local files dropped)
m3u_read() {
    python3 -I - "$1" "$SEP" <<'PY'
import os, re, sys
from urllib.parse import unquote, urlparse
path, sep = sys.argv[1], sys.argv[2]
with open(path, "rb") as fh:
    raw = fh.read(8 * 1024 * 1024)
try:
    text = raw.decode("utf-8-sig")
except UnicodeDecodeError:
    text = raw.decode("latin-1")
base = os.path.dirname(os.path.abspath(path))
clean = lambda v: re.sub(r"[\x00-\x1f]+", " ", v).strip()
title = ""
for line in text.splitlines():
    line = line.strip()
    if not line:
        continue
    if line.startswith("#"):
        if line.upper().startswith("#EXTINF:") and "," in line:
            title = line.split(",", 1)[1]
        continue
    if re.match(r"^https?://", line, re.I):
        m = re.match(r"^https?://youtu\.be/([A-Za-z0-9_-]{11})", line)
        link = "https://www.youtube.com/watch?v=" + m.group(1) if m else line
        name = title or link
    else:
        p = unquote(urlparse(line).path) if line.lower().startswith("file://") else line
        p = os.path.normpath(os.path.join(base, os.path.expanduser(p)))
        if not os.path.isfile(p):
            title = ""
            continue
        link, name = p, title or os.path.splitext(os.path.basename(p))[0]
    print(clean(name) + sep + clean(link))
    title = ""
PY
}

# import a .m3u or YouTube playlist link as NAME; MODE new or merge
import_list() {
    local src=$1 name=$2 mode=$3 lines=() f before=0 added
    [[ $mode == new || $mode == merge ]] || { reply false "Unknown mode"; return; }
    src=${src#"${src%%[![:space:]]*}"}; src=${src%"${src##*[![:space:]]}"}
    src=${src/#\~\//$HOME/}
    if [[ $src == https://* ]]; then
        yt_list "$src" || { reply false "Not a YouTube playlist link: it needs list=…"; return; }
        have_ytdlp || { reply false "Needs yt-dlp"; return; }
        mapfile -t lines < <(yt_playlist "$src")
        (( ${#lines[@]} )) || { reply false "Couldn't read it: private, or YouTube didn't answer"; return; }
        if [[ -z $name ]]; then name=${lines[0]%%"$SEP"*}; [[ $name == NA ]] && name=""; fi
        mapfile -t lines < <(printf '%s\n' "${lines[@]}" | awk -F"$SEP" -v sep="$SEP" '{ print $2 sep "https://www.youtube.com/watch?v=" $3 }')
    elif [[ -f $src && ${src,,} =~ \.m3u8?$ ]]; then
        mapfile -t lines < <(m3u_read "$src")
        (( ${#lines[@]} )) || { reply false "Nothing in it to play: no links, and none of its files are here"; return; }
        if [[ -z $name ]]; then name=${src##*/}; name=${name%.*}; fi
    else
        reply false "Give a .m3u or .m3u8 file, or a YouTube playlist link"; return
    fi
    name=$(clean_name "$name"); [[ -n $name ]] || name="Imported playlist"
    f=$(pl_file "$name")
    if [[ -e $f ]]; then
        [[ $mode == merge ]] || {
            jq -cn --arg msg "\"$name\" exists already: Merge adds only the songs it lacks, or give another name" --arg name "$name" \
                '{ok: false, exists: true, msg: $msg, name: $name}'
            return
        }
        before=$(pl_count "$f")
    fi
    { [[ -e $f ]] && pl_tracks "$f"; printf '%s\n' "${lines[@]}"; } | awk -F"$SEP" 'NF > 1 && !seen[$2]++' | pl_write "$f" ||
        { reply false "Couldn't write the playlist"; return; }
    added=$(( $(pl_count "$f") - before ))
    if (( before )); then reply true "Added $(songs "$added") to \"$name\"" "$name"
    else reply true "Saved \"$name\" · $(songs "$added")" "$name"; fi
}

# one click on the page
act() {
    local cmd=$1 n f t u lines
    shift
    case $cmd in
        pause)  playing && ipc '["cycle", "pause"]' >/dev/null; reply true ;;
        next)   playing && ipc '["playlist-next", "weak"]' >/dev/null; reply true ;;
        prev)   playing && ipc '["playlist-prev", "weak"]' >/dev/null; reply true ;;
        stop)   stop; reply true "Stopped" ;;
        volume) [[ ${1:-} =~ ^[0-9]+$ ]] && playing && ipc "[\"set_property\", \"volume\", $((${1} > 130 ? 130 : ${1}))]" >/dev/null; reply true ;;
        seek)   [[ ${1:-} =~ ^-?[0-9]+$ ]] && playing && ipc "[\"seek\", $1, \"absolute\"]" >/dev/null; reply true ;;
        play)   [[ ${1:-} == https://* ]] || { reply false "Not a link"; return; }
                online || { reply false "$OFFLINE"; return; }
                play "$1" "${2:-$1}" "$(vid_of "$1")"; reply true "Playing: ${2:-$1}" ;;
        mix)    [[ ${1:-} =~ ^[A-Za-z0-9_-]{11}$ ]] || { reply false "No YouTube id"; return; }
                online || { reply false "$OFFLINE"; return; }
                mix "$1" "${2:-}"; reply true "Mix started" ;;
        play-list) n=$(known_list "${1:-}") || { reply false "No such playlist"; return; }
                online || { reply false "$OFFLINE"; return; }
                play_list "$n" "${2:-}" && reply true "Playing \"$n\"" || reply false "\"$n\" is empty" ;;
        pl-tracks) n=$(known_list "${1:-}") || { echo '[]'; return; }
                pl_tracks "$(pl_file "$n")" | jq -cRn --arg sep "$SEP" '[inputs | split($sep) | {title: .[0], url: (.[1] // "")}]' ;;
        pl-new) n=$(clean_name "${1:-}"); [[ -n $n ]] || { reply false "Needs a name"; return; }
                [[ -e $(pl_file "$n") ]] && { reply false "\"$n\" exists already"; return; }
                printf '' | pl_write "$(pl_file "$n")"; reply true "Made \"$n\"" "$n" ;;
        pl-delete) n=$(known_list "${1:-}") || { reply false "No such playlist"; return; }
                gio trash "$(pl_file "$n")" && reply true "Deleted \"$n\" (in the trash)" || reply false "Couldn't delete it" ;;
        pl-add) n=$(known_list "${1:-}") || { reply false "No such playlist"; return; }
                [[ ${3:-} == https://* ]] || { reply false "Not a link"; return; }
                pl_add "$(pl_file "$n")" "${2:-$3}" "$3" && reply true "Added to \"$n\"" || reply false "Already in \"$n\"" ;;
        pl-add-now) n=$(known_list "${1:-}") || { reply false "No such playlist"; return; }
                f=$(current_song) || { reply false "Nothing playing"; return; }
                IFS="$SEP" read -r t u <<<"$f"
                pl_add "$(pl_file "$n")" "$t" "$u" && reply true "Added to \"$n\"" || reply false "Already in \"$n\"" ;;
        pl-remove) n=$(known_list "${1:-}") || { reply false "No such playlist"; return; }
                [[ ${2:-} =~ ^[0-9]+$ ]] || { reply false "No such song"; return; }
                f=$(pl_file "$n")
                pl_tracks "$f" | awk -v n=$((${2} + 1)) 'NR != n' | pl_write "$f"; reply true "Taken out" ;;
        save-queue) n=$(clean_name "${1:-}"); [[ -n $n ]] || { reply false "Needs a name"; return; }
                playing || { reply false "Nothing playing"; return; }
                # never over an existing playlist
                [[ -e $(pl_file "$n") ]] && { reply false "\"$n\" exists already: give another name"; return; }
                queue_tracks | pl_write "$(pl_file "$n")"
                reply true "Saved \"$n\"" "$n" ;;
        pl-import) import_list "${1:-}" "${2:-}" "${3:-new}" ;;
        queue-play) [[ ${1:-} =~ ^[0-9]+$ ]] && playing && ipc "[\"set_property\", \"playlist-pos\", $((10#$1))]" >/dev/null; reply true ;;
        queue-remove) [[ ${1:-} =~ ^[0-9]+$ ]] && playing && ipc "[\"playlist-remove\", $((10#$1))]" >/dev/null; reply true ;;
        queue-clear) playing && ipc '["playlist-clear"]' >/dev/null; reply true "Queue cleared" ;;
        shuffle) playing || { reply false "Nothing playing"; return; }
                case ${1:-} in
                    on)  ipc '["set_property", "shuffle", true]' >/dev/null; reply true "Shuffle on" ;;
                    off) ipc '["set_property", "shuffle", false]' >/dev/null; reply true "Shuffle off" ;;
                    *)   reply false "on or off" ;;
                esac ;;
        repeat) playing || { reply false "Nothing playing"; return; }
                case ${1:-} in
                    off)      ipc '["set_property", "loop-file", "no"]' >/dev/null; ipc '["set_property", "loop-playlist", "no"]' >/dev/null; reply true "Repeat off" ;;
                    playlist) ipc '["set_property", "loop-file", "no"]' >/dev/null; ipc '["set_property", "loop-playlist", "inf"]' >/dev/null; reply true "Repeating the queue" ;;
                    song)     ipc '["set_property", "loop-playlist", "no"]' >/dev/null; ipc '["set_property", "loop-file", "inf"]' >/dev/null; reply true "Repeating this song" ;;
                    *)        reply false "off, playlist or song" ;;
                esac ;;
        pl-rename) n=$(known_list "${1:-}") || { reply false "No such playlist"; return; }
                t=$(clean_name "${2:-}"); [[ -n $t ]] || { reply false "Needs a name"; return; }
                [[ $t == "$n" ]] && { reply true "" "$n"; return; }
                [[ -e $(pl_file "$t") ]] && { reply false "\"$t\" exists already"; return; }
                mv -- "$(pl_file "$n")" "$(pl_file "$t")" || { reply false "Couldn't rename it"; return; }
                [[ $(head -n1 "$NOW" 2>/dev/null) == "$n" ]] && printf '%s\n' "$t" >"$NOW"
                reply true "Renamed to \"$t\"" "$t" ;;
        pl-move) n=$(known_list "${1:-}") || { reply false "No such playlist"; return; }
                [[ ${2:-} =~ ^[0-9]+$ && ${3:-} =~ ^(up|down)$ ]] || { reply false "No such move"; return; }
                f=$(pl_file "$n")
                pl_tracks "$f" | awk -v i=$((${2} + 1)) -v d="$3" '
                    { l[NR] = $0 }
                    END { j = (d == "up") ? i - 1 : i + 1
                          if (j >= 1 && j <= NR && i >= 1 && i <= NR) { t = l[i]; l[i] = l[j]; l[j] = t }
                          for (k = 1; k <= NR; k++) print l[k] }' | pl_write "$f"
                reply true "" ;;
        lyrics) lyrics "${1:-}" "${2:-0}" "${3:-}" ;;
        install) in_terminal "Install yt-dlp" "sudo pacman -S --needed yt-dlp"; reply true ;;
        *)      reply false "Unknown action" ;;
    esac
}

case ${1:-} in
    --status) status ;;
    --json)   json_state ;;
    search)   search_json "${2:-}" ;;
    queue)    queue_json ;;
    pause|next|prev|stop|volume|seek|play|mix|play-list|pl-tracks|pl-new|pl-delete|pl-add|pl-add-now|pl-remove|pl-rename|pl-move|save-queue|pl-import|queue-play|queue-remove|queue-clear|shuffle|repeat|lyrics|install)
              act "$@" ;;
    *)        menu ;;
esac
