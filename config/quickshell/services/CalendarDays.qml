pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// Days the month views mark: holidays and your .ics calendars
// (apps/calendar-days.py). Links at most daily; nothing offline.
Singleton {
    id: root

    // Google holiday calendars: [id, label]
    readonly property var countries: [
        ["", "None"], ["en.indian", "India"], ["en.usa", "United States"], ["en.uk", "United Kingdom"],
        ["en.canadian", "Canada"], ["en.australian", "Australia"], ["en.new_zealand", "New Zealand"],
        ["en.irish", "Ireland"], ["en.german", "Germany"], ["en.french", "France"], ["en.italian", "Italy"],
        ["en.spain", "Spain"], ["en.dutch", "Netherlands"], ["en.russian", "Russia"], ["en.japanese", "Japan"],
        ["en.china", "China"], ["en.south_korea", "South Korea"], ["en.singapore", "Singapore"],
        ["en.malaysia", "Malaysia"], ["en.indonesian", "Indonesia"], ["en.philippines", "Philippines"],
        ["en.pk", "Pakistan"], ["en.bd", "Bangladesh"], ["en.lk", "Sri Lanka"], ["en.sa", "South Africa"],
        ["en.brazilian", "Brazil"], ["en.mexican", "Mexico"]
    ]
    readonly property var faiths: [["en.hinduism", "Hindu"], ["en.islamic", "Islamic"], ["en.christian", "Christian"], ["en.judaism", "Jewish"]]

    // "auto": the time zone's country
    readonly property string zone: Quickshell.env("TZ") || zoneName
    property string zoneName: ""
    readonly property string country: {
        const p = Prefs.holidayCountry ?? "auto";
        if (p !== "auto")
            return p;
        const z = zone;
        const by = { "Asia/Kolkata": "en.indian", "Asia/Calcutta": "en.indian", "Europe/London": "en.uk", "Europe/Berlin": "en.german",
            "Europe/Paris": "en.french", "Europe/Rome": "en.italian", "Europe/Madrid": "en.spain", "Europe/Amsterdam": "en.dutch",
            "Europe/Dublin": "en.irish", "Europe/Moscow": "en.russian", "Asia/Tokyo": "en.japanese", "Asia/Shanghai": "en.china",
            "Asia/Seoul": "en.south_korea", "Asia/Singapore": "en.singapore", "Asia/Kuala_Lumpur": "en.malaysia",
            "Asia/Jakarta": "en.indonesian", "Asia/Manila": "en.philippines", "Asia/Karachi": "en.pk", "Asia/Dhaka": "en.bd",
            "Asia/Colombo": "en.lk", "Africa/Johannesburg": "en.sa", "America/Sao_Paulo": "en.brazilian",
            "America/Mexico_City": "en.mexican", "Pacific/Auckland": "en.new_zealand" };
        if (by[z])
            return by[z];
        if (z.startsWith("Australia/"))
            return "en.australian";
        if (["America/Toronto", "America/Vancouver", "America/Edmonton", "America/Winnipeg", "America/Halifax"].includes(z))
            return "en.canadian";
        if (z.startsWith("America/"))
            return "en.usa";
        return "";
    }
    readonly property string countryLabel: (countries.find(c => c[0] === country) ?? ["", "None"])[1]

    // "YYYY-MM-DD" → [{ title, kind, time }]
    property var days: ({})
    property var errors: []

    function key(d) {
        return d.getFullYear() + "-" + String(d.getMonth() + 1).padStart(2, "0") + "-" + String(d.getDate()).padStart(2, "0");
    }

    // plus Timeworld reminders
    function on(d) {
        const k = key(d);
        const calls = Reminders.upcoming.filter(r => key(new Date(r.at)) === k)
            .map(r => ({ title: r.label, kind: "event", time: Qt.formatTime(new Date(r.at), Prefs.clock24h ? "HH:mm" : "h:mm AP"), reminder: true }));
        return calls.length ? (days[k] ?? []).concat(calls) : (days[k] ?? []);
    }

    function kindOf(d) {
        const list = on(d);
        return ["holiday", "event", "observance"].find(k => list.some(e => e.kind === k)) ?? "";
    }

    function says(d) {
        return on(d).map(e => e.title + (e.time ? " " + e.time : "")).join("  ·  ");
    }

    // next marked days, soonest first
    function upcoming(n) {
        const out = [], seen = [], start = new Date();
        start.setHours(12, 0, 0, 0);
        for (let i = 0; i < 120 && out.length < n; i++) {
            const d = new Date(start.getTime() + i * 86400000);
            for (const e of on(d)) {
                // a multi-day event: once, on its first day
                if (e.kind === "observance" || out.length >= n || seen.includes(e.title + e.time))
                    continue;
                seen.push(e.title + e.time);
                out.push({ date: d, title: e.title, kind: e.kind, time: e.time });
            }
        }
        return out;
    }

    function refresh() {
        const args = [Paths.script("apps/calendar-days.py")];
        if (country !== "")
            args.push("--holidays", country);
        for (const f of (Prefs.holidayFaiths ?? []))
            if (faiths.some(x => x[0] === f))
                args.push("--holidays", f);
        if (Prefs.holidayObservances)
            args.push("--observances");
        for (const f of (Prefs.calendarFeeds ?? []))
            if (String(f).trim() !== "")
                args.push("--feed", String(f).trim());
        if (args.length === 1) {
            days = {};
            return;
        }
        reader.command = args;
        if (!reader.running)
            reader.running = true;
        else
            again.restart();
    }

    onCountryChanged: Qt.callLater(refresh)

    Connections {
        target: Prefs
        function onHolidayObservancesChanged() {
            Qt.callLater(root.refresh);
        }
        function onHolidayFaithsChanged() {
            Qt.callLater(root.refresh);
        }
        function onCalendarFeedsChanged() {
            Qt.callLater(root.refresh);
        }
    }

    Process {
        running: true
        command: ["timedatectl", "show", "-p", "Timezone", "--value"]
        stdout: StdioCollector {
            onStreamFinished: root.zoneName = text.trim()
        }
    }

    Process {
        id: reader
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(text);
                    root.days = d.days ?? {};
                    root.errors = d.errors ?? [];
                } catch (e) {}
            }
        }
    }

    Timer {
        id: again
        interval: 1500
        onTriggered: root.refresh()
    }

    Timer {
        interval: 6 * 3600 * 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }
}
