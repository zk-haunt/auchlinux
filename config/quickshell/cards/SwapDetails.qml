import QtQuick
import Quickshell.Io
import qs.common
import qs.widgets

// Stats card swap page: usage, each device (zram ratio), swappiness, top
// swapped apps. Read from /proc and /sys every couple of seconds while shown.
Column {
    id: root

    // swap areas, fastest first { name, type, size, used, priority } (+ zram
    // { zram, algorithm, stored, ram })
    property var devices: []
    // The biggest holders of swap: { name, bytes, note }, at most `listSize`.
    property var rows: []
    property int swappiness: -1
    // False until the first reading is in, so "empty" is never claimed early.
    property bool loaded: false
    // swap in/out bytes/s (-1 until two readings); `paged`: last count and time
    property real inRate: -1
    property real outRate: -1
    property var paged: null

    readonly property int listSize: 5
    readonly property bool watching: root.visible && Bus.showing("system")
    readonly property real total: devices.reduce((a, d) => a + d.size, 0)
    readonly property real used: devices.reduce((a, d) => a + d.used, 0)
    readonly property real fraction: total > 0 ? Math.min(1, used / total) : 0
    readonly property int percent: Math.round(fraction * 100)
    readonly property bool hot: percent >= 85
    readonly property bool hasSwap: loaded && total > 0
    // Under a megabyte counts as nothing at all.
    readonly property bool empty: hasSwap && used < 1048576
    // zram in use: stored, RAM cost, ratio
    readonly property real stored: devices.reduce((a, d) => a + (d.stored ?? 0), 0)
    readonly property real ram: devices.reduce((a, d) => a + (d.ram ?? 0), 0)
    readonly property real ratio: ram > 0 ? stored / ram : 0

    signal back

    // "340 KB", "58 MB", "1.2 GB" (never "1024 MB")
    function human(bytes) {
        let v = Number.isFinite(bytes) && bytes > 0 ? bytes / 1024 : 0;
        if (v < 1)
            return "0 MB";
        let unit = 0;
        while (Math.round(v) >= 1024 && unit < 3) {
            v /= 1024;
            unit++;
        }
        return (unit > 0 && v < 10 ? v.toFixed(1) : Math.round(v)) + " " + ["KB", "MB", "GB", "TB"][unit];
    }

    function speed(bytes) {
        return bytes < 1024 ? "0 KB/s" : root.human(bytes) + "/s";
    }

    // parse the script output; needs the final "end", else keep the old data
    function read(text) {
        const lines = text.split("\n");
        if (!lines.includes("end"))
            return;

        const areas = [];
        const zram = {};
        const apps = [];
        let vm = -1;
        let held = -1;
        let pagesIn = -1;
        let pagesOut = -1;

        for (const line of lines) {
            let m;
            if (line.startsWith("/proc/swaps:")) {
                // The name comes first and may hold spaces (written as \040).
                m = /^(.+?)\s+(\S+)\s+(\d+)\s+(\d+)\s+(-?\d+)\s*$/.exec(line.slice(12));
                if (m)
                    areas.push({ name: m[1].replace(/\\([0-7]{3})/g, (_, o) => String.fromCharCode(parseInt(o, 8))), type: m[2], size: Number(m[3]) * 1024, used: Number(m[4]) * 1024, priority: Number(m[5]) });
            } else if (line.startsWith("/proc/sys/vm/swappiness:")) {
                const v = parseInt(line.slice(24));
                if (!isNaN(v))
                    vm = v;
            } else if ((m = /^\/sys\/block\/(zram\d+)\/mm_stat:(.*)$/.exec(line))) {
                // Bytes stored, bytes after compression, bytes of RAM it takes.
                const f = m[2].trim().split(/\s+/).map(Number);
                zram[m[1]] = zram[m[1]] ?? {};
                zram[m[1]].stored = f[0] > 0 ? f[0] : 0;
                zram[m[1]].ram = f[2] > 0 ? f[2] : 0;
            } else if ((m = /^\/sys\/block\/(zram\d+)\/comp_algorithm:.*\[([^\]]+)\]/.exec(line))) {
                zram[m[1]] = zram[m[1]] ?? {};
                zram[m[1]].algorithm = m[2];
            } else if (line.startsWith("/proc/vmstat:pswpin ")) {
                pagesIn = Number(line.slice(20));
            } else if (line.startsWith("/proc/vmstat:pswpout ")) {
                pagesOut = Number(line.slice(21));
            } else if (line.startsWith("procs ")) {
                const kb = Number(line.slice(6));
                if (isFinite(kb))
                    held = kb * 1024;
            } else if ((m = /^app (\d+) (\d+) (.+)$/.exec(line))) {
                apps.push({ name: m[3], bytes: Number(m[1]) * 1024, count: Number(m[2]) });
            }
        }

        const list = areas.map(d => {
            const z = zram[d.name.replace(/^\/dev\//, "")];
            return z && /^\/dev\/zram\d+$/.test(d.name) ? Object.assign(d, { zram: true, algorithm: z.algorithm ?? "", stored: z.stored ?? 0, ram: z.ram ?? 0 }) : d;
        });
        list.sort((a, b) => b.priority - a.priority);

        const inSwap = areas.reduce((a, d) => a + d.used, 0);
        const rows = apps.map(a => ({ name: a.name, bytes: a.bytes, note: a.count > 1 ? "×" + a.count : "" }));
        // shmem in swap isn't in VmSwap: the remainder
        const rest = inSwap - held;
        if (held >= 0 && rest >= Math.max(16777216, inSwap * 0.1))
            rows.push({ name: "Shared memory", bytes: rest, note: "tmpfs, shared buffers" });
        rows.sort((a, b) => b.bytes - a.bytes);

        // Pages are 4 KiB on x86.
        const now = Date.now();
        if (pagesIn >= 0 && pagesOut >= 0) {
            const last = root.paged;
            if (last && now > last.time && pagesIn >= last.pagesIn && pagesOut >= last.pagesOut) {
                const secs = (now - last.time) / 1000;
                root.inRate = (pagesIn - last.pagesIn) * 4096 / secs;
                root.outRate = (pagesOut - last.pagesOut) * 4096 / secs;
            }
            root.paged = { time: now, pagesIn: pagesIn, pagesOut: pagesOut };
        }

        root.devices = list;
        root.swappiness = vm;
        root.rows = rows.slice(0, root.listSize);
        root.loaded = true;
    }

    spacing: 12

    // swap areas, swappiness, zram counters, paging totals (grep -H); then, if
    // 1 MB+ is swapped, per-program swapped kB after a "procs" marker
    readonly property string script: `
        exec 2>/dev/null
        grep -s -H . /proc/swaps /proc/sys/vm/swappiness /sys/block/zram*/mm_stat /sys/block/zram*/comp_algorithm
        grep -s -H -E '^pswp(in|out) ' /proc/vmstat
        if awk 'NR > 1 { t += $(NF - 1) } END { exit !(t >= 1024) }' /proc/swaps; then
            grep -s -h -E '^(Name|VmSwap):' /proc/[0-9]*/status | awk '/^Name:/ { seen++; n = $0; sub(/^Name:[[:space:]]*/, "", n) } /^VmSwap:/ { t += $2; if ($2 > 0) { s[n] += $2; c[n]++ } } END { if (seen) { print "procs " t + 0; for (k in s) print "app " s[k] " " c[k] " " k } }'
        fi
        echo end
    `

    // only the visible copy reads, and never while a run is still going
    Timer {
        interval: Math.max(2, Prefs.statsInterval) * 1000
        running: root.watching
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!scan.running) scan.running = true
    }

    Process {
        id: scan
        command: ["sh", "-c", root.script]
        stdout: StdioCollector {
            onStreamFinished: root.read(text)
        }
    }

    // ── Header ────────────────────────────────────────────────────────────
    Item {
        width: parent.width
        height: 30

        BarButton {
            id: backButton
            anchors.verticalCenter: parent.verticalCenter
            icon: "\u{F0141}"
            text: "Swap"
            onClicked: root.back()
        }

        Label {
            anchors.right: parent.right
            anchors.left: backButton.right
            anchors.leftMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            horizontalAlignment: Text.AlignRight
            text: root.devices.map(d => d.name.replace(/^\/dev\//, "")).join(" · ")
            elide: Text.ElideLeft
            font.pixelSize: 10
            font.weight: Font.Normal
            color: Theme.textMuted
        }
    }

    // ── In use ────────────────────────────────────────────────────────────
    Rectangle {
        width: parent.width
        height: root.hasSwap ? 94 : 78
        radius: Theme.cr(20)
        color: Theme.tileFill
        border.width: Theme.tileEdge
        border.color: Theme.tileEdgeColor

        Column {
            x: 18
            y: root.hasSwap ? 13 : (parent.height - height) / 2
            spacing: 2

            Label {
                text: !root.loaded ? "…" : root.hasSwap ? root.human(root.used) : "No swap"
                font.pixelSize: 30
                font.weight: Font.Bold
                color: !root.hasSwap ? Theme.textMuted : root.hot ? Theme.error : Theme.primary
            }

            Label {
                text: !root.loaded ? "" : root.hasSwap ? "of " + root.human(root.total) + (root.devices.length > 1 ? " across " + root.devices.length + " devices" : "") : "nothing to move idle memory to"
                font.pixelSize: 11
                font.weight: Font.Normal
                color: Theme.textMuted
            }
        }

        Rectangle {
            anchors.right: parent.right
            anchors.rightMargin: 18
            y: 15
            visible: root.hasSwap
            width: chipRow.implicitWidth + 24
            height: 34
            radius: Theme.cr(17)
            color: root.hot ? Theme.errorContainer : Theme.withAlpha(Theme.primary, 0.14)

            Row {
                id: chipRow
                anchors.centerIn: parent
                spacing: 6

                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "\u{F04E1}"
                    font.pixelSize: 14
                    color: root.hot ? Theme.errorContainerContent : Theme.primary
                }

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.percent + "%"
                    font.pixelSize: 13
                    font.weight: Font.Bold
                    color: root.hot ? Theme.errorContainerContent : Theme.text
                }
            }
        }

        // Moving now: a busy line means RAM is short and apps wait on swap.
        Label {
            anchors.right: parent.right
            anchors.rightMargin: 20
            y: 53
            visible: root.hasSwap && root.inRate >= 0
            text: root.inRate < 1024 && root.outRate < 1024 ? "nothing moving now" : "in " + root.speed(root.inRate) + " · out " + root.speed(root.outRate)
            font.pixelSize: 11
            font.weight: Font.Normal
            color: Theme.textMuted
        }

        WavyBar {
            x: 18
            y: 74
            width: parent.width - 36
            visible: root.hasSwap
            value: root.fraction
            color: root.hot ? Theme.error : Theme.primary
            animate: root.watching && root.used > 0
        }
    }

    // ── Devices ───────────────────────────────────────────────────────────
    Label {
        visible: root.hasSwap
        leftPadding: 4
        text: "Devices"
        font.pixelSize: 10
        font.weight: Font.Bold
        font.letterSpacing: 1.8
        font.capitalization: Font.AllUppercase
        color: Theme.primary
    }

    Column {
        width: parent.width
        spacing: 8
        visible: root.hasSwap

        Repeater {
            model: root.devices.length

            Rectangle {
                id: device

                required property int index
                readonly property var info: root.devices[index] ?? ({ name: "", type: "", size: 0, used: 0, priority: 0 })
                readonly property real fill: info.size > 0 ? Math.min(1, info.used / info.size) : 0
                readonly property bool hot: Math.round(fill * 100) >= 85

                width: parent.width
                height: 62
                radius: Theme.cr(18)
                color: Theme.tileFill
                border.width: Theme.tileEdge
                border.color: Theme.tileEdgeColor

                Rectangle {
                    id: deviceIcon
                    x: 10
                    y: 9
                    width: 34
                    height: 34
                    radius: Theme.cr(11)
                    color: Theme.withAlpha(Theme.primary, 0.16)

                    Icon {
                        anchors.centerIn: parent
                        // Compressed RAM, a whole disk partition or a file.
                        text: device.info.zram ? "\u{F05C4}" : device.info.type === "file" ? "\u{F0224}" : "\u{F02CA}"
                        font.pixelSize: 15
                        color: Theme.primary
                    }
                }

                Column {
                    anchors.left: deviceIcon.right
                    anchors.leftMargin: 10
                    anchors.right: usage.left
                    anchors.rightMargin: 10
                    y: deviceIcon.y + (deviceIcon.height - height) / 2
                    spacing: 1

                    Label {
                        width: parent.width
                        text: device.info.name
                        elide: Text.ElideMiddle
                        font.pixelSize: 12
                        font.weight: Font.Bold
                    }

                    Label {
                        width: parent.width
                        text: [device.info.zram ? "zram" + (device.info.algorithm ? " " + device.info.algorithm : "") : device.info.type, "priority " + device.info.priority].join(" · ")
                        elide: Text.ElideRight
                        font.pixelSize: 10
                        font.weight: Font.Normal
                        color: Theme.textMuted
                    }
                }

                Column {
                    id: usage
                    anchors.right: parent.right
                    anchors.rightMargin: 16
                    y: deviceIcon.y + (deviceIcon.height - height) / 2
                    spacing: 1

                    Label {
                        anchors.right: parent.right
                        text: root.human(device.info.used)
                        font.pixelSize: 12
                        font.weight: Font.Bold
                        color: device.hot ? Theme.error : Theme.text
                    }

                    Label {
                        anchors.right: parent.right
                        text: "of " + root.human(device.info.size)
                        font.pixelSize: 10
                        font.weight: Font.Normal
                        color: Theme.textMuted
                    }
                }

                // How full it is.
                Rectangle {
                    x: 14
                    y: 50
                    width: parent.width - 28
                    height: 3
                    radius: Theme.cr(1.5)
                    color: Theme.withAlpha(device.hot ? Theme.error : Theme.primary, 0.18)

                    Rectangle {
                        width: parent.width * device.fill
                        height: parent.height
                        radius: parent.radius
                        color: device.hot ? Theme.error : Theme.primary
                        Behavior on width {
                            NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic }
                        }
                    }
                }
            }
        }
    }

    // ── Who holds it ──────────────────────────────────────────────────────
    Label {
        visible: appsTile.visible
        leftPadding: 4
        text: "Most swapped out"
        font.pixelSize: 10
        font.weight: Font.Bold
        font.letterSpacing: 1.8
        font.capitalization: Font.AllUppercase
        color: Theme.primary
    }

    Rectangle {
        id: appsTile

        width: parent.width
        height: appList.implicitHeight + 28
        radius: Theme.cr(18)
        color: Theme.tileFill
        border.width: Theme.tileEdge
        border.color: Theme.tileEdgeColor
        visible: root.hasSwap && !root.empty && root.rows.length > 0

        Column {
            id: appList
            x: 16
            y: 14
            width: parent.width - 32
            spacing: 10

            Repeater {
                model: root.listSize

                Item {
                    id: app

                    required property int index
                    readonly property var info: root.rows[index] ?? ({ name: "", bytes: 0, note: "" })

                    width: parent?.width ?? 0
                    height: 24
                    visible: index < root.rows.length

                    Label {
                        id: appName
                        width: Math.min(implicitWidth, app.width - appSize.implicitWidth - appNote.implicitWidth - 22)
                        text: app.info.name
                        elide: Text.ElideRight
                        font.pixelSize: 12
                    }

                    Label {
                        id: appNote
                        anchors.left: appName.right
                        anchors.leftMargin: 6
                        anchors.verticalCenter: appName.verticalCenter
                        text: app.info.note
                        font.pixelSize: 10
                        font.weight: Font.Normal
                        color: Theme.textMuted
                    }

                    Label {
                        id: appSize
                        anchors.right: parent.right
                        anchors.verticalCenter: appName.verticalCenter
                        text: root.human(app.info.bytes)
                        font.pixelSize: 12
                        font.weight: Font.Bold
                    }

                    // Its share of everything in swap.
                    Rectangle {
                        y: 21
                        width: parent.width
                        height: 3
                        radius: Theme.cr(1.5)
                        color: Theme.withAlpha(Theme.primary, 0.18)

                        Rectangle {
                            width: root.used > 0 ? parent.width * Math.min(1, app.info.bytes / root.used) : 0
                            height: parent.height
                            radius: parent.radius
                            color: Theme.primary
                            Behavior on width {
                                NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic }
                            }
                        }
                    }
                }
            }
        }
    }

    // ── Nothing in swap, or no swap at all ────────────────────────────────
    Rectangle {
        width: parent.width
        height: 60
        radius: Theme.cr(18)
        color: Theme.tileFill
        border.width: Theme.tileEdge
        border.color: Theme.tileEdgeColor
        visible: root.empty || (root.loaded && !root.hasSwap)

        Rectangle {
            id: noteIcon
            x: 10
            anchors.verticalCenter: parent.verticalCenter
            width: 34
            height: 34
            radius: Theme.cr(11)
            color: Theme.withAlpha(Theme.primary, 0.16)

            Icon {
                anchors.centerIn: parent
                text: root.empty ? "\u{F05E0}" : "\u{F02FD}"
                font.pixelSize: 15
                color: Theme.primary
            }
        }

        Column {
            anchors.left: noteIcon.right
            anchors.leftMargin: 10
            anchors.right: parent.right
            anchors.rightMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            spacing: 1

            Label {
                text: root.empty ? (root.used > 0 ? "Swap is nearly empty" : "Swap is empty") : "No swap"
                font.pixelSize: 11
                font.weight: Font.Bold
                font.capitalization: Font.AllUppercase
            }

            Label {
                width: parent.width
                text: root.empty ? "Good news: everything fits in RAM, so nothing is slowed down by paging." : "If RAM runs out, an app is killed. A swap file or zram would give it room."
                wrapMode: Text.WordWrap
                maximumLineCount: 2
                elide: Text.ElideRight
                font.pixelSize: 10
                font.weight: Font.Normal
                color: Theme.textMuted
            }
        }
    }

    // ── Policy ────────────────────────────────────────────────────────────
    Rectangle {
        width: parent.width
        height: 50
        radius: Theme.cr(18)
        color: Theme.tileFill
        border.width: Theme.tileEdge
        border.color: Theme.tileEdgeColor
        visible: root.hasSwap && strip.model.length > 0

        Row {
            anchors.centerIn: parent
            spacing: 22

            Repeater {
                id: strip

                model: [
                    ["Swappiness", root.swappiness >= 0 ? String(root.swappiness) : ""],
                    ["Compression", root.ratio > 0 && root.stored >= 1048576 ? root.ratio.toFixed(1) + "x" : ""],
                    ["In RAM", root.ram > 0 ? root.human(root.ram) : ""]
                ].filter(r => r[1])

                Row {
                    required property var modelData
                    spacing: 6

                    Label {
                        text: modelData[0]
                        font.pixelSize: 11
                        font.weight: Font.Normal
                        color: Theme.textMuted
                    }

                    Label {
                        text: modelData[1]
                        font.pixelSize: 11
                        font.weight: Font.Bold
                    }
                }
            }
        }
    }
}

