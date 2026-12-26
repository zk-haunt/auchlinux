import QtQuick
import Quickshell
import Quickshell.Io
import qs.common
import qs.widgets
import QtQuick.Shapes
import "PhoneFilesKind.js" as Kind

// The Phone page's Monitor tab: the phone live (CPU, memory, battery, temperatures, network, storage, app in front; Apps ranks by CPU or memory).
// Fed by phone-monitor.sh: one adb call every 2 s, CPU share and speeds from two samples in a row. Reads only while `live`.
Column {
    id: root

    // the adb serial of the phone (the page's info.serial), and whether the tab shows
    property string serial: ""
    property bool live: false
    // ms between answers
    property int interval: 2000

    // a message for the page's note strip; kind is "ok", "bad" or "info"
    signal say(string text, string kind)

    // which half shows: "live" or "apps"; and what the apps are sorted by: "cpu" or "mem"
    property string view: "live"
    property string sortBy: "cpu"

    // The last good answer (phone-monitor.sh sample) and the last "slow" one
    // (battery, temperatures, the app in front, storage), how many answers in
    // a row were none, and what the last of those said.
    property var cur: null
    property var slow: null
    property int fails: 0
    property string failMsg: ""
    property string failState: ""
    property int ticks: 0
    // Worked out from two answers: the busy share now and over the last
    // minute, each core's, and the speeds in bytes a second.
    property real cpuNow: -1
    property var cpuHistory: []
    property var coreLoad: []
    property var rates: ({ wifi: { rx: 0, tx: 0 }, mobile: { rx: 0, tx: 0 } })
    property bool haveRates: false
    // the apps (phone-monitor.sh procs): the answer's list, whether one has come in
    property var apps: []
    property bool measured: false
    property string appsNote: ""
    property real appsPeak: 1
    property real appsPeakMem: 1
    property int appsCores: 0
    property real appsWindow: 1

    readonly property int samples: 30
    // the room under the tab row: the page leaves about 400 px for the whole part
    readonly property int body: 356
    readonly property bool trouble: fails >= 2 || (cur === null && fails >= 1)
    readonly property var mem: cur ? cur.mem : null
    readonly property real memUsed: mem ? Math.max(0, mem.totalKb - Math.min(mem.availKb, mem.totalKb)) : 0
    readonly property int memPct: mem && mem.totalKb > 0 ? Math.round(memUsed / mem.totalKb * 100) : 0
    readonly property real swapUsed: mem ? Math.max(0, mem.swapTotalKb - mem.swapFreeKb) : 0
    readonly property int swapPct: mem && mem.swapTotalKb > 0 ? Math.round(swapUsed / mem.swapTotalKb * 100) : 0
    readonly property var battery: slow ? slow.battery : null
    readonly property var storage: slow ? slow.storage : null
    readonly property var cores: cur ? cur.cores : []
    // some core's clock is capped well below the chip's top one
    readonly property bool held: cores.some(c => c.max > 0 && c.cap < c.max * 0.9)
    readonly property int avgMhz: {
        const on = cores.filter(c => c.mhz > 0);
        return on.length ? Math.round(on.reduce((a, c) => a + c.mhz, 0) / on.length) : 0;
    }
    readonly property color batteryColor: !battery ? Theme.textMuted : battery.charging ? Theme.success
        : battery.level <= 15 ? Theme.error : battery.level <= 30 ? Theme.warning : Theme.success
    // the header's word and its colour
    readonly property var reach: root.trouble ? (failState === "unauthorized" ? ["Allow on the phone", Theme.warning] : ["Not answering", Theme.error])
        : cur === null ? ["Connecting…", Theme.textMuted] : ["Live", Theme.success]
    // The temperatures, one chip each.
    readonly property var chips: (slow ? slow.temps : []).slice(0, 8).map(t => ({ label: t.name, text: Math.round(t.c) + "°", level: heat(t), tip: heatTip(t) }))
    // The network card: a name, then the speed down and up, for each of the two.
    readonly property var netCells: {
        const out = [];
        for (const [name, key] of [["Wi-Fi", "wifi"], ["Mobile", "mobile"]]) {
            out.push({ name: true, text: name, color: Theme.textMuted });
            out.push({ name: false, text: "\u2193 " + (haveRates ? Kind.size(rates[key].rx) + "/s" : "…"), color: Theme.primary });
            out.push({ name: false, text: "\u2191 " + (haveRates ? Kind.size(rates[key].tx) + "/s" : "…"), color: Theme.tertiary });
        }
        return out;
    }
    // the phone's own throttling level (0 none, 1 light, 2 moderate and up)
    readonly property int throttle: slow && slow.thermal ? slow.thermal.status : 0
    // some reading is at or past the phone's own warm mark
    readonly property bool warmNow: chips.some(c => c.level > 0)
    // CPU card clock note: moderate and up is always loud; light only while a reading is warm too (the level lingers after cooling).
    readonly property var clockNote: throttle >= 2 ? ["throttling: " + slow.thermal.label, Theme.error, true]
        : throttle === 1 ? [(warmNow ? "throttling: " : "thermal status: ") + slow.thermal.label, warmNow ? Theme.warning : Theme.textMuted, warmNow]
        : held ? ["some clocks capped", Theme.textMuted, false] : ["", Theme.textMuted, false]

    spacing: 8

    function ghz(mhz) {
        return (mhz / 1000).toFixed(mhz >= 1000 ? 2 : 1) + " GHz";
    }

    // "1 d 9 h", "5 h 3 min", "12 min"
    function upText(sec) {
        const d = Math.floor(sec / 86400), h = Math.floor(sec % 86400 / 3600), m = Math.floor(sec % 3600 / 60);
        return d > 0 ? d + " d " + h + " h" : h > 0 ? h + " h " + m + " min" : m + " min";
    }

    // 0 cool, 1 warm, 2 hot: against the marks the phone gives, and what it
    // says itself (its status: 1 light, 2 moderate and up)
    function heat(t) {
        let level = 0;
        if (t.hot !== null && t.c >= t.hot)
            level = 2;
        else if (t.warm !== null && t.c >= t.warm)
            level = 1;
        if (t.status >= 2)
            level = 2;
        else if (t.status === 1)
            level = Math.max(level, 1);
        return level;
    }

    function heatTip(t) {
        const marks = [];
        if (t.warm !== null)
            marks.push("warm from " + Math.round(t.warm) + "°");
        if (t.hot !== null)
            marks.push("hot from " + Math.round(t.hot) + "°");
        return t.name + " " + t.c.toFixed(1) + "°C" + (marks.length ? ". The phone calls it " + marks.join(", ") : "");
    }

    // the word over the failure card
    function troubleTitle() {
        return failState === "unauthorized" ? "Allow this laptop on the phone"
            : failState === "offline" ? "The phone is offline"
            : failState === "timeout" ? "The phone is slow to answer"
            : failState === "noadb" ? "adb isn't installed" : "The phone isn't answering";
    }

    function forget() {
        cur = null;
        slow = null;
        fails = 0;
        failMsg = "";
        failState = "";
        ticks = 0;
        cpuNow = -1;
        cpuHistory = [];
        coreLoad = [];
        haveRates = false;
        apps = [];
        measured = false;
        appsNote = "";
        appModel.clear();
    }

    // Ask for the next answer; every third also brings the slower reports (and
    // the first one does).
    function ask() {
        if (sampleJob.running || serial === "")
            return;
        sampleJob.asked = serial;
        sampleJob.command = [Paths.script("phone/phone-monitor.sh"), serial, "sample"].concat(ticks % 3 === 0 || slow === null ? ["slow"] : []);
        ticks++;
        sampleJob.running = true;
    }

    function parse(text) {
        try {
            return JSON.parse(text.trim().split("\n").pop());
        } catch (e) {
            return null;
        }
    }

    function took(asked, text) {
        // an answer for a phone that is no longer shown
        if (asked !== serial || !live)
            return;
        const r = parse(text);
        if (r === null || !r.ok) {
            fails++;
            failMsg = r ? r.msg || "" : "The monitor script gave no answer.";
            failState = r ? r.state || "" : "error";
            return;
        }
        fails = 0;
        failMsg = "";
        failState = "";
        const p = cur;
        cur = r;
        if (r.slow)
            slow = r.slow;
        if (p === null)
            return;
        // the phone restarted: the counters began again
        if (!(r.up > p.up)) {
            cpuHistory = [];
            haveRates = false;
            return;
        }
        const dt = r.up - p.up;
        const dTotal = r.cpu.total - p.cpu.total, dBusy = r.cpu.busy - p.cpu.busy;
        if (dTotal > 0 && dBusy >= 0) {
            cpuNow = Math.min(100, 100 * dBusy / dTotal);
            cpuHistory = cpuHistory.concat(cpuNow).slice(-samples);
        }
        const before = {};
        p.cores.forEach(c => before[c.i] = c);
        coreLoad = r.cores.map(c => {
            const q = before[c.i];
            return q && c.total > q.total ? Math.max(0, Math.min(100, 100 * (c.busy - q.busy) / (c.total - q.total))) : -1;
        });
        // a counter that went back (an interface restarted) counts as no traffic
        const rate = (a, b) => b >= a ? (b - a) / dt : 0;
        rates = {
            wifi: { rx: rate(p.net.wifi.rx, r.net.wifi.rx), tx: rate(p.net.wifi.tx, r.net.wifi.tx) },
            mobile: { rx: rate(p.net.mobile.rx, r.net.mobile.rx), tx: rate(p.net.mobile.tx, r.net.mobile.tx) }
        };
        haveRates = true;
    }

    // The apps: measured over a second on the phone, so only while they show.
    function measure() {
        if (procsJob.running || serial === "")
            return;
        procsJob.asked = serial;
        procsJob.running = true;
    }

    function tookApps(asked, text) {
        if (asked !== serial || !live)
            return;
        const r = parse(text);
        if (r === null || !r.ok) {
            appsNote = r ? r.msg || "" : "The monitor script gave no answer.";
            return;
        }
        appsNote = "";
        apps = r.apps;
        appsCores = r.cores;
        appsWindow = r.window;
        appsPeak = Math.max(0.1, ...r.apps.map(a => a.cpu));
        appsPeakMem = Math.max(1, ...r.apps.map(a => a.mem));
        measured = true;
        syncApps();
    }

    // Rows are changed in place, not swapped for a new list: the list keeps
    // where it is scrolled to while the figures move under it.
    function syncApps() {
        const by = sortBy === "mem" ? (a, b) => b.mem - a.mem || b.cpu - a.cpu : (a, b) => b.cpu - a.cpu || b.mem - a.mem;
        const rows = apps.slice().sort(by);
        for (let i = 0; i < rows.length; i++) {
            const a = rows[i];
            const row = { title: a.name, proc: a.proc, kind: a.kind, cpu: a.cpu, mem: a.mem, n: a.n };
            if (i < appModel.count)
                appModel.set(i, row);
            else
                appModel.append(row);
        }
        if (appModel.count > rows.length)
            appModel.remove(rows.length, appModel.count - rows.length);
    }

    function copyName(text) {
        Quickshell.clipboardText = text;
        say("Copied " + text, "ok");
    }

    onLiveChanged: if (!live) forget()
    onSerialChanged: forget()
    onSortByChanged: syncApps()

    ListModel {
        id: appModel
    }

    // ── Reading ───────────────────────────────────────────────────────────
    Timer {
        interval: root.interval
        running: root.live && root.serial !== ""
        repeat: true
        triggeredOnStart: true
        onTriggered: root.ask()
    }

    Process {
        id: sampleJob

        property string asked: ""

        stdout: StdioCollector {
            onStreamFinished: root.took(sampleJob.asked, text)
        }
    }

    Timer {
        interval: 5000
        running: root.live && root.serial !== "" && root.view === "apps"
        repeat: true
        triggeredOnStart: true
        onTriggered: root.measure()
    }

    Process {
        id: procsJob

        property string asked: ""

        command: [Paths.script("phone/phone-monitor.sh"), root.serial, "procs"]
        stdout: StdioCollector {
            onStreamFinished: root.tookApps(procsJob.asked, text)
        }
    }

    Process {
        id: openJob

        command: [Paths.script("phone/phone-monitor.sh"), root.serial, "open"]
        stdout: StdioCollector {
            onStreamFinished: {
                const r = root.parse(text);
                root.say(r ? r.msg || "" : "The monitor script gave no answer.", r && r.ok ? "ok" : "bad");
            }
        }
    }

    // ── The tabs ──────────────────────────────────────────────────────────
    Item {
        width: parent.width
        height: 28

        Row {
            spacing: 6

            Repeater {
                model: [["live", "Live", "\u{F0A07}"], ["apps", "Apps", "\u{F003B}"]]

                BarButton {
                    required property var modelData

                    implicitHeight: 28
                    icon: modelData[2]
                    text: modelData[1]
                    active: root.view === modelData[0]
                    onClicked: root.view = modelData[0]
                }
            }
        }

        Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 10

            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 7
                    height: 7
                    radius: 3.5
                    color: root.reach[1]
                }

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.reach[0]
                    font.pixelSize: 11
                    font.weight: Font.Bold
                    color: root.reach[1]
                }
            }

            BarButton {
                anchors.verticalCenter: parent.verticalCenter
                implicitHeight: 28
                icon: "\u{F018D}"
                tooltip: "Open in a terminal window"
                onClicked: if (!openJob.running && root.serial !== "") openJob.running = true
            }
        }
    }

    // ── The room under them ───────────────────────────────────────────────
    Item {
        id: room

        width: parent.width
        height: root.body

        // ── Live ──────────────────────────────────────────────────────────
        Column {
            id: liveView

            width: parent.width
            spacing: 8
            visible: root.view === "live"
            opacity: root.trouble ? 0.28 : 1

            Behavior on opacity {
                NumberAnimation { duration: Theme.normal }
            }

            // the processor: the share now, the last minute, each core's clock
            Rectangle {
                id: cpuCard

                width: parent.width
                height: 134
                radius: 18
                color: Theme.tileFill

                Column {
                    x: 16
                    y: 12
                    width: 104
                    spacing: 1

                    PhoneMonitorCaption {
                        text: "CPU"
                    }

                    Label {
                        text: root.cpuNow >= 0 ? Math.round(root.cpuNow) + "%" : "…"
                        font.pixelSize: 30
                        font.weight: Font.Bold
                        color: root.cpuNow >= 85 ? Theme.error : Theme.primary
                    }

                    Label {
                        width: parent.width
                        text: root.cur ? root.cores.length + " cores" : ""
                        font.pixelSize: 10
                        font.weight: Font.Normal
                        color: Theme.textMuted
                    }

                    Label {
                        width: parent.width
                        text: root.avgMhz > 0 ? "avg " + root.ghz(root.avgMhz) : ""
                        elide: Text.ElideRight
                        font.pixelSize: 10
                        font.weight: Font.Normal
                        color: Theme.textMuted
                    }
                }

                PhoneMonitorChart {
                    x: 132
                    y: 12
                    width: parent.width - 148
                    height: 62
                    values: root.cpuHistory
                    samples: root.samples
                    ink: root.cpuNow >= 85 ? Theme.error : Theme.primary
                }

                Label {
                    x: 136
                    y: 12
                    text: "last " + (root.samples * root.interval / 1000 >= 60 ? Math.round(root.samples * root.interval / 60000) + " min" : root.samples * root.interval / 1000 + " s")
                        + (root.clockNote[0] !== "" ? " · " + root.clockNote[0] : "")
                    font.pixelSize: 9
                    font.weight: root.clockNote[2] ? Font.Bold : Font.Normal
                    color: root.clockNote[1]
                }

                Label {
                    anchors.right: parent.right
                    anchors.rightMargin: 16
                    y: 76
                    visible: root.cores.length > 0
                    text: "each core: clock in GHz, and how busy"
                    font.pixelSize: 9
                    font.weight: Font.Normal
                    color: Theme.textMuted
                }

                Row {
                    x: 16
                    y: 90
                    spacing: 5

                    // Model is the core COUNT, not the list: a new list each answer would rebuild every cell and close a tooltip.
                    Repeater {
                        model: root.cores.length

                        PhoneMonitorCore {
                            required property int index
                            readonly property var reading: root.cores[index] ?? ({ i: index, mhz: 0, max: 0, cap: 0 })

                            width: (cpuCard.width - 32 - 5 * (root.cores.length - 1)) / Math.max(1, root.cores.length)
                            height: 36
                            core: reading.i
                            mhz: reading.mhz
                            maxMhz: reading.max
                            capMhz: reading.cap
                            load: root.coreLoad[index] ?? -1
                        }
                    }
                }
            }

            // memory and swap, the battery
            Row {
                spacing: 8

                Rectangle {
                    width: (root.width - 8) / 2
                    height: 84
                    radius: 16
                    color: Theme.tileFill

                    PhoneMonitorCaption {
                        x: 14
                        y: 11
                        text: "Memory"
                    }

                    Label {
                        anchors.right: parent.right
                        anchors.rightMargin: 14
                        y: 9
                        text: root.mem ? root.memPct + "%" : ""
                        font.pixelSize: 12
                        font.weight: Font.Bold
                        color: root.memPct >= 90 ? Theme.error : Theme.text
                    }

                    Label {
                        x: 14
                        y: 25
                        width: parent.width - 28
                        text: root.mem ? Kind.size(root.memUsed * 1024) + " of " + Kind.size(root.mem.totalKb * 1024) : "…"
                        elide: Text.ElideRight
                        font.pixelSize: 12
                        font.weight: Font.Bold
                    }

                    WavyBar {
                        x: 14
                        y: 45
                        width: parent.width - 28
                        height: 10
                        value: root.memPct / 100
                        color: root.memPct >= 90 ? Theme.error : Theme.primary
                    }

                    Label {
                        x: 14
                        y: 62
                        width: parent.width - 28 - 58
                        text: root.mem ? (root.mem.swapTotalKb > 0 ? "Swap " + Kind.size(root.swapUsed * 1024) + " of " + Kind.size(root.mem.swapTotalKb * 1024) : "No swap") : ""
                        elide: Text.ElideRight
                        font.pixelSize: 10
                        font.weight: Font.Normal
                        color: Theme.textMuted
                    }

                    // how full the swap is
                    Rectangle {
                        anchors.right: parent.right
                        anchors.rightMargin: 14
                        y: 67
                        width: 50
                        height: 4
                        radius: 2
                        visible: root.mem !== null && root.mem.swapTotalKb > 0
                        color: Theme.withAlpha(Theme.primary, 0.18)

                        Rectangle {
                            width: parent.width * root.swapPct / 100
                            height: parent.height
                            radius: parent.radius
                            color: root.swapPct >= 95 ? Theme.error : Theme.primary
                        }
                    }
                }

                Rectangle {
                    width: (root.width - 8) / 2
                    height: 84
                    radius: 16
                    color: Theme.tileFill

                    PhoneMonitorCaption {
                        x: 14
                        y: 11
                        text: "Battery"
                    }

                    Label {
                        anchors.right: parent.right
                        anchors.rightMargin: 14
                        y: 9
                        // never over the heading, however many sources the phone lists
                        width: parent.width - 28 - 66
                        horizontalAlignment: Text.AlignRight
                        elide: Text.ElideRight
                        text: root.battery ? (root.battery.charging ? "Charging" : root.battery.state === "full" ? "Full" : root.battery.state === "not charging" ? "Not charging" : "On battery")
                            + (root.battery.plugged ? " · " + root.battery.source : "") : ""
                        font.pixelSize: 10
                        font.weight: Font.Bold
                        color: root.battery && root.battery.plugged ? Theme.success : Theme.textMuted
                    }

                    Label {
                        x: 14
                        y: 22
                        text: root.battery ? root.battery.level + "%" : root.slow !== null ? "no reading" : "…"
                        font.pixelSize: root.battery ? 22 : 13
                        font.weight: Font.Bold
                        color: root.batteryColor
                    }

                    Label {
                        anchors.right: parent.right
                        anchors.rightMargin: 14
                        y: 31
                        width: parent.width - 100
                        horizontalAlignment: Text.AlignRight
                        text: root.battery ? root.battery.tempC.toFixed(1) + "°C · " + (root.battery.mv / 1000).toFixed(2) + " V" : ""
                        elide: Text.ElideRight
                        font.pixelSize: 10
                        font.weight: Font.Normal
                        color: Theme.textMuted
                    }

                    WavyBar {
                        x: 14
                        y: 56
                        width: parent.width - 28
                        height: 10
                        value: root.battery ? root.battery.level / 100 : 0
                        color: root.batteryColor
                        animate: root.battery !== null && root.battery.charging && root.view === "live"
                    }

                    Label {
                        x: 14
                        y: 68
                        width: parent.width - 28
                        visible: root.battery !== null && root.battery.health !== "" && root.battery.health !== "good"
                        text: root.battery ? "Battery health: " + root.battery.health : ""
                        elide: Text.ElideRight
                        font.pixelSize: 9
                        font.weight: Font.Bold
                        color: Theme.warning
                    }
                }
            }

            // temperatures, tinted against the marks the phone gives: one row, as
            // tall as a chip (a shorter one would cut their bottoms off); more
            // chips than fit are not shown
            Flow {
                width: parent.width
                height: 28
                spacing: 5
                clip: true

                // counted, not the list itself: see the cores
                Repeater {
                    model: root.chips.length

                    PhoneMonitorChip {
                        required property int index
                        readonly property var chip: root.chips[index] ?? ({ label: "", text: "", level: 0, tip: "" })

                        label: chip.label
                        text: chip.text
                        level: chip.level
                        tip: chip.tip
                    }
                }

                Label {
                    visible: root.slow !== null && root.chips.length === 0
                    height: 28
                    text: "This phone reports no temperatures"
                    font.pixelSize: 11
                    font.weight: Font.Normal
                    color: Theme.textMuted
                }
            }

            // speed, storage
            Row {
                spacing: 8

                Rectangle {
                    width: (root.width - 8) / 2
                    height: 62
                    radius: 16
                    color: Theme.tileFill

                    PhoneMonitorCaption {
                        x: 14
                        y: 10
                        text: "Network"
                    }

                    Grid {
                        x: 14
                        y: 25
                        columns: 3
                        columnSpacing: 8
                        rowSpacing: 3

                        Repeater {
                            model: root.netCells.length

                            Label {
                                required property int index
                                readonly property var cell: root.netCells[index] ?? ({ name: false, text: "", color: Theme.textMuted })

                                width: cell.name ? 40 : 72
                                text: cell.text
                                elide: Text.ElideRight
                                font.pixelSize: cell.name ? 10 : 11
                                font.weight: cell.name ? Font.Normal : Font.Bold
                                color: cell.color
                            }
                        }
                    }
                }

                Rectangle {
                    width: (root.width - 8) / 2
                    height: 62
                    radius: 16
                    color: Theme.tileFill

                    PhoneMonitorCaption {
                        x: 14
                        y: 10
                        text: "Storage"
                    }

                    Label {
                        anchors.right: parent.right
                        anchors.rightMargin: 14
                        y: 8
                        text: root.storage ? root.storage.pct + "%" : ""
                        font.pixelSize: 12
                        font.weight: Font.Bold
                        color: root.storage && root.storage.pct >= 90 ? Theme.error : Theme.text
                    }

                    Label {
                        x: 14
                        y: 24
                        width: parent.width - 28
                        text: root.storage ? Kind.size(root.storage.usedKb * 1024) + " of " + Kind.size(root.storage.totalKb * 1024) : "…"
                        elide: Text.ElideRight
                        font.pixelSize: 11
                        font.weight: Font.Bold
                    }

                    WavyBar {
                        x: 14
                        y: 42
                        width: parent.width - 28
                        height: 10
                        value: root.storage ? root.storage.pct / 100 : 0
                        color: root.storage && root.storage.pct >= 90 ? Theme.error : Theme.primary
                    }
                }
            }

            // the app in front, the screen, how long it has been up
            Item {
                width: parent.width
                height: 16

                Row {
                    spacing: 6

                    Label {
                        text: "In front"
                        font.pixelSize: 11
                        font.weight: Font.Normal
                        color: Theme.textMuted
                        visible: root.slow !== null && root.slow.fg !== null
                    }

                    Label {
                        text: root.slow && root.slow.fg ? root.slow.fg.name : ""
                        font.pixelSize: 11
                        font.weight: Font.Bold
                        visible: text !== ""
                    }

                    Label {
                        text: (root.slow && root.slow.fg ? "· " : "") + [root.slow && root.slow.screen ? "screen " + root.slow.screen : "", root.cur ? "up " + root.upText(root.cur.up) : "",
                               root.cur && root.cur.load.length ? "load " + root.cur.load.map(v => v.toFixed(1)).join(" ") : ""].filter(s => s).join(" · ")
                        font.pixelSize: 11
                        font.weight: Font.Normal
                        color: Theme.textMuted
                    }
                }
            }
        }

        // ── Apps ──────────────────────────────────────────────────────────
        Item {
            id: appsView

            anchors.fill: parent
            visible: root.view === "apps"
            opacity: root.trouble ? 0.28 : 1

            Behavior on opacity {
                NumberAnimation { duration: Theme.normal }
            }

            Item {
                id: appsHead

                width: parent.width
                height: 28

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    x: 4
                    text: "Busiest apps"
                    font.pixelSize: 12
                    font.weight: Font.Bold
                }

                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4

                    Repeater {
                        model: [["cpu", "CPU"], ["mem", "Memory"]]

                        BarButton {
                            required property var modelData

                            implicitHeight: 26
                            text: modelData[1]
                            active: root.sortBy === modelData[0]
                            onClicked: root.sortBy = modelData[0]
                        }
                    }
                }
            }

            Label {
                id: appsInfo

                y: 30
                x: 4
                width: parent.width - 8
                text: root.measured ? "Share of all " + root.appsCores + " cores over " + Math.round(root.appsWindow) + " s · memory counts shared pages · a click copies the name" : ""
                elide: Text.ElideRight
                font.pixelSize: 10
                font.weight: Font.Normal
                color: Theme.textMuted
            }

            MusicScroll {
                y: 50
                width: parent.width
                height: parent.height - 50
                model: appModel
                empty: root.trouble ? "" : root.appsNote !== "" ? root.appsNote : "Measuring for a second…"

                delegate: PhoneMonitorApp {
                    share: root.sortBy === "mem" ? mem / root.appsPeakMem : cpu / root.appsPeak
                    onClicked: root.copyName(kind === "kernel" ? title : proc)
                }
            }
        }

        // ── The phone does not answer ─────────────────────────────────────
        Rectangle {
            anchors.centerIn: parent
            width: Math.min(parent.width - 32, 400)
            height: failText.implicitHeight + 32
            radius: 18
            visible: root.trouble
            color: Theme.errorContainer

            Column {
                id: failText

                x: 16
                y: 16
                width: parent.width - 32
                spacing: 4

                Label {
                    width: parent.width
                    text: root.troubleTitle()
                    wrapMode: Text.Wrap
                    font.pixelSize: 14
                    font.weight: Font.Bold
                    color: Theme.errorContainerContent
                }

                Label {
                    width: parent.width
                    text: root.failMsg
                    wrapMode: Text.Wrap
                    font.pixelSize: 11
                    font.weight: Font.Normal
                    color: Theme.errorContainerContent
                }

                Label {
                    width: parent.width
                    text: "Trying again every " + root.interval / 1000 + " s."
                    font.pixelSize: 10
                    font.weight: Font.Normal
                    color: Theme.withAlpha(Theme.errorContainerContent, 0.75)
                }
            }
        }
    }

    // One line of the Monitor tab's apps list (a delegate: the model's roles are
    // the properties below): what kind of thing it is, its name with the process
    // under it, and its CPU share and memory on the right.
    // A thin meter along the bottom shows how it ranks in the list (`share`).
    component PhoneMonitorApp: Rectangle {
        id: root

        required property string title
        required property string proc
        // app, system or kernel
        required property string kind
        // % of the whole phone
        required property real cpu
        // resident kB
        required property real mem
        required property int n
        // how far the meter runs, 0 to 1: against the busiest (or the biggest) in the list
        property real share: 0

        signal clicked

        // kB as "512 MB" or "1.4 GB"
        function size(kb) {
            if (kb <= 0)
                return "";
            return kb >= 1048576 ? (kb / 1048576).toFixed(1) + " GB" : Math.round(kb / 1024) + " MB";
        }

        width: parent ? parent.width : 0
        height: 46
        radius: 14
        color: mouse.containsMouse ? Theme.tileFillHigh : Theme.tileFill

        // the ranking, as a thin meter along the bottom
        Rectangle {
            x: 14
            y: parent.height - 7
            width: parent.width - 28
            height: 3
            radius: 1.5
            color: Theme.withAlpha(Theme.text, 0.07)

            Rectangle {
                width: parent.width * Math.max(0, Math.min(1, root.share))
                height: parent.height
                radius: parent.radius
                color: root.cpu >= 25 ? Theme.error : Theme.withAlpha(Theme.primary, 0.75)
            }
        }

        Icon {
            id: lead

            x: 12
            width: 20
            y: 9
            height: 24
            text: root.kind === "kernel" ? "\u{F035B}" : root.kind === "system" ? "\u{F0493}" : "\u{F03D6}"
            font.pixelSize: 16
            color: root.kind === "app" ? Theme.primary : Theme.textMuted
        }

        Column {
            anchors.left: lead.right
            anchors.leftMargin: 10
            anchors.right: numbers.left
            anchors.rightMargin: 8
            y: 6
            spacing: 1

            Label {
                width: parent.width
                text: root.title
                elide: Text.ElideRight
                font.pixelSize: 12
                font.weight: Font.Bold
                color: root.kind === "kernel" ? Theme.textMuted : Theme.text
            }

            Label {
                width: parent.width
                text: root.proc + (root.n > 1 ? " · " + root.n + " processes" : "")
                elide: Text.ElideMiddle
                font.pixelSize: 10
                font.weight: Font.Normal
                color: Theme.textMuted
            }
        }

        Column {
            id: numbers

            anchors.right: parent.right
            anchors.rightMargin: 14
            y: 6
            spacing: 1

            Label {
                anchors.right: parent.right
                text: root.cpu.toFixed(1) + "%"
                font.pixelSize: 12
                font.weight: Font.Bold
                color: root.cpu >= 25 ? Theme.error : root.cpu >= 10 ? Theme.warning : Theme.text
            }

            Label {
                anchors.right: parent.right
                text: root.size(root.mem) || " "
                font.pixelSize: 10
                font.weight: Font.Normal
                color: Theme.textMuted
            }
        }

        MouseArea {
            id: mouse

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.clicked()
        }
    }

    // The small spaced-out heading of a card on the Monitor tab: CPU, MEMORY,
    // NETWORK.
    component PhoneMonitorCaption: Label {
        font.pixelSize: 9
        font.weight: Font.Bold
        font.letterSpacing: 1
        font.capitalization: Font.AllUppercase
        color: Theme.textMuted
    }

    // A history line, newest on the right, drawn against 0 to `peak` with the area
    // under it faintly filled and guides at 0, half and the top (the shell's other
    // history charts do the same, cards/MemoryDetails.qml). `samples` is how many
    // points the width holds.
    component PhoneMonitorChart: Item {
        id: root

        property var values: []
        property real peak: 100
        property int samples: 30
        property color ink: Theme.primary

        readonly property var line: {
            const step = width / Math.max(1, samples - 1);
            const n = values.length;
            return values.map((v, i) => Qt.point(width - (n - 1 - i) * step, py(v)));
        }
        readonly property var area: line.length > 1 ? [Qt.point(line[0].x, height)].concat(line, [Qt.point(width, height)]) : []

        function py(v) {
            return height - Math.max(0, Math.min(peak, v)) / peak * height;
        }

        Repeater {
            model: [0, 0.5, 1]

            Rectangle {
                required property real modelData

                y: root.height - modelData * root.height
                width: root.width
                height: 1
                color: Theme.withAlpha(Theme.text, 0.06)
            }
        }

        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeColor: "transparent"
                fillColor: Theme.withAlpha(root.ink, 0.14)
                PathPolyline {
                    path: root.area
                }
            }

            ShapePath {
                strokeColor: root.ink
                strokeWidth: 2
                fillColor: "transparent"
                joinStyle: ShapePath.RoundJoin
                capStyle: ShapePath.RoundCap
                PathPolyline {
                    path: root.line
                }
            }
        }
    }

    // A reading on the Monitor tab as a small pill: a name and a value, tinted
    // when it is warm (level 1) or hot (level 2). The tip, on hover, says where
    // those marks are.
    component PhoneMonitorChip: Rectangle {
        id: root

        property string label: ""
        property string text: ""
        property int level: 0
        property string tip: ""

        readonly property color ink: level === 2 ? Theme.error : level === 1 ? Theme.warning : Theme.text

        implicitWidth: row.implicitWidth + 18
        implicitHeight: 28
        radius: 14
        color: level === 2 ? Theme.withAlpha(Theme.error, 0.2) : level === 1 ? Theme.withAlpha(Theme.warning, 0.18) : Theme.tileFill

        Row {
            id: row

            anchors.centerIn: parent
            spacing: 5

            Label {
                anchors.verticalCenter: parent.verticalCenter
                text: root.label
                font.pixelSize: 10
                font.weight: Font.Normal
                color: root.level > 0 ? root.ink : Theme.textMuted
            }

            Label {
                anchors.verticalCenter: parent.verticalCenter
                text: root.text
                font.pixelSize: 12
                font.weight: Font.Bold
                color: root.ink
            }
        }

        MouseArea {
            id: hover

            anchors.fill: parent
            hoverEnabled: true
        }

        Tooltip {
            target: root
            text: root.tip
            hovered: hover.containsMouse
        }
    }

    // One core of the phone: a small bar filled to the clock it runs at now,
    // against the chip's top clock, with a line where the phone is holding the
    // core back, the clock as text and how busy it is under that.
    component PhoneMonitorCore: Rectangle {
        id: root

        // which core, for the tooltip
        property int core: 0
        property int mhz: 0
        property int maxMhz: 0
        property int capMhz: 0
        // % busy; -1 until two samples are in
        property real load: -1

        readonly property real fill: maxMhz > 0 ? Math.min(1, mhz / maxMhz) : 0
        readonly property bool held: capMhz > 0 && maxMhz > 0 && capMhz < maxMhz
        readonly property bool hot: load >= 85

        implicitWidth: 52
        implicitHeight: 36
        radius: 10
        color: Theme.tileFillHigh
        clip: true

        Rectangle {
            anchors.bottom: parent.bottom
            width: parent.width
            height: parent.height * root.fill
            color: root.hot ? Theme.withAlpha(Theme.error, 0.32) : Theme.withAlpha(Theme.primary, 0.3)

            Behavior on height {
                NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
            }
        }

        // the clock the phone allows right now, where that is below the top one
        Rectangle {
            visible: root.held
            width: parent.width
            height: 2
            y: parent.height * (1 - root.capMhz / Math.max(1, root.maxMhz))
            color: Theme.warning
        }

        MouseArea {
            id: hover

            anchors.fill: parent
            hoverEnabled: true
        }

        Tooltip {
            target: root
            text: "Core " + root.core + ": " + (root.mhz > 0 ? root.mhz + " MHz of " + root.maxMhz : "off")
                + (root.load >= 0 ? ", " + Math.round(root.load) + "% busy" : "")
                + (root.held ? ". The phone allows only " + root.capMhz + " MHz right now" : "")
            hovered: hover.containsMouse
        }

        Column {
            anchors.centerIn: parent
            spacing: 0

            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.mhz > 0 ? (root.mhz / 1000).toFixed(2) : "off"
                font.pixelSize: 11
                font.weight: Font.Bold
            }

            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.load >= 0 ? Math.round(root.load) + "%" : " "
                font.pixelSize: 9
                font.weight: Font.Normal
                color: root.hot ? Theme.error : Theme.textMuted
            }
        }
    }
}
