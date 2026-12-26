pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.common

// Screenshots and recording for the capture card, the game bar and the bar's
// pill, through screenshot.sh (grim, slurp, satty) and screenrecord.sh
// (wf-recorder), so the keys (Print, Super+Print, Alt+Print, Super+Alt+R) do
// the same. Recording state comes from wf-recorder's process age, so it's right
// however it started: checked on `auch-shell.sh refresh screenrecord`, each
// second while recording, every 10 s otherwise.
Singleton {
    id: root

    property bool recording: false
    property int seconds: 0
    // what it records, from wf-recorder's own arguments: an area (-g, the
    // layout's coordinates: { x, y, w, h }) or null for a whole screen, and
    // that screen's name (-o) if it was given
    property var area: null
    property string output: ""
    // Settings → Services → Save paths, as the scripts read them
    readonly property string screenshots: Prefs.screenshotDir || (Quickshell.env("XDG_PICTURES_DIR") || Paths.home + "/Pictures") + "/Screenshots"
    readonly property string recordings: Prefs.recordingDir || (Quickshell.env("XDG_VIDEOS_DIR") || Paths.home + "/Videos") + "/Recordings"

    // 75 → "1:15", 3725 → "1:02:05"
    function clock(s) {
        const h = Math.floor(s / 3600), m = Math.floor(s % 3600 / 60), r = s % 60;
        return (h > 0 ? h + ":" + String(m).padStart(2, "0") : m) + ":" + String(r).padStart(2, "0");
    }

    // After the card has gone (plus `delay` s). mode: s (area/window, marked up),
    // sf (frozen area, copied), m (this monitor), p (all), sc (text), sq (QR),
    // lens. All but m and p open the screen picker (RegionOverlay.qml).
    readonly property var pickerModes: ({ lens: "lens", sc: "text", sq: "qr", s: "edit", sf: "copy" })

    function screenshot(mode, delay) {
        Bus.card = "";
        if (pickerModes[mode]) {
            pickerWait.action = pickerModes[mode];
            pickerWait.interval = 350 + delay * 1000;
            pickerWait.restart();
            return;
        }
        Quickshell.execDetached(["sh", "-c", 'sleep "$1"; exec "$2" "$3"', "sh",
            String(0.35 + delay), Paths.script("capture/screenshot.sh"), mode]);
    }

    Timer {
        id: pickerWait

        property string action: "lens"

        onTriggered: {
            Bus.regionAction = action;
            Hyprland.refreshToplevels();
            Bus.card = "region";
        }
    }

    // area: a box to drag (else the whole screen); audio: none, sys, mic,
    // both; half: half the resolution (screenrecord.sh keeps that choice).
    function record(area, audio, half, delay) {
        Bus.card = "";
        const args = [area ? "--area" : "--fullscreen"];
        if (audio !== "none")
            args.push("--audio-" + audio);
        Quickshell.execDetached(["sh", "-c", 'printf "%s\\n" "$1" > "$HOME/.cache/screenrecord_scale"; sleep "$2"; shift 2; exec "$@"', "sh",
            half ? "50%" : "100%", String(0.35 + delay), Paths.script("capture/screenrecord.sh")].concat(args));
    }

    function stop() {
        Quickshell.execDetached(["pkill", "-INT", "-x", "wf-recorder"]);
        soon.restart();
    }

    function check() {
        probe.running = true;
    }

    // The oldest wf-recorder's age in seconds, then its arguments one a line;
    // or nothing.
    Process {
        id: probe
        command: ["sh", "-c", "p=$(pgrep -xo wf-recorder) && ps -o etimes= -p \"$p\" && tr '\\0' '\\n' < /proc/$p/cmdline"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n");
                const s = parseInt(lines[0].trim());
                root.recording = !isNaN(s);
                root.seconds = isNaN(s) ? 0 : s;
                const args = lines.slice(1);
                const g = args.indexOf("-g") >= 0 ? args[args.indexOf("-g") + 1] : "";
                const m = /^(-?\d+),(-?\d+) (\d+)x(\d+)$/.exec((g ?? "").trim());
                root.area = root.recording && m ? { x: Number(m[1]), y: Number(m[2]), w: Number(m[3]), h: Number(m[4]) } : null;
                root.output = root.recording && args.indexOf("-o") >= 0 ? (args[args.indexOf("-o") + 1] ?? "") : "";
            }
        }
    }

    Timer {
        // an outside wf-recorder is noticed within 30 s; the shell's own
        // recordings at once (screenrecord.sh calls `auch-shell.sh refresh
        // screenrecord` as it starts and stops)
        interval: root.recording ? 1000 : 30000
        running: true
        repeat: true
        onTriggered: root.check()
    }

    Timer {
        id: soon
        interval: 600
        onTriggered: root.check()
    }

    Connections {
        target: Bus
        function onRefresh(name) {
            if (name === "screenrecord")
                root.check();
        }
    }

    Component.onCompleted: check()
}
