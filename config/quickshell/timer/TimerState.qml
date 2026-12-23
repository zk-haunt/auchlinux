pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common
import qs.services

// The timer card's clock: countdown, stopwatch, pomodoro, kept as epoch ms in
// timer.json, so nothing is lost on close or restart. Pomodoro: the break
// starts itself, the next focus waits; every 4th break is long. Focus
// silences notifications (Prefs.focusSilent) and can play a noise
// (Prefs.focusNoise, audio/focus-noise.sh).
Singleton {
    id: root

    // ── Countdown ─────────────────────────────────────────────────────────
    property int timerSet: 5 * 60 * 1000          // the length you picked
    property real timerEnds: 0                    // epoch ms while running
    property int timerLeft: timerSet              // while paused or stopped
    readonly property bool timerRunning: timerEnds > 0
    readonly property int timerRemaining: timerRunning ? Math.max(0, timerEnds - now) : timerLeft

    // ── Stopwatch ─────────────────────────────────────────────────────────
    property real watchStarted: 0                 // epoch ms while running
    property int watchBanked: 0                   // time before the last start
    property var laps: []                         // elapsed ms at each lap
    readonly property bool watchRunning: watchStarted > 0
    readonly property int watchElapsed: watchBanked + (watchRunning ? now - watchStarted : 0)

    // ── Pomodoro ──────────────────────────────────────────────────────────
    property int focusMin: 25
    property int breakMin: 5
    property int longBreakMin: 15
    readonly property int roundsPerLong: 4
    property string phase: "focus"                // "focus", "break", "long"
    property int round: 1                         // which focus of the set
    property real pomoEnds: 0
    property int pomoLeft: focusMin * 60 * 1000
    readonly property bool pomoRunning: pomoEnds > 0
    readonly property int pomoRemaining: pomoRunning ? Math.max(0, pomoEnds - now) : pomoLeft
    readonly property int phaseLength: (phase === "focus" ? focusMin : phase === "break" ? breakMin : longBreakMin) * 60 * 1000

    readonly property bool anyRunning: timerRunning || watchRunning || pomoRunning
    property real now: Date.now()

    // the bar's timer pill: the running one, else a paused one, else ""
    readonly property string showing: pomoRunning ? "pomodoro" : timerRunning ? "timer" : watchRunning ? "stopwatch"
        : pomoLeft > 0 && pomoLeft < phaseLength ? "pomodoro"
        : timerLeft > 0 && timerLeft < timerSet ? "timer"
        : watchBanked > 0 ? "stopwatch" : ""

    // the tools card's line
    readonly property string summary: pomoRunning ? phaseName(phase) + " · " + clock(pomoRemaining)
        : timerRunning ? "Timer · " + clock(timerRemaining)
        : watchRunning ? "Stopwatch · " + elapsed(watchElapsed)
        : timerLeft !== timerSet && timerLeft > 0 ? "Timer paused · " + clock(timerLeft)
        : "Timer, stopwatch, pomodoro"

    // ── Focus mode ────────────────────────────────────────────────────────
    readonly property bool focusing: pomoRunning && phase === "focus"
    property bool silencedByFocus: false

    function syncFocusSilence() {
        const want = focusing && Prefs.focusSilent;
        if (want && !silencedByFocus && !Notifs.dnd) {
            Notifs.dnd = true;
            silencedByFocus = true;
        } else if (!want && silencedByFocus) {
            Notifs.dnd = false;
            silencedByFocus = false;
        }
    }

    onFocusingChanged: syncFocusSilence()

    // ── Focus sound ───────────────────────────────────────────────────────
    readonly property bool noiseOn: focusing && Prefs.focusNoise
    readonly property var noiseKinds: [
        { value: "rain", label: "Rain", icon: "\u{F0597}" },
        { value: "cafe", label: "Café", icon: "\u{F0176}" },
        { value: "brown", label: "Brown noise", short: "Brown", icon: "\u{F0E6D}" }
    ]

    Process {
        id: noise
        running: root.noiseOn
        command: [Paths.script("audio/focus-noise.sh"), "play", Prefs.focusNoiseKind, String(Prefs.focusNoiseVolume)]
    }

    // restart the sound when its kind or volume changes
    Timer {
        id: noiseAgain
        interval: 50
        onTriggered: noise.running = root.noiseOn
    }
    function replayNoise() {
        if (noise.running) {
            noise.running = false;
            noiseAgain.restart();
        }
    }
    Connections {
        target: Prefs
        function onFocusNoiseKindChanged() {
            root.replayNoise();
        }
        function onFocusNoiseVolumeChanged() {
            root.replayNoise();
        }
    }

    // a preview, for Settings
    function previewNoise(kind) {
        Quickshell.execDetached(["timeout", "6", Paths.script("audio/focus-noise.sh"), "play", kind, String(Prefs.focusNoiseVolume)]);
    }

    // after a reload silent mode's old value comes back late: check again
    Timer {
        id: settle
        interval: 1500
        onTriggered: if (root.focusing && Prefs.focusSilent && root.silencedByFocus && !Notifs.dnd) Notifs.dnd = true
    }

    Connections {
        target: Prefs
        function onFocusSilentChanged() {
            root.syncFocusSilence();
        }
    }

    function phaseName(p) {
        return p === "focus" ? "Focus" : p === "break" ? "Break" : "Long break";
    }

    function pad(n) {
        return n < 10 ? "0" + n : "" + n;
    }

    // ms → "MM:SS" or "H:MM:SS", rounded up
    function clock(ms) {
        const t = Math.ceil(ms / 1000), h = Math.floor(t / 3600), m = Math.floor(t % 3600 / 60), s = t % 60;
        return h > 0 ? h + ":" + pad(m) + ":" + pad(s) : pad(m) + ":" + pad(s);
    }

    // counting up: rounded down
    function elapsed(ms) {
        return clock(Math.floor(ms / 1000) * 1000);
    }

    function alert(title, text) {
        Quickshell.execDetached(["notify-send", "-a", "Timer", "-u", "critical", "-i", "alarm-clock", title, text]);
        if (Prefs.soundTimer)
            Quickshell.execDetached(["pw-play", "/usr/share/sounds/freedesktop/stereo/alarm-clock-elapsed.oga"]);
    }

    // ── Countdown ─────────────────────────────────────────────────────────
    function setTimer(ms) {
        timerSet = Math.max(1000, Math.min(ms, 100 * 3600 * 1000 - 1000));
        timerEnds = 0;
        timerLeft = timerSet;
        save();
    }

    function toggleTimer() {
        if (timerRunning) {
            timerLeft = timerRemaining;
            timerEnds = 0;
        } else {
            if (timerLeft <= 0)
                timerLeft = timerSet;
            now = Date.now();
            timerEnds = now + timerLeft;
        }
        save();
    }

    function resetTimer() {
        timerEnds = 0;
        timerLeft = timerSet;
        save();
    }

    // ── Stopwatch ─────────────────────────────────────────────────────────
    function toggleWatch() {
        now = Date.now();
        if (watchRunning) {
            watchBanked += now - watchStarted;
            watchStarted = 0;
        } else {
            watchStarted = now;
        }
        save();
    }

    function lap() {
        if (watchElapsed > 0)
            laps = [watchElapsed].concat(laps).slice(0, 50);
        save();
    }

    function resetWatch() {
        watchStarted = 0;
        watchBanked = 0;
        laps = [];
        save();
    }

    // ── Pomodoro ──────────────────────────────────────────────────────────
    function togglePomo() {
        if (pomoRunning) {
            pomoLeft = pomoRemaining;
            pomoEnds = 0;
        } else {
            if (pomoLeft <= 0)
                pomoLeft = phaseLength;
            now = Date.now();
            pomoEnds = now + pomoLeft;
        }
        save();
    }

    // next phase; `run` starts it
    function nextPhase(run) {
        if (phase === "focus") {
            phase = round % roundsPerLong === 0 ? "long" : "break";
        } else {
            phase = "focus";
            round = round % roundsPerLong + 1;
        }
        pomoLeft = phaseLength;
        now = Date.now();
        pomoEnds = run ? now + pomoLeft : 0;
        save();
    }

    function resetPomo() {
        phase = "focus";
        round = 1;
        pomoEnds = 0;
        pomoLeft = phaseLength;
        save();
    }

    function setPomoLengths(focus, brk, longBrk) {
        focusMin = focus;
        breakMin = brk;
        longBreakMin = longBrk;
        if (!pomoRunning)
            pomoLeft = phaseLength;
        save();
    }

    // ── Ticking and finishing ─────────────────────────────────────────────
    function check() {
        now = Date.now();
        if (timerRunning && now >= timerEnds) {
            timerEnds = 0;
            timerLeft = 0;
            save();
            alert("Time's up", clock(timerSet) + " timer finished.");
        }
        if (pomoRunning && now >= pomoEnds) {
            const was = phase;
            nextPhase(was === "focus");
            if (was === "focus")
                alert("Focus done", (phase === "long" ? "Long break" : "Break") + ": " + clock(phaseLength) + ". Step away.");
            else
                alert("Break over", "Start focus " + round + " of " + roundsPerLong + " when you're ready.");
        }
    }

    Timer {
        interval: 250
        running: root.anyRunning
        repeat: true
        triggeredOnStart: true
        onTriggered: root.check()
    }

    // ── Kept across restarts ──────────────────────────────────────────────
    property bool loaded: false

    function save() {
        if (!loaded)
            return;
        store.setText(JSON.stringify({
            timerSet, timerEnds, timerLeft,
            watchStarted, watchBanked, laps,
            focusMin, breakMin, longBreakMin, phase, round, pomoEnds, pomoLeft
        }));
    }

    FileView {
        id: store
        path: Quickshell.statePath("timer.json")
        printErrors: false
        onLoaded: {
            try {
                const d = JSON.parse(store.text());
                for (const k of ["timerSet", "timerEnds", "timerLeft", "watchStarted", "watchBanked", "laps",
                                 "focusMin", "breakMin", "longBreakMin", "phase", "round", "pomoEnds", "pomoLeft"])
                    if (d[k] !== undefined)
                        root[k] = d[k];
            } catch (e) {}
            root.loaded = true;
            root.check();   // something may have finished while the shell was down
            settle.restart();
        }
        onLoadFailed: root.loaded = true
    }
}
