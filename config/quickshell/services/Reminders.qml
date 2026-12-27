pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// Timeworld call reminders (plan a time with the tab's slider, then "Remind
// me"): a notification 10 min before, an island countdown in the last hour,
// a notification on time; reminders.json. Ones missed while asleep are dropped.
Singleton {
    id: root

    // [{ id, at (ms), label, detail }]
    property var list: []
    // ticks every 20 s while any
    property real now: Date.now()
    readonly property int before: 10

    readonly property var upcoming: list.filter(r => r.at + 5 * 60000 > now).sort((a, b) => a.at - b.at)
    // island activities for the next hour
    readonly property var activities: upcoming.filter(r => r.at - now <= 3600000).map(r => ({
        kind: "reminder",
        icon: "\u{F00F0}",
        text: r.at <= now ? r.label + " now" : r.label + " in " + inText(r.at - now),
        urgent: r.at - now <= before * 60000,
        id: r.id
    }))

    function inText(ms) {
        const m = Math.max(1, Math.ceil(ms / 60000));
        return m < 60 ? m + " min" : Math.floor(m / 60) + " h " + (m % 60 ? m % 60 + " min" : "");
    }

    function add(at, label, detail) {
        if (at <= Date.now())
            return;
        list = list.filter(r => r.at !== at).concat([{ id: "r" + Date.now().toString(36), at: at, label: label || "Call", detail: detail || "" }]);
        now = Date.now();
        save();
        Notifs.osd("reminder", "\u{F00F0}", "Reminder set", Qt.formatDateTime(new Date(at), "ddd d MMM, " + (Prefs.clock24h ? "HH:mm" : "h:mm AP")) + " · " + before + " min before", -1);
    }
    function remove(id) {
        list = list.filter(r => r.id !== id);
        save();
    }
    function has(at) {
        return list.some(r => r.at === at);
    }

    function notify(title, body) {
        Quickshell.execDetached(["notify-send", "-a", "Timeworld", "-i", "appointment-soon", "-u", "critical", title, body]);
    }

    function check() {
        now = Date.now();
        let changed = false;
        const keep = [];
        for (const r of list) {
            const r2 = Object.assign({}, r);
            if (!r2.warned && now >= r2.at - before * 60000) {
                // slept through it: no ping
                if (now < r2.at + 60000)
                    notify(r2.label + " in " + inText(r2.at - now), Qt.formatDateTime(new Date(r2.at), Prefs.clock24h ? "HH:mm" : "h:mm AP") + (r2.detail ? " · " + r2.detail : ""));
                r2.warned = true;
                changed = true;
            }
            if (!r2.rang && now >= r2.at) {
                if (now < r2.at + 5 * 60000)
                    notify(r2.label + " now", r2.detail);
                r2.rang = true;
                changed = true;
            }
            if (now < r2.at + 5 * 60000)
                keep.push(r2);
            else
                changed = true;
        }
        if (changed) {
            list = keep;
            save();
        }
    }

    Timer {
        interval: 20000
        repeat: true
        running: root.list.length > 0
        triggeredOnStart: true
        onTriggered: root.check()
    }

    readonly property string path: (Quickshell.env("XDG_STATE_HOME") || Paths.home + "/.local/state") + "/auch/reminders.json"
    function save() {
        writer.setText(JSON.stringify(list));
    }
    FileView {
        path: root.path
        printErrors: false
        onLoaded: {
            // merged with any added before the read
            try {
                const d = JSON.parse(text());
                const read = Array.isArray(d) ? d.filter(r => r && typeof r.at === "number") : [];
                root.list = read.filter(r => !root.list.some(x => x.id === r.id)).concat(root.list);
            } catch (e) {}
        }
    }
    FileView {
        id: writer
        path: root.path
        printErrors: false
    }
}
