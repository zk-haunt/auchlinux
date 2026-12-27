pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// USB drives (system/usb-drives.sh): what's plugged in; a new one is
// mounted with a notification to Open or Eject it. Listens to udev; drives
// already in at start are left alone.
Singleton {
    id: root

    // [{ path, label, size, fstype, mount, drive, model }]
    property var parts: []
    property bool started: false

    function refresh() {
        lister.running = true;
    }

    Process {
        id: watcher
        running: true
        command: ["udevadm", "monitor", "--udev", "--subsystem-match=block"]
        stdout: SplitParser {
            onRead: line => {
                if (/\s(add|remove|change)\s/.test(line))
                    settle.restart();
            }
        }
    }

    Timer {
        id: settle
        interval: 1500
        onTriggered: root.refresh()
    }

    Process {
        id: lister
        command: [Paths.script("system/usb-drives.sh"), "--json"]
        stdout: StdioCollector {
            onStreamFinished: {
                let now = [];
                try {
                    now = JSON.parse(text);
                } catch (e) {
                    return;
                }
                const before = root.parts.map(p => p.path);
                if (root.started && Prefs.usbAutomount) {
                    for (const p of now)
                        if (!before.includes(p.path) && p.mount === "")
                            Quickshell.execDetached([Paths.script("system/usb-drives.sh"), "plugged", p.path]);
                }
                root.parts = now;
                root.started = true;
            }
        }
    }

    Component.onCompleted: refresh()
}
