pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// Data moved (network/data-usage.py), sampled every minute
Singleton {
    id: root

    // { today: {rx, tx, nets}, days: [{date, rx, tx}], month: {rx, tx} }
    property var report: ({})
    readonly property var today: report.today ?? ({ rx: 0, tx: 0, nets: [] })
    readonly property var days: report.days ?? []
    readonly property var month: report.month ?? ({ rx: 0, tx: 0 })

    function refresh() {
        if (!sampler.running)
            sampler.running = true;
    }

    // bytes, 1024-based
    function size(bytes) {
        const units = ["B", "KB", "MB", "GB", "TB"];
        let v = Math.max(0, bytes), i = 0;
        while (v >= 1024 && i < units.length - 1) {
            v /= 1024;
            i++;
        }
        return (i > 0 && v < 10 ? v.toFixed(1) : Math.round(v)) + " " + units[i];
    }

    Process {
        id: sampler
        command: [Paths.script("network/data-usage.py"), "sample"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.report = JSON.parse(text);
                } catch (e) {}
            }
        }
    }

    Timer {
        interval: 60000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }
}
