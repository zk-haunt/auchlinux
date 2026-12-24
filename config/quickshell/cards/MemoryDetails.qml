import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import qs.common
import qs.widgets

// Stats card memory page: used vs available, used vs cache, /proc/meminfo
// figures, top apps, compressed swap. Read only while shown.
Column {
    id: root

    // kB, as /proc/meminfo counts them.
    property real total: 0
    property real free: 0
    property real available: 0
    property real cached: 0
    property real buffers: 0
    property real shared: 0
    // memory pressure (some, avg10); -1 if unsupported
    property real pressure: -1
    // top apps { name, kb, icon }
    property var apps: []
    property bool scanned: false
    // zram { algo, stored, packed } kB or null; zswap [stored, packed]
    property var zram: null
    property var zswap: [0, 0]
    property string zswapAlgo: ""
    // used % history; restarts on return
    property var history: []

    // available = free + reclaimable cache
    readonly property real used: Math.max(0, total - Math.min(available, total))
    readonly property real spare: Math.min(free, available, total)
    readonly property real cache: Math.max(0, Math.min(available, total) - spare)
    readonly property int percent: total > 0 ? Math.round(used / total * 100) : 0
    readonly property bool hot: percent >= 85
    readonly property real biggest: apps.length ? apps[0].kb : 1
    readonly property int samples: 60
    readonly property string trend: history.length > 1 ? `avg ${Math.round(history.reduce((a, b) => a + b, 0) / history.length)}% · peak ${Math.max(...history)}%` : ""
    // How long the chart reaches back, at the page's interval.
    readonly property string span: {
        const s = samples * Math.max(2, Prefs.statsInterval);
        return s >= 60 ? Math.round(s / 60) + " min" : s + " s";
    }
    // What compression keeps in memory: { kind, algo, stored, packed } in kB.
    readonly property var packs: {
        const list = [];
        if (zram)
            list.push({ kind: "zram", algo: zram.algo, stored: zram.stored, packed: zram.packed });
        if (zswap[0] > 0)
            list.push({ kind: "zswap", algo: zswapAlgo, stored: zswap[0], packed: zswap[1] });
        return list;
    }

    // launchers (session, compositor, shell, sandbox, Quickshell): what they
    // start is its own app; deeper processes count for their app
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

    signal back

    // kB as "512 MB" or "3.4 GB" (1024-based, like the stats tile).
    function size(kb) {
        const v = kb > 0 ? kb : 0;
        return v >= 1048576 ? (v / 1048576).toFixed(1) + " GB" : Math.round(v / 1024) + " MB";
    }

    function readMem(text) {
        const kb = {};
        for (const line of text.split("\n")) {
            const m = /^(\w+):\s+(\d+)/.exec(line);
            if (m)
                kb[m[1]] = Number(m[2]);
        }
        root.total = kb.MemTotal || 0;
        root.free = kb.MemFree || 0;
        root.cached = kb.Cached || 0;
        root.buffers = kb.Buffers || 0;
        root.shared = kb.Shmem || 0;
        // Kernels before 3.14 have no MemAvailable: free and cache stand in.
        root.available = kb.MemAvailable ?? (root.free + root.cached + root.buffers);
        root.zswap = [kb.Zswapped || 0, kb.Zswap || 0];
        if (root.total > 0)
            root.history = root.history.concat(root.percent).slice(-root.samples);
    }

    // The scan's two halves: zram's files, then the processes.
    function readScan(text) {
        const [files, list] = text.split(/^@@\n/m);

        const z = { algo: "", disk: 0, stored: 0, packed: 0 };
        let swapAlgo = "";
        for (const line of files.split("\n")) {
            let m = /zram\d+\/comp_algorithm:.*\[([^\]]+)\]/.exec(line);
            if (m) {
                z.algo = m[1];
                continue;
            }
            m = /zram\d+\/disksize:(\d+)/.exec(line);
            if (m) {
                z.disk += Number(m[1]);
                continue;
            }
            m = /zram\d+\/mm_stat:\s*(\d+)\s+\d+\s+(\d+)/.exec(line);
            if (m) {
                z.stored += Number(m[1]) / 1024;
                z.packed += Number(m[2]) / 1024;
                continue;
            }
            m = /zswap\/parameters\/compressor:(\S+)/.exec(line);
            if (m)
                swapAlgo = m[1];
        }
        root.zram = z.disk > 0 ? z : null;
        root.zswapAlgo = swapAlgo;
        root.apps = root.readApps(list || "");
        root.scanned = true;
    }

    // pid, parent, private kB (or -1), RSS kB, name -> apps by private memory
    // (RSS double-counts shared libraries)
    function readApps(text) {
        const procs = new Map();
        for (const line of text.split("\n")) {
            const f = line.split("\t");
            if (f.length > 4)
                procs.set(f[0], { ppid: f[1], anon: Number(f[2]), rss: Number(f[3]), comm: f[4], launch: root.launcher.test(f[4]) });
        }

        // climb to the launcher; old kernels: RSS stands in
        const groups = new Map();
        for (const p of procs.values()) {
            const kb = p.anon >= 0 ? p.anon : p.rss;
            if (kb <= 0)
                continue;
            let top = p;
            for (let i = 0; i < 40; i++) {
                const up = procs.get(top.ppid);
                if (!up || up.launch)
                    break;
                top = up;
            }
            groups.set(top.comm, (groups.get(top.comm) ?? 0) + kb);
        }

        // merge duplicate names
        const named = new Map();
        for (const [comm, kb] of [...groups].sort((a, b) => b[1] - a[1]).slice(0, 14)) {
            const entry = AppInfo.entry(comm) ?? AppInfo.entry(comm.replace(/[-.]bin$/, ""));
            const name = root.names.get(comm.toLowerCase()) ?? entry?.name ?? comm.charAt(0).toUpperCase() + comm.slice(1).replace(/[-_]+/g, " ");
            const app = named.get(name) ?? { name: name, kb: 0, icon: entry?.icon ?? "" };
            app.kb += kb;
            named.set(name, app);
        }
        return [...named.values()].sort((a, b) => b.kb - a.kb).slice(0, 6);
    }

    spacing: 12

    // Only the copy of the card that is showing this page reads anything.
    Timer {
        interval: Math.max(2, Prefs.statsInterval) * 1000
        running: root.visible && Bus.showing("system")
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            meminfo.reload();
            pressureFile.reload();
            scan.running = true;
        }
        onRunningChanged: if (!running) root.history = []
    }

    FileView {
        id: meminfo
        path: "/proc/meminfo"
        onLoaded: root.readMem(text())
    }

    FileView {
        id: pressureFile
        path: "/proc/pressure/memory"
        printErrors: false
        onLoaded: {
            const m = /^some avg10=([\d.]+)/m.exec(text());
            root.pressure = m ? Number(m[1]) : -1;
        }
    }

    // zram files, @@, then per-process status lines (awk drops kernel threads)
    Process {
        id: scan
        command: ["sh", "-c", `
            grep -H . /sys/block/zram*/comp_algorithm /sys/block/zram*/disksize /sys/block/zram*/mm_stat /sys/module/zswap/parameters/compressor 2>/dev/null
            echo @@
            grep -H -E '^(Name|PPid|VmRSS|RssAnon):' /proc/[0-9]*/status 2>/dev/null | awk -F'\\t' '
                { split($1, a, "[/:]"); p = a[3]; f = a[5]; seen[p] = 1
                  if (f == "Name") n[p] = $2
                  else if (f == "PPid") pp[p] = $2
                  else if (f == "VmRSS") rss[p] = $2 + 0
                  else if (f == "RssAnon") an[p] = $2 + 0 }
                END { for (p in seen) if (p in rss) print p "\\t" pp[p] "\\t" (p in an ? an[p] : -1) "\\t" rss[p] "\\t" n[p] }'
        `]
        stdout: StdioCollector {
            onStreamFinished: root.readScan(text)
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
            text: "Memory"
            onClicked: root.back()
        }

        Label {
            anchors.right: parent.right
            anchors.left: backButton.right
            anchors.leftMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            horizontalAlignment: Text.AlignRight
            text: root.total > 0 ? root.size(root.total) + " usable" : ""
            elide: Text.ElideLeft
            font.pixelSize: 10
            font.weight: Font.Normal
            color: Theme.textMuted
        }
    }

    // ── Overall ───────────────────────────────────────────────────────────
    Rectangle {
        width: parent.width
        height: 78
        radius: Theme.cr(20)
        color: Theme.tileFill
        border.width: Theme.tileEdge
        border.color: Theme.tileEdgeColor

        Column {
            x: 18
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2

            Label {
                text: root.percent + "%"
                font.pixelSize: 30
                font.weight: Font.Bold
                color: root.hot ? Theme.error : Theme.primary
            }

            Label {
                text: root.total > 0 ? root.size(root.used) + " used of " + root.size(root.total) : "…"
                font.pixelSize: 11
                font.weight: Font.Normal
                color: Theme.textMuted
            }
        }

        Rectangle {
            anchors.right: parent.right
            anchors.rightMargin: 18
            anchors.verticalCenter: parent.verticalCenter
            visible: root.total > 0
            width: availableRow.implicitWidth + 24
            height: 34
            radius: Theme.cr(17)
            color: root.hot ? Theme.errorContainer : Theme.withAlpha(Theme.primary, 0.14)

            Row {
                id: availableRow
                anchors.centerIn: parent
                spacing: 6

                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "\u{F05E1}"
                    font.pixelSize: 14
                    color: root.hot ? Theme.errorContainerContent : Theme.primary
                }

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.size(root.available) + " available"
                    font.pixelSize: 13
                    font.weight: Font.Bold
                    color: root.hot ? Theme.errorContainerContent : Theme.text
                }
            }
        }
    }

    // ── The last minutes ──────────────────────────────────────────────────
    Rectangle {
        width: parent.width
        height: 96
        radius: Theme.cr(18)
        color: Theme.tileFill
        border.width: Theme.tileEdge
        border.color: Theme.tileEdgeColor
        visible: root.total > 0

        Label {
            x: 16
            y: 12
            text: "Used · last " + root.span
            font.pixelSize: 10
            font.weight: Font.Bold
            font.letterSpacing: 1.6
            font.capitalization: Font.AllUppercase
            color: Theme.primary
        }

        Label {
            anchors.right: parent.right
            anchors.rightMargin: 16
            y: 11
            text: root.trend
            font.pixelSize: 10
            font.weight: Font.Normal
            color: Theme.textMuted
        }

        Item {
            id: chart

            function py(v) {
                return height - Math.max(0, Math.min(100, v)) / 100 * height;
            }

            // Newest on the right, one step per sample.
            readonly property var line: {
                const step = width / (root.samples - 1);
                const n = root.history.length;
                return root.history.map((v, i) => Qt.point(width - (n - 1 - i) * step, py(v)));
            }
            readonly property var area: line.length > 1 ? [Qt.point(line[0].x, height)].concat(line, [Qt.point(width, height)]) : []
            readonly property color ink: root.hot ? Theme.error : Theme.primary

            x: 16
            y: 34
            width: parent.width - 32
            height: parent.height - 48

            // 0, 50 and 100 % guides.
            Repeater {
                model: [0, 50, 100]

                Rectangle {
                    required property int modelData
                    y: chart.py(modelData)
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
                    fillColor: Theme.withAlpha(chart.ink, 0.14)
                    PathPolyline {
                        path: chart.area
                    }
                }

                ShapePath {
                    strokeColor: chart.ink
                    strokeWidth: 2
                    fillColor: "transparent"
                    joinStyle: ShapePath.RoundJoin
                    PathPolyline {
                        path: chart.line
                    }
                }
            }
        }
    }

    // ── Breakdown ─────────────────────────────────────────────────────────
    Rectangle {
        width: parent.width
        height: breakdown.implicitHeight + 28
        radius: Theme.cr(18)
        color: Theme.tileFill
        border.width: Theme.tileEdge
        border.color: Theme.tileEdgeColor

        Column {
            id: breakdown
            x: 16
            y: 12
            width: parent.width - 32
            spacing: 10

            Label {
                text: "Breakdown"
                font.pixelSize: 10
                font.weight: Font.Bold
                font.letterSpacing: 1.6
                font.capitalization: Font.AllUppercase
                color: Theme.primary
            }

            // Used, cache and free, side by side: they add up to all of it.
            Row {
                id: bar

                readonly property var parts: [
                    { kb: root.used, color: root.hot ? Theme.error : Theme.primary },
                    { kb: root.cache, color: Theme.withAlpha(Theme.primary, 0.4) },
                    { kb: root.spare, color: Theme.withAlpha(Theme.text, 0.14) }
                ]
                readonly property int count: parts.filter(p => p.kb > 0).length
                readonly property real room: width - spacing * Math.max(0, count - 1)

                width: parent.width
                height: 12
                spacing: 3

                // Until the first reading.
                Rectangle {
                    visible: root.total <= 0
                    width: bar.width
                    height: bar.height
                    radius: Theme.cr(height / 2)
                    color: Theme.withAlpha(Theme.text, 0.14)
                }

                Repeater {
                    model: 3

                    Rectangle {
                        required property int index
                        readonly property var part: bar.parts[index]

                        visible: part.kb > 0
                        width: root.total > 0 ? bar.room * part.kb / root.total : 0
                        height: bar.height
                        radius: Theme.cr(height / 2)
                        color: part.color

                        Behavior on width {
                            NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
                        }
                    }
                }
            }

            Row {
                spacing: 18

                Repeater {
                    model: 3

                    Row {
                        id: legend

                        required property int index
                        readonly property var part: bar.parts[index]

                        spacing: 6

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 8
                            height: 8
                            radius: Theme.cr(4)
                            color: legend.part.color
                        }

                        Label {
                            anchors.verticalCenter: parent.verticalCenter
                            text: ["Used", "Cache", "Free"][legend.index]
                            font.pixelSize: 11
                            font.weight: Font.Normal
                            color: Theme.textMuted
                        }

                        Label {
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.size(legend.part.kb)
                            font.pixelSize: 12
                            font.weight: Font.Bold
                        }
                    }
                }
            }

            Label {
                width: parent.width
                text: "Available is what new apps can use: free memory plus cache the system gives back."
                wrapMode: Text.WordWrap
                font.pixelSize: 10
                font.weight: Font.Normal
                color: Theme.textMuted
            }
        }
    }

    // ── Cached, buffers, shared, pressure ─────────────────────────────────
    Row {
        id: facts

        readonly property int count: root.pressure >= 0 ? 4 : 3
        readonly property real cell: (root.width - (count - 1) * spacing) / count

        spacing: 10

        FactTile {
            width: facts.cell
            icon: "\u{F00E8}"
            value: root.size(root.cached)
            caption: "Cached"
        }

        FactTile {
            width: facts.cell
            icon: "\u{F01BC}"
            value: root.size(root.buffers)
            caption: "Buffers"
        }

        FactTile {
            width: facts.cell
            icon: "\u{F0497}"
            value: root.size(root.shared)
            caption: "Shared"
        }

        FactTile {
            visible: root.pressure >= 0
            width: facts.cell
            icon: "\u{F029A}"
            value: root.pressure.toFixed(1) + "%"
            caption: "Pressure"
        }
    }

    // ── Apps ──────────────────────────────────────────────────────────────
    Item {
        width: parent.width
        height: appsTitle.implicitHeight
        visible: !root.scanned || root.apps.length > 0

        Label {
            id: appsTitle
            leftPadding: 4
            text: "Top apps"
            font.pixelSize: 10
            font.weight: Font.Bold
            font.letterSpacing: 1.8
            font.capitalization: Font.AllUppercase
            color: Theme.primary
        }

        Label {
            anchors.right: parent.right
            anchors.rightMargin: 4
            anchors.verticalCenter: parent.verticalCenter
            text: "private memory"
            font.pixelSize: 10
            font.weight: Font.Normal
            color: Theme.textMuted
        }
    }

    Grid {
        columns: 2
        spacing: 8

        Repeater {
            model: 6

            Rectangle {
                id: app

                required property int index
                readonly property var info: root.apps[index] ?? null

                width: (root.width - 8) / 2
                height: 48
                radius: Theme.cr(14)
                color: Theme.tileFill
                border.width: Theme.tileEdge
                border.color: Theme.tileEdgeColor
                // empty until scanned, then one per app
                visible: info !== null || !root.scanned

                Item {
                    anchors.fill: parent
                    visible: app.info !== null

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
                            source: app.info?.icon ? Quickshell.iconPath(app.info.icon, true) : ""
                            asynchronous: true
                        }

                        Label {
                            anchors.centerIn: parent
                            visible: appIcon.status !== Image.Ready
                            text: app.info ? app.info.name.charAt(0).toUpperCase() : ""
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
                        text: app.info?.name ?? ""
                        elide: Text.ElideRight
                        font.pixelSize: 12
                        font.weight: Font.Bold
                    }

                    Label {
                        id: amount
                        anchors.right: parent.right
                        anchors.rightMargin: 12
                        y: 9
                        text: app.info ? root.size(app.info.kb) : ""
                        font.pixelSize: 11
                        font.weight: Font.Normal
                        color: Theme.textMuted
                    }

                    // How much, against the biggest.
                    Rectangle {
                        x: 44
                        y: 32
                        width: parent.width - 44 - 12
                        height: 4
                        radius: Theme.cr(2)
                        color: Theme.withAlpha(Theme.primary, 0.16)

                        Rectangle {
                            height: parent.height
                            width: parent.width * (app.info ? app.info.kb / root.biggest : 0)
                            radius: parent.radius
                            color: Theme.primary

                            Behavior on width {
                                NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
                            }
                        }
                    }
                }
            }
        }
    }

    // ── Compressed memory ─────────────────────────────────────────────────
    Repeater {
        model: root.packs.length

        Rectangle {
            id: pack

            required property int index
            readonly property var info: root.packs[index] ?? null

            width: root.width
            height: 50
            radius: Theme.cr(18)
            color: Theme.tileFill
            border.width: Theme.tileEdge
            border.color: Theme.tileEdgeColor

            Row {
                anchors.centerIn: parent
                spacing: 22

                Repeater {
                    model: pack.info ? [
                        [pack.info.kind, pack.info.algo || "on"],
                        ["Stored", pack.info.stored > 0 ? root.size(pack.info.stored) : "nothing yet"],
                        ["In RAM", pack.info.stored > 0 ? root.size(pack.info.packed) : ""],
                        ["Saved", pack.info.stored > pack.info.packed ? root.size(pack.info.stored - pack.info.packed) : ""]
                    ].filter(r => r[1]) : []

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
}

