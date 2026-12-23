pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// Low memory (after iNiR): sets Bus.memoryTight so heavy parts pause.
// Short: stall > 10 % or < 8 % free; eased: < 2 % and > 15 % for a minute.
// Read every 5 s.
Singleton {
    id: root

    property real stall: 0
    property real available: 1
    readonly property bool short: stall > 10 || available < 0.08
    readonly property bool calm: stall < 2 && available > 0.15

    function check() {
        pressure.reload();
        meminfo.reload();
    }

    FileView {
        id: pressure
        path: "/proc/pressure/memory"
        printErrors: false
        onLoaded: {
            const m = /^some avg10=([\d.]+)/m.exec(pressure.text());
            root.stall = m ? Number(m[1]) : 0;
        }
    }

    FileView {
        id: meminfo
        path: "/proc/meminfo"
        onLoaded: {
            const t = meminfo.text();
            const total = Number((/^MemTotal:\s+(\d+)/m.exec(t) ?? [])[1] ?? 0);
            const avail = Number((/^MemAvailable:\s+(\d+)/m.exec(t) ?? [])[1] ?? 0);
            root.available = total > 0 ? avail / total : 1;
        }
    }

    Timer {
        interval: 5000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            root.check();
            if (root.short && !Bus.memoryTight) {
                Bus.memoryTight = true;
                easing.stop();
                Quickshell.execDetached(["notify-send", "-a", "Desktop", "-i", "dialog-warning", "Memory is short",
                    "The live wallpaper, the music visualiser and the window pins are paused until it eases."]);
            } else if (Bus.memoryTight && root.calm && !easing.running) {
                easing.start();
            } else if (!root.calm) {
                easing.stop();
            }
        }
    }

    Timer {
        id: easing
        interval: 60000
        onTriggered: Bus.memoryTight = false
    }
}
