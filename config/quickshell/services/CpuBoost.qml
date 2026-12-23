pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import qs.common

// CPU boost state (system/cpu-boost.sh); reapplies your setting after a
// profile or charger change.
Singleton {
    id: root

    // "on", "off", "setup", "unsupported" or ""
    property string state: ""
    // old helper: rerun scripts/install/cpu-boost-setup.sh
    property bool needsUpdate: false
    readonly property bool on: state === "on"
    readonly property bool busy: toggler.running
    readonly property bool onBattery: UPower.onBattery

    function refresh() {
        if (!status.running)
            status.running = true;
    }

    function toggle() {
        if (!toggler.running)
            toggler.running = true;
    }

    Process {
        id: status
        command: [Paths.script("system/cpu-boost.sh"), "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                const w = text.trim().split(/\s+/);
                root.state = w[0] ?? "";
                root.needsUpdate = w.includes("update");
            }
        }
    }

    Process {
        id: toggler
        command: [Paths.script("system/cpu-boost.sh"), "toggle"]
        onExited: root.refresh()
    }

    Process {
        id: reapplier
        command: [Paths.script("system/cpu-boost.sh"), "reapply"]
        onExited: root.refresh()
    }

    // after the daemon set its own
    Timer {
        id: settle
        interval: 700
        onTriggered: reapplier.running = true
    }

    Connections {
        target: PowerProfiles
        function onProfileChanged() {
            settle.restart();
        }
    }

    Connections {
        target: UPower
        function onOnBatteryChanged() {
            settle.restart();
        }
    }

    Component.onCompleted: refresh()
}
