import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import qs.common
import qs.services
import qs.widgets

// Stats card storage page: fullness, hottest drive, live read/write and busy
// with a history line, other volumes, drives, top writers. Read only while
// shown; missing things are hidden.
Column {
    id: root

    // only the open copy on this page reads (the card exists twice)
    readonly property bool live: root.visible && Bus.showing("system")
    // Points in the activity line.
    readonly property int samples: 60
    readonly property var units: ["B", "KB", "MB", "GB", "TB", "PB"]

    // bytes/s across drives; busy = the busiest drive's share
    property real readRate: 0
    property real writeRate: 0
    property int busy: 0
    // A speed needs two readings.
    property bool measured: false
    // No /proc/diskstats to read: the activity section is left out.
    property bool unreadable: false
    property var readHistory: []
    property var writeHistory: []
    // The latest reading: { t: ms, disks: { name: { read, written, busyMs } } }
    property var last: null

    // top writers { name, icon, total, rate } (rate -1 until a second read);
    // `wrote`: each process's last count
    property var writers: []
    property var wrote: null

    // launchers: processes count for the app above, up to one of these
    readonly property var launcher: /^(systemd|init|login|su|sudo|doas|sshd.*|sddm.*|gdm.*|lightdm.*|uwsm.*|start-.*|startplasma.*|plasma_session|gnome-session.*|xfce4-session|cinnamon-session.*|mate-session|lxsession|dbus.*|bwrap|flatpak|firejail|snap-confine|sh|bash|zsh|fish|dash|nu|tmux.*|screen|qs|quickshell|Hyprland|sway|river|niri|labwc|wayfire|gnome-shell|mutter|kwin_.*|plasmashell|i3|bspwm|openbox|rofi|wofi|fuzzel|tofi|bemenu|krunner|ulauncher|anyrun|walker)$/
    // Process names that no desktop entry explains.
    readonly property var names: new Map([
        ["qs", "Quickshell"],
        ["quickshell", "Quickshell"],
        ["claude", "Claude Code"],
        ["xdg-desktop-por", "Desktop portal"],
        ["pipewire", "PipeWire"],
        ["wireplumber", "WirePlumber"]
    ])

    // From df, lsblk and the drives' hwmon sensors.
    property var volumes: []
    property var drives: []
    property var temps: []

    // The volume the card's Disk tile shows: /, or whatever is first.
    readonly property var main: volumes.find(v => v.mount === "/") ?? volumes[0] ?? null
    readonly property var others: volumes.filter(v => v !== main)
    // row cap; the rest are counted
    readonly property int cap: 4
    readonly property var shownOthers: others.slice(0, cap)
    readonly property var shownDrives: drives.slice(0, cap)
    // Until df has answered here, the card's own numbers.
    readonly property real used: main ? main.used : SysStats.diskUsed
    readonly property real total: main ? main.size : SysStats.diskSize
    readonly property int percent: total > 0 ? Math.round(used / total * 100) : 0
    readonly property bool full: percent >= 90
    readonly property int hottest: temps.reduce((m, t) => Math.max(m, t.celsius), 0)
    readonly property bool hot: hottest >= 70
    readonly property real peak: Math.max(0, ...readHistory, ...writeHistory)

    signal back

    // whole drives only (no partitions, dm, raid, loop, zram)
    function isDrive(name) {
        return /^(sd[a-z]+|hd[a-z]+|vd[a-z]+|xvd[a-z]+|nvme\d+n\d+|mmcblk\d+)$/.test(name);
    }

    // The unit a size reads best in, in 1024s like the card's GB.
    function unitOf(bytes) {
        let i = 0;
        for (let b = bytes; b >= 1024 && i < units.length - 1; b /= 1024)
            i++;
        return i;
    }

    // The number alone, in unit i, with a digit more while it is small.
    function digits(bytes, i) {
        const v = bytes / Math.pow(1024, i);
        return v >= 100 || i === 0 ? v.toFixed(0) : v >= 10 ? v.toFixed(1) : v.toFixed(2);
    }

    function fmt(bytes) {
        if (!(bytes >= 0))
            return "";
        const i = unitOf(bytes);
        return digits(bytes, i) + " " + units[i];
    }

    // "197 of 468 GB"; mixed units: "700 GB of 1.82 TB"
    function share(part, whole) {
        const i = unitOf(whole);
        if (part < Math.pow(1024, i))
            return fmt(part) + " of " + fmt(whole);
        return digits(part, i) + " of " + digits(whole, i) + " " + units[i];
    }

    function kind(d) {
        if (d.name.startsWith("mmcblk"))
            return "Flash storage";
        const type = d.spinning ? "HDD" : "SSD";
        return d.bus === "nvme" ? "NVMe " + type : d.bus === "sata" ? "SATA " + type : d.bus === "usb" ? (d.spinning ? "USB HDD" : "USB drive") : type;
    }

    // writers: names and parents, then bytes written (own processes only)
    function readWriters(text) {
        const lines = text.split("\n");
        if (!lines.includes("end"))
            return;
        const now = Date.now();
        const procs = new Map();
        const io = [];
        for (const line of lines) {
            const f = line.split("\t");
            if (f[0] === "proc" && f.length > 3)
                procs.set(f[1], { ppid: f[2], comm: f[3], launch: root.launcher.test(f[3]) });
            else if (f[0] === "io" && f.length > 2)
                io.push({ pid: f[1], bytes: Number(f[2]) });
        }

        const last = root.wrote;
        const next = { time: now, bytes: {} };
        const named = new Map();
        for (const w of io) {
            next.bytes[w.pid] = w.bytes;
            const was = last ? last.bytes[w.pid] : undefined;
            const rate = was !== undefined && now > last.time && w.bytes >= was ? (w.bytes - was) / ((now - last.time) / 1000) : (last ? 0 : -1);
            if (w.bytes <= 0 && rate <= 0)
                continue;
            let top = procs.get(w.pid);
            for (let i = 0; top && i < 40; i++) {
                const up = procs.get(top.ppid);
                if (!up || up.launch)
                    break;
                top = up;
            }
            if (!top)
                continue;
            const entry = AppInfo.entry(top.comm) ?? AppInfo.entry(top.comm.replace(/[-.]bin$/, ""));
            const name = root.names.get(top.comm.toLowerCase()) ?? entry?.name ?? top.comm.charAt(0).toUpperCase() + top.comm.slice(1).replace(/[-_]+/g, " ");
            const app = named.get(name) ?? { name: name, icon: entry?.icon ?? "", total: 0, rate: last ? 0 : -1 };
            app.total += w.bytes;
            if (rate > 0)
                app.rate += rate;
            named.set(name, app);
        }
        root.wrote = next;
        root.writers = [...named.values()].sort((a, b) => b.total - a.total).slice(0, root.cap);
    }

    function pushed(history, value) {
        const h = history.concat([value]);
        return h.length > samples ? h.slice(h.length - samples) : h;
    }

    // diskstats: 512-byte sectors; reads, merged, sectors, ms, writes, merged,
    // sectors, ms, in flight, busy ms
    function readStats(text) {
        const now = Date.now();
        const disks = {};
        for (const line of text.split("\n")) {
            const f = line.trim().split(/\s+/);
            if (f.length > 12 && isDrive(f[2]))
                disks[f[2]] = { read: Number(f[5]) * 512, written: Number(f[9]) * 512, busyMs: Number(f[12]) };
        }
        const before = root.last;
        // Two loads within a blink would divide a few bytes by almost nothing.
        if (before && now - before.t < 200)
            return;
        root.last = { t: now, disks: disks };
        if (!before)
            return;

        const secs = (now - before.t) / 1000;
        let read = 0;
        let written = 0;
        let worst = 0;
        for (const name in disks) {
            const was = before.disks[name];
            if (!was)
                continue;
            // A counter that went down (a drive replugged) counts as no traffic.
            read += Math.max(0, disks[name].read - was.read);
            written += Math.max(0, disks[name].written - was.written);
            worst = Math.max(worst, (disks[name].busyMs - was.busyMs) / (secs * 10));
        }
        root.readRate = read / secs;
        root.writeRate = written / secs;
        root.busy = Math.round(Math.max(0, Math.min(100, worst)));
        root.readHistory = pushed(root.readHistory, root.readRate);
        root.writeHistory = pushed(root.writeHistory, root.writeRate);
        root.measured = true;
    }

    // df lines; mount point may have spaces; one per filesystem (shortest mount)
    function readVolumes(text) {
        const list = [];
        const seen = {};
        for (const line of text.split("\n").slice(1)) {
            const f = line.trim().split(/\s+/);
            const size = Number(f[2]);
            if (f.length < 6 || !(size > 0) || f[0].startsWith("/dev/loop"))
                continue;
            const volume = { source: f[0], type: f[1], size: size, used: Number(f[3]) || 0, avail: Number(f[4]) || 0, mount: f.slice(5).join(" ") };
            const key = f[0] + " " + f[1] + " " + size;
            if (seen[key] === undefined) {
                seen[key] = list.length;
                list.push(volume);
            } else if (volume.mount.length < list[seen[key]].mount.length) {
                list[seen[key]] = volume;
            }
        }
        // An empty answer (df killed on a hung mount) keeps what was shown.
        if (list.length)
            root.volumes = list;
    }

    function readDrives(text) {
        try {
            root.drives = JSON.parse(text).blockdevices
                .filter(d => isDrive(d.name) && Number(d.size) > 0)
                .map(d => ({ name: d.name, model: (d.model ?? "").trim(), size: Number(d.size), spinning: d.rota === true || d.rota === 1 || d.rota === "1", bus: d.tran ?? "" }));
        } catch (e) {
            // not JSON: keep the list as it was
        }
    }

    // "milli-°C block names…", one line per sensor.
    function readTemps(text) {
        const list = [];
        for (const line of text.split("\n")) {
            const f = line.trim().split(/\s+/);
            const c = Math.round(Number(f[0]) / 1000);
            if (c > 0 && c < 150)
                list.push({ celsius: c, blocks: f.slice(1) });
        }
        root.temps = list;
    }

    spacing: 12

    // section caps with an optional note
    component Heading: Item {
        property alias text: title.text
        property alias note: aside.text

        width: parent.width
        height: title.implicitHeight

        Label {
            id: title
            leftPadding: 4
            font.pixelSize: 10
            font.weight: Font.Bold
            font.letterSpacing: 1.8
            font.capitalization: Font.AllUppercase
            color: Theme.primary
        }

        Label {
            id: aside
            anchors.right: parent.right
            anchors.rightMargin: 14
            anchors.verticalCenter: parent.verticalCenter
            font.pixelSize: 10
            font.weight: Font.Normal
            color: Theme.textMuted
        }
    }

    // A page that is shown again starts its line afresh.
    onLiveChanged: if (!live) {
        last = null;
        measured = false;
        readRate = 0;
        writeRate = 0;
        busy = 0;
        readHistory = [];
        writeHistory = [];
        wrote = null;
    }

    FileView {
        id: diskstats
        path: "/proc/diskstats"
        printErrors: false
        onLoaded: {
            root.unreadable = false;
            if (root.live)
                root.readStats(text());
        }
        onLoadFailed: root.unreadable = true
    }

    Timer {
        interval: Prefs.statsInterval * 1000
        running: root.live
        repeat: true
        triggeredOnStart: true
        onTriggered: diskstats.reload()
    }

    // Space, drives and heat barely move: a slower beat.
    Timer {
        interval: 5000
        running: root.live
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            df.running = true;
            lsblk.running = true;
            sensors.running = true;
            if (!writersScan.running)
                writersScan.running = true;
        }
    }

    Process {
        id: writersScan
        command: ["sh", "-c", `
            exec 2>/dev/null
            grep -H -E '^(Name|PPid):' /proc/[0-9]*/status | awk -F'\t' '
                { split($1, a, "[/:]"); p = a[3]; if (a[5] == "Name") n[p] = $2; else pp[p] = $2 }
                END { for (p in n) print "proc\t" p "\t" pp[p] "\t" n[p] }'
            grep -H '^write_bytes:' /proc/[0-9]*/io | awk '{ split($1, a, "/"); print "io\t" a[3] "\t" $2 }'
            echo end
        `]
        stdout: StdioCollector {
            onStreamFinished: root.readWriters(text)
        }
    }

    // local only (-l) plus timeout: a stale network mount would hang df
    Process {
        id: df
        command: ["timeout", "3", "df", "-l", "-B1", "--output=source,fstype,size,used,avail,target", "-x", "tmpfs", "-x", "devtmpfs", "-x", "ramfs", "-x", "squashfs", "-x", "erofs", "-x", "overlay", "-x", "efivarfs", "-x", "iso9660", "-x", "udf"]
        stdout: StdioCollector {
            onStreamFinished: root.readVolumes(text)
        }
    }

    Process {
        id: lsblk
        command: ["lsblk", "-J", "-b", "-d", "-o", "NAME,SIZE,MODEL,ROTA,TRAN"]
        stdout: StdioCollector {
            onStreamFinished: root.readDrives(text)
        }
    }

    // drive hwmon sensors (numbers change per boot), read directly (cheaper)
    Process {
        id: sensors
        command: ["sh", "-c", "exec 2>/dev/null; for h in /sys/class/hwmon/hwmon*; do read -r n < $h/name || continue; case $n in nvme|drivetemp) ;; *) continue;; esac; read -r t < $h/temp1_input || continue; s=; for b in $h/device/block/* $h/device/nvme*n*; do [ -e $b ] && s=\"$s ${b##*/}\"; done; echo \"$t$s\"; done"]
        stdout: StdioCollector {
            onStreamFinished: root.readTemps(text)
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
            text: "Storage"
            onClicked: root.back()
        }

        Label {
            anchors.right: parent.right
            anchors.left: backButton.right
            anchors.leftMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            horizontalAlignment: Text.AlignRight
            text: root.drives.map(d => d.model || d.name).join(" · ")
            // With several drives, the first ones stay.
            elide: Text.ElideRight
            font.pixelSize: 10
            font.weight: Font.Normal
            color: Theme.textMuted
        }
    }

    // ── The system volume ─────────────────────────────────────────────────
    Rectangle {
        width: parent.width
        height: 112
        radius: Theme.cr(22)
        color: Theme.tileFill
        border.color: Theme.withAlpha(Theme.primary, 0.25)
        border.width: 1

        Rectangle {
            id: disc
            x: 18
            y: 20
            width: 46
            height: 46
            radius: Theme.cr(23)
            color: root.full ? Theme.errorContainer : Theme.withAlpha(Theme.primary, 0.16)

            Icon {
                anchors.centerIn: parent
                text: "\u{F02CA}"
                font.pixelSize: 22
                color: root.full ? Theme.errorContainerContent : Theme.primary
            }
        }

        Row {
            id: headline
            anchors.left: disc.right
            anchors.leftMargin: 16
            y: 14
            spacing: 14

            Label {
                text: root.percent + "%"
                font.pixelSize: 34
                font.weight: Font.Bold
                color: root.full ? Theme.error : Theme.text
            }

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                visible: root.main !== null
                width: typeLabel.implicitWidth + 22
                height: 22
                radius: Theme.cr(11)
                color: root.full ? Theme.error : Theme.primary

                Label {
                    id: typeLabel
                    anchors.centerIn: parent
                    text: root.main ? root.main.type : ""
                    font.pixelSize: 9
                    font.weight: Font.Bold
                    font.letterSpacing: 1
                    font.capitalization: Font.AllUppercase
                    color: root.full ? Theme.errorContent : Theme.primaryContent
                }
            }
        }

        Label {
            anchors.left: headline.left
            y: 58
            text: root.total > 0 ? root.share(root.used, root.total) + " used" + (root.main && root.main.avail > 0 ? " · " + root.fmt(root.main.avail) + " free" : "") : ""
            font.pixelSize: 10
            font.weight: Font.Bold
            font.letterSpacing: 1.2
            font.capitalization: Font.AllUppercase
            color: Theme.textMuted
        }

        // The hottest drive.
        Rectangle {
            anchors.right: parent.right
            anchors.rightMargin: 18
            y: 17
            visible: root.hottest > 0
            width: tempRow.implicitWidth + 24
            height: 34
            radius: Theme.cr(17)
            color: root.hot ? Theme.errorContainer : Theme.withAlpha(Theme.primary, 0.14)

            Row {
                id: tempRow
                anchors.centerIn: parent
                spacing: 6

                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "\u{F050F}"
                    font.pixelSize: 14
                    color: root.hot ? Theme.errorContainerContent : Theme.primary
                }

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.hottest + "°C"
                    font.pixelSize: 13
                    font.weight: Font.Bold
                    color: root.hot ? Theme.errorContainerContent : Theme.text
                }
            }
        }

        WavyBar {
            x: 18
            y: 86
            width: parent.width - 36
            value: root.percent / 100
            color: root.full ? Theme.error : Theme.primary
        }
    }

    // ── Activity ──────────────────────────────────────────────────────────
    Heading {
        visible: !root.unreadable
        text: "Activity"
    }

    Rectangle {
        id: activity

        width: parent.width
        height: 116
        radius: Theme.cr(18)
        color: Theme.tileFill
        border.width: Theme.tileEdge
        border.color: Theme.tileEdgeColor
        visible: !root.unreadable

        // Read and write speed now.
        Row {
            x: 16
            y: 12

            Repeater {
                model: 2

                Row {
                    id: readout

                    required property int index
                    readonly property bool reading: index === 0

                    width: 150
                    spacing: 10

                    Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        text: readout.reading ? "\u{F01DA}" : "\u{F0552}"
                        font.pixelSize: 18
                        color: readout.reading ? Theme.primary : Theme.tertiary
                    }

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 1

                        Label {
                            text: root.measured ? root.fmt(readout.reading ? root.readRate : root.writeRate) + "/s" : "…"
                            font.pixelSize: 14
                            font.weight: Font.Bold
                        }

                        Label {
                            text: readout.reading ? "Read" : "Write"
                            font.pixelSize: 9
                            font.weight: Font.Bold
                            font.letterSpacing: 1
                            font.capitalization: Font.AllUppercase
                            color: Theme.textMuted
                        }
                    }
                }
            }
        }

        Column {
            anchors.right: parent.right
            anchors.rightMargin: 16
            y: 12
            spacing: 3

            Row {
                anchors.right: parent.right
                spacing: 6

                Label {
                    text: "Busy"
                    font.pixelSize: 11
                    font.weight: Font.Normal
                    color: Theme.textMuted
                }

                Label {
                    text: root.measured ? root.busy + "%" : "…"
                    font.pixelSize: 11
                    font.weight: Font.Bold
                }
            }

            Row {
                anchors.right: parent.right
                spacing: 6

                Label {
                    text: Prefs.statsInterval + " min peak"
                    font.pixelSize: 11
                    font.weight: Font.Normal
                    color: Theme.textMuted
                }

                Label {
                    text: root.measured ? root.fmt(root.peak) + "/s" : "…"
                    font.pixelSize: 11
                    font.weight: Font.Bold
                }
            }
        }

        // newest right; scale = peak, at least 1 MB/s
        Item {
            id: chart

            readonly property real ceiling: Math.max(1048576, root.peak)

            function line(history) {
                const pts = [];
                for (let i = 0; i < history.length; i++)
                    pts.push(Qt.point((root.samples - history.length + i) / (root.samples - 1) * width, 1 + (height - 2) * (1 - history[i] / ceiling)));
                return pts;
            }

            // The same line closed along the bottom, for the shading under it.
            function area(pts) {
                return pts.length > 1 ? [Qt.point(pts[0].x, height)].concat(pts, [Qt.point(width, height)]) : [];
            }

            readonly property var readLine: line(root.readHistory)
            readonly property var writeLine: line(root.writeHistory)

            x: 16
            y: 54
            width: parent.width - 32
            height: 50

            // 0, 50 and 100 % guides.
            Repeater {
                model: [0, 0.5, 1]

                Rectangle {
                    required property real modelData
                    y: 1 + (chart.height - 2) * (1 - modelData)
                    width: chart.width
                    height: 1
                    color: Theme.withAlpha(Theme.text, 0.06)
                }
            }

            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer

                ShapePath {
                    strokeColor: "transparent"
                    fillColor: Theme.withAlpha(Theme.tertiary, 0.14)
                    PathPolyline {
                        path: chart.area(chart.writeLine)
                    }
                }

                ShapePath {
                    strokeColor: "transparent"
                    fillColor: Theme.withAlpha(Theme.primary, 0.14)
                    PathPolyline {
                        path: chart.area(chart.readLine)
                    }
                }

                ShapePath {
                    strokeColor: Theme.tertiary
                    strokeWidth: 2
                    fillColor: "transparent"
                    joinStyle: ShapePath.RoundJoin
                    PathPolyline {
                        path: chart.writeLine
                    }
                }

                ShapePath {
                    strokeColor: Theme.primary
                    strokeWidth: 2
                    fillColor: "transparent"
                    joinStyle: ShapePath.RoundJoin
                    PathPolyline {
                        path: chart.readLine
                    }
                }
            }
        }
    }

    // ── The other volumes ─────────────────────────────────────────────────
    Heading {
        visible: root.others.length > 0
        text: "Also mounted"
        note: root.others.length > root.cap ? "+" + (root.others.length - root.cap) + " more" : ""
    }

    Repeater {
        model: root.shownOthers.length

        Rectangle {
            id: volume

            required property int index
            readonly property var info: root.shownOthers[index] ?? ({ source: "", type: "", mount: "", size: 0, used: 0 })
            readonly property int percent: info.size > 0 ? Math.round(info.used / info.size * 100) : 0
            readonly property bool hot: percent >= 90

            width: parent.width
            height: 58
            radius: Theme.cr(18)
            color: Theme.tileFill
            border.width: Theme.tileEdge
            border.color: Theme.tileEdgeColor

            Label {
                x: 14
                y: 9
                width: parent.width - 42 - Math.max(volumeShare.implicitWidth, 30)
                text: volume.info.mount
                elide: Text.ElideMiddle
                font.pixelSize: 12
                font.weight: Font.Bold
            }

            Label {
                x: 14
                y: 26
                width: parent.width - 42 - Math.max(volumeShare.implicitWidth, 30)
                text: volume.info.type + " · " + volume.info.source
                elide: Text.ElideRight
                font.pixelSize: 10
                font.weight: Font.Normal
                color: Theme.textMuted
            }

            Label {
                anchors.right: parent.right
                anchors.rightMargin: 14
                y: 8
                text: volume.percent + "%"
                font.pixelSize: 13
                font.weight: Font.Bold
                color: volume.hot ? Theme.error : Theme.primary
            }

            Label {
                id: volumeShare
                anchors.right: parent.right
                anchors.rightMargin: 14
                y: 26
                text: root.share(volume.info.used, volume.info.size)
                font.pixelSize: 10
                font.weight: Font.Normal
                color: Theme.textMuted
            }

            WavyBar {
                x: 12
                y: 43
                width: parent.width - 24
                value: volume.percent / 100
                color: volume.hot ? Theme.error : Theme.primary
            }
        }
    }

    // ── The drives ────────────────────────────────────────────────────────
    Heading {
        visible: root.drives.length > 0
        text: "Drives"
        note: "since boot" + (root.drives.length > root.cap ? " · +" + (root.drives.length - root.cap) + " more" : "")
    }

    Repeater {
        model: root.shownDrives.length

        Rectangle {
            id: drive

            required property int index
            readonly property var info: root.shownDrives[index] ?? ({ name: "", model: "", size: 0, spinning: false, bus: "" })
            readonly property var counted: root.last ? root.last.disks[info.name] : undefined
            // only with several drives
            readonly property int temp: root.drives.length > 1 ? (root.temps.find(t => t.blocks.includes(info.name))?.celsius ?? 0) : 0

            width: parent.width
            height: 56
            radius: Theme.cr(18)
            color: Theme.tileFill
            border.width: Theme.tileEdge
            border.color: Theme.tileEdgeColor

            Rectangle {
                id: driveIcon
                x: 10
                anchors.verticalCenter: parent.verticalCenter
                width: 34
                height: 34
                radius: Theme.cr(11)
                color: Theme.tileFillHigh
                border.width: Theme.tileEdge
                border.color: Theme.tileEdgeColor

                Icon {
                    anchors.centerIn: parent
                    text: drive.info.bus === "usb" ? "\u{F129E}" : "\u{F02CA}"
                    font.pixelSize: 15
                    color: Theme.primary
                }
            }

            Column {
                anchors.left: driveIcon.right
                anchors.leftMargin: 10
                anchors.right: counts.left
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                spacing: 1

                Label {
                    width: parent.width
                    text: drive.info.model || drive.info.name
                    elide: Text.ElideRight
                    font.pixelSize: 11
                    font.weight: Font.Bold
                }

                Label {
                    width: parent.width
                    text: [root.kind(drive.info), root.fmt(drive.info.size), drive.info.name, drive.temp > 0 ? drive.temp + "°C" : ""].filter(s => s).join(" · ")
                    elide: Text.ElideRight
                    font.pixelSize: 10
                    font.weight: Font.Normal
                    color: Theme.textMuted
                }
            }

            // Read and written since boot.
            Column {
                id: counts
                anchors.right: parent.right
                anchors.rightMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                visible: drive.counted !== undefined
                spacing: 2

                Repeater {
                    model: 2

                    Row {
                        id: count

                        required property int index
                        readonly property bool reading: index === 0

                        anchors.right: parent.right
                        spacing: 6

                        Icon {
                            anchors.verticalCenter: parent.verticalCenter
                            text: count.reading ? "\u{F01DA}" : "\u{F0552}"
                            font.pixelSize: 11
                            color: count.reading ? Theme.primary : Theme.tertiary
                        }

                        Label {
                            anchors.verticalCenter: parent.verticalCenter
                            text: drive.counted ? root.fmt(count.reading ? drive.counted.read : drive.counted.written) : ""
                            font.pixelSize: 11
                            font.weight: Font.Bold
                        }
                    }
                }
            }
        }
    }

    // ── The apps writing ──────────────────────────────────────────────────
    Heading {
        visible: root.writers.length > 0
        text: "Apps writing"
        note: "since each started"
    }

    Grid {
        columns: 2
        spacing: 8
        visible: root.writers.length > 0

        Repeater {
            model: root.writers.length

            Rectangle {
                id: writer

                required property int index
                readonly property var info: root.writers[index] ?? null
                readonly property bool now: (info?.rate ?? 0) >= 4096

                width: (root.width - 8) / 2
                height: 48
                radius: Theme.cr(14)
                color: Theme.tileFill
                border.width: Theme.tileEdge
                border.color: Theme.tileEdgeColor

                // Its icon; without one, its first letter.
                Rectangle {
                    id: badge
                    x: 10
                    anchors.verticalCenter: parent.verticalCenter
                    width: 24
                    height: 24
                    radius: Theme.cr(8)
                    color: appIcon.status === Image.Ready ? "transparent" : Theme.tileFillHigh

                    IconImage {
                        id: appIcon
                        anchors.fill: parent
                        source: writer.info?.icon ? Quickshell.iconPath(writer.info.icon, true) : ""
                        asynchronous: true
                    }

                    Label {
                        anchors.centerIn: parent
                        visible: appIcon.status !== Image.Ready
                        text: writer.info ? writer.info.name.charAt(0).toUpperCase() : ""
                        font.pixelSize: 11
                        font.weight: Font.Bold
                        color: Theme.primary
                    }
                }

                Label {
                    anchors.left: badge.right
                    anchors.leftMargin: 10
                    anchors.right: amount.left
                    anchors.rightMargin: 8
                    y: 8
                    text: writer.info?.name ?? ""
                    elide: Text.ElideRight
                    font.pixelSize: 12
                    font.weight: Font.Bold
                }

                Label {
                    id: amount
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    y: 9
                    text: writer.info ? root.fmt(writer.info.total) : ""
                    font.pixelSize: 11
                    font.weight: Font.Normal
                    color: Theme.textMuted
                }

                // How much, against the most; and the speed while it writes.
                Rectangle {
                    id: track
                    x: 44
                    y: 32
                    width: parent.width - 44 - 12 - (writer.now ? rate.implicitWidth + 8 : 0)
                    height: 4
                    radius: Theme.cr(2)
                    color: Theme.withAlpha(Theme.tertiary, 0.16)

                    Rectangle {
                        height: parent.height
                        width: parent.width * (writer.info && root.writers[0].total > 0 ? writer.info.total / root.writers[0].total : 0)
                        radius: parent.radius
                        color: Theme.tertiary
                    }
                }

                Label {
                    id: rate
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    anchors.verticalCenter: track.verticalCenter
                    visible: writer.now
                    text: writer.info ? root.fmt(writer.info.rate) + "/s" : ""
                    font.pixelSize: 10
                    font.weight: Font.Bold
                    color: Theme.tertiary
                }
            }
        }
    }
}
