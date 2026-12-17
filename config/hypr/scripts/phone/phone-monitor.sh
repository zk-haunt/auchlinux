#!/usr/bin/env bash
# Phone monitor: a live look at the connected phone. The Phone page's Monitor
# tab (config/quickshell/auch/tools/PhoneMonitor.qml) runs `sample` every two
# seconds and `procs` every few while its list shows, and draws what they
# print; `term` is the same view in a terminal window.
#
#   phone-monitor.sh SERIAL sample [slow]   one JSON line, from ONE adb round trip
#   phone-monitor.sh SERIAL procs           the busiest apps over one second
#   phone-monitor.sh SERIAL term            the live view, drawn in this terminal
#   phone-monitor.sh SERIAL open            `term` in a floating kitty window
#
# SERIAL is the phone's adb serial (an IP:port, or the _adb-tls-connect name
# wireless debugging gives). Every call says `adb -s SERIAL`: a phone that adb
# lists twice (its mDNS name and its IP:port) is a "more than one device" error
# for plain adb. Nothing here changes anything on the phone: it only reads
# /proc, /sys and a few dumpsys reports.
#
# sample prints {ok, msg, wifi, up, cpu, cores, mem, load, net} and, with `slow`,
# also "slow": {battery, temps, thermal, fg, screen, storage}. The page asks for
# slow every third sample: those are dumpsys reports, a bit dearer for the
# phone, and they change slowly. The counters (cpu, cores, net) are
# cumulative, like the kernel's: the reader takes two samples and divides by
# the uptime between them (`up`, the phone's own clock, so Wi-Fi delays don't
# matter).
#
#   up       seconds since the phone booted (with the cpu/net counters: the clock)
#   cpu      {busy, total}: jiffies of all cores together, since boot
#   cores    [{i, busy, total, mhz, max, cap}]: per core; mhz now, max the chip's
#            top clock, cap the clock the phone allows right now (below max
#            while it is throttled)
#   mem      {totalKb, availKb, freeKb, cachedKb, swapTotalKb, swapFreeKb}
#   load     the three load averages
#   net      {wifi, mobile}, each {rx, tx} bytes since boot
#   slow.battery  {level, state, charging, plugged, source, tempC, mv, health, tech}
#   slow.temps    [{name, raw, type, c, status, warm, hot}]: the thermal HAL's
#                 readings with the °C it calls warm and hot (null where the
#                 phone gives none); status is its own verdict (0 none, 1 light,
#                 2 moderate, 3 and up severe)
#   slow.thermal  {status, label}: the whole phone's throttling level
#   slow.fg       {pkg, activity, name}: the app in front
#   slow.screen   on | off | dozing
#   slow.storage  {totalKb, usedKb, pct}: shared storage (/sdcard)
#
# procs prints {ok, msg, cores, window, total, apps}: apps, busiest first, each
# {name, proc, kind, cpu, mem, n}: cpu is the share of the whole phone (all
# cores = 100) over `window` seconds, mem the resident KB (shared pages
# included, as top counts them), n the processes of that app, kind app,
# system or kernel. Processes of one app (name:suffix) are added up.
#
# A call that can't reach the phone prints {ok: false, state, wifi, msg}: state
# is gone, offline, unauthorized, timeout, noadb or error, and msg says what
# it means in words the page can show as they are.
#
# Test hooks: PHONE_MONITOR_FRAMES=N draws N plain frames and stops,
# PHONE_MONITOR_INTERVAL=SECONDS sets the refresh, PHONE_MONITOR_COLS and
# PHONE_MONITOR_LINES the size.

# no -e: a page polls this (see menu-shim.sh)
set -uo pipefail

# say OK MESSAGE [EXTRA-JSON-OBJECT]: the one line every action prints.
say() {
    local extra=${3:-}
    [[ -n $extra ]] || extra='{}'
    jq -cn --argjson ok "$1" --arg msg "$2" --argjson extra "$extra" '{ok: $ok, msg: $msg} + $extra'
}

# adb's serials are letters, digits and . _ : - ; one that starts with a dash
# could be read as an option. The C locale keeps the ranges to plain ASCII: in
# a UTF-8 one [A-Za-z] takes accented letters too.
ok_serial() { local LC_ALL=C; [[ $1 =~ ^[A-Za-z0-9][A-Za-z0-9._:-]*$ ]]; }
# A Wi-Fi serial is an IP:port, or the mDNS name wireless debugging uses.
is_wifi() { [[ $1 =~ :[0-9]+$|_adb-tls-connect ]]; }

# ── Asking the phone ────────────────────────────────────────────────────────
# What goes to the phone's shell, as ONE string (like phone-menu.sh --json): a
# line "@@x" starts the answer to the next command. Plain sh (mksh) and
# toybox only: no awk on the phone, no arrays; all the sums happen here. Every
# command only reads.
#   u  uptime                         s  cpu jiffies (all cores, then each)
#   n  network counters: Wi-Fi and the mobile data interfaces. Not v4-ccmni0:
#      the translated copy of ccmni0's traffic, it would count twice
#   m  memory and swap                l  load averages
#   f  clocks: now, allowed right now (throttling), the chip's top
IFS= read -r -d '' ASK_FAST <<'EOF'
echo @@u; cat /proc/uptime
echo @@s; grep "^cpu" /proc/stat
echo @@n; grep -E "^ *(wlan|ccmni|rmnet|ccinet|wwan|seth|pdp)" /proc/net/dev
echo @@m; grep -E "^(MemTotal|MemFree|MemAvailable|Buffers|Cached|SwapTotal|SwapFree):" /proc/meminfo
echo @@l; cat /proc/loadavg
echo @@f; grep -H . /sys/devices/system/cpu/cpu[0-9]*/cpufreq/scaling_cur_freq /sys/devices/system/cpu/cpu[0-9]*/cpufreq/scaling_max_freq /sys/devices/system/cpu/cpu[0-9]*/cpufreq/cpuinfo_max_freq
EOF
# The slower reports. grep -m1 ends a long dump at the line wanted (dumpsys then
# gets SIGPIPE and stops writing). Shared storage is df's /sdcard line: newer
# Android shows the shell nothing for /data.
#   b  battery        t  thermal service: its HAL's readings and thresholds
#   a  the activity in front          w  screen: awake or asleep
#   d  storage
IFS= read -r -d '' ASK_SLOW <<'EOF'
echo @@b; dumpsys battery
echo @@t; dumpsys thermalservice | grep -E "Thermal Status|from HAL:|mName="
echo @@a; dumpsys activity activities | grep -m1 topResumedActivity
echo @@w; dumpsys power | grep -m1 mWakefulness=
echo @@d; df -k /sdcard
EOF
# procs: /proc/PID/stat of every process twice, a second apart, cut down to the
# fields wanted (pid, "(comm)", state, ppid, utime, stime, threads, rss in
# pages). A name with a space in it shifts the fields: those lines are
# dropped when read.
IFS= read -r -d '' ASK_PROCS <<'EOF'
echo @@x
grep "^cpu" /proc/stat
cat /proc/[0-9]*/stat | cut -d" " -f1-4,14,15,20,24
sleep 1
echo @@y
grep "^cpu" /proc/stat
cat /proc/[0-9]*/stat | cut -d" " -f1-4,14,15,20,24
EOF

# ask SECONDS COMMAND [nul]: run COMMAND on the phone. RAW gets what came back,
# without the carriage returns an old adb adds; with `nul`, the NULs of /proc's
# cmdline files come back as \001 (a shell variable can't hold them). Returns 0
# when the answer looks like ours; else 1, and FAIL says why: gone, offline,
# unauthorized, timeout, noadb or error. Few processes on purpose: it runs
# every two seconds.
FAIL=""
RAW=""
ask() {
    local secs=$1 rc
    FAIL=""
    RAW=""
    command -v adb >/dev/null || { FAIL=noadb; return 1; }
    # The command goes in braces, so a file it can't read stays silent. stdin is
    # /dev/null: adb shell hands its stdin on to the phone, and in `term` it
    # would swallow the keys meant for the loop.
    if [[ ${3:-} == nul ]]; then
        RAW=$(timeout "$secs" adb -s "$SERIAL" shell "{ $2
} 2>/dev/null" </dev/null 2>&1 | tr '\0' '\001')
    else
        RAW=$(timeout "$secs" adb -s "$SERIAL" shell "{ $2
} 2>/dev/null" </dev/null 2>&1)
    fi
    rc=$?
    if (( rc == 124 )); then FAIL=timeout; return 1; fi
    RAW=${RAW//$'\r'/}
    # an answer has at least one of our markers at the start of a line
    if [[ $RAW == *$'\n@@'* || $RAW == @@* ]]; then return 0; fi
    case $RAW in
        *unauthorized*)  FAIL=unauthorized ;;
        *offline*)       FAIL=offline ;;
        *"not found"*|*"no devices"*|*closed*|*"No route"*|*"timed out"*|*"Connection refused"*|*"Connection reset"*|*"protocol fault"*|*"still connecting"*|*"Broken pipe"*|*"cannot connect"*) FAIL=gone ;;
        *)               FAIL=error ;;
    esac
    return 1
}

# fail: print the failure the last ask() left, as the page wants it.
fail() {
    local wifi=false msg
    is_wifi "$SERIAL" && wifi=true
    case ${FAIL:-error} in
        noadb)        msg="adb isn't installed (sudo pacman -S android-tools)" ;;
        unauthorized) msg="Unlock the phone and tap Allow on the debugging prompt." ;;
        offline)      if $wifi; then msg="adb sees the phone but it is offline. Switch Wireless debugging off and on, then wait a moment."
                      else msg="adb sees the phone but it is offline. Unplug and replug the cable, then wait a moment."; fi ;;
        timeout)      if $wifi; then msg="The phone took too long to answer. Is the Wi-Fi signal weak?"
                      else msg="The phone took too long to answer."; fi ;;
        gone)         if $wifi; then msg="The phone isn't answering. Over Wi-Fi that is usually the phone asleep, off this network, or Wireless debugging switched off."
                      else msg="The phone isn't answering. Is the cable still in, with USB debugging on?"; fi ;;
        *)            msg="The phone's answer couldn't be read." ;;
    esac
    jq -cn --arg state "${FAIL:-error}" --argjson wifi "$wifi" --arg msg "$msg" '{ok: false, state: $state, wifi: $wifi, msg: $msg}'
}

# ── Reading the answers (jq) ────────────────────────────────────────────────
# Shared by the programs below.
IFS= read -r -d '' JQ_LIB <<'EOF'
def jf: split(" ") | map(select(. != ""));
# a text that is a whole number as Java prints one (34.276, -3.0, 1.0E-4), not NaN
def isnum: test("^-?[0-9]+(\\.[0-9]+)?([eE][-+]?[0-9]+)?$");
# the number a text starts with, else 0
def num: first((tostring | capture("^\\s*(?<n>-?[0-9]+(\\.[0-9]+)?)").n | tonumber), 0);
# capture, or null when there is no match
def cap($re): first(capture($re), null);
# the answer as { marker: [lines] }
def sections:
  reduce (split("\n")[]) as $l ({k: null, o: {}};
    if ($l | test("^@@[0-9A-Za-z]+$")) then (.k = $l[2:]) | (.o[.k] = [])
    elif .k != null and $l != "" then .o[.k] += [$l]
    else . end).o;
# "Name: value" lines as an object of texts
def kv: reduce (.[] | cap("^\\s*(?<k>[A-Za-z][^:]*?):\\s*(?<v>.*?)\\s*$")) as $m ({};
  if $m == null then . else .[$m.k] = $m.v end);
# a /proc/stat line: busy and total jiffies (guest time is inside user already)
def ticks: jf as $f | ($f[1:] | map(tonumber? // 0)) as $v
  | {name: $f[0],
     busy: (($v[0] // 0) + ($v[1] // 0) + ($v[2] // 0) + ($v[5] // 0) + ($v[6] // 0) + ($v[7] // 0)),
     total: ($v[0:8] | add // 0)};
# what to call things the phone knows by a package or daemon name
def known: {
  "system_server": "System server", "zygote": "Zygote", "zygote64": "Zygote", "webview_zygote": "WebView zygote",
  "com.android.systemui": "System UI", "com.android.settings": "Settings", "com.android.phone": "Phone services",
  "com.android.chrome": "Chrome", "com.android.vending": "Play Store", "com.android.bluetooth": "Bluetooth",
  "com.android.nfc": "NFC", "com.android.launcher3": "Launcher", "com.nothing.launcher": "Nothing Launcher",
  "com.google.android.gms": "Google Play services", "com.google.android.gms.persistent": "Google Play services",
  "com.google.android.googlequicksearchbox": "Google app", "com.google.android.apps.nexuslauncher": "Pixel Launcher",
  "com.google.android.inputmethod.latin": "Gboard", "com.google.android.youtube": "YouTube",
  "com.google.android.apps.photos": "Google Photos", "com.google.android.gm": "Gmail",
  "com.google.android.apps.messaging": "Messages", "com.google.android.dialer": "Phone",
  "com.google.android.apps.maps": "Google Maps", "com.google.android.apps.youtube.music": "YouTube Music",
  "com.whatsapp": "WhatsApp", "org.telegram.messenger": "Telegram", "com.instagram.android": "Instagram",
  "com.spotify.music": "Spotify", "com.facebook.katana": "Facebook", "com.facebook.orca": "Messenger",
  "android.process.media": "Media storage", "android.process.acore": "Contacts storage"
};
def basename: sub("^.*/"; "");
# Control characters and invisible formatting marks out. An app can name its
# process anything: a terminal acts on escape sequences, and a right-to-left
# mark reorders the text round it.
def plain: gsub("[\\x{0}-\\x{1f}\\x{7f}-\\x{9f}\\x{200b}-\\x{200f}\\x{2028}-\\x{202e}\\x{2060}-\\x{2064}\\x{2066}-\\x{2069}\\x{feff}]"; "");
# a package looks like dotted words; the phone's own daemons with dots are not packages
def isapp: test("^[A-Za-z][A-Za-z0-9_]*(\\.[A-Za-z0-9_]+)+$")
  and (test("^(android\\.(hardware|hidl|system|frameworks)|vendor\\.)") | not);
# "com.google.android.apps.nexuslauncher" -> "Nexuslauncher"
def appname: (split(".") | map(select(. != ""))) as $p | ($p | length) as $n
  | (if $n >= 2 and (["android", "app", "mobile", "client", "service", "services"] | index($p[$n - 1])) != null
     then $p[$n - 2] else $p[$n - 1] end)
  | (.[0:1] | ascii_upcase) + .[1:];
# a process or package name as people would say it
def friendly: (split(":")[0]) as $b | (known[$b] // (if ($b | isapp) then ($b | appname) else ($b | basename) end));
EOF

# The `sample` program: the phone's answer (read as one text) in, the JSON out.
# $wifi and $slow come in as arguments. Prints nothing when the answer has no
# clock or no cpu line: that is not a phone's answer.
IFS= read -r -d '' JQ_SAMPLE <<'EOF'
sections as $s
| ($s.u // [] | .[0] // "0" | jf | .[0] | num) as $up
| ($s.s // [] | map(select(startswith("cpu")) | ticks)) as $t
| ($t | map(select(.name == "cpu")) | .[0]) as $all
| ($t | map(select(.name | test("^cpu[0-9]+$")))) as $cores
# clocks by core: { "0": {scaling_cur_freq: kHz, ...} }
| (reduce ($s.f // [])[] as $l ({};
    ($l | cap("cpu(?<i>[0-9]+)/cpufreq/(?<f>[a-z_]+):(?<v>[0-9]+)")) as $m
    | if $m == null then . else .[$m.i][$m.f] = ($m.v | tonumber) end)) as $fr
| ($s.m // [] | kv) as $m
| ($s.n // [] | map(gsub(":"; " ") | jf)) as $nets
# bytes in and out over the interfaces whose name matches
| def net($re): [$nets[] | select(.[0] | test($re))] | {rx: (map(.[1] | tonumber? // 0) | add // 0), tx: (map(.[9] | tonumber? // 0) | add // 0)};
select($all != null and $up > 0)
| {
  ok: true,
  msg: "",
  wifi: $wifi,
  up: $up,
  cpu: ($all | {busy, total}),
  cores: [$cores[] | (.name[3:] | tonumber) as $i | ($fr[$i | tostring] // {}) as $f
          | {i: $i, busy, total,
             mhz: (($f.scaling_cur_freq // 0) / 1000 | round),
             max: (($f.cpuinfo_max_freq // $f.scaling_max_freq // 0) / 1000 | round),
             cap: (($f.scaling_max_freq // $f.cpuinfo_max_freq // 0) / 1000 | round)}],
  mem: {totalKb: ($m.MemTotal | num),
        availKb: (($m.MemAvailable // (($m.MemFree | num) + ($m.Cached | num) + ($m.Buffers | num))) | num),
        freeKb: ($m.MemFree | num), cachedKb: ($m.Cached | num),
        swapTotalKb: ($m.SwapTotal | num), swapFreeKb: ($m.SwapFree | num)},
  load: ($s.l // [] | .[0] // "" | jf | .[0:3] | map(tonumber? // 0)),
  net: {wifi: net("^wlan[0-9]+$"), mobile: net("^(ccmni|rmnet|ccinet|wwan|seth|pdp)")}
}
| if $slow then . + {slow: (
    ($s.b // [] | kv) as $b
    | ($s.t // []) as $tl
    | ($s.a // [] | .[0] // "" | cap("ActivityRecord\\{[0-9a-f]+ u[0-9]+ (?<pkg>[A-Za-z0-9._]+)/(?<act>[^ }]+)")) as $fg
    | ($s.w // [] | .[0] // "" | cap("mWakefulness=(?<w>[A-Za-z]+)")) as $wk
    | ($s.d // [] | map(select(startswith("/"))) | last // "" | jf) as $df
    # the thermal service, block by block: the readings now, and the thresholds
    | (reduce $tl[] as $l ({blk: "", cur: [], thr: {}, status: 0};
        if ($l | test("^Thermal Status:")) then .status = ($l | sub("^Thermal Status:\\s*"; "") | num)
        elif ($l | test("from HAL:$")) then
          .blk = (if ($l | test("^Current temperatures")) then "cur" elif ($l | test("static thresholds")) then "thr" else "other" end)
        elif .blk == "cur" and ($l | test("Temperature\\{")) then
          (($l | cap("mValue=(?<v>[^,]+), mType=(?<t>[0-9]+), mName=(?<n>[^,}]+), mStatus=(?<s>[0-9]+)")) as $r
           | if $r == null then . else .cur += [$r] end)
        elif .blk == "thr" and ($l | test("TemperatureThreshold\\{")) then
          (($l | cap("mName=(?<n>[^,}]+), mHotThrottlingThresholds=\\[(?<h>[^\\]]*)\\]")) as $r
           | if $r == null then . else .thr[$r.n] = ($r.h | split(", ") | map(if isnum then tonumber else null end)) end)
        else . end)) as $th
    | {
        battery: (if ($b.level // null) == null then null else
            (($b.scale | num) | if . > 0 then . else 100 end) as $sc
            | ($b.status | num) as $st
            | ([(if $b["AC powered"] == "true" then "wall charger" else empty end),
                (if $b["USB powered"] == "true" then "USB" else empty end),
                (if $b["Wireless powered"] == "true" then "wireless pad" else empty end),
                (if $b["Dock powered"] == "true" then "dock" else empty end)]) as $src
            | {level: (($b.level | num) * 100 / $sc | round),
               state: (if $st == 2 then "charging" elif $st == 5 then "full" elif $st == 3 then "discharging" elif $st == 4 then "not charging" else "unknown" end),
               charging: ($st == 2), plugged: ($src | length > 0), source: ($src | join(" + ")),
               tempC: (($b.temperature | num) / 10), mv: ($b.voltage | num),
               health: ({"2": "good", "3": "overheat", "4": "dead", "5": "over voltage", "6": "failure", "7": "cold"}[($b.health | num | tostring)] // ""),
               tech: ($b.technology // "")}
          end),
        temps: ([$th.cur[]
          # not the battery current and voltage limits (types 6 to 8): they are no temperatures
          | select((.t | tonumber) as $ty | $ty != 6 and $ty != 7 and $ty != 8)
          | select(.v | isnum)
          | {raw: .n, type: (.t | tonumber), c: (.v | tonumber), status: (.s | tonumber)}
          | select(.c > -40 and .c < 150)
          | ($th.thr[.raw] // []) as $h
          # hot: where it turns moderate (or severe, where the phone gives no earlier mark);
          # warm: its light mark, else 85% of hot
          | ($h[2] // $h[3]) as $hot
          | . + {hot: $hot, warm: ($h[1] // (if $hot == null then null else ($hot * 0.85 | floor) end))}
          | . + {name: ({"CPU": "CPU", "GPU": "GPU", "BATTERY": "Battery", "SKIN": "Skin", "POWER_AMPLIFIER": "Radio", "NPU": "NPU",
                         "USB_PORT": "USB port", "SOC": "SoC", "MODEM": "Modem", "DISPLAY": "Display"}[.raw]
                         // (.raw | ascii_downcase | gsub("_"; " ") | (.[0:1] | ascii_upcase) + .[1:]))}]
          | sort_by({"0": 0, "1": 1, "3": 2, "2": 3, "9": 4, "5": 5}[.type | tostring] // 9)),
        thermal: {status: $th.status,
                  label: (["none", "light", "moderate", "severe", "critical", "emergency", "shutdown"][$th.status] // "none")},
        fg: (if $fg == null then null else {pkg: $fg.pkg, activity: $fg.act, name: ($fg.pkg | friendly)} end),
        screen: (if $wk == null then null else ({"Awake": "on", "Asleep": "off"}[$wk.w] // "dozing") end),
        storage: (if ($df | length) < 5 then null else
            (($df[1] | num) as $total | ($df[2] | num) as $used | ($df[3] | num) as $avail
             | {totalKb: $total, usedKb: $used,
                pct: (if $used + $avail > 0 then ($used * 100 / ($used + $avail) | round) else 0 end)}) end)
      })} else . end
EOF

sample() {
    local cmd=$ASK_FAST slow=false wifi=false out
    [[ ${1:-} == slow ]] && { slow=true; cmd+=$'\n'$ASK_SLOW; }
    is_wifi "$SERIAL" && wifi=true
    ask 6 "$cmd" || { fail; return; }
    out=$(jq -cRs --argjson wifi "$wifi" --argjson slow "$slow" "$JQ_LIB $JQ_SAMPLE" <<<"$RAW" 2>/dev/null)
    if [[ -n $out ]]; then printf '%s\n' "$out"; else FAIL=error; fail; fi
}

# ── The busiest apps ────────────────────────────────────────────────────────
# Stage 1: the two snapshots in, each process's CPU over the second between
# them out (as a share of the whole phone), and which ones are worth a name:
# the 30 busiest and the 30 biggest. Kernel threads (parent 2) have no
# command line to ask for.
IFS= read -r -d '' JQ_PROCS1 <<'EOF'
def snap($lines):
  { cpu: ($lines | map(select(startswith("cpu "))) | .[0] // "cpu" | ticks),
    n: ($lines | map(select(test("^cpu[0-9]+ "))) | length),
    # "pid (comm) state ppid utime stime threads rss": eight words, or the line is
    # not one of ours (a comm with a space in it shifts the rest)
    procs: ($lines | map(split(" ") | select(length == 8 and (.[1] | startswith("(") and endswith(")")))
            | try {pid: (.[0] | tonumber), comm: .[1][1:-1], ppid: (.[3] | tonumber),
                   ticks: ((.[4] | tonumber) + (.[5] | tonumber)), rss: (.[7] | tonumber)} catch empty)
            | INDEX(.pid)) };
sections as $s
| snap($s.x // []) as $a
| snap($s.y // []) as $b
| ($b.cpu.total - $a.cpu.total) as $dt
| ($b.cpu.busy - $a.cpu.busy) as $db
| select($dt > 0 and $b.n > 0)
| [$b.procs[] | . as $p | $a.procs[$p.pid | tostring] as $q
    | select($q != null and $q.comm == $p.comm)
    | $p + {d: ([$p.ticks - $q.ticks, 0] | max)}
    | . + {share: (100 * .d / $dt), kernel: (.ppid == 2 or .pid == 2)}] as $all
| (($all | sort_by(-.d, -.rss) | .[0:30]) + ($all | map(select(.kernel | not)) | sort_by(-.rss) | .[0:30]) | unique_by(.pid)) as $pick
| {ok: true, cores: $b.n, window: ($dt / $b.n / 100), total: (100 * $db / $dt),
   procs: $pick, need: [$pick[] | select(.kernel | not) | .pid]}
EOF
# Stage 2: the names and owners of those processes in (the answer to a second,
# short question), the apps out: one entry per app, its processes added up.
IFS= read -r -d '' JQ_PROCS2 <<'EOF'
sections as $s
| ($s.u // [] | map(cap("^/proc/(?<p>[0-9]+) (?<u>[0-9]+)$")) | map(select(. != null) | {key: .p, value: (.u | tonumber)}) | from_entries) as $uid
| [$st.procs[] | . as $p | try (
    ((((($s[$p.pid | tostring] // []) | .[0] // "") | split("\u0001")[0]) // "") | plain) as $raw
    # kernel threads by what they are ("kworker/0:1-events" is "kworker"), the rest
    # by their name before any :suffix; an unreadable name falls back to the short one
    | (if $p.kernel then ($p.comm | sub("[/:-].*$"; "") | sub("[0-9]+$"; ""))
       elif $raw != "" then ($raw | split(":")[0] | basename | sub("^com\\.google\\.android\\.gms\\..*$"; "com.google.android.gms"))
       else $p.comm end) as $key
    | {key: $key, kernel: $p.kernel, uid: ($uid[$p.pid | tostring] // 0), share: $p.share, kb: ($p.rss * 4)}
  ) catch empty]
| group_by(.key)
| map({name: (if .[0].kernel then .[0].key else (.[0].key | friendly) end),
       proc: (if .[0].kernel then "kernel thread" else .[0].key end),
       kind: (if any(.[]; .kernel) then "kernel" elif any(.[]; .uid >= 10000) then "app" else "system" end),
       cpu: ((map(.share) | add) * 10 | round / 10), mem: (map(.kb) | add), n: length})
| sort_by(-.cpu, -.mem) | .[0:60]
| {ok: true, msg: "", cores: $st.cores, window: ($st.window * 100 | round / 100), total: ($st.total * 10 | round / 10), apps: .}
EOF

# names_cmd PID...: the second question, a command line and an owner for each.
names_cmd() {
    local p cmd="" list=""
    for p in "$@"; do
        [[ $p =~ ^[0-9]+$ ]] || continue
        cmd+="echo @@$p; cat /proc/$p/cmdline; echo
"
        list+=" /proc/$p"
    done
    printf '%secho @@u; stat -c "%%n %%u"%s' "$cmd" "$list"
}

procs() {
    local st need=() cmd names=""
    ask 14 "$ASK_PROCS" || { fail; return; }
    st=$(jq -cRs "$JQ_LIB $JQ_PROCS1" <<<"$RAW" 2>/dev/null)
    [[ -n $st ]] || { FAIL=error; fail; return; }
    mapfile -t need < <(jq -r '.need[]' <<<"$st")
    if (( ${#need[@]} )); then
        cmd=$(names_cmd "${need[@]}")
        ask 8 "$cmd" nul && names=$RAW
    fi
    # without the names it still answers, by the short names the kernel keeps
    jq -cRs --argjson st "$st" "$JQ_LIB $JQ_PROCS2" <<<"$names" 2>/dev/null || { FAIL=error; fail; }
}

# ── The terminal view ───────────────────────────────────────────────────────
# What `term` draws, from the samples so far (an array, oldest first), the
# last `procs` answer, and whether the phone is answering. A line is a list of
# [text, ANSI code] pieces; fit cuts it to the window's width (a long line
# is cut, never wrapped), and the frame ends each line with "clear to the end"
# so nothing of the last frame is left behind.
IFS= read -r -d '' JQ_TERM <<'EOF'
def r1: . * 10 | round / 10;
def d1: (. * 10 | round) as $x | "\($x / 10 | floor).\($x % 10)";
def rep($s; $n): if $n > 0 then $s * $n else "" end;
def pad($n): tostring | (. + rep(" "; $n))[0:$n];
def lpad($n): tostring | (rep(" "; $n) + .)[-$n:];
def size($b): ([$b, 0] | max) as $v
  | if $v >= 1073741824 then ($v / 1073741824 | d1) + " GB"
    elif $v >= 104857600 then ($v / 1048576 | round | tostring) + " MB"
    elif $v >= 1048576 then ($v / 1048576 | d1) + " MB"
    elif $v >= 1024 then ($v / 1024 | round | tostring) + " KB"
    else ($v | round | tostring) + " B" end;
def dur($s): if $s >= 86400 then "\($s / 86400 | floor) d \(($s % 86400) / 3600 | floor) h"
  elif $s >= 3600 then "\($s / 3600 | floor) h \(($s % 3600) / 60 | floor) min"
  else "\($s / 60 | floor) min" end;
# green, yellow, red by how full
def hue($p): if $p >= 85 then "31" elif $p >= 60 then "33" else "32" end;
def bar($f; $w; $code):
  ([([$f, 0] | max), 1] | min) as $x | ($x * $w | round) as $n
  | [[rep("█"; $n), $code], [rep("░"; $w - $n), "2"]];
def spark($v; $w): "▁▂▃▄▅▆▇█" as $b
  | ($v | .[-$w:] | map((([(. / 100 * 8 | floor), 7] | min) | [., 0] | max) as $i | $b[$i:$i + 1]) | join(""));
def busy($a; $b): if ($b.total - $a.total) > 0 then 100 * ($b.busy - $a.busy) / ($b.total - $a.total) else 0 end;
# a sentence broken into lines of at most $w characters, at the spaces
def wrap($w): reduce (split(" ")[]) as $word ([""];
  if (.[-1] | length) == 0 then .[-1] = $word
  elif ((.[-1] | length) + 1 + ($word | length)) <= $w then .[-1] += " " + $word
  else . + [$word] end);
def fit($w): reduce .[] as $p ({o: "", n: 0};
  if .n >= $w then . else
    .n as $used | ($p[0] | tostring | plain | .[0:($w - $used)]) as $t
    | .o += (if ($p[1] // "") == "" then $t else "\u001b[" + $p[1] + "m" + $t + "\u001b[0m" end)
    | .n += ($t | length)
  end).o;

. as $S | ($S | length) as $n | $S[-1] as $cur | ($S | map(select(.slow)) | last | .slow) as $slow
| ([range(1; $n) as $i | busy($S[$i - 1].cpu; $S[$i].cpu)]) as $series
| ($series | last) as $cpu
| ($S[-2]) as $prev
| (if $prev != null and $cur.up > $prev.up then $cur.up - $prev.up else null end) as $dt
| def rate($k; $d): if $dt == null then null else ([$cur.net[$k][$d] - $prev.net[$k][$d], 0] | max) / $dt end;
  def speed($v): if $v == null then "…" else size($v) + "/s" end;
  def memused: $cur.mem.totalKb - $cur.mem.availKb;
  def mempct: memused * 100 / ([$cur.mem.totalKb, 1] | max);
  def batcode: if $slow.battery.level <= 15 then "31" elif $slow.battery.level <= 30 then "33" else "32" end;
  [
    [[" " + $title, "1"], ["   " + (if $wifi then "Wi-Fi" else "cable" end) + " · " + $serial, "2"]],
    (if $st.fail then ((" ✖ " + $st.msg + " Trying again.") | wrap([$w - 2, 20] | max) | map([[" " + ., "1;31"]]) | .[]) else empty end),
    (if $cur == null then (if $st.fail then empty else [[" Asking the phone…", "2"]] end) else
      (
        [[" " + (if $slow.screen then "screen " + $slow.screen + " · " else "" end) + "up " + dur($cur.up)
           + (if $slow.fg then " · in front: " else "" end), "2"]]
          + (if $slow.fg then [[$slow.fg.name, "1"], [" (" + $slow.fg.pkg + ")", "2"]] else [] end),
        [],
        ([[" CPU ", "1"], [(($cpu // 0) | round | lpad(3)) + "%", hue($cpu // 0)], [" ", ""]] + bar(($cpu // 0) / 100; 20; hue($cpu // 0))
          + [["  ", ""], [spark($series; ([($w - 54), 12] | max | [., 60] | min)), "36"],
             ["  load " + ($cur.load | map(r1 | tostring) | join(" ")), "2"]]),
        (($cur.cores | map(. as $c | ($prev.cores // [] | map(select(.i == $c.i)) | .[0]) as $p
              | (if $p != null then busy($p; $c) else 0 end) as $l
              | [["  c\($c.i) ", "2"]] + bar($l / 100; 6; hue($l))
                + [[" " + ($l | round | lpad(3)) + "% " + (if $c.mhz > 0 then ($c.mhz / 1000 | d1 | pad(3)) + " GHz" else "  -    " end), ""],
                   [(if $c.cap < $c.max then "▼" else " " end), "33"]])) as $cells
          | ([1, ($w / 25 | floor), 8] | sort | .[1]) as $per
          | [range(0; $cells | length; $per) as $i | $cells[$i:$i + $per] | add]
          | .[]),
        ([[" MEM ", "1"], [(mempct | round | lpad(3)) + "%", hue(mempct)], [" ", ""]] + bar(mempct / 100; 20; hue(mempct))
          + [["  " + size(memused * 1024) + " of " + size($cur.mem.totalKb * 1024), ""],
             ["   swap " + (if $cur.mem.swapTotalKb > 0 then size(($cur.mem.swapTotalKb - $cur.mem.swapFreeKb) * 1024) + " of " + size($cur.mem.swapTotalKb * 1024) else "none" end), "2"]]),
        (if $slow.battery != null then
          ([[" BAT ", "1"], [($slow.battery.level | lpad(3)) + "%", batcode], [" ", ""]] + bar($slow.battery.level / 100; 20; batcode)
            + [["  " + $slow.battery.state + (if $slow.battery.source != "" then " (" + $slow.battery.source + ")" else "" end)
                + " · " + ($slow.battery.tempC | d1) + "°C · " + ($slow.battery.mv / 1000 | tostring | .[0:4]) + " V"
                + (if $slow.battery.health != "" and $slow.battery.health != "good" then " · " + $slow.battery.health else "" end), ""]])
         else empty end),
        (if $slow != null and ($slow.temps | length) > 0 then
          ([[" TEMP", "1"]]
            + ($slow.temps | map(. as $t
                | (if ($t.hot != null and $t.c >= $t.hot) or $t.status >= 2 then "1;31"
                   elif ($t.warm != null and $t.c >= $t.warm) or $t.status >= 1 then "33" else "" end) as $code
                | [["  " + $t.name + " ", "2"], [($t.c | round | tostring) + "°", $code]]) | add)
            # moderate and up is always said; a light level only while a reading is warm
            # too (the service keeps its level until the phone's next report, so a
            # phone that has cooled can still say "light")
            + (if $slow.thermal.status >= 2 then [["   throttling: " + $slow.thermal.label, "1;31"]]
               elif $slow.thermal.status == 1 then
                 (if any($slow.temps[]; (.warm != null and .c >= .warm) or (.hot != null and .c >= .hot) or .status >= 1)
                  then [["   throttling: " + $slow.thermal.label, "33"]] else [["   thermal status: " + $slow.thermal.label, "2"]] end)
               else [] end))
         else empty end),
        [[" NET ", "1"], ["Wi-Fi ", "2"], ["↓ " + speed(rate("wifi"; "rx")), "36"], ["  ", ""], ["↑ " + speed(rate("wifi"; "tx")), "35"],
         ["    mobile ", "2"], ["↓ " + speed(rate("mobile"; "rx")), "36"], ["  ", ""], ["↑ " + speed(rate("mobile"; "tx")), "35"]],
        (if $slow.storage != null then
          ([[" DISK ", "1"], [($slow.storage.pct | lpad(2)) + "%", hue($slow.storage.pct)], [" ", ""]] + bar($slow.storage.pct / 100; 20; hue($slow.storage.pct))
            + [["  " + size($slow.storage.usedKb * 1024) + " of " + size($slow.storage.totalKb * 1024) + " of shared storage", ""]])
         else empty end)
      ) end)
  ] as $top
  # the apps fill what is left, under their own heading
  | ($top | length) as $used
  | ($h - $used - 4) as $room
  | ($procs // null) as $pr
  | (if $cur == null then [] else [[], [[" APPS", "1"], [(if $sort == "mem" then "  by memory" else "  by CPU" end)
        + (if $pr != null and $pr.ok then " · over \($pr.window) s, share of all \($pr.cores) cores" else "" end), "2"]]]
     + (if $pr == null then [[[" measuring…", "2"]]]
        elif ($pr.ok | not) then [[[" " + ($pr.msg // "couldn't measure"), "33"]]]
        else
          ($pr.apps | sort_by(if $sort == "mem" then -.mem else -.cpu end, -.mem) | .[0:([$room, 0] | max)]) as $rows
          | ([$w - 24, 10] | max) as $name
          | $rows | map([[" " + ((.name + (if .n > 1 then " ×\(.n)" else "" end)) | pad($name)), (if .kind == "kernel" then "2" else "" end)],
                         [(.cpu | d1 | lpad(5)) + "%", (if .cpu >= 25 then "1;31" elif .cpu >= 10 then "33" else "" end)],
                         [((if .mem > 0 then size(.mem * 1024) else "-" end) | lpad(9)), "2"]])
        end) end) as $apps
  | (($top + $apps) | .[0:($h - 1)]) as $body
  | ($body + [range(0; ($h - 1 - ($body | length))) | []]
     + [[[" q quit · c / m sort apps by CPU / memory · every \($interval) s", "2"]]])
  | map(if $st.fail and ($S | length) > 0 then map(if .[1] == "" then [.[0], "2"] else . end) else . end)
  | map(fit($w)) | join("\u001b[K\n") + "\u001b[K"
EOF

# ── term ────────────────────────────────────────────────────────────────────
# The phone can come back under another name (wireless debugging picks a new
# port): same_phone OLD NEW says whether NEW is OLD after such a change.
same_phone() {
    local a=$1 b=$2
    [[ $a == "$b" ]] && return 0
    # IP:port serials: the same address
    [[ $a =~ ^([0-9.]+):[0-9]+$ && $b == "${BASH_REMATCH[1]}":* ]] && return 0
    # the mDNS names carry the phone's serial number: adb-SERIALNO-suffix
    [[ $a =~ ^(adb-[A-Za-z0-9]+)- && $b == "${BASH_REMATCH[1]}"-* ]] && return 0
    return 1
}

# The window's size: the terminal's own, else the test hooks', else 100 x 32.
COLS=100
ROWS=32
term_size() {
    local r c
    if [[ -t 0 ]] && read -r r c < <(stty size </dev/tty 2>/dev/null) && [[ $c =~ ^[0-9]+$ && $r =~ ^[0-9]+$ ]]; then
        COLS=$c; ROWS=$r
    else
        COLS=${PHONE_MONITOR_COLS:-100}; ROWS=${PHONE_MONITOR_LINES:-32}
    fi
}

TMP=""
PROCS_PID=""
term_end() {
    [[ -n $PROCS_PID ]] && kill "$PROCS_PID" 2>/dev/null
    [[ -n $TMP ]] && rm -rf -- "$TMP"
    if [[ -z ${PHONE_MONITOR_FRAMES:-} ]]; then printf '\033[?25h\033[?1049l'; fi
}

# The apps are measured in the background (it takes a second), so a frame
# never waits for it. A failed measuring keeps the last good one on screen.
term_procs() {
    if [[ -n $PROCS_PID ]] && kill -0 "$PROCS_PID" 2>/dev/null; then return; fi
    (
        procs >"$TMP/procs.new" 2>/dev/null
        if jq -e '.ok' "$TMP/procs.new" >/dev/null 2>&1 || [[ ! -s $TMP/procs.json ]]; then mv -f "$TMP/procs.new" "$TMP/procs.json"; fi
    ) &
    PROCS_PID=$!
}

term() {
    local interval=${PHONE_MONITOR_INTERVAL:-2} frames=${PHONE_MONITOR_FRAMES:-0} shown=0 tick=0
    local sort=cpu title=Phone key out st frame last="" procs_json=null info d state again=0
    if ! command -v adb >/dev/null; then
        printf "adb isn't installed (sudo pacman -S android-tools)\n" >&2
        [[ -t 0 ]] && read -rsn1 -p "Press a key to close. "
        return 1
    fi
    TMP=$(mktemp -d "${XDG_RUNTIME_DIR:-/tmp}/phone-monitor.XXXXXX") || return 1
    : >"$TMP/samples"
    trap 'term_end' EXIT
    trap 'exit 0' INT TERM HUP
    # the window is the view's from the start: asking can take a few seconds
    # when the phone is slow, and a blank window looks stuck
    if (( frames == 0 )); then printf '\033[?1049h\033[?25l\033[H\033[2m Asking the phone…\033[0m'; fi
    # the name the owner gave the phone, else maker and model; asked once
    info=$(timeout 6 adb -s "$SERIAL" shell 'settings get global device_name; getprop ro.product.manufacturer; getprop ro.product.model' </dev/null 2>/dev/null | tr -d '\r')
    if [[ -n $info ]]; then
        mapfile -t info <<<"$info"
        if [[ -n ${info[0]} && ${info[0]} != null ]]; then title=${info[0]}; else title="${info[1]:-} ${info[2]:-}"; fi
    fi
    while :; do
        term_size
        if (( ! again )); then
            # the slow reports on every third round, the apps measured on those too
            if (( tick % 3 == 0 )); then out=$(sample slow); term_procs; else out=$(sample); fi
            tick=$((tick + 1))
            if [[ $(jq -r '.ok' <<<"$out" 2>/dev/null) == true ]]; then
                printf '%s\n' "$out" >>"$TMP/samples"
                tail -n 60 "$TMP/samples" >"$TMP/samples.new" && mv -f "$TMP/samples.new" "$TMP/samples"
                st='{"fail":false,"msg":"","state":""}'
            else
                st=$(jq -c '{fail: true, msg: (.msg // "The phone isn'"'"'t answering."), state: (.state // "error")}' <<<"$out" 2>/dev/null) ||
                    st='{"fail":true,"msg":"The phone is not answering.","state":"error"}'
                state=$(jq -r '.state' <<<"$st")
                # back under a new address? follow it, when there is no doubt
                if [[ $state == gone || $state == offline ]]; then
                    while read -r d; do
                        if [[ -n $d && $d != "$SERIAL" ]] && ok_serial "$d" && same_phone "$SERIAL" "$d"; then SERIAL=$d; break; fi
                    done < <(adb devices </dev/null 2>/dev/null | awk 'NR > 1 && $2 == "device" { print $1 }')
                fi
            fi
        fi
        again=0
        [[ -s $TMP/procs.json ]] && procs_json=$(<"$TMP/procs.json")
        frame=$(jq -rs --argjson procs "$procs_json" --argjson st "$st" --argjson w "$COLS" --argjson h "$ROWS" \
                    --arg sort "$sort" --arg title "$title" --arg serial "$SERIAL" --arg interval "$interval" \
                    --argjson wifi "$(is_wifi "$SERIAL" && echo true || echo false)" \
                    "$JQ_LIB $JQ_TERM" "$TMP/samples" 2>/dev/null) && last=$frame || frame=$last
        if (( frames > 0 )); then
            printf '%s\n\f\n' "$frame"
            shown=$((shown + 1))
            (( shown >= frames )) && return 0
        else
            printf '\033[H%s\033[J' "$frame"
        fi
        # wait for the next round, or a key: q quits, c and m sort and redraw at once
        if [[ -t 0 && $frames == 0 ]]; then
            if IFS= read -rsn1 -t "$interval" key; then
                # any other key (an arrow is three of them) only redraws: it must not
                # ask the phone again before the next round
                case $key in
                    q|Q) return 0 ;;
                    c|C) sort=cpu; again=1 ;;
                    m|M) sort=mem; again=1 ;;
                    *)   again=1 ;;
                esac
            fi
        else
            sleep "$interval"
        fi
    done
}

# `term` in a floating terminal window of its own (the sysmon-float rule).
open_term() {
    command -v kitty >/dev/null || { say false "kitty isn't installed"; return; }
    setsid -f kitty --class sysmon-float --title "Phone monitor" "$(readlink -f -- "$0")" "$SERIAL" term >/dev/null 2>&1
    say true "Opened in a terminal window"
}

# ── main ────────────────────────────────────────────────────────────────────
SERIAL=${1:-}
ACTION=${2:-}
if ! ok_serial "$SERIAL"; then
    if [[ $ACTION == term ]]; then echo "phone-monitor.sh SERIAL term: that doesn't look like an adb serial" >&2; exit 1; fi
    say false "That doesn't look like an adb serial"
    exit 0
fi
case $ACTION in
    sample) sample "${3:-}" ;;
    procs)  procs ;;
    term)   term; exit $? ;;
    open)   open_term ;;
    *)      say false "Unknown action" ;;
esac
exit 0
