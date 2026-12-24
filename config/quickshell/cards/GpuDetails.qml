import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import qs.common
import qs.services
import qs.widgets

// Stats card graphics page: load and history, temperature, VRAM and shared
// memory, clocks, power, apps with decode/encode. Same card as the overview
// tile, read only while shown. amdgpu gives all; i915 a clock; NVIDIA's
// driver just the name. Missing values are hidden, never 0.
Column {
    id: root

    // probe results (sysfs dir, hwmon, driver, lspci line, power file); empty
    // until answered or if there's no card
    property string dir: ""
    property string hwmon: ""
    property string driver: ""
    property string pci: ""
    property string powerName: ""
    property string powerLabel: ""
    property bool probed: false
    property bool searched: false
    // The busy share, 0 to 100: one sample a tick while the page shows.
    property var history: []
    // apps { name, icon, busy %, vram KiB }, busiest first; decode/encode %
    // (-1 until two readings)
    property var apps: []
    property real decode: -1
    property real encode: -1
    // per-process engine ns at the last reading, and when
    property var engines: ({})

    readonly property int samples: 60
    // launchers: processes count for the app above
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
    readonly property bool active: visible && Bus.showing("system")
    readonly property bool hasLoad: SysStats.gpuBusy >= 0
    // i915 keeps its clock files beside the device's folder, not in it.
    readonly property string cardDir: dir.replace(/\/device$/, "")
    readonly property string gpuName: nameOf(pci) || ({ amdgpu: "AMD graphics", radeon: "AMD graphics", i915: "Intel graphics", xe: "Intel graphics", nvidia: "NVIDIA graphics", nouveau: "NVIDIA graphics" })[driver] || driver

    // clock levels from pp_dpm_*; the starred one is in use (MHz)
    readonly property var coreDpm: dpm(sclkFile.content)
    readonly property var memDpm: dpm(mclkFile.content)
    readonly property int coreMhz: Math.round(Number(freqFile.content) / 1e6) || coreDpm.levels[coreDpm.now] || Number(gtActFile.content) || 0
    // A clock that reads 0 is a card asleep (i915 in RC6), not a missing one.
    readonly property bool hasCore: coreMhz > 0 || freqFile.content !== "" || gtActFile.content !== ""
    readonly property int coreMax: Math.max(coreMhz, ...coreDpm.levels, Number(gtMaxFile.content) || 0)
    readonly property int memMhz: memDpm.levels[memDpm.now] || 0
    readonly property int memMax: Math.max(memMhz, ...memDpm.levels)

    // this card's own sensor (SysStats may follow another)
    readonly property int temp: Math.round(Number(tempFile.content) / 1000) || 0
    // Bytes, W (the files count in µW) and V (they count in mV).
    readonly property real vramUsed: Number(vramUsedFile.content) || 0
    readonly property real vramTotal: Number(vramTotalFile.content) || 0
    readonly property real gttUsed: Number(gttUsedFile.content) || 0
    readonly property real gttTotal: Number(gttTotalFile.content) || 0
    readonly property real watts: (Number(powerFile.content) || 0) / 1e6
    readonly property real wattCap: (Number(capFile.content) || 0) / 1e6
    readonly property real volts: (Number(voltFile.content) || 0) / 1000

    readonly property int memCells: (vramTotal > 0 ? 1 : 0) + (gttTotal > 0 ? 1 : 0)
    readonly property int clockCells: (hasCore ? 1 : 0) + (memMhz > 0 ? 1 : 0)
    // Under the percentage: the clock, else what there is to say about the card.
    readonly property string summary: hasCore ? coreMhz + " MHz now" + (coreMax > 0 ? " · up to " + coreMax + " MHz" : "")
        : searched && !dir ? "No graphics card found"
        : driver ? driver + " driver" : ""
    // An APU reports the power of its whole package, the CPU's cores with the GPU's.
    readonly property var facts: [
        [powerLabel === "PPT" ? "Package" : "Power", watts > 0 ? watts.toFixed(1) + (wattCap > 0 ? " / " + wattCap.toFixed(0) : "") + " W" : ""],
        ["Voltage", volts > 0 ? volts.toFixed(2) + " V" : ""],
        ["Driver", driver],
        ["Clocks", perfFile.content.replace(/^profile_/, "").replace(/_/g, " ")]
    ].filter(r => r[1])
    readonly property string trend: history.length > 1 ? `avg ${Math.round(history.reduce((a, b) => a + b, 0) / history.length)}% · peak ${Math.max(...history)}%` : ""
    // How long the chart reaches back, at the stats interval.
    readonly property string span: {
        const s = samples * Math.max(1, Prefs.statsInterval);
        return s >= 60 ? Math.round(s / 60) + " min" : s + " s";
    }

    signal back

    // lspci -mm: maker and chip; brackets hold the sales name
    function nameOf(line) {
        const m = /"[^"]*" "([^"]*)" "([^"]*)"/.exec(line);
        if (!m)
            return "";
        const tag = /\[([^\]\/]+)/.exec(m[1]);
        const maker = tag ? tag[1] : m[1].replace(/,? (Inc|Corporation|Corp|Ltd)\.?$/i, "");
        const sold = /\[([^\]]+)\]/.exec(m[2]);
        if (sold) {
            const sale = sold[1].split(" / ")[0];
            return sale.startsWith(maker) ? sale : maker + " " + sale;
        }
        return maker === "AMD" ? `AMD Radeon Graphics (${m[2]})` : maker + " " + m[2];
    }

    // "0: 200Mhz", "1: 400Mhz *": the levels in MHz and the index of the starred one.
    function dpm(text) {
        const levels = [];
        let now = -1;
        for (const line of text.split("\n")) {
            const m = /^\d+:\s*(\d+)\s*mhz\s*(\*)?/i.exec(line);
            if (!m)
                continue;
            if (m[2])
                now = levels.length;
            levels.push(Number(m[1]));
        }
        return { levels: levels, now: now };
    }

    function sizeText(bytes) {
        return bytes >= 1073741824 ? (bytes / 1073741824).toFixed(1) + " GB" : Math.round(bytes / 1048576) + " MB";
    }

    function percent(used, total) {
        return total > 0 ? Math.round(used / total * 100) : 0;
    }

    // The width of one of n tiles that share a row.
    function share(n) {
        return (width - 10 * (n - 1)) / Math.max(1, n);
    }

    function readProbe(text) {
        const found = {};
        for (const line of text.split("\n")) {
            const i = line.indexOf("=");
            if (i > 0)
                found[line.slice(0, i)] = line.slice(i + 1).trim();
        }
        dir = found.dir ?? "";
        hwmon = found.hwmon ?? "";
        driver = found.driver ?? "";
        pci = found.pci ?? "";
        powerName = found.power ?? "";
        powerLabel = found.label ?? "";
        searched = true;
    }

    // clients: engine times and VRAM, then parents
    function readClients(text) {
        const lines = text.split("\n");
        if (!lines.includes("end"))
            return;
        const now = Date.now();
        const procs = new Map();
        const found = [];
        for (const line of lines) {
            let m;
            if ((m = /^proc (\d+) (\d+) (.+)$/.exec(line)))
                procs.set(m[1], { ppid: m[2], comm: m[3], launch: root.launcher.test(m[3]) });
            else if ((m = /^gpu (\d+) (\d+) (\d+) (\d+) (\d+)$/.exec(line)))
                found.push({ pid: m[1], busy: Number(m[2]), dec: Number(m[3]), enc: Number(m[4]), vram: Number(m[5]) });
        }

        const last = root.engines;
        const next = {};
        const named = new Map();
        let dec = 0;
        let enc = 0;
        let timed = false;
        for (const g of found) {
            next[g.pid] = { time: now, busy: g.busy, dec: g.dec, enc: g.enc };
            const was = last[g.pid];
            const ns = was && now > was.time ? (now - was.time) * 1e6 : 0;
            const busy = ns > 0 && g.busy >= was.busy ? (g.busy - was.busy) / ns * 100 : 0;
            if (ns > 0) {
                timed = true;
                dec += g.dec >= was.dec ? (g.dec - was.dec) / ns * 100 : 0;
                enc += g.enc >= was.enc ? (g.enc - was.enc) / ns * 100 : 0;
            }

            let top = procs.get(g.pid);
            for (let i = 0; top && i < 24; i++) {
                const up = procs.get(top.ppid);
                if (!up || up.launch)
                    break;
                top = up;
            }
            if (!top)
                continue;
            const entry = AppInfo.entry(top.comm) ?? AppInfo.entry(top.comm.replace(/[-.]bin$/, ""));
            const name = root.names.get(top.comm.toLowerCase()) ?? entry?.name ?? top.comm.charAt(0).toUpperCase() + top.comm.slice(1).replace(/[-_]+/g, " ");
            const app = named.get(name) ?? { name: name, icon: entry?.icon ?? "", busy: 0, vram: 0 };
            app.busy = Math.min(100, app.busy + busy);
            app.vram += g.vram;
            named.set(name, app);
        }

        root.engines = next;
        root.apps = [...named.values()].sort((a, b) => b.busy - a.busy || b.vram - a.vram).slice(0, 6);
        if (timed) {
            root.decode = Math.min(100, dec);
            root.encode = Math.min(100, enc);
        }
    }

    function poll() {
        if (hasLoad)
            history = history.concat(SysStats.gpuBusy).slice(-samples);
        // first tick finds the card; files load once known
        if (!probed) {
            probed = true;
            probe.running = true;
            return;
        }
        if (!clients.running)
            clients.running = true;
        const files = [vramUsedFile, vramTotalFile, gttUsedFile, gttTotalFile, sclkFile, mclkFile, perfFile, tempFile, freqFile, powerFile, capFile, voltFile, gtActFile, gtMaxFile];
        for (const f of files) {
            if (f.path)
                f.reload();
        }
    }

    spacing: 12

    // one sysfs file; `content` after each reload, "" if absent
    component Sysfs: FileView {
        property string base
        property string file
        property string content: ""

        path: base && file ? base + "/" + file : ""
        printErrors: false
        onLoaded: content = text().trim()
        onLoadFailed: content = ""
    }

    // tile like a core tile with a fill to `fill` (0..1); clocks list levels
    component Cell: Rectangle {
        id: cell

        property string title
        property string figure
        property string note
        property real fill: 0
        property bool hot: false
        property var levels: []
        property int now: -1

        height: 58
        radius: Theme.cr(14)
        color: Theme.tileFill
        border.width: Theme.tileEdge
        border.color: Theme.tileEdgeColor

        // clipped to the tile's shape so the fill keeps rounded corners
        Item {
            anchors.bottom: parent.bottom
            width: parent.width
            height: parent.height * Math.max(0, Math.min(1, cell.fill))
            clip: true
            Behavior on height {
                NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
            }

            Rectangle {
                anchors.bottom: parent.bottom
                width: parent.width
                height: cell.height
                radius: cell.radius
                color: cell.hot ? Theme.withAlpha(Theme.error, 0.28) : Theme.withAlpha(Theme.primary, 0.22)
            }
        }

        Label {
            x: 10
            y: 8
            width: Math.max(0, parent.width - 30 - figureLabel.implicitWidth)
            text: cell.title
            elide: Text.ElideRight
            font.pixelSize: 10
            font.weight: Font.Bold
            font.letterSpacing: 1
            font.capitalization: Font.AllUppercase
            color: Theme.textMuted
        }

        Label {
            id: figureLabel
            anchors.right: parent.right
            anchors.rightMargin: 10
            y: 6
            text: cell.figure
            font.pixelSize: 13
            font.weight: Font.Bold
            color: cell.hot ? Theme.error : Theme.text
        }

        Label {
            x: 10
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 8
            visible: !stops.visible
            text: cell.note
            font.pixelSize: 10
            font.weight: Font.Normal
            color: Theme.textMuted
        }

        Row {
            id: stops
            x: 10
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 8
            spacing: 8
            visible: cell.levels.length > 1 && cell.levels.length <= 5

            Repeater {
                model: cell.levels

                Label {
                    required property int index
                    required property var modelData

                    text: modelData
                    font.pixelSize: 10
                    font.weight: index === cell.now ? Font.Bold : Font.Normal
                    color: index === cell.now ? Theme.primary : Theme.textMuted
                }
            }
        }
    }

    // find the card (busy counter first); key=value output
    Process {
        id: probe
        command: ["sh", "-c", [
            'set -- /sys/class/drm/card*/device/gpu_busy_percent',
            '[ -e "$1" ] || set -- /sys/class/drm/card*/device/vendor',
            '[ -e "$1" ] || exit 0',
            'd=${1%/*}',
            'echo "dir=$d"',
            'echo "driver=$(basename "$(readlink -f $d/driver)")"',
            'set -- $d/hwmon/hwmon*',
            '[ -e "$1" ] && echo "hwmon=$1" && echo "label=$(cat $1/power1_label 2>/dev/null)"',
            '[ -e "$1/power1_input" ] && echo "power=power1_input" || echo "power=power1_average"',
            's=$(grep -h PCI_SLOT_NAME $d/uevent | cut -d= -f2)',
            '[ -z "$s" ] || echo "pci=$(lspci -s $s -mm 2>/dev/null)"',
            'exit 0'
        ].join("\n")]
        stdout: StdioCollector {
            onStreamFinished: root.readProbe(text)
        }
    }

    // The files read each tick; the hwmon ones sit in the folder the probe found.
    Sysfs { id: vramUsedFile; base: root.dir; file: "mem_info_vram_used" }
    Sysfs { id: vramTotalFile; base: root.dir; file: "mem_info_vram_total" }
    Sysfs { id: gttUsedFile; base: root.dir; file: "mem_info_gtt_used" }
    Sysfs { id: gttTotalFile; base: root.dir; file: "mem_info_gtt_total" }
    Sysfs { id: sclkFile; base: root.dir; file: "pp_dpm_sclk" }
    Sysfs { id: mclkFile; base: root.dir; file: "pp_dpm_mclk" }
    Sysfs { id: perfFile; base: root.dir; file: "power_dpm_force_performance_level" }
    Sysfs { id: tempFile; base: root.hwmon; file: "temp1_input" }
    Sysfs { id: freqFile; base: root.hwmon; file: "freq1_input" }
    Sysfs { id: powerFile; base: root.hwmon; file: root.powerName }
    Sysfs { id: capFile; base: root.hwmon; file: "power1_cap" }
    Sysfs { id: voltFile; base: root.hwmon; file: "in0_input" }
    Sysfs { id: gtActFile; base: root.cardDir; file: "gt_act_freq_mhz" }
    Sysfs { id: gtMaxFile; base: root.cardDir; file: "gt_max_freq_mhz" }

    // nothing read while hidden; chart restarts on return
    Timer {
        interval: Math.max(1, Prefs.statsInterval) * 1000
        running: root.active
        repeat: true
        triggeredOnStart: true
        onTriggered: root.poll()
        onRunningChanged: {
            if (!running) {
                root.history = [];
                root.engines = ({});
                root.apps = [];
                root.decode = -1;
                root.encode = -1;
            }
        }
    }

    // fdinfo DRM stats per process: busy = gfx+compute (render on Intel),
    // decode/encode = video; shared clients once; then parents to init
    readonly property string clientScript: `
        exec 2>/dev/null
        find /proc/[0-9]*/fd -maxdepth 1 -lname '/dev/dri/renderD*' | sed 's#/fd/#/fdinfo/#' | xargs -r awk '
            function climb(q,   i, f, line, name, pp) {
                for (i = 0; i < 24 && q > 1 && !(q in told); i++) {
                    told[q] = 1; name = ""; pp = 0; f = "/proc/" q "/status"
                    while ((getline line < f) > 0) {
                        if (line ~ /^Name:/) { name = line; sub(/^Name:[ \t]*/, "", name) }
                        else if (line ~ /^PPid:/) { pp = line; sub(/^PPid:[ \t]*/, "", pp); break }
                    }
                    close(f)
                    if (name == "") return
                    print "proc " q " " (pp + 0) " " name
                    q = pp + 0
                }
            }
            FNR == 1 { split(FILENAME, a, "/"); pid = a[3]; skip = 0 }
            /^drm-client-id:/ { if ($2 in seen) skip = 1; else seen[$2] = 1 }
            skip { next }
            /^drm-engine-/ { k = $1; sub(/^drm-engine-/, "", k); sub(/:$/, "", k); sub(/_[0-9]+$/, "", k); ns[pid, k] += $2; pids[pid] = 1 }
            /^drm-memory-vram:/ { vram[pid] += $2; pids[pid] = 1 }
            END {
                for (p in pids) {
                    print "gpu " p " " (ns[p, "gfx"] + ns[p, "compute"] + ns[p, "render"]) " " (ns[p, "dec"] + ns[p, "jpeg"] + ns[p, "video"]) " " (ns[p, "enc"] + 0) " " (vram[p] + 0)
                    climb(p)
                }
            }'
        echo end
    `

    Process {
        id: clients
        command: ["sh", "-c", root.clientScript]
        stdout: StdioCollector {
            onStreamFinished: root.readClients(text)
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
            text: "Graphics"
            onClicked: root.back()
        }

        Label {
            anchors.right: parent.right
            anchors.left: backButton.right
            anchors.leftMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            horizontalAlignment: Text.AlignRight
            text: root.gpuName
            elide: Text.ElideLeft
            font.pixelSize: 10
            font.weight: Font.Normal
            color: Theme.textMuted
        }
    }

    // ── Load and temperature ──────────────────────────────────────────────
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
                text: root.hasLoad ? SysStats.gpuBusy + "%" : "No sensor"
                font.pixelSize: root.hasLoad ? 30 : 22
                font.weight: Font.Bold
                color: !root.hasLoad ? Theme.textMuted : SysStats.gpuBusy >= 85 ? Theme.error : Theme.primary
            }

            Label {
                text: root.summary
                font.pixelSize: 11
                font.weight: Font.Normal
                color: Theme.textMuted
            }
        }

        Rectangle {
            anchors.right: parent.right
            anchors.rightMargin: 18
            anchors.verticalCenter: parent.verticalCenter
            visible: root.temp > 0
            width: tempRow.implicitWidth + 24
            height: 34
            radius: Theme.cr(17)
            color: root.temp >= 85 ? Theme.errorContainer : Theme.withAlpha(Theme.primary, 0.14)

            Row {
                id: tempRow
                anchors.centerIn: parent
                spacing: 6

                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "\u{F050F}"
                    font.pixelSize: 14
                    color: root.temp >= 85 ? Theme.errorContainerContent : Theme.primary
                }

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.temp + "°C"
                    font.pixelSize: 13
                    font.weight: Font.Bold
                    color: root.temp >= 85 ? Theme.errorContainerContent : Theme.text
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
        visible: root.hasLoad

        Label {
            x: 16
            y: 12
            text: "Load · last " + root.span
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
                    fillColor: Theme.withAlpha(Theme.primary, 0.14)
                    PathPolyline {
                        path: chart.area
                    }
                }

                ShapePath {
                    strokeColor: Theme.primary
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

    // ── Memory and clocks ──
    // two rows of up to two tiles
    Column {
        spacing: 10
        visible: root.memCells + root.clockCells > 0

        Row {
            spacing: 10
            visible: root.memCells > 0

            Cell {
                visible: root.vramTotal > 0
                width: root.share(root.memCells)
                title: "Video memory"
                figure: root.percent(root.vramUsed, root.vramTotal) + "%"
                note: root.sizeText(root.vramUsed) + " of " + root.sizeText(root.vramTotal)
                fill: root.vramTotal > 0 ? root.vramUsed / root.vramTotal : 0
                hot: fill >= 0.95
            }

            Cell {
                visible: root.gttTotal > 0
                width: root.share(root.memCells)
                title: "Shared memory"
                figure: root.percent(root.gttUsed, root.gttTotal) + "%"
                note: root.sizeText(root.gttUsed) + " of " + root.sizeText(root.gttTotal)
                fill: root.gttTotal > 0 ? root.gttUsed / root.gttTotal : 0
                hot: fill >= 0.95
            }
        }

        Row {
            spacing: 10
            visible: root.clockCells > 0

            Cell {
                visible: root.hasCore
                width: root.share(root.clockCells)
                title: "GPU clock"
                figure: root.coreMhz + " MHz"
                note: root.coreMax > 0 ? "up to " + root.coreMax + " MHz" : ""
                fill: root.coreMax > 0 ? root.coreMhz / root.coreMax : 0
                levels: root.coreDpm.levels
                now: root.coreDpm.now
            }

            Cell {
                visible: root.memMhz > 0
                width: root.share(root.clockCells)
                title: "Memory clock"
                figure: root.memMhz + " MHz"
                note: root.memMax > 0 ? "up to " + root.memMax + " MHz" : ""
                fill: root.memMax > 0 ? root.memMhz / root.memMax : 0
                levels: root.memDpm.levels
                now: root.memDpm.now
            }
        }
    }

    // ── Apps on the card ──────────────────────────────────────────────────
    Item {
        width: parent.width
        height: appsTitle.implicitHeight
        visible: root.apps.length > 0

        Label {
            id: appsTitle
            leftPadding: 4
            text: "Apps on it"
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
            text: root.decode < 0 ? "" : "video decode " + Math.round(root.decode) + "% · encode " + Math.round(root.encode) + "%"
            font.pixelSize: 10
            font.weight: Font.Normal
            color: Theme.textMuted
        }
    }

    Grid {
        columns: 2
        spacing: 8
        visible: root.apps.length > 0

        Repeater {
            model: root.apps.length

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
                    text: app.info ? Math.round(app.info.busy) + "% · " + root.sizeText(app.info.vram * 1024) : ""
                    font.pixelSize: 11
                    font.weight: Font.Normal
                    color: Theme.textMuted
                }

                // Its share of the card.
                Rectangle {
                    x: 44
                    y: 32
                    width: parent.width - 44 - 12
                    height: 4
                    radius: Theme.cr(2)
                    color: Theme.withAlpha(Theme.primary, 0.16)

                    Rectangle {
                        height: parent.height
                        width: parent.width * (app.info ? app.info.busy / 100 : 0)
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

    // ── Driver and policy ─────────────────────────────────────────────────
    Rectangle {
        width: parent.width
        height: 50
        radius: Theme.cr(18)
        color: Theme.tileFill
        border.width: Theme.tileEdge
        border.color: Theme.tileEdgeColor
        visible: root.facts.length > 0

        Row {
            anchors.centerIn: parent
            spacing: 20
            // On a narrow card the row shrinks to fit rather than being cut off.
            scale: Math.min(1, Math.max(0, parent.width - 24) / Math.max(1, implicitWidth))

            Repeater {
                model: root.facts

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

