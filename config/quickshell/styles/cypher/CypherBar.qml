import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Hyprland
import Quickshell.Networking
import Quickshell.Services.SystemTray
import Quickshell.Wayland
import qs.bar
import qs.common
import qs.services
import qs.widgets
import "cy.js" as C

// The cypher top: no bar, a HUD over the wallpaper (a faint shade behind).
//   left    level badge (workspace number; click: the deck) and the machine as
//           game bars: CPU heat line, load as health, RAM cells, battery or disk
//           as stamina; a click opens the diagnostics
//   middle  workspaces as RAM cells on a red line (the red end cell is the
//           scratchpad, Super+minus); a click goes there
//   right   tray, messages, Wi-Fi, sound, controls, time and date (calendar)
PanelWindow {
    id: root

    required property ShellScreen modelData

    readonly property var ids: {
        const s = new Set();
        for (let i = 1; i <= Prefs.workspaces; i++)
            s.add(i);
        for (const ws of Hyprland.workspaces.values) {
            if (ws.id > 0 && (!ws.monitor || ws.monitor.name === root.modelData.name))
                s.add(ws.id);
        }
        return Array.from(s).sort((a, b) => a - b);
    }
    readonly property int activeId: Hyprland.workspaces.values.find(w => w.active && w.monitor?.name === root.modelData.name)?.id ?? -1
    readonly property int usedCount: ids.filter(id => Hyprland.workspaces.values.some(w => w.id === id && (w.toplevels?.values?.length ?? 0) > 0)).length
    readonly property bool stashFull: Hyprland.workspaces.values.some(w => w.name === "special:magic" && (w.toplevels?.values?.length ?? 0) > 0)
    readonly property var wifiNetwork: {
        const dev = Networking.devices.values.find(d => d.type === DeviceType.Wifi && d.connected);
        return dev ? (dev.networks.values.find(n => n.connected) ?? null) : null;
    }
    // the stamina bar: the battery, or the free disk
    readonly property real stamina: (Battery.present ? Battery.percent : 100 - SysStats.diskPercent) / 100
    readonly property bool staminaLow: Battery.present && Battery.percent <= 15 && !Battery.charging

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

    function gb(v) {
        return Number(v || 0).toFixed(1);
    }

    screen: modelData
    anchors {
        top: true
        left: true
        right: true
    }
    implicitHeight: C.barHeight
    exclusiveZone: C.barHeight
    color: "transparent"
    WlrLayershell.namespace: "auch-statusbar"
    WlrLayershell.layer: WlrLayer.Top

    SystemClock {
        id: time
        precision: Prefs.clockSeconds ? SystemClock.Seconds : SystemClock.Minutes
    }

    // the shade: under Hyprland's blur cut-off, so it stays a shade
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0; color: C.a(C.bg, 0.18) }
            GradientStop { position: 1; color: "transparent" }
        }
    }

    component Mono: Text {
        font.family: C.mono
        font.pixelSize: 13
        color: C.dim
    }

    // a bar with a slanted right end: the track, and `frac` of it filled
    component Slant: Item {
        id: sl

        property real frac: 0
        property color ink: C.red
        property real slant: height

        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                fillColor: C.a(sl.ink, 0.14)
                strokeColor: C.a(sl.ink, 0.35)
                strokeWidth: 1
                startX: 0.5
                startY: 0.5
                PathLine { x: sl.width - 0.5; y: 0.5 }
                PathLine { x: sl.width - sl.slant; y: sl.height - 0.5 }
                PathLine { x: 0.5; y: sl.height - 0.5 }
                PathLine { x: 0.5; y: 0.5 }
            }
        }

        Item {
            width: sl.width * Math.max(0.02, Math.min(1, sl.frac))
            height: sl.height
            clip: true

            Behavior on width {
                NumberAnimation { duration: 450; easing.type: Easing.OutCubic }
            }

            Shape {
                width: sl.width
                height: sl.height
                preferredRendererType: Shape.CurveRenderer

                ShapePath {
                    fillColor: sl.ink
                    strokeColor: "transparent"
                    startX: 0
                    startY: 0
                    PathLine { x: sl.width; y: 0 }
                    PathLine { x: sl.width - sl.slant; y: sl.height }
                    PathLine { x: 0; y: sl.height }
                    PathLine { x: 0; y: 0 }
                }
            }

            // the bright edge where the fill ends
            Rectangle {
                anchors.right: parent.right
                width: 2
                height: parent.height
                color: Qt.lighter(sl.ink, 1.6)
            }
        }
    }

    // a glyph that lights when hovered or its panel is open
    component Glyph: Item {
        id: g

        property string glyph
        property bool lit: false
        property color ink: C.text
        signal clicked

        width: 24
        height: 30

        Icon {
            anchors.centerIn: parent
            text: g.glyph
            font.pixelSize: 18
            color: g.lit || gMouse.containsMouse ? C.cyan : g.ink
        }

        MouseArea {
            id: gMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: g.clicked()
        }
    }

    // ── Left: the level badge and the game bars ───────────────────────────
    Item {
        id: badge

        x: 16
        y: (C.barHeight - height) / 2
        width: 46
        height: 46

        CypherShape {
            anchors.fill: parent
            cut: 11
            fill: badgeMouse.containsMouse || root.showing("launcher") ? C.a(C.cyan, 0.25) : C.a(C.bg, 0.6)
            stroke: C.cyan
            strokeWidth: 1.5
        }

        Mono {
            x: 13
            y: 3
            text: "LV"
            font.pixelSize: 9
            color: C.a(C.cyan, 0.8)
        }

        GlowText {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: 4
            text: String(Math.max(0, root.activeId))
            font.pixelSize: 26
            color: C.cyan
            glow: 0.6
        }

        MouseArea {
            id: badgeMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: Bus.toggleCard("launcher")
        }
    }

    Item {
        id: stats

        readonly property real barW: 320

        x: badge.x + badge.width + 12
        y: (C.barHeight - height) / 2
        width: barW + 90
        height: 46

        // the CPU's heat: a thin cyan line
        Rectangle {
            visible: SysStats.cpuTemp > 0
            y: 0
            width: stats.barW - 12
            height: 3
            color: C.a(C.cyan, 0.12)

            Rectangle {
                width: parent.width * Math.max(0.02, Math.min(1, SysStats.cpuTemp / 100))
                height: parent.height
                color: SysStats.cpuTemp >= 85 ? C.yellow : C.cyan

                Behavior on width {
                    NumberAnimation { duration: 450; easing.type: Easing.OutCubic }
                }
            }
        }

        // health: the CPU's load
        Slant {
            id: health
            y: 6
            width: stats.barW
            height: 15
            slant: 10
            frac: SysStats.cpu / 100
            ink: C.red
        }

        // RAM: cells
        Row {
            id: ram

            y: 25
            spacing: 3

            Repeater {
                model: 16

                Shape {
                    id: ramCell

                    required property int index
                    readonly property bool lit: index < Math.round(SysStats.memPercent / 100 * 16)

                    width: 11
                    height: 10
                    preferredRendererType: Shape.CurveRenderer

                    ShapePath {
                        fillColor: ramCell.lit ? C.cyan : C.a(C.cyan, 0.14)
                        strokeColor: "transparent"
                        startX: 3
                        startY: 0
                        PathLine { x: 11; y: 0 }
                        PathLine { x: 8; y: 10 }
                        PathLine { x: 0; y: 10 }
                        PathLine { x: 3; y: 0 }
                    }
                }
            }
        }

        Text {
            anchors.left: ram.right
            anchors.leftMargin: 10
            anchors.verticalCenter: ram.verticalCenter
            text: root.gb(SysStats.memUsed) + " / " + root.gb(SysStats.memTotal) + " GB"
            font.family: C.font
            font.pixelSize: 15
            font.weight: Font.Bold
            color: C.cyan
        }

        // stamina: the battery, or the disk
        Slant {
            y: 39
            width: stats.barW
            height: 6
            slant: 6
            frac: root.stamina
            ink: root.staminaLow ? C.red : C.green
        }

        // the numbers on the right: the load big, the stamina under it
        Mono {
            x: stats.barW + 12
            y: -2
            text: "CPU"
            font.pixelSize: 10
            color: C.a(C.red, 0.8)
        }

        GlowText {
            x: stats.barW + 12
            y: 6
            text: SysStats.cpu + "%"
            font.pixelSize: 28
            lineHeight: 0.8
            color: SysStats.cpu >= 85 ? C.yellow : C.red
            glow: 0.55
        }

        Mono {
            x: stats.barW + 12
            y: 35
            text: Battery.present ? (Battery.charging ? "CHG " : "BAT ") + Battery.percent + "%" : "DSK " + (100 - SysStats.diskPercent) + "%"
            font.pixelSize: 11
            color: root.staminaLow ? C.red : C.green
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.toggle("system")
        }
    }

    // ── Middle: the RAM cells on their line ───────────────────────────────
    Item {
        id: middle

        // how wide each wing (the text and its line) is: narrower on a small
        // screen, so the middle keeps clear of the left and right
        readonly property real wing: Math.max(0, Math.min(230, root.width / 2 - cells.width / 2 - stats.x - stats.width - 24))

        anchors.horizontalCenter: parent.horizontalCenter
        y: 0
        width: cells.width + 2 * wing
        height: C.barHeight

        Mono {
            visible: middle.wing >= 130
            x: 2
            y: 12
            text: "cyberdeck RAM:"
            font.pixelSize: 14
            color: C.a(C.red, 0.85)
        }

        Rectangle {
            x: 0
            y: 33
            width: Math.max(0, middle.wing - 10)
            height: 2
            color: C.a(C.red, 0.75)
        }

        Mono {
            visible: middle.wing >= 130
            x: middle.width - middle.wing + 10
            y: 12
            text: root.usedCount + "/" + root.ids.length + "  " + Qt.formatDate(Timeworld.shown(time.date), "ddd dd MMM")
            font.pixelSize: 14
            color: C.a(C.red, 0.85)
        }

        Rectangle {
            x: middle.width - middle.wing + 10
            y: 33
            width: Math.max(0, middle.wing - 10)
            height: 2
            color: C.a(C.red, 0.75)
        }

        Row {
            id: cells

            anchors.horizontalCenter: parent.horizontalCenter
            y: 4
            spacing: 4

            Repeater {
                model: root.ids

                Item {
                    id: cell

                    required property int modelData
                    readonly property bool here: modelData === root.activeId
                    readonly property bool used: Hyprland.workspaces.values.some(w => w.id === modelData && (w.toplevels?.values?.length ?? 0) > 0)

                    width: 18
                    height: C.barHeight - 10

                    CellShape {
                        anchors.fill: parent
                        fill: cell.here ? C.cyan : cell.used ? C.a(C.cyan, 0.3) : C.a(C.cyanDim, 0.45)
                        stroke: cell.here ? C.cyan : cell.used ? C.a(C.cyan, 0.75) : C.a(C.cyan, 0.3)
                    }

                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -2
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Hyprland.dispatch(Hyprland.usingLua ? `hl.dsp.focus({ workspace = ${cell.modelData} })` : `workspace ${cell.modelData}`)
                    }
                }
            }

            // the scratchpad (Super+minus): red, filled while it holds windows
            Item {
                width: 18
                height: C.barHeight - 10

                CellShape {
                    anchors.fill: parent
                    fill: root.stashFull ? C.a(C.red, 0.45) : "transparent"
                    stroke: C.red
                }

                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -2
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Hyprland.dispatch(Hyprland.usingLua ? `hl.dsp.workspace.toggle_special("magic")` : `togglespecialworkspace magic`)
                }
            }
        }
    }

    // a workspace cell: tall, its left edge stepping in two thirds down, the
    // foot's right corner cut
    component CellShape: Shape {
        id: cs

        property color fill
        property color stroke

        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            fillColor: cs.fill
            strokeColor: cs.stroke
            strokeWidth: 1
            joinStyle: ShapePath.MiterJoin
            startX: 0.5
            startY: 0.5
            PathLine { x: cs.width - 0.5; y: 0.5 }
            PathLine { x: cs.width - 0.5; y: cs.height - 6 }
            PathLine { x: cs.width - 6; y: cs.height - 0.5 }
            PathLine { x: 5; y: cs.height - 0.5 }
            PathLine { x: 5; y: cs.height * 0.66 }
            PathLine { x: 0.5; y: cs.height * 0.58 }
            PathLine { x: 0.5; y: 0.5 }
        }
    }

    // ── Right: the tray, the messages, the switches and the time ─────────
    Row {
        id: right

        anchors.right: parent.right
        anchors.rightMargin: 18
        anchors.verticalCenter: parent.verticalCenter
        height: 42
        spacing: 14

        // a phone plugged in or paired (Settings → Appearance → Phone in the tray)
        PhoneTray {
            anchors.verticalCenter: parent.verticalCenter
            size: 24
            ink: C.text
            hoverFill: Theme.withAlpha(C.text, 0.1)
        }

        Row {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8
            visible: SystemTray.items.values.length > 0

            Repeater {
                model: SystemTray.items.values

                TrayIcon {
                    shown: BarItems.trayPinned(modelData.id)
                    tint: Prefs.trayTint ? C.text : "transparent"
                    onPinToggled: BarItems.trayToggle(modelData.id)
                }
            }
        }

        // the icons kept off the bar: an arrow to the tray panel, while
        // there are any (CardHost's "tray")
        Glyph {
            anchors.verticalCenter: parent.verticalCenter
            visible: SystemTray.items.values.some(i => !BarItems.trayPinned(i.id))
            glyph: root.showing("tray") ? "\u{F0143}" : "\u{F0140}"
            ink: C.a(C.cyan, 0.85)
            lit: root.showing("tray")
            onClicked: root.toggle("tray")
        }

        Mono {
            anchors.verticalCenter: parent.verticalCenter
            text: "//"
            color: C.red
        }

        // the messages
        Item {
            width: msgRow.implicitWidth
            height: 30
            anchors.verticalCenter: parent.verticalCenter

            Row {
                id: msgRow
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6

                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Notifs.dnd ? "\u{F009B}" : "\u{F009A}"
                    font.pixelSize: 18
                    color: root.showing("notifications") || msgMouse.containsMouse ? C.cyan : Notifs.count > 0 ? C.red : C.text
                }
                Mono {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "MSG " + Notifs.count
                    color: Notifs.count > 0 ? C.red : C.dim
                }
            }

            MouseArea {
                id: msgMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.toggle("notifications")
            }
        }

        Glyph {
            anchors.verticalCenter: parent.verticalCenter
            glyph: Toggles.wifi ? "\u{F05A9}" : "\u{F05AA}"
            ink: root.wifiNetwork ? C.text : C.dim
            lit: root.showing("wifi")
            onClicked: root.toggle("wifi")
        }

        Glyph {
            anchors.verticalCenter: parent.verticalCenter
            glyph: Audio.muted ? "\u{F075F}" : "\u{F057E}"
            ink: Audio.muted ? C.red : C.text
            lit: root.showing("mixer")
            onClicked: root.toggle("mixer")
        }

        Glyph {
            anchors.verticalCenter: parent.verticalCenter
            glyph: "\u{F0493}"
            lit: root.showing("controls")
            onClicked: root.toggle("controls")
        }

        // the time, the date under it
        Item {
            width: clock.width + 14
            height: 42
            anchors.verticalCenter: parent.verticalCenter

            Rectangle {
                anchors.left: parent.left
                y: 4
                width: 3
                height: 34
                color: root.showing("calendar") || clockMouse.containsMouse ? C.cyan : C.red
            }

            Column {
                id: clock

                x: 12
                anchors.verticalCenter: parent.verticalCenter
                spacing: -4

                // the time decodes into place as it changes (not with the
                // seconds on: it would never be still)
                CipherText {
                    id: timeCode
                    visible: false
                    onShow: false
                    plain: Prefs.clockSeconds ? "" : Qt.formatTime(Timeworld.shown(time.date), Prefs.clock24h ? "HH:mm" : "h:mm")
                }

                GlowText {
                    text: Prefs.clockSeconds ? Qt.formatTime(Timeworld.shown(time.date), (Prefs.clock24h ? "HH:mm" : "h:mm") + ":ss") : timeCode.shownText
                    font.pixelSize: 27
                    color: C.text
                    glow: 0.35
                }
                Mono {
                    text: Qt.formatDate(Timeworld.shown(time.date), "ddd dd MMM").toUpperCase()
                    font.pixelSize: 11
                    font.letterSpacing: 2
                    color: C.red
                }
            }

            MouseArea {
                id: clockMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.toggle("calendar")
            }
        }
    }
}
