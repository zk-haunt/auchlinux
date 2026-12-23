pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Screen brightness 0..1 (-1: no backlight). Read via brightnessctl while
// held, updated from the OSD, written just after the slider stops.
Singleton {
    id: root

    property real value: -1
    readonly property bool present: value >= 0

    // panels showing it
    property int holders: 0
    function hold() {
        holders++;
    }
    function release() {
        holders = Math.max(0, holders - 1);
    }

    property real movedAt: 0
    property int pending: 50

    function set(v) {
        value = Math.max(0.01, Math.min(1, v));
        movedAt = Date.now();
        pending = Math.round(value * 100);
        write.restart();
    }

    Timer {
        id: write
        interval: 60
        onTriggered: Quickshell.execDetached(["brightnessctl", "-q", "set", root.pending + "%"])
    }

    Connections {
        target: Notifs
        function onOsd(kind, icon, label, text, value) {
            if (kind === "brightness" && value >= 0)
                root.value = value / 100;
        }
    }

    Process {
        id: read
        command: ["brightnessctl", "-m"]
        stdout: StdioCollector {
            // "intel_backlight,backlight,48000,50%,96000"
            onStreamFinished: {
                const f = text.trim().split(",");
                root.value = f.length >= 5 && parseInt(f[4]) > 0 ? parseInt(f[2]) / parseInt(f[4]) : -1;
            }
        }
    }

    // skip right after a drag (brightnessctl lags)
    Timer {
        running: root.holders > 0
        interval: 3000
        repeat: true
        triggeredOnStart: true
        onTriggered: if (Date.now() - root.movedAt > 1500) read.running = true
    }
}
