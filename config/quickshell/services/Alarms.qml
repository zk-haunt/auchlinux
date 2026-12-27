pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// Alarms (timer card's Alarms tab, after prism-shell): time, repeat days,
// label, switch, skip-next; alarms.json. Rings over everything (AlarmRing)
// with a looping sound; 10 min unanswered -> "missed". Catches up after sleep.
Singleton {
    id: root

    // [{ id, h, m, days: [0..6, Sunday 0], label, on, skip: "YYYY-MM-DD" | "" }]
    property var list: []
    // snoozed: { id: epoch ms }
    property var snoozed: ({})
    // "id@date time": each minute rings once
    property var fired: ({})
    property var ringing: null
    property real ringingSince: 0
    property int snoozeMin: 10

    readonly property var sorted: list.slice().sort((a, b) => (a.h * 60 + a.m) - (b.h * 60 + b.m))

    function day(d) {
        return Qt.formatDate(d, "yyyy-MM-dd");
    }

    function save(next) {
        list = next;
        file.setText(JSON.stringify(next, null, 1));
    }

    function add(h, m, days, label) {
        const id = Date.now().toString(36);
        save(list.concat([{ id: id, h: h, m: m, days: days, label: label || "", on: true, skip: "" }]));
        return id;
    }

    function change(id, fields) {
        save(list.map(a => a.id === id ? Object.assign({}, a, fields) : a));
    }

    function remove(id) {
        save(list.filter(a => a.id !== id));
    }

    // next ring (Date), or null
    function next(a, from) {
        if (!a.on)
            return null;
        const now = from ?? new Date();
        for (let i = 0; i < 8; i++) {
            const d = new Date(now.getFullYear(), now.getMonth(), now.getDate() + i, a.h, a.m, 0, 0);
            if (d <= now)
                continue;
            if ((a.days ?? []).length && !a.days.includes(d.getDay()))
                continue;
            if (a.skip && a.skip === day(d))
                continue;
            return d;
        }
        return null;
    }

    // "in 7 h 20 min", "tomorrow 07:30", "Mon 07:30"
    function nextText(a) {
        const d = next(a);
        if (!d)
            return a.on ? "" : "Off";
        const mins = Math.round((d - new Date()) / 60000);
        if (mins < 1)
            return "in under a minute";
        if (mins < 60)
            return "in " + mins + " min";
        if (mins < 24 * 60)
            return "in " + Math.floor(mins / 60) + " h " + (mins % 60) + " min";
        return Qt.formatDateTime(d, "ddd hh:mm");
    }

    function daysText(days) {
        const d = (days ?? []).slice().sort();
        if (!d.length)
            return "Once";
        if (d.length === 7)
            return "Every day";
        if (d.join() === "1,2,3,4,5")
            return "Weekdays";
        if (d.join() === "0,6")
            return "Weekends";
        const names = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];
        return [1, 2, 3, 4, 5, 6, 0].filter(x => d.includes(x)).map(x => names[x]).join(" ");
    }

    // ── Ringing ──
    function ring(a) {
        if (ringing)
            return;
        ringing = a;
        ringingSince = Date.now();
        tone.running = true;
        // a once alarm turns off
        if (!(a.days ?? []).length)
            change(a.id, { on: false });
    }

    function stop() {
        ringing = null;
        tone.running = false;
    }

    function snooze() {
        if (!ringing)
            return;
        const s = Object.assign({}, snoozed);
        s[ringing.id] = Date.now() + snoozeMin * 60000;
        snoozed = s;
        stop();
    }

    function check() {
        const now = new Date();
        const key = Qt.formatDateTime(now, "yyyy-MM-dd hh:mm");
        // 10 min unanswered: stop and notify
        if (ringing && Date.now() - ringingSince > 10 * 60000) {
            Quickshell.execDetached(["notify-send", "-a", "Alarm", "-i", "alarm-clock", "Missed alarm", (ringing.label || "Alarm") + " at " + String(ringing.h).padStart(2, "0") + ":" + String(ringing.m).padStart(2, "0")]);
            stop();
        }
        for (const id of Object.keys(snoozed)) {
            if (Date.now() >= snoozed[id]) {
                const s = Object.assign({}, snoozed);
                delete s[id];
                snoozed = s;
                const a = list.find(x => x.id === id);
                if (a)
                    ring(a);
            }
        }
        for (const a of list) {
            if (!a.on || a.h !== now.getHours() || a.m !== now.getMinutes())
                continue;
            if ((a.days ?? []).length && !a.days.includes(now.getDay()))
                continue;
            const k = a.id + "@" + key;
            if (fired[k])
                continue;
            const f = Object.assign({}, fired);
            f[k] = true;
            fired = f;
            if (a.skip === day(now)) {
                change(a.id, { skip: "" });
                continue;
            }
            ring(a);
        }
    }

    // after sleep: ring one due in the last hour
    function catchUp(fromMs) {
        const from = new Date(fromMs);
        for (const a of list) {
            const d = next(a, from);
            if (d && d.getTime() <= Date.now() && Date.now() - d.getTime() < 3600000) {
                const f = Object.assign({}, fired);
                f[a.id + "@" + Qt.formatDateTime(d, "yyyy-MM-dd hh:mm")] = true;
                fired = f;
                ring(a);
                return;
            }
        }
    }

    property real lastTick: Date.now()

    Timer {
        // every 5 s
        interval: 5000
        running: root.list.length > 0 || root.ringing !== null
        repeat: true
        triggeredOnStart: true
        onRunningChanged: if (running) root.lastTick = Date.now()
        onTriggered: {
            const t = Date.now();
            if (t - root.lastTick > 60000)
                root.catchUp(root.lastTick);
            root.lastTick = t;
            root.check();
        }
    }

    // loops until stopped
    Process {
        id: tone
        command: ["sh", "-c", "while :; do pw-play /usr/share/sounds/freedesktop/stereo/alarm-clock-elapsed.oga || paplay /usr/share/sounds/freedesktop/stereo/alarm-clock-elapsed.oga || sleep 2; sleep 0.4; done"]
    }

    FileView {
        id: file
        path: Quickshell.statePath("alarms.json")
        printErrors: false
        onLoaded: {
            try {
                const l = JSON.parse(file.text());
                if (Array.isArray(l))
                    root.list = l;
            } catch (e) {}
        }
    }
}
