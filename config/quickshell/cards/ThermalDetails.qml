import QtQuick
import QtQuick.Shapes
import Quickshell.Io
import qs.common
import qs.widgets

// Stats card thermal page: the overview's sensor, then a tile per device
// (CPU, GPU, board, SSD, Wi-Fi, battery) with driver marks, smaller extra
// sensors, fans. Read from hwmon and thermal zones while shown; bad readings
// hidden.
Column {
    id: root

    readonly property real half: (width - 10) / 2
    readonly property real cell: (width - 3 * 8) / 4
    // As many of the smaller sensors as three rows hold; the rest are counted.
    readonly property int maxExtras: 12

    // tiles per device (main sensor), extras, fans; loaded: first reading in
    property var tiles: []
    property var extras: []
    property int moreExtras: 0
    property var fans: []
    property bool loaded: false
    // °C history per tile; restarts on return
    property var history: ({})
    readonly property int samples: 60

    // overview reads thermal_zone0; without it the hottest leads
    readonly property var everything: tiles.concat(extras)
    readonly property var hottest: everything.reduce((a, b) => a === null || b.c > a.c ? b : a, null)
    readonly property var lead: tiles.find(t => t.zone0) ?? hottest
    // Something else running three degrees hotter than the lead gets a pill.
    readonly property var warmer: lead !== null && hottest !== null && hottest.key !== lead.key && hottest.c >= lead.c + 3 ? hottest : null
    readonly property string summary: {
        const n = everything.length + moreExtras;
        const f = fans.length;
        return [n > 0 ? n + (n === 1 ? " sensor" : " sensors") : "", f > 0 ? f + (f === 1 ? " fan" : " fans") : ""].filter(t => t).join(" · ");
    }
    // 0 rpm while hot: probably unreported
    readonly property bool fansSilent: fans.length > 0 && fans.every(f => f.rpm === 0) && hottest !== null && hottest.c >= 70

    // per kind: name, icon, sort, fallback red mark; CPU, GPU and the board
    // zone (80) keep the overview's marks, others use the driver's
    readonly property var kinds: ({
        cpu: { title: "CPU", icon: "\u{F035B}", rank: 0, alert: 85, card: true },
        gpu: { title: "GPU", icon: "\u{F0379}", rank: 1, alert: 85, card: true },
        board: { title: "Board", icon: "\u{F0697}", rank: 2, alert: 80 },
        disk: { title: "Disk", icon: "\u{F02CA}", rank: 3, alert: 70 },
        ram: { title: "Memory", icon: "\u{F061A}", rank: 4, alert: 85 },
        wifi: { title: "Wi-Fi", icon: "\u{F05A9}", rank: 5, alert: 85 },
        net: { title: "Network", icon: "\u{F0200}", rank: 6, alert: 85 },
        battery: { title: "Battery", icon: "\u{F0079}", rank: 7, alert: 45 },
        other: { title: "Sensor", icon: "\u{F050F}", rank: 8, alert: 85 }
    })

    signal back

    // one grep over hwmon ("hwmonN/file:value"), one over thermal zones with
    // their hwmon link; sleeping devices (dGPU) are skipped so they stay asleep;
    // zone0 read directly only without a hwmon face
    readonly property string script: [
        "cd /sys/class/hwmon 2>/dev/null && {",
        "set --",
        "for h in hwmon*; do",
        "s=; { read s < $h/device/power/runtime_status; } 2>/dev/null",
        "[ \"$s\" = suspended ] || set -- \"$@\" $h/name $h/device/model $h/temp*_input $h/temp*_label $h/temp*_max $h/temp*_crit $h/temp*_emergency $h/temp*_alarm $h/temp*_fault $h/fan*_input $h/fan*_label $h/pwm*_enable",
        "done",
        "grep -H . \"$@\" 2>/dev/null",
        "}",
        "cd /sys/class/thermal 2>/dev/null && {",
        "grep -H . thermal_zone*/type thermal_zone*/trip_point_*_temp thermal_zone*/trip_point_*_type 2>/dev/null",
        "set -- thermal_zone*/hwmon*",
        "printf 'hw %s\\n' \"$@\"",
        "case \"$*\" in *thermal_zone0/hwmon*) ;; *) grep -H . thermal_zone0/temp 2>/dev/null ;; esac",
        "}"
    ].join("\n")

    function kindOf(driver) {
        if (/^(k10temp|zenpower|coretemp|cpu[-_]thermal|x86_pkg_temp|soc_dts|tcpu|intel_pkg)/i.test(driver))
            return "cpu";
        if (/^(amdgpu|radeon|nouveau|nvidia|gpu|i915)|^xe$/i.test(driver))
            return "gpu";
        if (/^(nvme|drivetemp)/i.test(driver))
            return "disk";
        if (/^(iwlwifi|mt7|ath\d|rtw|rtl8|brcm|mwifiex|wlan|wifi)/i.test(driver))
            return "wifi";
        if (/^(bat|battery|bq27|cw2015|max170)/i.test(driver))
            return "battery";
        if (/^(spd5118|jc42|ee1004)/i.test(driver))
            return "ram";
        if (/^(r8169|igc|igb|e1000|ixgbe|i40e|atlantic|tg3|bnxt|mlx|enp|eth)/i.test(driver))
            return "net";
        if (/^(acpitz|pch|thinkpad|dell_smm|nct|it8|f718|w836|asus|applesmc|board)/i.test(driver))
            return "board";
        return "other";
    }

    // "cpu_fan" as people write it.
    function pretty(s) {
        return s.replace(/[_-]+/g, " ").trim().replace(/\b(cpu|gpu)\b/gi, w => w.toUpperCase()).replace(/^./, c => c.toUpperCase());
    }

    // What a device's other sensors are called, after the device's own name.
    function labelName(label) {
        const l = label.toLowerCase();
        let m;
        if (l === "tdie")
            return "die";
        if ((m = /^tccd(\d+)$/.exec(l)))
            return "chiplet " + m[1];
        if (l === "junction")
            return "hotspot";
        if (l === "mem")
            return "memory";
        if (l === "systin")
            return "system";
        if (l === "cputin")
            return "socket";
        if ((m = /^auxtin(\d+)$/.exec(l)))
            return "aux " + m[1];
        return label;
    }

    // one sensor, or null outside 1-150 °C (missing, 0, junk); marks -1 if none
    function reading(d, n, zone) {
        const t = d.temps[n];
        const c = t.input / 1000;
        if (!(c >= 1 && c <= 150) || t.fault === 1)
            return null;

        const mark = v => v / 1000 >= 1 && v / 1000 <= 200 ? Math.round(v / 1000) : -1;
        let high = mark(t.max);
        let crit = mark(t.crit);
        if (crit < 0)
            crit = mark(t.emergency);
        // zone trip points fill missing marks
        if (zone && n === 1) {
            let passive = Infinity;
            let hot = Infinity;
            for (const k of Object.keys(zone.trips)) {
                const trip = zone.trips[k];
                const v = mark(trip.temp);
                if (v < 0)
                    continue;
                if (trip.type === "passive")
                    passive = Math.min(passive, v);
                else if (trip.type === "hot" || trip.type === "critical")
                    hot = Math.min(hot, v);
            }
            if (high < 0 && passive < Infinity)
                high = passive;
            if (crit < 0 && hot < Infinity)
                crit = hot;
        }
        if (high >= 0 && crit >= 0 && high >= crit)
            high = -1;

        const line = d.zone0 ? 80 : kinds[d.kind].alert;
        const marks = Math.min(high >= 0 ? high : Infinity, crit >= 0 ? crit : Infinity);
        const limit = d.zone0 || kinds[d.kind].card ? Math.min(line, marks) : marks < Infinity ? marks : line;
        const alarm = t.alarm === 1 || t.max_alarm === 1 || t.crit_alarm === 1 || t.emergency_alarm === 1;
        const rounded = Math.round(c);
        return { n: n, label: t.label ?? "", c: rounded, high: high, crit: crit, hot: alarm || rounded >= limit, scale: Math.max(100, high, crit) };
    }

    // Turn the script's output into the tiles, the smaller sensors and the fans.
    function apply(text) {
        const hw = {};       // hwmon number -> what it reports
        const zones = {};    // "thermal_zone0" -> { type, trips }
        const zoneOf = {};   // hwmon number -> the thermal zone it is the face of
        const device = i => hw[i] ?? (hw[i] = { idx: Number(i), name: "hwmon" + i, model: "", kind: "other", temps: {}, fans: {}, pwm: {} });

        for (const line of text.split("\n")) {
            let m = /^hw (thermal_zone\d+)\/hwmon(\d+)$/.exec(line);
            if (m) {
                zoneOf[m[2]] = m[1];
                continue;
            }
            const cut = line.indexOf(":");
            if (cut < 0)
                continue;
            const key = line.slice(0, cut);
            const val = line.slice(cut + 1).trim();

            if ((m = /^hwmon(\d+)\/(.+)$/.exec(key))) {
                const d = device(m[1]);
                const file = m[2];
                if (file === "name") {
                    d.name = val;
                } else if (file === "device/model") {
                    d.model = val;
                } else if ((m = /^(temp|fan)(\d+)_(\w+)$/.exec(file))) {
                    const set = m[1] === "temp" ? d.temps : d.fans;
                    const s = set[m[2]] ?? (set[m[2]] = {});
                    s[m[3]] = m[3] === "label" ? val : Number(val);
                } else if ((m = /^pwm(\d+)_enable$/.exec(file))) {
                    d.pwm[m[1]] = Number(val);
                }
            } else if ((m = /^(thermal_zone\d+)\/(.+)$/.exec(key))) {
                const z = zones[m[1]] ?? (zones[m[1]] = { type: "", trips: {} });
                const file = m[2];
                if (file === "type") {
                    z.type = val;
                } else if ((m = /^trip_point_(\d+)_(temp|type)$/.exec(file))) {
                    const trip = z.trips[m[1]] ?? (z.trips[m[1]] = {});
                    trip[m[2]] = m[2] === "temp" ? Number(val) : val;
                }
            }
        }

        const byNumber = (a, b) => a - b;
        const devices = [];
        const fans = [];
        for (const k of Object.keys(hw)) {
            const d = hw[k];
            d.kind = kindOf(d.name);
            d.zone0 = zoneOf[k] === "thermal_zone0";
            const readings = Object.keys(d.temps).map(Number).sort(byNumber).map(n => reading(d, n, zones[zoneOf[k]])).filter(r => r !== null);
            if (readings.length > 0)
                devices.push({ idx: d.idx, driver: d.name, model: d.model, kind: d.kind, zone0: d.zone0, readings: readings });

            const numbers = Object.keys(d.fans).map(Number).sort(byNumber).filter(n => d.fans[n].input >= 0 && d.fans[n].input < 100000);
            for (const n of numbers) {
                const f = d.fans[n];
                // Its own pwmN_enable, or the device's only one (hp has one for both fans).
                const pwms = Object.keys(d.pwm);
                const mode = d.pwm[n] ?? (pwms.length === 1 ? d.pwm[pwms[0]] : undefined);
                fans.push({
                    key: d.idx + "/" + n,
                    name: f.label ? pretty(f.label) : (d.kind === "gpu" ? "GPU fan" : "Fan") + (numbers.length > 1 ? " " + n : ""),
                    rpm: Math.round(f.input),
                    detail: [d.name, mode === 0 ? "full speed" : mode === 1 ? "manual" : mode >= 2 ? "automatic" : ""].filter(s => s).join(" · ")
                });
            }
        }

        // x86_pkg_temp is coretemp's package reading again.
        const shown = devices.filter(v => v.zone0 || v.driver !== "x86_pkg_temp" || !devices.some(o => o.driver === "coretemp"));
        shown.sort((a, b) => kinds[a.kind].rank - kinds[b.kind].rank || a.idx - b.idx);

        // Names: the kind's, an SSD where it is one, a number where two share.
        const count = {};
        for (const v of shown) {
            v.title = v.kind === "disk" ? (/nvme/i.test(v.driver) || /ssd/i.test(v.model) ? "SSD" : "Disk")
                : v.kind === "board" && /^pch/i.test(v.driver) ? "Chipset"
                : v.kind === "other" ? pretty(v.driver)
                : kinds[v.kind].title;
            count[v.title] = (count[v.title] ?? 0) + 1;
        }
        const seen = {};
        for (const v of shown) {
            if (count[v.title] > 1) {
                seen[v.title] = (seen[v.title] ?? 0) + 1;
                v.title += " " + seen[v.title];
            }
        }

        const tiles = [];
        const extras = [];
        for (const v of shown) {
            const r = v.readings[0];
            const parts = [];
            if (r.high >= 0)
                parts.push("high " + r.high + "°");
            if (r.crit >= 0)
                parts.push("crit " + r.crit + "°");
            parts.push(v.driver + (r.label ? " " + r.label : ""));
            tiles.push({ key: v.idx + "/" + r.n, name: v.title, tag: v.zone0 ? "on the Thermal tile" : v.model, driver: v.driver, icon: kinds[v.kind].icon, c: r.c, hot: r.hot, high: r.high, crit: r.crit, scale: r.scale, zone0: v.zone0, detail: parts.join(" · ") });

            for (const e of v.readings.slice(1)) {
                extras.push({
                    key: v.idx + "/" + e.n,
                    name: /^core \d+$/i.test(e.label) ? e.label : v.title + " " + (e.label ? labelName(e.label) : "sensor " + e.n),
                    c: e.c,
                    hot: e.hot,
                    scale: e.scale
                });
            }
        }

        // Past the room there is, the hottest are kept, still in device order.
        let kept = extras;
        if (extras.length > root.maxExtras) {
            const top = extras.map((e, i) => ({ i: i, c: e.c })).sort((a, b) => b.c - a.c || a.i - b.i).slice(0, root.maxExtras).map(o => o.i);
            kept = extras.filter((e, i) => top.indexOf(i) >= 0);
        }

        const past = {};
        for (const t of tiles)
            past[t.key] = (root.history[t.key] ?? []).concat(t.c).slice(-root.samples);
        root.history = past;
        root.tiles = tiles;
        root.extras = kept;
        root.moreExtras = extras.length - kept.length;
        root.fans = fans;
        root.loaded = true;
    }

    spacing: 12

    Process {
        id: reader
        command: ["sh", "-c", root.script]
        stdout: StdioCollector {
            onStreamFinished: root.apply(text)
        }
    }

    // only the visible copy reads
    Timer {
        interval: Prefs.statsInterval * 1000
        running: root.visible && Bus.showing("system")
        repeat: true
        triggeredOnStart: true
        onTriggered: reader.running = true
        onRunningChanged: if (!running) root.history = ({})
    }

    // ── Header ────────────────────────────────────────────────────────────
    Item {
        width: parent.width
        height: 30

        BarButton {
            id: backButton
            anchors.verticalCenter: parent.verticalCenter
            icon: "\u{F0141}"
            text: "Thermal"
            onClicked: root.back()
        }

        Label {
            anchors.right: parent.right
            anchors.left: backButton.right
            anchors.leftMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            horizontalAlignment: Text.AlignRight
            text: root.summary
            elide: Text.ElideLeft
            font.pixelSize: 10
            font.weight: Font.Normal
            color: Theme.textMuted
        }
    }

    // ── The reading the overview shows ────────────────────────────────────
    Rectangle {
        width: parent.width
        height: 78
        radius: Theme.cr(20)
        color: Theme.tileFill
        border.width: Theme.tileEdge
        border.color: Theme.tileEdgeColor
        visible: root.lead !== null

        Column {
            x: 18
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - 36
            spacing: 2

            Label {
                text: root.lead ? root.lead.c + "°C" : ""
                font.pixelSize: 30
                font.weight: Font.Bold
                color: root.lead && root.lead.hot ? Theme.error : Theme.primary
            }

            Label {
                width: parent.width
                text: !root.lead ? "" : root.lead.zone0 ? root.lead.name + " · " + root.lead.driver + " (thermal_zone0), on the Thermal tile" : "Hottest sensor · " + root.lead.name
                elide: Text.ElideRight
                font.pixelSize: 11
                font.weight: Font.Normal
                color: Theme.textMuted
            }
        }

        // Beside the big number, clear of the line under it.
        Rectangle {
            id: hottestPill
            anchors.right: parent.right
            anchors.rightMargin: 18
            y: 14
            visible: root.warmer !== null
            width: pillRow.implicitWidth + 24
            height: 34
            radius: Theme.cr(17)
            color: root.warmer && root.warmer.hot ? Theme.errorContainer : Theme.withAlpha(Theme.primary, 0.14)

            Row {
                id: pillRow
                anchors.centerIn: parent
                spacing: 6

                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "\u{F0E01}"
                    font.pixelSize: 14
                    color: root.warmer && root.warmer.hot ? Theme.errorContainerContent : Theme.primary
                }

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Hottest"
                    font.pixelSize: 11
                    font.weight: Font.Normal
                    color: root.warmer && root.warmer.hot ? Theme.errorContainerContent : Theme.textMuted
                }

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.warmer ? root.warmer.name + " " + root.warmer.c + "°C" : ""
                    font.pixelSize: 13
                    font.weight: Font.Bold
                    color: root.warmer && root.warmer.hot ? Theme.errorContainerContent : Theme.text
                }
            }
        }
    }

    // ── Sensors ───────────────────────────────────────────────────────────
    Label {
        leftPadding: 4
        visible: root.tiles.length > 0
        text: "Sensors"
        font.pixelSize: 10
        font.weight: Font.Bold
        font.letterSpacing: 1.8
        font.capitalization: Font.AllUppercase
        color: Theme.primary
    }

    Grid {
        columns: 2
        spacing: 10

        Repeater {
            model: root.tiles.length

            Rectangle {
                id: tile

                required property int index
                readonly property var s: root.tiles[index] ?? ({})

                width: root.half
                height: 92
                radius: Theme.cr(18)
                color: Theme.tileFill
                // The one the overview's tile reads.
                border.color: s.zone0 ? Theme.withAlpha(Theme.primary, 0.45) : "transparent"
                border.width: 1

                Icon {
                    x: 14
                    y: 14
                    text: tile.s.icon ?? ""
                    font.pixelSize: 15
                    color: tile.s.hot ? Theme.error : Theme.primary
                }

                // own range (min 5°), newest right
                Shape {
                    id: spark

                    readonly property var points: {
                        const h = root.history[tile.s.key] ?? [];
                        if (h.length < 2)
                            return [];
                        const lo = Math.min(...h);
                        const span = Math.max(5, Math.max(...h) - lo);
                        const floor = lo - (span - (Math.max(...h) - lo)) / 2;
                        const step = width / (root.samples - 1);
                        return h.map((v, i) => Qt.point(width - (h.length - 1 - i) * step, height - 1 - (v - floor) / span * (height - 2)));
                    }

                    x: 40
                    y: 12
                    width: tile.width - 112
                    height: 20
                    visible: points.length > 1
                    preferredRendererType: Shape.CurveRenderer

                    ShapePath {
                        strokeColor: Theme.withAlpha(tile.s.hot ? Theme.error : Theme.primary, 0.6)
                        strokeWidth: 1.5
                        fillColor: "transparent"
                        joinStyle: ShapePath.RoundJoin
                        capStyle: ShapePath.RoundCap
                        PathPolyline {
                            path: spark.points
                        }
                    }
                }

                Label {
                    anchors.right: parent.right
                    anchors.rightMargin: 14
                    y: 12
                    text: (tile.s.c ?? 0) + "°C"
                    font.pixelSize: 15
                    font.weight: Font.Bold
                    color: tile.s.hot ? Theme.error : Theme.primary
                }

                Row {
                    x: 14
                    y: 36
                    spacing: 8

                    Label {
                        id: nameLabel
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(implicitWidth, tile.width - 28)
                        text: tile.s.name ?? ""
                        elide: Text.ElideRight
                        font.pixelSize: 13
                        font.weight: Font.Bold
                    }

                    Label {
                        anchors.baseline: nameLabel.baseline
                        width: Math.max(0, Math.min(implicitWidth, tile.width - 28 - nameLabel.width - 8))
                        text: tile.s.tag ?? ""
                        elide: Text.ElideRight
                        font.pixelSize: 10
                        font.weight: Font.Normal
                        color: Theme.textMuted
                    }
                }

                Label {
                    x: 14
                    y: 53
                    width: parent.width - 28
                    text: tile.s.detail ?? ""
                    elide: Text.ElideRight
                    font.pixelSize: 10
                    font.weight: Font.Normal
                    color: Theme.textMuted
                }

                WavyBar {
                    id: bar
                    x: 12
                    y: 72
                    width: parent.width - 24
                    value: (tile.s.c ?? 0) / (tile.s.scale ?? 100)
                    color: tile.s.hot ? Theme.error : Theme.primary
                    animate: Bus.showing("system")
                }

                // driver marks on 0-100 °C: throttle, critical
                Rectangle {
                    visible: (tile.s.high ?? -1) >= 0
                    x: bar.x + 0.5 + (tile.s.high ?? 0) / (tile.s.scale ?? 100) * (bar.width - 3)
                    y: bar.y
                    width: 2
                    height: bar.height
                    radius: Theme.cr(1)
                    color: Theme.warning
                }

                Rectangle {
                    visible: (tile.s.crit ?? -1) >= 0
                    x: bar.x + 0.5 + (tile.s.crit ?? 0) / (tile.s.scale ?? 100) * (bar.width - 3)
                    y: bar.y
                    width: 2
                    height: bar.height
                    radius: Theme.cr(1)
                    color: Theme.error
                }
            }
        }
    }

    Rectangle {
        width: parent.width
        height: 50
        radius: Theme.cr(18)
        color: Theme.tileFill
        border.width: Theme.tileEdge
        border.color: Theme.tileEdgeColor
        visible: root.loaded && root.tiles.length === 0

        Label {
            anchors.centerIn: parent
            text: "No temperature sensors found"
            font.pixelSize: 11
            font.weight: Font.Normal
            color: Theme.textMuted
        }
    }

    // ── The device's other sensors ────────────────────────────────────────
    Item {
        width: parent.width
        height: moreLabel.implicitHeight
        visible: root.extras.length > 0

        Label {
            id: moreLabel
            leftPadding: 4
            text: "More sensors"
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
            visible: root.moreExtras > 0
            text: "+" + root.moreExtras + " cooler not shown"
            font.pixelSize: 10
            font.weight: Font.Normal
            color: Theme.textMuted
        }
    }

    Grid {
        columns: 4
        spacing: 8

        Repeater {
            model: root.extras.length

            Rectangle {
                id: extra

                required property int index
                readonly property var s: root.extras[index] ?? ({})

                width: root.cell
                height: 58
                radius: Theme.cr(14)
                color: Theme.tileFill
                border.width: Theme.tileEdge
                border.color: Theme.tileEdgeColor
                clip: true

                // The temperature, as a fill rising from the bottom.
                Rectangle {
                    anchors.bottom: parent.bottom
                    width: parent.width
                    height: parent.height * Math.min(1, (extra.s.c ?? 0) / (extra.s.scale ?? 100))
                    color: extra.s.hot ? Theme.withAlpha(Theme.error, 0.28) : Theme.withAlpha(Theme.primary, 0.22)
                    Behavior on height {
                        NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
                    }
                }

                Label {
                    x: 10
                    y: 6
                    text: (extra.s.c ?? 0) + "°C"
                    font.pixelSize: 13
                    font.weight: Font.Bold
                    color: extra.s.hot ? Theme.error : Theme.text
                }

                Label {
                    x: 10
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 8
                    width: parent.width - 20
                    text: extra.s.name ?? ""
                    elide: Text.ElideRight
                    font.pixelSize: 10
                    font.weight: Font.Normal
                    color: Theme.textMuted
                }
            }
        }
    }

    // ── Fans ──────────────────────────────────────────────────────────────
    Item {
        width: parent.width
        height: fansLabel.implicitHeight
        visible: root.fans.length > 0

        Label {
            id: fansLabel
            leftPadding: 4
            text: "Fans"
            font.pixelSize: 10
            font.weight: Font.Bold
            font.letterSpacing: 1.8
            font.capitalization: Font.AllUppercase
            color: Theme.primary
        }

        Label {
            anchors.left: fansLabel.right
            anchors.leftMargin: 12
            anchors.right: parent.right
            anchors.rightMargin: 4
            anchors.verticalCenter: parent.verticalCenter
            horizontalAlignment: Text.AlignRight
            visible: root.fansSilent
            text: "0 rpm while hot: the speed may not be reported"
            elide: Text.ElideLeft
            font.pixelSize: 10
            font.weight: Font.Normal
            color: Theme.textMuted
        }
    }

    Grid {
        columns: 2
        spacing: 10

        Repeater {
            model: root.fans.length

            Rectangle {
                id: fan

                required property int index
                readonly property var s: root.fans[index] ?? ({})
                readonly property bool spinning: (s.rpm ?? 0) > 0

                width: root.half
                height: 56
                radius: Theme.cr(18)
                color: Theme.tileFill
                border.width: Theme.tileEdge
                border.color: Theme.tileEdgeColor

                Rectangle {
                    id: fanIcon
                    x: 10
                    anchors.verticalCenter: parent.verticalCenter
                    width: 34
                    height: 34
                    radius: Theme.cr(11)
                    color: fan.spinning ? Theme.withAlpha(Theme.primary, 0.16) : Theme.tileFillHigh
                    border.width: Theme.tileEdge
                    border.color: Theme.tileEdgeColor

                    Icon {
                        anchors.centerIn: parent
                        text: "\u{F0210}"
                        font.pixelSize: 15
                        color: fan.spinning ? Theme.primary : Theme.textMuted
                    }
                }

                Column {
                    anchors.left: fanIcon.right
                    anchors.leftMargin: 10
                    anchors.right: fanSpeed.left
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 1

                    Label {
                        width: parent.width
                        text: fan.s.name ?? ""
                        elide: Text.ElideRight
                        font.pixelSize: 11
                        font.weight: Font.Bold
                        font.capitalization: Font.AllUppercase
                    }

                    Label {
                        width: parent.width
                        text: fan.s.detail ?? ""
                        elide: Text.ElideRight
                        font.pixelSize: 10
                        font.weight: Font.Normal
                        color: Theme.textMuted
                    }
                }

                Label {
                    id: fanSpeed
                    anchors.right: parent.right
                    anchors.rightMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    text: (fan.s.rpm ?? 0) + " rpm"
                    font.pixelSize: 13
                    font.weight: Font.Bold
                    color: fan.spinning ? Theme.text : Theme.textMuted
                }
            }
        }
    }
}

