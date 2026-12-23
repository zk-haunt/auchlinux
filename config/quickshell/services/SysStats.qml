pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// CPU, memory, temperatures and disk from /proc and /sys, every
// Prefs.statsInterval s while shown; df once a minute.
Singleton {
    id: root

    // busy %, since the last sample
    property int cpu: 0
    property string loadAverage: ""

    // GiB, as `free` (used = total - available)
    property real memTotal: 0
    property real memUsed: 0
    property real memAvailable: 0
    property real swapTotal: 0
    property real swapUsed: 0
    readonly property int memPercent: memTotal > 0 ? Math.round(memUsed / memTotal * 100) : 0
    readonly property int swapPercent: swapTotal > 0 ? Math.round(swapUsed / swapTotal * 100) : 0

    // °C; 0 where missing
    property int cpuTemp: 0
    property int gpuTemp: 0
    property int boardTemp: 0
    property int gpuBusy: -1

    // bytes, for /
    property real diskUsed: 0
    property real diskSize: 0
    readonly property int diskPercent: diskSize > 0 ? Math.round(diskUsed / diskSize * 100) : 0

    // per core: load % and MHz (clocks only while the page is open)
    property var coreLoad: []
    property var coreMhz: []
    property int maxMhz: 0
    property string cpuModel: ""
    property string governor: ""
    property string energyPreference: ""
    property string driver: ""
    property int boost: -1               // 1 on, 0 off, -1 not exposed
    // set by the processor page
    property bool coresWatched: false

    property var lastCpu: null
    property var lastCores: []
    property string cpuSensor: ""
    property string gpuSensor: ""
    property string gpuBusyFile: ""

    // also the Jarvis power menu and cypher's bar
    readonly property bool watched: Bus.showing("system") || Bus.card === "gamebar" || (Bus.card === "power" && Prefs.powerLook === "jarvis") || Style.current === "cypher"
    // anything in the red turns the bar's gauge red, so read every 5 s
    // (disk every 5 min) even when hidden
    readonly property bool alarm: cpu >= 85 || cpuTemp >= 85 || gpuBusy >= 85 || gpuTemp >= 85 || boardTemp >= 80 || memPercent >= 90 || diskPercent >= 90

    function gib(bytes) {
        return bytes / 1073741824;
    }

    // busy share between two /proc/stat samples
    function sample(line) {
        const f = line.trim().split(/\s+/).slice(1).map(Number);
        return { idle: f[3] + (f[4] || 0), total: f.slice(0, 8).reduce((a, b) => a + b, 0) };
    }

    function busy(now, before) {
        const dt = now.total - before.total;
        return dt > 0 ? Math.round((dt - (now.idle - before.idle)) / dt * 100) : 0;
    }

    function readCpu(text) {
        const lines = text.split("\n");
        const all = sample(lines[0]);
        if (root.lastCpu)
            root.cpu = busy(all, root.lastCpu);
        root.lastCpu = all;

        const cores = lines.filter(l => /^cpu\d+ /.test(l)).map(sample);
        if (root.lastCores.length === cores.length)
            root.coreLoad = cores.map((c, i) => busy(c, root.lastCores[i]));
        root.lastCores = cores;
    }

    function readMem(text) {
        const kb = {};
        for (const line of text.split("\n")) {
            const m = /^(\w+):\s+(\d+)/.exec(line);
            if (m)
                kb[m[1]] = Number(m[2]);
        }
        const g = v => (v || 0) / 1048576;
        root.memTotal = g(kb.MemTotal);
        root.memAvailable = g(kb.MemAvailable);
        root.memUsed = g(kb.MemTotal - kb.MemAvailable);
        root.swapTotal = g(kb.SwapTotal);
        root.swapUsed = g(kb.SwapTotal - kb.SwapFree);
    }

    // hwmon numbers change per boot: find by name
    Process {
        running: true
        command: ["sh", "-c", "for h in /sys/class/hwmon/hwmon*; do printf '%s %s\\n' \"$(cat \"$h/name\")\" \"$h\"; done; ls /sys/class/drm/card*/device/gpu_busy_percent 2>/dev/null | head -n1"]
        stdout: SplitParser {
            onRead: line => {
                const [name, path] = line.split(" ");
                if (!path && name.endsWith("gpu_busy_percent"))
                    root.gpuBusyFile = name;
                else if (name === "k10temp" || name === "coretemp")
                    root.cpuSensor = path + "/temp1_input";
                else if (name === "amdgpu")
                    root.gpuSensor = path + "/temp1_input";
            }
        }
    }

    FileView {
        id: stat
        path: "/proc/stat"
        onLoaded: root.readCpu(text())
    }

    FileView {
        id: meminfo
        path: "/proc/meminfo"
        onLoaded: root.readMem(text())
    }

    FileView {
        id: loadavg
        path: "/proc/loadavg"
        onLoaded: root.loadAverage = text().split(" ").slice(0, 3).join("  ")
    }

    FileView {
        id: board
        path: "/sys/class/thermal/thermal_zone0/temp"
        printErrors: false
        onLoaded: root.boardTemp = Math.round(Number(text()) / 1000)
    }

    FileView {
        id: cpuTempFile
        path: root.cpuSensor
        printErrors: false
        onLoaded: root.cpuTemp = Math.round(Number(text()) / 1000)
    }

    FileView {
        id: gpuTempFile
        path: root.gpuSensor
        printErrors: false
        onLoaded: root.gpuTemp = Math.round(Number(text()) / 1000)
    }

    FileView {
        id: gpuBusyView
        path: root.gpuBusyFile
        printErrors: false
        onLoaded: root.gpuBusy = Number(text())
    }

    // clocks and cpufreq policy
    Process {
        id: freq
        command: ["sh", "-c", "grep -H . /sys/devices/system/cpu/cpu[0-9]*/cpufreq/scaling_cur_freq /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor /sys/devices/system/cpu/cpu0/cpufreq/energy_performance_preference /sys/devices/system/cpu/cpu0/cpufreq/scaling_driver /sys/devices/system/cpu/cpu0/cpufreq/cpuinfo_max_freq /sys/devices/system/cpu/cpufreq/boost 2>/dev/null; grep -m1 'model name' /proc/cpuinfo"]
        stdout: StdioCollector {
            onStreamFinished: {
                const mhz = [];
                for (const line of text.split("\n")) {
                    let m = /cpu(\d+)\/cpufreq\/scaling_cur_freq:(\d+)/.exec(line);
                    if (m) {
                        mhz[Number(m[1])] = Math.round(Number(m[2]) / 1000);
                        continue;
                    }
                    m = /\/([a-z_]+):(.*)$/.exec(line);
                    if (m && m[1] === "scaling_governor")
                        root.governor = m[2];
                    else if (m && m[1] === "energy_performance_preference")
                        root.energyPreference = m[2];
                    else if (m && m[1] === "scaling_driver")
                        root.driver = m[2];
                    else if (m && m[1] === "cpuinfo_max_freq")
                        root.maxMhz = Math.round(Number(m[2]) / 1000);
                    else if (m && m[1] === "boost")
                        root.boost = Number(m[2]);
                    else if (line.startsWith("model name"))
                        root.cpuModel = line.split(":").slice(1).join(":").trim();
                }
                root.coreMhz = mhz;
            }
        }
    }

    Timer {
        interval: Prefs.statsInterval * 1000
        running: root.coresWatched
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            freq.running = true;
            stat.reload();
        }
    }

    Process {
        id: df
        command: ["df", "-B1", "--output=used,size", "/"]
        stdout: StdioCollector {
            onStreamFinished: {
                const f = text.trim().split("\n").pop().trim().split(/\s+/).map(Number);
                root.diskUsed = f[0];
                root.diskSize = f[1];
            }
        }
    }

    // only while shown
    Timer {
        interval: Prefs.statsInterval * 1000
        running: root.watched || Bus.desktopStats
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            stat.reload();
            meminfo.reload();
            loadavg.reload();
            board.reload();
            if (root.cpuSensor)
                cpuTempFile.reload();
            if (root.gpuSensor)
                gpuTempFile.reload();
            if (root.gpuBusyFile)
                gpuBusyView.reload();
        }
    }

    Timer {
        interval: 60000
        running: root.watched || Bus.desktopStats
        repeat: true
        triggeredOnStart: true
        onTriggered: df.running = true
    }

    // background `alarm` check
    Timer {
        interval: 5000
        running: !root.watched && !Bus.desktopStats
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            stat.reload();
            meminfo.reload();
            board.reload();
            if (root.cpuSensor)
                cpuTempFile.reload();
            if (root.gpuSensor)
                gpuTempFile.reload();
            if (root.gpuBusyFile)
                gpuBusyView.reload();
        }
    }

    Timer {
        interval: 300000
        running: !root.watched && !Bus.desktopStats
        repeat: true
        triggeredOnStart: true
        onTriggered: df.running = true
    }

    // no stale numbers on open
    onWatchedChanged: if (watched) {
        stat.reload();
        meminfo.reload();
        df.running = true;
    }
}
