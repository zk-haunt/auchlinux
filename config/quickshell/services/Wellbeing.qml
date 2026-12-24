pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.common

// Settings > Wellbeing: screen time (7 days per app and idle; Prefs.screenTime),
// break reminders, 20-20-20 eye breaks, bedtime dimming, OLED pixel shift.
//   active  every 10 s while used, to the app in front
//   idle    after 2 min without input; those 2 min move to idle
Singleton {
    id: root

    // { "YYYY-MM-DD": { apps: { kitty: 1830 }, idle: 900 } }, seconds
    property var days: ({})
    property string todayKey: key(new Date())
    // seconds since the last break
    property int streak: 0
    property bool dirty: false
    // last 12 ticks, undone when idle starts
    property var recent: []

    readonly property int keep: 7
    readonly property int idleAfter: 120
    // counting at all
    readonly property bool wanted: Prefs.screenTime || Prefs.breakMinutes > 0 || Prefs.eyeBreaks

    // ── 20-20-20 ──
    // seconds since the last rest; rest end (ms, 0 none)
    property int eyeStreak: 0
    property real eyeUntil: 0
    property real eyeNow: Date.now()
    readonly property bool eyeResting: eyeUntil > eyeNow
    readonly property var eyeActivity: eyeResting && Prefs.eyeBreaks
        ? [{ kind: "eyes", icon: "\u{F0208}", text: "Look 6 m away · " + Math.ceil((eyeUntil - eyeNow) / 1000) + " s", urgent: true }] : []

    function restEyes() {
        eyeStreak = 0;
        eyeNow = Date.now();
        eyeUntil = eyeNow + 20000;
        // island countdown, else a notification
        if (!Notifs.islandShows)
            Quickshell.execDetached(["notify-send", "-a", "Wellbeing", "-u", "low", "-t", "20000", "-i", "view-reveal-symbolic", "Rest your eyes", "20 seconds looking at something about 6 m away."]);
    }

    Timer {
        interval: 1000
        repeat: true
        running: root.eyeResting
        onTriggered: {
            root.eyeNow = Date.now();
            if (!root.eyeResting)
                root.eyeUntil = 0;
        }
    }

    IdleMonitor {
        id: eyeIdle
        enabled: Prefs.eyeBreaks
        timeout: 60
        respectInhibitors: true
        onIsIdleChanged: if (isIdle) root.eyeStreak = 0
    }

    // switched off: reset
    Connections {
        target: Prefs
        function onEyeBreaksChanged() {
            root.eyeStreak = 0;
            root.eyeUntil = 0;
        }
    }

    function key(d) {
        return d.getFullYear() + "-" + String(d.getMonth() + 1).padStart(2, "0") + "-" + String(d.getDate()).padStart(2, "0");
    }

    function day(k) {
        return days[k] ?? { apps: {}, idle: 0 };
    }

    function active(k) {
        return Object.values(day(k).apps).reduce((a, b) => a + b, 0);
    }

    function idleOf(k) {
        return day(k).idle ?? 0;
    }

    // last `keep` days, oldest first
    function week() {
        const out = [];
        for (let i = keep - 1; i >= 0; i--) {
            const d = new Date();
            d.setDate(d.getDate() - i);
            const k = key(d);
            out.push({ key: k, day: d, active: active(k), idle: idleOf(k) });
        }
        return out;
    }

    // a day's apps (or the week's, k = ""), most used first
    function apps(k) {
        const sum = {};
        for (const d of (k ? [{ key: k }] : week()))
            for (const [a, s] of Object.entries(day(d.key).apps))
                sum[a] = (sum[a] ?? 0) + s;
        return Object.entries(sum).map(([a, s]) => ({ app: a, seconds: s })).sort((a, b) => b.seconds - a.seconds);
    }

    // 4000 -> "1 h 06 min", 20 -> "<1 min"
    function format(s) {
        if (s < 60)
            return s > 0 ? "<1 min" : "0 min";
        const h = Math.floor(s / 3600), m = Math.floor(s % 3600 / 60);
        return h > 0 ? `${h} h ${String(m).padStart(2, "0")} min` : `${m} min`;
    }

    function clearAll() {
        days = {};
        recent = [];
        file.setText("{}\n");
    }

    // copy with `change` applied to day k
    function edit(k, change) {
        const d = Object.assign({}, days);
        const one = { apps: Object.assign({}, day(k).apps), idle: day(k).idle ?? 0 };
        change(one);
        d[k] = one;
        days = d;
        dirty = true;
    }

    // last `keep` days; old format converted
    function pruned(all) {
        const out = {};
        for (const d of week()) {
            const v = all[d.key];
            if (!v)
                continue;
            out[d.key] = v.apps ? { apps: v.apps, idle: v.idle ?? 0 } : { apps: v, idle: 0 };
        }
        return out;
    }

    IdleMonitor {
        id: idle
        enabled: root.wanted
        timeout: root.idleAfter
        respectInhibitors: true
        // move the 2 min before idle from the app to idle
        onIsIdleChanged: if (isIdle && Prefs.screenTime && root.recent.length) {
            const undo = root.recent;
            root.recent = [];
            const d = Object.assign({}, root.days);
            for (const t of undo) {
                const one = d[t.day] ? { apps: Object.assign({}, d[t.day].apps), idle: d[t.day].idle ?? 0 } : null;
                if (!one || !one.apps[t.app])
                    continue;
                one.apps[t.app] = Math.max(0, one.apps[t.app] - 10);
                if (one.apps[t.app] === 0)
                    delete one.apps[t.app];
                one.idle += 10;
                d[t.day] = one;
            }
            root.days = d;
            root.dirty = true;
        }
    }

    IdleMonitor {
        id: rest
        enabled: Prefs.breakMinutes > 0
        timeout: 300
        respectInhibitors: true
        onIsIdleChanged: if (isIdle) root.streak = 0
    }

    Timer {
        interval: 10000
        running: root.wanted
        repeat: true
        onTriggered: {
            const k = root.key(new Date());
            if (k !== root.todayKey)
                root.todayKey = k;
            if (idle.isIdle) {
                if (Prefs.screenTime)
                    root.edit(k, d => d.idle += 10);
                return;
            }
            if (Prefs.screenTime) {
                const app = ToplevelManager.activeToplevel?.appId || "desktop";
                root.edit(k, d => d.apps[app] = (d.apps[app] ?? 0) + 10);
                root.recent = root.recent.concat([{ day: k, app: app }]).slice(-root.idleAfter / 10);
            }
            if (Prefs.eyeBreaks && !root.eyeResting && !eyeIdle.isIdle) {
                root.eyeStreak += 10;
                // rest now unless something is fullscreen
                if (root.eyeStreak >= 1200 && !Notifs.fullscreen)
                    root.restEyes();
            }
            if (Prefs.breakMinutes > 0) {
                root.streak += 10;
                if (root.streak >= Prefs.breakMinutes * 60) {
                    root.streak = 0;
                    Quickshell.execDetached(["notify-send", "-a", "Wellbeing", "-i", "preferences-desktop-screensaver", "Time for a break",
                        `${Prefs.breakMinutes} minutes at the screen. Look away, stretch, get some water.`]);
                }
            }
        }
    }

    // saved once a minute
    Timer {
        interval: 60000
        running: true
        repeat: true
        onTriggered: {
            if (!root.dirty)
                return;
            root.days = root.pruned(root.days);
            file.setText(JSON.stringify(root.days) + "\n");
            root.dirty = false;
        }
    }

    FileView {
        id: file
        path: Quickshell.statePath("screentime.json")
        printErrors: false
        onLoaded: {
            try {
                // add what was counted before loading
                const saved = root.pruned(JSON.parse(file.text()));
                for (const [k, v] of Object.entries(root.days)) {
                    saved[k] = saved[k] ?? { apps: {}, idle: 0 };
                    for (const [a, s] of Object.entries(v.apps))
                        saved[k].apps[a] = (saved[k].apps[a] ?? 0) + s;
                    saved[k].idle += v.idle ?? 0;
                }
                root.days = saved;
            } catch (e) {}
        }
    }

    // ── Bedtime: 6 h of dimming from Prefs.bedtime.at ──
    readonly property bool bedtimeOn: Prefs.bedtime?.on === true
    readonly property string bedtimeAt: /^([01]\d|2[0-3]):[0-5]\d$/.test(Prefs.bedtime?.at ?? "") ? Prefs.bedtime.at : "23:30"
    // snoozed until (ms); night dismissed
    property real bedtimeSnoozedTill: 0
    property string bedtimeDoneFor: ""
    property bool bedtimeDue: false

    // date the current night began, or ""
    function nightOf(d) {
        const [h, m] = bedtimeAt.split(":").map(Number);
        const start = new Date(d.getFullYear(), d.getMonth(), d.getDate(), h, m);
        if (d < start)
            start.setDate(start.getDate() - 1);
        return d - start < 6 * 3600 * 1000 ? Qt.formatDate(start, "yyyy-MM-dd") : "";
    }

    function checkBedtime() {
        const now = new Date();
        const night = nightOf(now);
        bedtimeDue = bedtimeOn && !Bus.locked && night !== "" && night !== bedtimeDoneFor && now.getTime() >= bedtimeSnoozedTill;
    }

    function snoozeBedtime(minutes) {
        bedtimeSnoozedTill = Date.now() + minutes * 60000;
        checkBedtime();
    }

    function bedtimeDone() {
        bedtimeDoneFor = nightOf(new Date());
        checkBedtime();
    }

    onBedtimeOnChanged: checkBedtime()
    onBedtimeAtChanged: {
        bedtimeDoneFor = "";
        bedtimeSnoozedTill = 0;
        checkBedtime();
    }

    Connections {
        target: Bus
        function onLockedChanged() {
            root.checkBedtime();
        }
    }

    Timer {
        interval: 30000
        running: root.bedtimeOn
        repeat: true
        triggeredOnStart: true
        onTriggered: root.checkBedtime()
    }

    // ── OLED: a pixel's shift every 2 min ──
    readonly property var steps: [Qt.point(0, 0), Qt.point(1, 0), Qt.point(1, 1), Qt.point(0, 1), Qt.point(-1, 1), Qt.point(-1, 0), Qt.point(-1, -1), Qt.point(0, -1), Qt.point(1, -1)]
    property int step: 0
    readonly property point shift: Prefs.oledShift ? steps[step % steps.length] : Qt.point(0, 0)

    Timer {
        interval: 120000
        running: Prefs.oledShift
        repeat: true
        onTriggered: root.step++
    }
}
