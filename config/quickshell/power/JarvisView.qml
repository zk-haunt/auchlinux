import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import qs.common
import qs.services
import qs.widgets

// The Jarvis power menu (Prefs.powerLook; ideas from Eaquo's Quick-Bar, our
// own drawing): a HUD ring of actions round the clock, with system, session,
// network and log panels. Same two-press rules as the tiles.
//   ←/→ Tab move  Enter do it  L U H O R S that one  Esc back/close
Item {
    id: view

    property bool open: false
    property int current: 0
    // the pointer picks only once it really moves
    property point hoverFrom: Qt.point(NaN, NaN)
    property bool hoverArmed: false
    // waiting for its second press, or ""
    property string armed: ""
    property bool pointing: false

    readonly property var tiles: [
        { id: "lock", label: "Lock", key: "L", icon: "\u{F033E}", confirm: false, cmd: "lock.sh" },
        { id: "suspend", label: "Suspend", key: "U", icon: "\u{F0904}", confirm: true, cmd: "systemctl suspend" },
        { id: "hibernate", label: "Hibernate", key: "H", icon: "\u{F0717}", confirm: true, cmd: "systemctl hibernate", hidden: !Session.canHibernate },
        { id: "logout", label: "Log out", key: "O", icon: "\u{F0343}", confirm: true, cmd: "uwsm stop" },
        { id: "restart", label: "Restart", key: "R", icon: "\u{F0709}", confirm: true, cmd: "systemctl reboot" },
        { id: "shutdown", label: "Shut down", key: "S", icon: "\u{F0425}", confirm: true, cmd: "systemctl poweroff" }
    ].filter(t => !t.hidden)
    readonly property var tile: tiles[current] ?? tiles[0]

    readonly property UPowerDevice battery: UPower.displayDevice

    signal closeRequested

    // ── The look ──────────────────────────────────────────────────────────
    // white and greys; amber while a press waits
    readonly property color ink: "#e4eef2"
    readonly property color dim: Qt.rgba(0.89, 0.93, 0.95, 0.55)
    readonly property color faint: Qt.rgba(0.89, 0.93, 0.95, 0.16)
    readonly property color accent: "#6fdcff"
    readonly property color warn: "#ffb24d"
    readonly property color hot: armed !== "" ? warn : accent
    readonly property string mono: Theme.monoFont

    readonly property real cx: width / 2
    readonly property real cy: height / 2
    readonly property real dialR: Math.round(Math.min(width, height) * 0.27)
    readonly property real segR: dialR * 0.72
    readonly property real segW: Math.round(dialR * 0.17)
    readonly property real span: 360 / Math.max(1, tiles.length)
    readonly property real gapDeg: 3
    readonly property real margin: Math.round(Math.min(width, height) * 0.045)
    readonly property real panelW: Math.min(340, width * 0.19)

    property real intro: 0
    property real lead: 1
    property real pulse: 0
    property var now: new Date()

    function midAngle(i) {
        return -90 + (i + 0.5) * span;
    }

    readonly property real leadRad: midAngle(current) * Math.PI / 180
    readonly property real side: Math.cos(leadRad) >= -0.01 ? 1 : -1
    readonly property real p0x: cx + (segR + segW / 2 + 14) * Math.cos(leadRad)
    readonly property real p0y: cy + (segR + segW / 2 + 14) * Math.sin(leadRad)
    readonly property real p1x: cx + (dialR + 34) * Math.cos(leadRad)
    readonly property real p1y: cy + (dialR + 34) * Math.sin(leadRad)
    readonly property real legW: 36 + Math.max(calloutTitle.implicitWidth, calloutCmd.implicitWidth) + 6
    readonly property real p2x: p1x + side * legW * lead

    // ── What it does ──────────────────────────────────────────────────────
    function activate(i) {
        const t = tiles[i];
        if (!t)
            return;
        const moved = current !== i;
        current = i;
        if (t.confirm && armed !== t.id) {
            if (moved) {
                targetLog.stop();
                say("> target " + t.label.toLowerCase() + " [" + t.key + "]");
            }
            armed = t.id;
            disarm.restart();
            const anyway = Session.warnings.length > 0 && ["logout", "restart", "shutdown"].includes(t.id);
            say("> confirm: press " + t.key + " again" + (anyway ? " to go anyway" : ""));
            return;
        }
        armed = "";
        closeRequested();
        Session.run(t.id, true);
    }

    function hover(i, p) {
        const still = !isNaN(hoverFrom.x) && Math.abs(p.x - hoverFrom.x) < 2 && Math.abs(p.y - hoverFrom.y) < 2;
        const first = isNaN(hoverFrom.x);
        hoverFrom = p;
        if (!hoverArmed) {
            if (first || still)
                return;
            hoverArmed = true;
        }
        if (armed === "")
            current = i;
    }

    function move(by) {
        armed = "";
        current = (current + by + tiles.length) % tiles.length;
    }

    // a segment index, "centre", or -1
    function hit(x, y) {
        const dx = x - cx, dy = y - cy;
        const d = Math.sqrt(dx * dx + dy * dy);
        if (d < segR - segW / 2 - 10)
            return d < dialR * 0.52 ? "centre" : -1;
        if (d > segR + segW / 2 + 14)
            return -1;
        const a = (Math.atan2(dy, dx) * 180 / Math.PI + 90 + 360) % 360;
        return Math.min(tiles.length - 1, Math.floor(a / span));
    }

    function start() {
        current = 0;
        armed = "";
        hoverFrom = Qt.point(NaN, NaN);
        hoverArmed = false;
        now = new Date();
        Session.refresh();
        keys.forceActiveFocus();
        logDone = [];
        logLive = "";
        logQueue = [];
        say("> session protocol started");
        bootLog.restart();
        introAnim.restart();
    }

    Timer {
        id: bootLog
        interval: 400
        onTriggered: {
            view.say("> operator " + User.login + " on " + view.host);
            view.say("> diagnostics: cpu " + SysStats.cpu + "%, memory " + SysStats.memPercent + "%");
            view.say("> uptime " + Session.uptimeText());
            view.say("> awaiting your order, " + User.login);
        }
    }

    onOpenChanged: if (open)
        start()
    Component.onCompleted: if (open)
        start()

    onCurrentChanged: {
        leadAnim.restart();
        if (intro >= 1)
            targetLog.restart();
    }

    NumberAnimation {
        id: introAnim
        target: view
        property: "intro"
        from: 0
        to: 1
        duration: 900
        easing.type: Easing.OutCubic
    }

    NumberAnimation {
        id: leadAnim
        target: view
        property: "lead"
        from: 0
        to: 1
        duration: 320
        easing.type: Easing.OutCubic
    }

    SequentialAnimation on pulse {
        loops: Animation.Infinite
        running: view.armed !== ""
        NumberAnimation { to: 1; duration: 420; easing.type: Easing.InOutSine }
        NumberAnimation { to: 0; duration: 420; easing.type: Easing.InOutSine }
    }

    Timer {
        id: disarm
        interval: 4000
        onTriggered: view.armed = ""
    }

    Timer {
        id: targetLog
        interval: 450
        onTriggered: view.say("> target " + view.tile.label.toLowerCase() + " [" + view.tile.key + "]")
    }

    Timer {
        interval: 1000
        running: view.open && view.visible
        repeat: true
        triggeredOnStart: true
        onTriggered: view.now = new Date()
    }

    Connections {
        target: Session
        enabled: view.open
        function onWarningsChanged() {
            for (const w of Session.warnings)
                view.say("! " + w.text.toLowerCase());
        }
    }

    // ── The log, typed a couple of letters at a time ──────────────────────
    property var logDone: []
    property string logLive: ""
    property var logQueue: []

    function say(text) {
        logQueue = logQueue.concat([text]);
        typer.start();
    }

    Timer {
        id: typer
        interval: 16
        repeat: true
        onTriggered: {
            if (view.logQueue.length === 0) {
                stop();
                return;
            }
            const head = view.logQueue[0];
            if (view.logLive.length < head.length) {
                view.logLive = head.slice(0, view.logLive.length + 2);
                return;
            }
            view.logDone = view.logDone.concat([head]).slice(-7);
            view.logLive = "";
            view.logQueue = view.logQueue.slice(1);
        }
    }

    // ── The numbers in the corners ────────────────────────────────────────
    property string host: "localhost"
    property real netRx: 0
    property real netTx: 0
    property real netT: 0
    property real down: 0
    property real up: 0

    FileView {
        path: "/etc/hostname"
        printErrors: false
        onLoaded: view.host = text().trim() || "localhost"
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
            if (view.netT > 0 && t > view.netT) {
                const dt = (t - view.netT) / 1000;
                view.down = Math.max(0, (rx - view.netRx) / dt);
                view.up = Math.max(0, (tx - view.netTx) / dt);
            }
            view.netRx = rx;
            view.netTx = tx;
            view.netT = t;
        }
    }

    Timer {
        interval: 1000
        running: view.open && view.visible
        repeat: true
        triggeredOnStart: true
        onTriggered: netdev.reload()
    }

    function rate(b) {
        return b >= 1048576 ? (b / 1048576).toFixed(1) + " MB/S" : Math.round(b / 1024) + " KB/S";
    }

    function diag(k) {
        if (k === "cpu")
            return { label: "CPU", value: SysStats.cpu, text: SysStats.cpu + "%" };
        if (k === "mem")
            return { label: "MEMORY", value: SysStats.memPercent, text: SysStats.memPercent + "%" };
        if (k === "cpuT")
            return { label: "CPU TEMP", value: SysStats.cpuTemp, text: SysStats.cpuTemp + "°C" };
        return { label: "GPU TEMP", value: SysStats.gpuTemp, text: SysStats.gpuTemp + "°C" };
    }

    function session(k) {
        if (k === "user")
            return User.name.toUpperCase();
        if (k === "host")
            return host.toUpperCase();
        if (k === "date")
            return Qt.formatDate(now, "ddd d MMM yyyy").toUpperCase();
        if (k === "uptime")
            return Session.uptimeText().toUpperCase();
        if (k === "power") {
            if (!battery?.isPresent)
                return "AC";
            return Math.round(battery.percentage * 100) + "% " + (UPower.onBattery ? "BATTERY" : "CHARGING");
        }
        const n = Session.warnings.length;
        return n === 0 ? "NOMINAL" : n + (n === 1 ? " WARNING" : " WARNINGS");
    }

    // ── The pointer ───────────────────────────────────────────────────────
    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: view.pointing ? Qt.PointingHandCursor : Qt.ArrowCursor
        onPositionChanged: mouse => {
            const h = view.hit(mouse.x, mouse.y);
            view.pointing = h !== -1;
            if (typeof h === "number" && h >= 0)
                view.hover(h, Qt.point(mouse.x, mouse.y));
        }
        onClicked: mouse => {
            const h = view.hit(mouse.x, mouse.y);
            if (h === "centre")
                view.activate(view.current);
            else if (h >= 0)
                view.activate(h);
            else
                view.closeRequested();
        }
    }

    // ── The dial ──────────────────────────────────────────────────────────
    Item {
        id: dial

        readonly property real box: 2 * (view.dialR + 48)
        x: view.cx - box / 2
        y: view.cy - box / 2
        width: box
        height: box
        opacity: Math.min(1, view.intro * 1.6)
        scale: 0.94 + 0.06 * view.intro

        Rectangle {
            anchors.centerIn: parent
            width: 2 * view.dialR
            height: width
            radius: width / 2
            color: "transparent"
            border.width: 1
            border.color: view.faint
        }

        Repeater {
            model: 72

            Item {
                required property int index
                anchors.fill: parent
                rotation: index * 5

                Rectangle {
                    readonly property bool major: parent.index % 6 === 0
                    x: parent.width / 2 - width / 2
                    y: parent.height / 2 - view.dialR
                    width: major ? 2 : 1
                    height: major ? 14 : 6
                    color: major ? view.dim : view.faint
                }
            }
        }

        Repeater {
            model: 12

            Text {
                required property int index
                readonly property real a: (index * 30 - 90) * Math.PI / 180
                x: dial.width / 2 + (view.dialR + 22) * Math.cos(a) - width / 2
                y: dial.height / 2 + (view.dialR + 22) * Math.sin(a) - height / 2
                text: ("00" + index * 30).slice(-3)
                color: view.faint
                font.family: view.mono
                font.pixelSize: 9
            }
        }

        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer

            RotationAnimation on rotation {
                running: view.open && view.visible
                loops: Animation.Infinite
                from: 0
                to: 360
                duration: 48000
            }

            ShapePath {
                strokeColor: view.faint
                strokeWidth: 1
                fillColor: "transparent"
                strokeStyle: ShapePath.DashLine
                dashPattern: [2, 5]
                PathAngleArc {
                    centerX: dial.width / 2
                    centerY: dial.height / 2
                    radiusX: view.dialR * 0.9
                    radiusY: view.dialR * 0.9
                    startAngle: 0
                    sweepAngle: 360
                }
            }
        }

        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer

            RotationAnimation on rotation {
                running: view.open && view.visible
                loops: Animation.Infinite
                from: 360
                to: 0
                duration: 30000
            }

            ShapePath {
                strokeColor: Qt.alpha(view.accent, 0.55)
                strokeWidth: 2
                fillColor: "transparent"
                capStyle: ShapePath.FlatCap
                PathAngleArc {
                    centerX: dial.width / 2
                    centerY: dial.height / 2
                    radiusX: view.dialR + 9
                    radiusY: view.dialR + 9
                    startAngle: 20
                    sweepAngle: 50
                }
            }

            ShapePath {
                strokeColor: Qt.alpha(view.accent, 0.55)
                strokeWidth: 2
                fillColor: "transparent"
                capStyle: ShapePath.FlatCap
                PathAngleArc {
                    centerX: dial.width / 2
                    centerY: dial.height / 2
                    radiusX: view.dialR + 9
                    radiusY: view.dialR + 9
                    startAngle: 200
                    sweepAngle: 50
                }
            }
        }

        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeColor: view.faint
                strokeWidth: 1
                fillColor: "transparent"
                PathAngleArc {
                    centerX: dial.width / 2
                    centerY: dial.height / 2
                    radiusX: view.dialR * 0.56
                    radiusY: view.dialR * 0.56
                    startAngle: 0
                    sweepAngle: 360
                }
            }

            ShapePath {
                strokeColor: view.hot
                strokeWidth: 2
                fillColor: "transparent"
                capStyle: ShapePath.FlatCap
                PathAngleArc {
                    centerX: dial.width / 2
                    centerY: dial.height / 2
                    radiusX: view.dialR * 0.56
                    radiusY: view.dialR * 0.56
                    startAngle: -90
                    sweepAngle: Math.max(0.5, view.now.getSeconds() * 6)
                }
            }
        }

        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer

            RotationAnimation on rotation {
                running: view.open && view.visible
                loops: Animation.Infinite
                from: 360
                to: 0
                duration: 60000
            }

            ShapePath {
                strokeColor: view.faint
                strokeWidth: 1
                fillColor: "transparent"
                strokeStyle: ShapePath.DashLine
                dashPattern: [8, 6]
                PathAngleArc {
                    centerX: dial.width / 2
                    centerY: dial.height / 2
                    radiusX: view.dialR * 0.51
                    radiusY: view.dialR * 0.51
                    startAngle: 0
                    sweepAngle: 360
                }
            }
        }
    }

    // ── The segments, glowing ─────────────────────────────────────────────
    Item {
        id: segs

        readonly property real box: 2 * (view.segR + view.segW / 2 + 30)
        x: view.cx - box / 2
        y: view.cy - box / 2
        width: box
        height: box

        layer.enabled: true
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: view.hot
            shadowBlur: 0.7
            shadowOpacity: 0.7
            shadowHorizontalOffset: 0
            shadowVerticalOffset: 0
            blurMax: 24
        }

        Repeater {
            model: view.tiles

            Shape {
                id: seg

                required property var modelData
                required property int index
                readonly property bool picked: index === view.current
                readonly property bool waiting: view.armed === modelData.id
                readonly property real grow: Math.max(0, Math.min(1, view.intro * (1 + view.tiles.length * 0.12) - index * 0.12))
                property real pop: picked ? 7 : 0
                readonly property real r: view.segR + pop
                readonly property real from: -90 + index * view.span + view.gapDeg / 2
                readonly property real sweep: Math.max(0.01, (view.span - view.gapDeg) * grow)
                readonly property color fill: waiting ? view.warn : picked ? view.accent : Qt.rgba(0.89, 0.93, 0.95, 0.09)
                readonly property color edge: picked || waiting ? view.ink : view.faint

                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                opacity: waiting ? 0.55 + 0.45 * view.pulse : 1

                Behavior on pop {
                    NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
                }

                ShapePath {
                    strokeColor: seg.fill
                    strokeWidth: view.segW
                    fillColor: "transparent"
                    capStyle: ShapePath.FlatCap
                    PathAngleArc {
                        centerX: segs.width / 2
                        centerY: segs.height / 2
                        radiusX: seg.r
                        radiusY: seg.r
                        startAngle: seg.from
                        sweepAngle: seg.sweep
                    }
                }

                ShapePath {
                    strokeColor: seg.edge
                    strokeWidth: 1
                    fillColor: "transparent"
                    capStyle: ShapePath.FlatCap
                    PathAngleArc {
                        centerX: segs.width / 2
                        centerY: segs.height / 2
                        radiusX: seg.r - (view.segW / 2 + 4)
                        radiusY: seg.r - (view.segW / 2 + 4)
                        startAngle: seg.from
                        sweepAngle: seg.sweep
                    }
                }

                ShapePath {
                    strokeColor: seg.edge
                    strokeWidth: 1
                    fillColor: "transparent"
                    capStyle: ShapePath.FlatCap
                    PathAngleArc {
                        centerX: segs.width / 2
                        centerY: segs.height / 2
                        radiusX: seg.r + (view.segW / 2 + 4)
                        radiusY: seg.r + (view.segW / 2 + 4)
                        startAngle: seg.from
                        sweepAngle: seg.sweep
                    }
                }
            }
        }

        Repeater {
            model: view.tiles

            Column {
                required property var modelData
                required property int index
                readonly property bool picked: index === view.current
                readonly property real a: view.midAngle(index) * Math.PI / 180
                readonly property real r: view.segR + (picked ? 7 : 0)

                x: segs.width / 2 + r * Math.cos(a) - width / 2
                y: segs.height / 2 + r * Math.sin(a) - height / 2
                spacing: 1
                opacity: Math.max(0, Math.min(1, view.intro * (1 + view.tiles.length * 0.12) - index * 0.12))

                Icon {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: parent.modelData.icon
                    font.pixelSize: Math.round(view.segW * 0.42)
                    color: parent.picked ? "#03141c" : view.ink
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: parent.modelData.key
                    color: parent.picked ? "#03141c" : view.dim
                    font.family: view.mono
                    font.pixelSize: 10
                    font.weight: Font.Bold
                }
            }
        }
    }

    // ── The middle ────────────────────────────────────────────────────────
    Column {
        anchors.centerIn: parent
        spacing: 6
        opacity: view.intro

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: "J.A.R.V.I.S."
            color: view.dim
            font.family: view.mono
            font.pixelSize: 12
            font.letterSpacing: 6
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatTime(view.now, "HH:mm")
            color: view.ink
            font.family: view.mono
            font.pixelSize: Math.round(view.dialR * 0.22)
            font.weight: Font.Light
            font.letterSpacing: 2
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: view.tile.label.toUpperCase()
            color: view.hot
            font.family: view.mono
            font.pixelSize: 13
            font.weight: Font.DemiBold
            font.letterSpacing: 4
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: view.armed !== "" ? "PRESS " + view.tile.key + " AGAIN" + (Session.warnings.length > 0 && ["logout", "restart", "shutdown"].includes(view.armed) ? ": ANYWAY" : "") : view.tile.confirm ? "ENTER, THEN AGAIN" : "ENTER TO EXECUTE"
            color: view.armed !== "" ? view.warn : view.dim
            font.family: view.mono
            font.pixelSize: 10
            font.letterSpacing: 2
        }
    }

    // ── The leader line and what it points at ─────────────────────────────
    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        opacity: view.intro

        ShapePath {
            strokeColor: view.hot
            strokeWidth: 1.5
            fillColor: "transparent"
            PathPolyline {
                path: [Qt.point(view.p0x, view.p0y), Qt.point(view.p1x, view.p1y), Qt.point(view.p2x, view.p1y)]
            }
        }
    }

    Rectangle {
        x: view.p0x - 4
        y: view.p0y - 4
        width: 8
        height: 8
        radius: 4
        color: view.hot
        opacity: view.intro
    }

    Rectangle {
        x: view.p1x - 4
        y: view.p1y - 4
        width: 8
        height: 8
        rotation: 45
        color: "transparent"
        border.width: 1.5
        border.color: view.hot
        opacity: view.intro
    }

    Text {
        id: calloutTitle
        x: view.side > 0 ? view.p1x + 36 : view.p1x - 36 - width
        y: view.p1y - height - 5
        text: "[" + view.tile.key + "]  " + view.tile.label.toUpperCase()
        color: view.ink
        opacity: view.lead * view.intro
        font.family: view.mono
        font.pixelSize: 14
        font.weight: Font.DemiBold
        font.letterSpacing: 3
    }

    Text {
        id: calloutCmd
        x: view.side > 0 ? view.p1x + 36 : view.p1x - 36 - width
        y: view.p1y + 6
        text: "$ " + view.tile.cmd
        color: view.dim
        opacity: view.lead * view.intro
        font.family: view.mono
        font.pixelSize: 11
    }

    // ── Along the top ─────────────────────────────────────────────────────
    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        y: view.margin + 4
        spacing: 14
        opacity: view.intro

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: 110
            height: 1
            color: view.faint
        }

        Text {
            text: "POWER  //  SESSION CONTROL"
            color: view.dim
            font.family: view.mono
            font.pixelSize: 11
            font.letterSpacing: 4
        }

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: 110
            height: 1
            color: view.faint
        }
    }

    // ── System diagnostics, top left ──────────────────────────────────────
    HudFrame {
        x: view.margin - (1 - view.intro) * 16
        y: view.margin
        width: view.panelW
        opacity: view.intro
        title: "SYSTEM DIAGNOSTICS"
        ink: view.ink
        line: view.faint

        Column {
            width: parent.width
            spacing: 12

            Repeater {
                model: ["cpu", "mem", "cpuT", "gpuT"].filter(k => !k.endsWith("T") || view.diag(k).value > 0)

                Column {
                    id: row

                    required property string modelData
                    readonly property var d: view.diag(modelData)
                    readonly property int lit: Math.round(Math.max(0, Math.min(100, d.value)) / 100 * 24)
                    width: parent.width
                    spacing: 5

                    Item {
                        width: parent.width
                        height: 14

                        Text {
                            text: row.d.label
                            color: view.dim
                            font.family: view.mono
                            font.pixelSize: 10
                            font.letterSpacing: 2
                        }

                        Text {
                            anchors.right: parent.right
                            text: row.d.text
                            color: row.d.value >= 85 ? view.warn : view.ink
                            font.family: view.mono
                            font.pixelSize: 12
                        }
                    }

                    Row {
                        spacing: 2

                        Repeater {
                            model: 24

                            Rectangle {
                                required property int index
                                width: (row.width - 23 * 2) / 24
                                height: 6
                                color: index < row.lit ? (row.d.value >= 85 ? view.warn : Qt.alpha(view.ink, 0.85)) : view.faint
                            }
                        }
                    }
                }
            }

            Text {
                width: parent.width
                elide: Text.ElideRight
                text: (SysStats.cpuModel || "CPU").toUpperCase() + (SysStats.loadAverage ? "  ·  LOAD " + SysStats.loadAverage.split(" ")[0] : "")
                color: view.faint
                font.family: view.mono
                font.pixelSize: 9
                font.letterSpacing: 1
            }
        }
    }

    // ── The session, top right ────────────────────────────────────────────
    HudFrame {
        x: view.width - view.margin - width + (1 - view.intro) * 16
        y: view.margin
        width: view.panelW
        opacity: view.intro
        title: "SESSION"
        ink: view.ink
        line: view.faint

        Column {
            width: parent.width
            spacing: 8

            Repeater {
                model: ["user", "host", "date", "uptime", "power", "state"]

                Item {
                    required property string modelData
                    width: parent.width
                    height: 16

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: parent.modelData.toUpperCase()
                        color: view.dim
                        font.family: view.mono
                        font.pixelSize: 10
                        font.letterSpacing: 2
                    }

                    Text {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(implicitWidth, parent.width - 90)
                        elide: Text.ElideLeft
                        text: view.session(parent.modelData)
                        color: parent.modelData === "state" && Session.warnings.length > 0 ? view.warn : view.ink
                        font.family: view.mono
                        font.pixelSize: 12
                    }
                }
            }
        }
    }

    // ── The network, bottom left ──────────────────────────────────────────
    HudFrame {
        x: view.margin - (1 - view.intro) * 16
        y: view.height - view.margin - 34 - height
        width: view.panelW
        opacity: view.intro
        title: "NETWORK"
        ink: view.ink
        line: view.faint

        Row {
            spacing: 22

            Item {
                id: radar

                width: 112
                height: 112
                property real sweep: 0

                NumberAnimation on sweep {
                    running: view.open && view.visible
                    loops: Animation.Infinite
                    from: 0
                    to: 360
                    duration: 3200
                }

                Repeater {
                    model: 3

                    Rectangle {
                        required property int index
                        anchors.centerIn: parent
                        width: radar.width * (1 - index * 0.33)
                        height: width
                        radius: width / 2
                        color: "transparent"
                        border.width: 1
                        border.color: view.faint
                    }
                }

                Rectangle {
                    anchors.centerIn: parent
                    width: parent.width
                    height: 1
                    color: view.faint
                }

                Rectangle {
                    anchors.centerIn: parent
                    width: 1
                    height: parent.height
                    color: view.faint
                }

                Canvas {
                    anchors.fill: parent
                    rotation: radar.sweep
                    onPaint: {
                        const c = getContext("2d");
                        c.reset();
                        const r = width / 2;
                        for (let k = 0; k < 24; k++) {
                            c.beginPath();
                            c.moveTo(r, r);
                            c.arc(r, r, r, -(k + 1) * 3 * Math.PI / 180, -k * 3 * Math.PI / 180, false);
                            c.closePath();
                            c.fillStyle = Qt.rgba(0.44, 0.86, 1, 0.3 * (1 - k / 24));
                            c.fill();
                        }
                        c.strokeStyle = "#6fdcff";
                        c.lineWidth = 1.5;
                        c.beginPath();
                        c.moveTo(r, r);
                        c.lineTo(2 * r, r);
                        c.stroke();
                    }
                }

                Repeater {
                    model: [[40, 0.55], [128, 0.8], [215, 0.35], [302, 0.7], [76, 0.24]]

                    Rectangle {
                        required property var modelData
                        readonly property real a: modelData[0] * Math.PI / 180
                        x: radar.width / 2 + modelData[1] * radar.width / 2 * Math.cos(a) - 2.5
                        y: radar.height / 2 + modelData[1] * radar.height / 2 * Math.sin(a) - 2.5
                        width: 5
                        height: 5
                        radius: 2.5
                        color: view.accent
                        opacity: Math.max(0, 1 - ((radar.sweep - modelData[0] + 360) % 360) / 160)
                    }
                }
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4

                Text {
                    text: "DOWN"
                    color: view.dim
                    font.family: view.mono
                    font.pixelSize: 10
                    font.letterSpacing: 2
                }

                Text {
                    text: view.rate(view.down)
                    color: view.ink
                    font.family: view.mono
                    font.pixelSize: 15
                }

                Item {
                    width: 1
                    height: 8
                }

                Text {
                    text: "UP"
                    color: view.dim
                    font.family: view.mono
                    font.pixelSize: 10
                    font.letterSpacing: 2
                }

                Text {
                    text: view.rate(view.up)
                    color: view.ink
                    font.family: view.mono
                    font.pixelSize: 15
                }
            }
        }
    }

    // ── The log, bottom right ─────────────────────────────────────────────
    HudFrame {
        x: view.width - view.margin - width + (1 - view.intro) * 16
        y: view.height - view.margin - 34 - height
        width: view.panelW
        opacity: view.intro
        title: "LOG"
        ink: view.ink
        line: view.faint

        Column {
            width: parent.width
            height: 8 * 16
            spacing: 2

            Repeater {
                model: view.logDone

                Text {
                    required property string modelData
                    width: parent.width
                    elide: Text.ElideRight
                    text: modelData
                    color: modelData.startsWith("!") ? view.warn : view.dim
                    font.family: view.mono
                    font.pixelSize: 11
                }
            }

            Text {
                id: live

                property bool blink: true
                width: parent.width
                elide: Text.ElideRight
                text: view.logLive + (blink ? "█" : " ")
                color: view.logLive.startsWith("!") ? view.warn : view.ink
                font.family: view.mono
                font.pixelSize: 11

                Timer {
                    interval: 530
                    running: view.open && view.visible
                    repeat: true
                    onTriggered: live.blink = !live.blink
                }
            }
        }
    }

    // ── The keys, along the bottom ────────────────────────────────────────
    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        y: view.height - view.margin + 6
        spacing: 18
        opacity: view.intro

        Repeater {
            model: [{ k: "← →", t: "SELECT" }, { k: "ENTER", t: "EXECUTE" }].concat(view.tiles.map(t => ({ k: t.key, t: t.label.toUpperCase() }))).concat([{ k: "ESC", t: "ABORT" }])

            Row {
                required property var modelData
                spacing: 7

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: keyText.implicitWidth + 10
                    height: 18
                    color: "transparent"
                    border.width: 1
                    border.color: view.dim

                    Text {
                        id: keyText
                        anchors.centerIn: parent
                        text: parent.parent.modelData.k
                        color: view.ink
                        font.family: view.mono
                        font.pixelSize: 10
                        font.weight: Font.Bold
                    }
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: parent.modelData.t
                    color: view.dim
                    font.family: view.mono
                    font.pixelSize: 10
                    font.letterSpacing: 2
                }
            }
        }
    }

    // ── Keys ──────────────────────────────────────────────────────────────
    Item {
        id: keys

        focus: view.open

        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) {
                if (view.armed)
                    view.armed = "";
                else
                    view.closeRequested();
            } else if (event.key === Qt.Key_Right || event.key === Qt.Key_Tab || event.key === Qt.Key_Down) {
                view.move(1);
            } else if (event.key === Qt.Key_Left || event.key === Qt.Key_Backtab || event.key === Qt.Key_Up) {
                view.move(-1);
            } else if (event.isAutoRepeat) {
                // a held key isn't a confirm
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                view.activate(view.current);
            } else {
                const i = view.tiles.findIndex(t => t.key === event.text.toUpperCase());
                if (i < 0 || event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))
                    return;
                view.activate(i);
            }
            event.accepted = true;
        }
    }

    // A HUD panel: hairline frame, corner ticks, a spaced title; content `pad` in.
    component HudFrame: Item {
        id: root

        property string title: ""
        property color ink: "#e4eef2"
        property color line: Qt.rgba(0.89, 0.93, 0.95, 0.16)
        property real pad: 16
        property real tick: 12
        default property alias content: holder.data

        implicitWidth: holder.childrenRect.width + 2 * pad
        implicitHeight: heading.height + holder.childrenRect.height + 2 * pad + 10

        Rectangle {
            anchors.fill: parent
            color: Qt.rgba(0.02, 0.04, 0.05, 0.35)
            border.width: 1
            border.color: root.line
        }

        Repeater {
            model: 4

            Item {
                required property int index
                readonly property bool atRight: index % 2 === 1
                readonly property bool atBottom: index >= 2
                x: atRight ? root.width - root.tick : 0
                y: atBottom ? root.height - root.tick : 0
                width: root.tick
                height: root.tick

                Rectangle {
                    y: parent.atBottom ? parent.height - 2 : 0
                    width: parent.width
                    height: 2
                    color: root.ink
                }

                Rectangle {
                    x: parent.atRight ? parent.width - 2 : 0
                    width: 2
                    height: parent.height
                    color: root.ink
                }
            }
        }

        Item {
            id: heading

            x: root.pad
            y: root.pad - 2
            width: root.width - 2 * root.pad
            height: titleText.height + 8

            Rectangle {
                width: 6
                height: 6
                anchors.verticalCenter: titleText.verticalCenter
                rotation: 45
                color: root.ink
            }

            Text {
                id: titleText
                x: 14
                text: root.title
                color: root.ink
                font.family: Theme.monoFont
                font.pixelSize: 11
                font.weight: Font.DemiBold
                font.letterSpacing: 3
            }

            Rectangle {
                anchors.bottom: parent.bottom
                width: parent.width
                height: 1
                color: root.line
            }
        }

        Item {
            id: holder

            x: root.pad
            y: heading.y + heading.height + 10
            width: root.width - 2 * root.pad
        }
    }
}
