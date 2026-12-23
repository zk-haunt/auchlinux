import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.UPower
import qs.common

// Watches started with the shell: volume limit and earbang, battery warnings,
// public Wi-Fi wallpaper hiding, idle times per power source, a keyboard
// layout per window.
Scope {
    id: root

    // ── Earbang protection ────────────────────────────────────────────────
    property real lastVolume: Audio.volume

    Connections {
        target: Audio

        function onVolumeChanged() {
            const v = Audio.volume;
            let want = v;
            if (Prefs.earbang && v - root.lastVolume > Prefs.earbangStep / 100 + 0.005)
                want = root.lastVolume + Prefs.earbangStep / 100;
            want = Math.min(want, Audio.limit);
            if (Math.abs(want - v) > 0.005)
                Audio.setVolume(want);
            else
                root.lastVolume = v;
        }
    }

    // ── The battery ───────────────────────────────────────────────────────
    property bool warnedLow: false
    property bool warnedCritical: false
    property bool suspended: false
    property bool saidFull: false

    function check() {
        if (!Battery.present)
            return;
        const p = Battery.percent;
        if (Battery.pluggedIn) {
            warnedLow = warnedCritical = suspended = false;
            if (p >= Prefs.batteryFull && !saidFull) {
                saidFull = true;
                warn("Battery charged", p + " %: it can come off the charger.", "normal");
            }
            return;
        }
        saidFull = false;
        if (p <= Prefs.batteryCritical && !warnedCritical) {
            warnedCritical = warnedLow = true;
            warn("Battery critical", p + " % left. Plug it in now.", "critical");
        } else if (p <= Prefs.batteryLow && !warnedLow) {
            warnedLow = true;
            warn("Battery low", p + " % left.", "normal");
        }
        if (Prefs.batterySuspend && p <= Prefs.batterySuspendAt && !suspended) {
            suspended = true;
            warn("Suspending", "The battery is at " + p + " %.", "critical");
            Quickshell.execDetached(["systemctl", "suspend"]);
        }
    }

    function warn(title, body, urgency) {
        Quickshell.execDetached(["notify-send", "-a", "Battery", "-u", urgency, "-i", "battery-caution", title, body]);
        if (Prefs.soundBattery)
            Quickshell.execDetached(["pw-play", "/usr/share/sounds/freedesktop/stereo/dialog-warning.oga"]);
    }

    Connections {
        target: Battery

        function onPercentChanged() {
            root.check();
        }
        function onPluggedInChanged() {
            root.check();
        }
    }

    Timer {
        interval: 300000
        repeat: true
        running: root.warnedCritical && Battery.present && !Battery.pluggedIn
        onTriggered: root.warn("Battery critical", Battery.percent + " % left. Plug it in now.", "critical")
    }

    Component.onCompleted: {
        check();
        if (Prefs.layoutPerWindow)
            layoutReader.running = true;
    }

    // ── Work safety (after end-4's) ────────────────────────────────────────
    // hide matching wallpapers on matching Wi-Fi (end-4's word lists)
    readonly property var wallpaperWords: ["anime", "booru", "ecchi", "hentai", "yande.re", "konachan", "breast", "nipples", "pussy", "nsfw", "spoiler", "girl"]
    readonly property var networkWords: ["airport", "cafe", "college", "company", "eduroam", "free", "guest", "public", "school", "university"]

    property string wifiName: ""
    readonly property bool sussyWallpaper: wallpaperWords.some(w => Wallpapers.current.toLowerCase().includes(w))
    readonly property bool publicWifi: networkWords.some(w => wifiName.toLowerCase().includes(w))
    readonly property bool hideWallpaper: Prefs.wallSafety && sussyWallpaper && publicWifi
    property bool hidden: false

    function applyWallpaperSafety() {
        if (hideWallpaper && !hidden) {
            hidden = true;
            const fill = Qt.tint(Theme.surfaceContainerLowest, Qt.alpha(Theme.primary, 0.25)).toString().replace("#", "");
            Quickshell.execDetached(["awww", "clear", fill]);
        } else if (!hideWallpaper && hidden) {
            hidden = false;
            if (Wallpapers.current)
                Quickshell.execDetached(["awww", "img", Wallpapers.current, "--resize", "crop", "--transition-type", "fade"]);
        }
    }

    onHideWallpaperChanged: applyWallpaperSafety()

    Connections {
        target: Wallpapers

        function onCurrentChanged() {
            root.hidden = false;
            root.applyWallpaperSafety();
        }
    }

    Process {
        id: wifi
        command: ["nmcli", "-t", "-f", "TYPE,NAME", "connection", "show", "--active"]
        stdout: StdioCollector {
            onStreamFinished: {
                const line = text.split("\n").find(l => l.startsWith("802-11-wireless:"));
                root.wifiName = line ? line.slice("802-11-wireless:".length).replace(/\\:/g, ":") : "";
            }
        }
    }

    Timer {
        interval: 30000
        running: Prefs.wallSafety
        repeat: true
        triggeredOnStart: true
        onTriggered: wifi.running = true
    }

    // ── The idle times for the power source ───────────────────────────────
    Connections {
        target: UPower
        function onOnBatteryChanged() {
            Quickshell.execDetached([Paths.script("system/idle.sh"), "power"]);
        }
    }

    // ── A keyboard layout per window ───────────────────────────────────────
    property var layoutOf: ({})   // window address → layout index
    property int layoutNow: 0
    property int layoutCount: 1
    property string windowNow: ""

    function focusWindow(address) {
        windowNow = address;
        if (!address || layoutCount < 2)
            return;
        const want = Math.min(layoutOf[address] ?? 0, layoutCount - 1);
        if (want !== layoutNow) {
            layoutNow = want;
            Quickshell.execDetached(["hyprctl", "switchxkblayout", "all", String(want)]);
        }
    }

    Connections {
        target: Hyprland
        enabled: Prefs.layoutPerWindow

        function onRawEvent(event) {
            if (event.name === "activewindowv2")
                root.focusWindow(event.data);
            else if (event.name === "activelayout" || event.name === "configreloaded")
                layoutReader.running = true;
            else if (event.name === "closewindow")
                delete root.layoutOf[event.data];
        }
    }

    Process {
        id: layoutReader
        command: ["hyprctl", "devices", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const k = (JSON.parse(text).keyboards ?? []).find(k => k.main);
                    if (!k)
                        return;
                    root.layoutCount = String(k.layout || "").split(",").filter(l => l).length || 1;
                    root.layoutNow = k.active_layout_index ?? 0;
                    if (root.windowNow)
                        root.layoutOf[root.windowNow] = root.layoutNow;
                } catch (e) {}
            }
        }
    }

    Connections {
        target: Prefs
        function onLayoutPerWindowChanged() {
            root.layoutOf = {};
            if (Prefs.layoutPerWindow)
                layoutReader.running = true;
        }
    }
}
