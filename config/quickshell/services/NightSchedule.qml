pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// Night light (Prefs.nightSchedule) and dark mode (Prefs.themeSchedule) on a
// schedule: "sun" (weather cache; 18:30-06:30 until known), "custom" or "off".
// Switches only at the edges, so manual changes hold.
Singleton {
    id: root

    readonly property string mode: Prefs.nightSchedule
    property string sunset: ""     // "HH:mm", 24 h
    property string sunrise: ""
    readonly property string from: mode === "sun" ? (sunset || "18:30") : Prefs.nightFrom
    readonly property string to: mode === "sun" ? (sunrise || "06:30") : Prefs.nightTo
    readonly property string themeMode: Prefs.themeSchedule ?? "off"
    readonly property string darkFrom: themeMode === "sun" ? (sunset || "18:30") : (Prefs.darkFrom || "19:00")
    readonly property string darkTo: themeMode === "sun" ? (sunrise || "06:30") : (Prefs.darkTo || "07:00")
    property string themeApplied: ""
    // last side: "on", "off" or ""
    property string applied: ""
    property bool ready: false

    // "05:44 PM" -> "17:44"
    function to24(t) {
        const m = /^(\d{1,2}):(\d{2})\s*([AP]M)?$/i.exec((t || "").trim());
        if (!m)
            return "";
        let h = parseInt(m[1]) % 12;
        if (!m[3])
            h = parseInt(m[1]);
        else if (m[3].toUpperCase() === "PM")
            h += 12;
        return String(h).padStart(2, "0") + ":" + m[2];
    }

    function minutes(hhmm) {
        const m = /^(\d{1,2}):(\d{2})$/.exec(hhmm || "");
        return m ? parseInt(m[1]) * 60 + parseInt(m[2]) : -1;
    }

    // `now` (minutes) inside from..to (may cross midnight)
    function within(now) {
        return between(now, from, to);
    }

    function between(now, f, t) {
        const a = minutes(f), b = minutes(t);
        if (a < 0 || b < 0 || a === b)
            return false;
        return a < b ? now >= a && now < b : now >= a || now < b;
    }

    function checkTheme() {
        if (!ready || themeMode === "off")
            return;
        const d = new Date();
        const side = between(d.getHours() * 60 + d.getMinutes(), darkFrom, darkTo) ? "dark" : "light";
        if (side === themeApplied)
            return;
        themeApplied = side;
        themeState.setText(side + "\n");
        if ((side === "dark") !== Toggles.dark)
            Toggles.flip("dark");
    }

    onDarkFromChanged: Qt.callLater(checkTheme)
    onDarkToChanged: Qt.callLater(checkTheme)
    onThemeModeChanged: if (ready) {
        themeApplied = "";
        Qt.callLater(checkTheme);
    }

    FileView {
        id: themeState
        path: Quickshell.statePath("theme-schedule")
        printErrors: false
        onLoaded: root.themeApplied = themeState.text().trim()
    }

    function check() {
        checkTheme();
        if (!ready || mode === "off")
            return;
        const d = new Date();
        const side = within(d.getHours() * 60 + d.getMinutes()) ? "on" : "off";
        if (side === applied)
            return;
        applied = side;
        stateFile.setText(side + "\n");
        Quickshell.execDetached({
            command: [Paths.script("system/nightlight.sh"), side],
            environment: { NIGHTLIGHT_QUIET: "1" }
        });
        Toggles.refreshSoon();
    }

    onFromChanged: Qt.callLater(check)
    onToChanged: Qt.callLater(check)
    // reset only on changes while running
    onModeChanged: if (ready) {
        applied = "";
        Qt.callLater(check);
    }

    FileView {
        id: weather
        path: Paths.home + "/.cache/weather.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                const a = JSON.parse(weather.text()).weather[0].astronomy[0];
                root.sunset = root.to24(a.sunset);
                root.sunrise = root.to24(a.sunrise);
            } catch (e) {}
        }
    }

    FileView {
        id: stateFile
        path: Quickshell.statePath("night-schedule")
        printErrors: false
        onLoaded: root.applied = stateFile.text().trim()
    }

    // after nightlight.sh's login restore
    Timer {
        interval: 6000
        running: true
        onTriggered: {
            root.ready = true;
            root.check();
        }
    }

    Timer {
        interval: 30000
        running: root.ready && (root.mode !== "off" || root.themeMode !== "off")
        repeat: true
        onTriggered: root.check()
    }
}
