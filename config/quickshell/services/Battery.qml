pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower

// Battery details: UPower (level, state, times, week's history over D-Bus)
// and sysfs (volts, watts, energy...). Unreported values stay unset.
// Read every 5 s while `watched`.
Singleton {
    id: root

    property bool watched: false

    readonly property UPowerDevice device: UPower.displayDevice
    readonly property UPowerDevice laptop: UPower.devices.values.find(d => d.isLaptopBattery) ?? null
    readonly property string sysfs: laptop?.nativePath ? "/sys/class/power_supply/" + laptop.nativePath : ""
    readonly property bool present: device?.isPresent ?? false

    readonly property int percent: device && device.energyCapacity > 0 ? Math.round(device.energy / device.energyCapacity * 100) : Math.round((device?.percentage ?? 0) * 100)
    readonly property bool charging: device?.state === UPowerDeviceState.Charging
    readonly property bool pluggedIn: !UPower.onBattery
    readonly property bool full: device?.state === UPowerDeviceState.FullyCharged || (pluggedIn && percent >= 99)
    readonly property real seconds: charging ? (device?.timeToFull ?? 0) : (device?.timeToEmpty ?? 0)

    // sysfs; -1 or "" when unreported
    property real volts: -1
    property real watts: -1
    property real energyNow: -1          // Wh
    property real energyFull: -1
    property real energyDesign: -1
    property int cycles: -1
    property real celsius: -1
    property int threshold: -1           // charge_control_end_threshold, %
    property string status: ""           // "Charging", "Not charging", …
    property string technology: ""
    property string maker: ""
    property string model: ""

    // only when real (full == design is fake)
    readonly property int health: energyDesign > 0 && energyFull > 0 && energyFull !== energyDesign ? Math.round(energyFull / energyDesign * 100) : -1

    // [{ t: epoch s, v: percent }], oldest first
    property var history: []

    function timeText(s) {
        if (!(s > 0))
            return "";
        return `${Math.floor(s / 3600)}h ${String(Math.floor(s % 3600 / 60)).padStart(2, "0")}m`;
    }

    function refresh() {
        if (sysfs)
            read.running = true;
        if (laptop)
            historyProc.running = true;
    }

    onWatchedChanged: if (watched) refresh()
    // UPower lists devices late: retry
    onLaptopChanged: if (watched) refresh()

    Process {
        id: read
        // "file:value" lines
        command: ["sh", "-c", "cd \"$0\" && grep -H . voltage_now power_now energy_now energy_full energy_full_design cycle_count temp charge_control_end_threshold status technology manufacturer model_name 2>/dev/null", root.sysfs]
        stdout: StdioCollector {
            onStreamFinished: {
                const v = {};
                for (const line of text.split("\n")) {
                    const i = line.indexOf(":");
                    if (i > 0)
                        v[line.slice(0, i)] = line.slice(i + 1).trim();
                }
                const num = k => v[k] !== undefined && v[k] !== "" ? Number(v[k]) : NaN;
                root.volts = num("voltage_now") > 0 ? num("voltage_now") / 1e6 : -1;
                root.watts = num("power_now") >= 0 ? num("power_now") / 1e6 : -1;
                root.energyNow = num("energy_now") > 0 ? num("energy_now") / 1e6 : -1;
                root.energyFull = num("energy_full") > 0 ? num("energy_full") / 1e6 : -1;
                root.energyDesign = num("energy_full_design") > 0 ? num("energy_full_design") / 1e6 : -1;
                root.cycles = num("cycle_count") > 0 ? num("cycle_count") : -1;
                root.celsius = num("temp") > 0 ? num("temp") / 10 : -1;
                root.threshold = num("charge_control_end_threshold") > 0 ? num("charge_control_end_threshold") : -1;
                root.status = v.status ?? "";
                root.technology = v.technology ?? "";
                root.maker = v.manufacturer ?? "";
                root.model = v.model_name ?? "";
            }
        }
    }

    Process {
        id: historyProc
        command: ["busctl", "--json=short", "call", "org.freedesktop.UPower", "/org/freedesktop/UPower/devices/battery_" + (root.laptop?.nativePath ?? ""), "org.freedesktop.UPower.Device", "GetHistory", "suu", "charge", "604800", "200"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const pts = JSON.parse(text).data[0]
                        .filter(p => p[2] !== 0)           // state 0: unknown
                        .map(p => ({ t: p[0], v: p[1] }))
                        .sort((a, b) => a.t - b.t);
                    root.history = pts;
                } catch (e) {
                    root.history = [];
                }
            }
        }
    }

    Timer {
        interval: 5000
        running: root.watched
        repeat: true
        onTriggered: {
            if (root.sysfs)
                read.running = true;
            if (root.laptop && root.history.length === 0)
                historyProc.running = true;
        }
    }
}
