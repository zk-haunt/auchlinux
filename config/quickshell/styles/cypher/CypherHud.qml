import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Networking
import Quickshell.Wayland
import qs.common
import qs.services
import qs.widgets
import "cy.js" as C

// The cypher desktop HUD, over the wallpaper and under the windows:
//   top right     INTEL: time, place, date, weather and forecast, network, the
//                 system feed (CPU, RAM, heat, down, up with 90 s lines), what's
//                 playing; clicks open calendar, Wi-Fi, diagnostics, player
//   bottom left   slots VOL, CTL, MIC, MUS up the side; REC, NET, BT, PWR along
//                 the foot
//   bottom right  APPS LAUNCHER (the deck)
// Only these take clicks; network speed from /proc/net/dev every 2 s.
PanelWindow {
    id: root

    required property ShellScreen modelData

    readonly property var wifiNetwork: {
        const dev = Networking.devices.values.find(d => d.type === DeviceType.Wifi && d.connected);
        return dev ? (dev.networks.values.find(n => n.connected) ?? null) : null;
    }

    // the forecast's columns: now, the next four three-hour slots, the next
    // two days ({ label, icon, temp, rain, now })
    readonly property var forecast: {
        if (!Weather.ready)
            return [];
        const w = Weather.data?.weather ?? [];
        const at = new Date();
        const cols = [];
        let rainNow = 0;
        const hours = [];
        for (const d of w) {
            for (const h of (d.hourly ?? [])) {
                const hh = Math.floor(Number(h.time) / 100);
                const t = new Date(d.date + "T" + String(hh).padStart(2, "0") + ":00:00");
                if (t <= at) {
                    rainNow = Number(h.chanceofrain) || 0;
                    continue;
                }
                if (hours.length < 4)
                    hours.push({
                        label: String(hh).padStart(2, "0") + ":00",
                        icon: Weather.iconFor(Number(h.weatherCode ?? 0)),
                        temp: Number(h.tempC),
                        rain: Number(h.chanceofrain) || 0
                    });
            }
        }
        cols.push({ label: "NOW", icon: Weather.icon, temp: Weather.temp, rain: rainNow, now: true });
        for (const h of hours)
            cols.push(h);
        for (const d of Weather.days)
            cols.push({ label: d.day, icon: d.icon, temp: d.max, rain: d.rain });
        return cols;
    }

    // ── The feed: the last 45 samples (two seconds apart) of each ─────────
    readonly property int feedLength: 45
    property var feed: ({ cpu: [], ram: [], heat: [], down: [], up: [] })
    property real down: 0
    property real up: 0
    property real netRx: -1
    property real netTx: -1
    property real netT: 0

    function push(list, v) {
        const l = list.concat([v]);
        return l.length > feedLength ? l.slice(l.length - feedLength) : l;
    }

    function rate(bytes) {
        const bits = bytes * 8;
        return bits >= 1e6 ? (bits / 1e6).toFixed(1) + " Mbps" : Math.round(bits / 1e3) + " kbps";
    }

    function toggle(name) {
        if (Bus.card !== "" && Bus.card === Style.route(name).card && Bus.cardScreen === modelData.name) {
            Bus.card = "";
            return;
        }
        Bus.show(name);
        Bus.cardScreen = modelData.name;
    }

    function showing(name) {
        return Bus.card === Style.route(name).card && Bus.cardScreen === modelData.name;
    }

    FileView {
        id: netdev

        path: "/proc/net/dev"
        printErrors: false
        onLoaded: {
            let rx = 0, tx = 0;
            for (const line of text().split("\n").slice(2)) {
                const f = line.trim().split(/[:\s]+/);
                if (f.length < 10 || f[0] === "lo")
                    continue;
                rx += Number(f[1]) || 0;
                tx += Number(f[9]) || 0;
            }
            const t = Date.now();
            // a speed needs two readings: the first only remembers
            const measured = root.netT > 0 && t > root.netT && rx >= root.netRx && tx >= root.netTx;
            if (measured) {
                const dt = (t - root.netT) / 1000;
                root.down = (rx - root.netRx) / dt;
                root.up = (tx - root.netTx) / dt;
            }
            root.netRx = rx;
            root.netTx = tx;
            root.netT = t;
            // nothing until SysStats has read the machine once
            const f = root.feed;
            const known = SysStats.memTotal > 0;
            root.feed = {
                cpu: known ? root.push(f.cpu, SysStats.cpu) : f.cpu,
                ram: known ? root.push(f.ram, SysStats.memPercent) : f.ram,
                heat: SysStats.cpuTemp > 0 ? root.push(f.heat, SysStats.cpuTemp) : f.heat,
                down: measured ? root.push(f.down, root.down) : f.down,
                up: measured ? root.push(f.up, root.up) : f.up
            };
        }
    }

    Timer {
        interval: 2000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: netdev.reload()
    }

    SystemClock {
        id: time
        precision: Prefs.clockSeconds ? SystemClock.Seconds : SystemClock.Minutes
    }

    screen: modelData
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    mask: Region {
        regions: [intelArea, slotsArea, launchArea]
    }
    WlrLayershell.namespace: "auch-hud"
    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    readonly property Region intelArea: Region { item: intel }
    readonly property Region slotsArea: Region { item: slots }
    readonly property Region launchArea: Region { item: launch }

    component Mono: Text {
        font.family: C.mono
        font.pixelSize: 12
        color: C.dim
    }

    // thin corner brackets round a block
    component Brackets: Item {
        id: br

        property color ink: C.cyan
        property real len: 14

        Rectangle { width: br.len; height: 2; color: br.ink }
        Rectangle { width: 2; height: br.len; color: br.ink }
        Rectangle { x: br.width - br.len; width: br.len; height: 2; color: br.ink }
        Rectangle { x: br.width - 2; width: 2; height: br.len; color: br.ink }
        Rectangle { y: br.height - 2; width: br.len; height: 2; color: br.ink }
        Rectangle { y: br.height - br.len; width: 2; height: br.len; color: br.ink }
        Rectangle { x: br.width - br.len; y: br.height - 2; width: br.len; height: 2; color: br.ink }
        Rectangle { x: br.width - 2; y: br.height - br.len; width: 2; height: br.len; color: br.ink }
    }

    // a section's heading: its name, then a rule to the edge
    component Head: Item {
        id: hd

        property string text
        property color ink: C.yellow

        width: parent?.width ?? 0
        height: 18

        CipherText {
            id: hdText
            anchors.verticalCenter: parent.verticalCenter
            plain: hd.text
            font.pixelSize: 13
            font.letterSpacing: 2
            color: hd.ink
        }
        Rectangle {
            anchors.left: hdText.right
            anchors.leftMargin: 10
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            height: 1
            color: C.a(hd.ink, 0.45)
        }
        Rectangle {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: 6
            height: 6
            color: hd.ink
        }
    }

    // a line drawn through the samples so far (up to the last minute and a
    // half), scaled to `ceiling` (or to its own highest)
    component Spark: Canvas {
        id: sp

        property var values: []
        property real ceiling: 0
        property color ink: C.green

        onValuesChanged: requestPaint()
        onPaint: {
            const ctx = getContext("2d");
            ctx.reset();
            const v = sp.values;
            if (v.length < 2)
                return;
            const hi = sp.ceiling > 0 ? sp.ceiling : Math.max(1, ...v) * 1.15;
            // the samples there are, across the whole width
            const step = width / (v.length - 1);
            const x0 = 0;
            ctx.beginPath();
            for (let i = 0; i < v.length; i++) {
                const x = x0 + i * step;
                const y = height - 1.5 - Math.max(0, Math.min(1, v[i] / hi)) * (height - 3);
                if (i === 0)
                    ctx.moveTo(x, y);
                else
                    ctx.lineTo(x, y);
            }
            ctx.strokeStyle = sp.ink;
            ctx.lineWidth = 1.6;
            ctx.lineJoin = "round";
            ctx.stroke();
            ctx.lineTo(width, height);
            ctx.lineTo(x0, height);
            ctx.closePath();
            ctx.fillStyle = Qt.rgba(sp.ink.r, sp.ink.g, sp.ink.b, 0.12);
            ctx.fill();
        }
    }

    // a row of the system feed: its name, the value now, the line, the move
    component FeedRow: Item {
        id: fr

        property string label
        property string value
        property var values: []
        property real ceiling: 0
        // how to show the move since the first sample
        property var fmt: d => (d >= 0 ? "+" : "") + Math.round(d)
        // rising is bad (the load, the heat) or good (nothing here is)
        property bool upIsBad: true

        readonly property real move: values.length > 1 ? values[values.length - 1] - values[0] : 0
        readonly property bool rising: move > 0.0001
        readonly property bool falling: move < -0.0001

        width: parent?.width ?? 0
        height: 26

        Mono {
            anchors.verticalCenter: parent.verticalCenter
            width: 58
            text: fr.label
            font.pixelSize: 13
            color: C.cyan
        }
        Text {
            x: 58
            anchors.verticalCenter: parent.verticalCenter
            width: 92
            text: fr.value
            font.family: C.font
            font.pixelSize: 16
            font.weight: Font.Bold
            color: C.text
        }
        Spark {
            x: 156
            anchors.verticalCenter: parent.verticalCenter
            width: fr.width - 156 - 78
            height: 22
            values: fr.values
            ceiling: fr.ceiling
            ink: fr.rising && fr.upIsBad ? C.red : C.green
        }
        Mono {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: (fr.rising ? "▲ " : fr.falling ? "▼ " : "◆ ") + fr.fmt(fr.move)
            font.pixelSize: 12
            color: fr.rising && fr.upIsBad ? C.red : fr.falling ? C.green : C.dim
        }
    }

    // a quick slot: a tile with two corners cut, its glyph, its name tag
    component Slot: Item {
        id: slot

        property string glyph
        property bool on: false
        property bool alarm: false
        signal clicked

        width: 66
        height: 54

        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                fillColor: slot.alarm ? C.a(C.red, 0.24) : slot.on || slotMouse.containsMouse ? C.a(C.cyan, 0.2) : C.a(C.bg, 0.6)
                strokeColor: slot.alarm ? C.red : slot.on || slotMouse.containsMouse ? C.cyan : C.a(C.cyan, 0.55)
                strokeWidth: 1.5
                joinStyle: ShapePath.MiterJoin
                startX: 0.75
                startY: 0.75
                PathLine { x: slot.width - 12; y: 0.75 }
                PathLine { x: slot.width - 0.75; y: 12 }
                PathLine { x: slot.width - 0.75; y: slot.height - 0.75 }
                PathLine { x: 12; y: slot.height - 0.75 }
                PathLine { x: 0.75; y: slot.height - 12 }
                PathLine { x: 0.75; y: 0.75 }
            }
        }

        Icon {
            anchors.centerIn: parent
            text: slot.glyph
            font.pixelSize: 24
            color: slot.alarm ? C.red : slot.on || slotMouse.containsMouse ? C.cyan : C.a(C.cyan, 0.85)
        }

        MouseArea {
            id: slotMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: slot.clicked()
        }
    }

    // a slot's name, in a small box beside or under it
    component Tag: Item {
        id: tag

        property string text
        property bool alarm: false

        width: 40
        height: 20

        Rectangle {
            anchors.fill: parent
            color: C.a(C.bg, 0.6)
            border.width: 1
            border.color: tag.alarm ? C.red : C.a(C.cyan, 0.7)
        }
        Mono {
            anchors.centerIn: parent
            text: tag.text
            font.pixelSize: 11
            font.letterSpacing: 1
            color: tag.alarm ? C.red : C.cyan
        }
    }

    // ── Top right: INTEL ───────────────────────────────────────────────────
    Item {
        id: intel

        anchors.right: parent.right
        anchors.rightMargin: 24
        y: C.barHeight + 14
        width: 420
        height: body.implicitHeight + 32

        Rectangle {
            anchors.fill: parent
            color: C.a(C.bg, 0.62)
        }

        Brackets {
            anchors.fill: parent
        }

        Column {
            id: body

            x: 16
            y: 16
            width: parent.width - 32
            spacing: 12

            // the time; the place and the date
            Item {
                width: parent.width
                height: 44

                // the time decodes into place as it changes
                CipherText {
                    id: timeCode
                    visible: false
                    onShow: false
                    plain: Qt.formatTime(Timeworld.shown(time.date), Prefs.clock24h ? "HH:mm" : "h:mm")
                }

                GlowText {
                    id: bigTime
                    anchors.verticalCenter: parent.verticalCenter
                    text: timeCode.shownText
                    font.family: C.mono
                    font.weight: Font.Normal
                    font.pixelSize: 44
                    color: C.cyan
                    glow: 0.6
                }

                Column {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2

                    Text {
                        anchors.right: parent.right
                        text: Weather.place ? Weather.place.toUpperCase() : "// INTEL"
                        font.family: C.font
                        font.pixelSize: 17
                        font.weight: Font.Bold
                        font.letterSpacing: 1
                        color: C.green
                    }
                    Mono {
                        anchors.right: parent.right
                        text: Qt.formatDate(Timeworld.shown(time.date), "ddd dd MMM yyyy").toUpperCase()
                        font.pixelSize: 12
                        font.letterSpacing: 1
                        color: C.yellow
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.toggle("calendar")
                }
            }

            // the weather now
            Item {
                width: parent.width
                height: 50
                visible: Weather.ready

                Icon {
                    id: wIcon
                    anchors.verticalCenter: parent.verticalCenter
                    text: Weather.icon
                    font.pixelSize: 36
                    color: C.cyan
                }

                GlowText {
                    id: wTemp
                    anchors.left: wIcon.right
                    anchors.leftMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    text: Weather.temp + "°"
                    font.pixelSize: 42
                    color: C.text
                    glow: 0.3
                }

                Column {
                    anchors.left: wTemp.right
                    anchors.leftMargin: 14
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2

                    Text {
                        width: parent.width
                        text: Weather.condition.toUpperCase()
                        elide: Text.ElideRight
                        font.family: C.font
                        font.pixelSize: 17
                        font.weight: Font.Bold
                        color: C.text
                    }
                    Mono {
                        width: parent.width
                        text: "FEELS " + Weather.feelsLike + "°  H " + Weather.high + "°  L " + Weather.low + "°  RH " + Weather.humidity + "%"
                        elide: Text.ElideRight
                        font.pixelSize: 12
                        color: C.a(C.cyan, 0.9)
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.toggle("calendar")
                }
            }

            Mono {
                visible: !Weather.ready
                text: "NO WEATHER DATA"
                color: C.dim
            }

            // the forecast
            Head {
                visible: root.forecast.length > 0
                text: "FORECAST"
            }

            Row {
                id: cols

                visible: root.forecast.length > 0

                Repeater {
                    model: root.forecast

                    Item {
                        id: col

                        required property var modelData

                        width: body.width / Math.max(1, root.forecast.length)
                        height: 86

                        Rectangle {
                            anchors.fill: parent
                            anchors.margins: 1
                            visible: col.modelData.now === true
                            color: C.a(C.yellow, 0.1)
                            border.width: 1
                            border.color: C.a(C.yellow, 0.75)
                        }

                        Column {
                            anchors.centerIn: parent
                            spacing: 3

                            Mono {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: col.modelData.label
                                font.pixelSize: 11
                                color: col.modelData.now ? C.yellow : C.a(C.text, 0.85)
                            }
                            Icon {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: col.modelData.icon
                                font.pixelSize: 20
                                color: col.modelData.now ? C.yellow : C.cyan
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: col.modelData.temp + "°"
                                font.family: C.font
                                font.pixelSize: 17
                                font.weight: Font.Bold
                                color: C.text
                            }
                            Mono {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: col.modelData.rain + "%"
                                font.pixelSize: 10
                                color: col.modelData.rain >= 50 ? C.cyan : C.dim
                            }
                        }
                    }
                }
            }

            // the network
            Head {
                text: "NETWORK STATUS"
            }

            Item {
                width: parent.width
                height: 26

                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.wifiNetwork ? "\u{F05A9}" : "\u{F0026}"
                        font.pixelSize: 18
                        color: root.wifiNetwork ? C.cyan : C.yellow
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 190
                        elide: Text.ElideRight
                        text: !Toggles.wifi ? "Wi-Fi OFF" : root.wifiNetwork ? "Wi-Fi: " + root.wifiNetwork.name + "  " + Math.round((root.wifiNetwork.signalStrength ?? 0) * 100) + "%" : "NOT CONNECTED"
                        font.family: C.font
                        font.pixelSize: 17
                        font.weight: Font.Bold
                        color: root.wifiNetwork ? C.text : C.yellow
                    }
                }

                Column {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 0

                    Mono {
                        anchors.right: parent.right
                        text: "▲ " + root.rate(root.up)
                        font.pixelSize: 12
                        color: C.green
                    }
                    Mono {
                        anchors.right: parent.right
                        text: "▼ " + root.rate(root.down)
                        font.pixelSize: 12
                        color: C.red
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.toggle("wifi")
                }
            }

            // the system feed
            Head {
                text: "SYSTEM FEED"
                ink: C.red
            }

            Column {
                width: parent.width
                spacing: 2

                FeedRow {
                    label: "CPU"
                    value: SysStats.cpu + "%"
                    values: root.feed.cpu
                    ceiling: 100
                    fmt: d => Math.abs(Math.round(d)) + "%"
                }
                FeedRow {
                    label: "RAM"
                    value: SysStats.memPercent + "%"
                    values: root.feed.ram
                    ceiling: 100
                    fmt: d => Math.abs(Math.round(d)) + "%"
                }
                FeedRow {
                    visible: SysStats.cpuTemp > 0
                    label: "HEAT"
                    value: SysStats.cpuTemp + "°C"
                    values: root.feed.heat
                    ceiling: 100
                    fmt: d => Math.abs(Math.round(d)) + "°"
                }
                FeedRow {
                    label: "DOWN"
                    value: root.rate(root.down)
                    values: root.feed.down
                    upIsBad: false
                    fmt: d => root.rate(Math.abs(d))
                }
                FeedRow {
                    label: "UP"
                    value: root.rate(root.up)
                    values: root.feed.up
                    upIsBad: false
                    fmt: d => root.rate(Math.abs(d))
                }

                TapHandler {
                    onTapped: root.toggle("system")
                }
                HoverHandler {
                    cursorShape: Qt.PointingHandCursor
                }
            }

            // what's playing
            Item {
                width: parent.width
                height: 24
                visible: Media.present

                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 10

                    Mono {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Media.playing ? "▶ PLAYING" : "‖ PAUSED"
                        font.pixelSize: 12
                        color: C.red
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        width: body.width - 120
                        elide: Text.ElideRight
                        text: (Media.player?.trackTitle || "") + (Media.player?.trackArtist ? "  ·  " + Media.player.trackArtist : "")
                        font.family: C.font
                        font.pixelSize: 16
                        font.weight: Font.Bold
                        color: C.cyan
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.toggle("media")
                }
            }
        }
    }

    // ── Bottom left: the quick slots ───────────────────────────────────────
    Item {
        id: slots

        readonly property real step: 64

        x: 24
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 20
        width: foot.x + foot.width
        height: 3 * step + 54 + 6 + 20

        // up the side: the tag left of each slot
        Repeater {
            model: [
                { tag: "VOL", glyph: Audio.muted ? "\u{F075F}" : "\u{F057E}", on: root.showing("mixer"), alarm: Audio.muted, act: () => root.toggle("mixer") },
                { tag: "CTL", glyph: "\u{F0493}", on: root.showing("controls"), alarm: false, act: () => root.toggle("controls") },
                { tag: "MIC", glyph: Audio.micMuted ? "\u{F036D}" : "\u{F036C}", on: false, alarm: Audio.micMuted, act: () => Audio.toggleMic() },
                { tag: "MUS", glyph: "\u{F075A}", on: root.showing("media") || Media.playing, alarm: false, act: () => root.toggle("media") }
            ]

            Item {
                id: sideItem

                required property var modelData
                required property int index

                y: index * slots.step
                width: 40 + 8 + 66
                height: 54

                Tag {
                    anchors.verticalCenter: parent.verticalCenter
                    text: sideItem.modelData.tag
                    alarm: sideItem.modelData.alarm
                }
                Slot {
                    x: 48
                    glyph: sideItem.modelData.glyph
                    on: sideItem.modelData.on
                    alarm: sideItem.modelData.alarm
                    onClicked: sideItem.modelData.act()
                }
            }
        }

        // along the foot: the tag under each slot
        Row {
            id: foot

            x: 48 + 66 + 12
            y: 3 * slots.step
            spacing: 10

            Repeater {
                model: [
                    { tag: "REC", glyph: Toggles.recording ? "\u{F044A}" : "\u{F0E51}", on: root.showing("capture"), alarm: Toggles.recording, act: () => root.toggle("capture") },
                    { tag: "NET", glyph: Toggles.wifi ? "\u{F05A9}" : "\u{F05AA}", on: Toggles.wifi && root.wifiNetwork !== null, alarm: false, act: () => root.toggle("wifi") },
                    { tag: "BT", glyph: Toggles.bluetooth ? "\u{F00AF}" : "\u{F00B2}", on: Toggles.bluetooth, alarm: false, act: () => root.toggle("bluetooth") },
                    { tag: "PWR", glyph: "\u{F0425}", on: false, alarm: false, act: () => Bus.toggleCard("power") }
                ]

                Column {
                    id: footItem

                    required property var modelData

                    spacing: 6

                    Slot {
                        glyph: footItem.modelData.glyph
                        on: footItem.modelData.on
                        alarm: footItem.modelData.alarm
                        onClicked: footItem.modelData.act()
                    }
                    Tag {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: footItem.modelData.tag
                        alarm: footItem.modelData.alarm
                    }
                }
            }
        }
    }

    // ── Bottom right: the launcher ─────────────────────────────────────────
    Item {
        id: launch

        anchors.right: parent.right
        anchors.rightMargin: 24
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 26
        width: launchRow.implicitWidth + 16
        height: 40

        Row {
            id: launchRow

            anchors.centerIn: parent
            spacing: 12

            GlowText {
                anchors.verticalCenter: parent.verticalCenter
                text: "APPS LAUNCHER"
                font.pixelSize: 21
                font.letterSpacing: 1
                color: launchMouse.containsMouse ? C.cyan : C.red
                glow: 0.55
            }

            Item {
                anchors.verticalCenter: parent.verticalCenter
                width: keyText.implicitWidth + 16
                height: 24

                Rectangle {
                    anchors.fill: parent
                    color: C.a(C.cyan, 0.12)
                    border.width: 1
                    border.color: C.cyan
                }
                Mono {
                    id: keyText
                    anchors.centerIn: parent
                    text: "SUPER + D"
                    font.pixelSize: 12
                    color: C.cyan
                }
            }
        }

        MouseArea {
            id: launchMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: Bus.toggleCard("launcher")
        }
    }
}
