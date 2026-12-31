import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.SystemTray
import Quickshell.Wayland
import qs.bar
import qs.common
import qs.services
import qs.widgets
import "nd.js" as N

// The pacman status bar: 32 px on top, solid black (white in light mode).
//   left    time and date in dot-matrix type (a click: the calendar)
//   middle  workspaces as dots (filled: this one, ring: has windows)
//   right   tray (Settings → Appearance → Tray), red REC while recording, the
//           bell (red dot unread), Wi-Fi and battery (quick settings)
PanelWindow {
    id: root

    required property ShellScreen modelData

    readonly property var c: N.palette(Theme.dark)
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

    screen: modelData
    anchors {
        top: true
        left: true
        right: true
    }
    implicitHeight: N.statusHeight
    exclusiveZone: N.statusHeight
    color: Theme.withAlpha(c.bg, 0.96)
    WlrLayershell.namespace: "auch-statusbar"
    WlrLayershell.layer: WlrLayer.Top

    // ── The time and date ─────────────────────────────────────────────────
    Item {
        id: clockItem

        x: 12
        height: parent.height
        width: clockRow.implicitWidth + 16

        Rectangle {
            anchors.fill: parent
            anchors.topMargin: 4
            anchors.bottomMargin: 4
            radius: 12
            color: root.showing("calendar") ? root.c.raised : clockMouse.containsMouse ? Theme.withAlpha(root.c.text, 0.06) : "transparent"
        }

        Row {
            id: clockRow

            anchors.centerIn: parent
            spacing: 10

            DotText {
                anchors.verticalCenter: parent.verticalCenter
                text: Qt.formatTime(Timeworld.shown(time.date), (Prefs.clock24h ? "HH:mm" : "h:mm") + (Prefs.clockSeconds ? ":ss" : ""))
                size: 19
                color: root.c.text
            }

            // The date in the same dots, a little smaller.
            DotText {
                anchors.verticalCenter: parent.verticalCenter
                text: Qt.formatDate(Timeworld.shown(time.date), "ddd d MMM").toUpperCase()
                size: 16
                weight: 900
                color: root.c.text
            }
        }

        MouseArea {
            id: clockMouse

            anchors.fill: parent
            hoverEnabled: true
            onClicked: root.toggle("calendar")
        }
    }

    SystemClock {
        id: time
        precision: Prefs.clockSeconds ? SystemClock.Seconds : SystemClock.Minutes
    }

    // ── The workspaces ────────────────────────────────────────────────────
    Row {
        anchors.centerIn: parent
        spacing: 10

        Repeater {
            model: root.ids

            Item {
                id: wsDot

                required property int modelData
                readonly property bool active: modelData === root.activeId
                readonly property bool used: Hyprland.workspaces.values.some(w => w.id === modelData && (w.toplevels?.values?.length ?? 0) > 0)

                width: 14
                height: N.statusHeight

                Rectangle {
                    anchors.centerIn: parent
                    width: wsDot.active ? 10 : wsDot.used ? 9 : 5
                    height: width
                    radius: width / 2
                    color: wsDot.active ? root.c.text : "transparent"
                    border.width: wsDot.active ? 0 : wsDot.used ? 1.5 : 0
                    border.color: root.c.text
                    Rectangle {
                        anchors.fill: parent
                        radius: parent.radius
                        visible: !wsDot.active && !wsDot.used
                        color: root.c.muted
                    }
                    Behavior on width {
                        NumberAnimation { duration: 150 }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (!wsDot.active)
                            Hyprland.dispatch(Hyprland.usingLua ? `hl.dsp.focus({ workspace = ${wsDot.modelData} })` : `workspace ${wsDot.modelData}`);
                    }
                }
            }
        }
    }

    // ── The right side ────────────────────────────────────────────────────
    Row {
        anchors.right: parent.right
        anchors.rightMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        spacing: 10

        // Your own items (Settings → Appearance), in Nothing's type.
        OwnItems {
            anchors.verticalCenter: parent.verticalCenter
            size: 12
            pillHeight: 22
            fill: root.c.raised
            ink: root.c.text
            warn: N.red
            fontFamily: "Space Grotesk"
        }

        // An app on the microphone, the camera or the screen: Nothing's red.
        PrivacyIndicator {
            anchors.verticalCenter: parent.verticalCenter
            accent: N.red
            size: 13
            implicitHeight: 22
            fill: root.c.raised
        }

        // a phone plugged in or paired (Settings → Appearance → Phone in the tray)
        PhoneTray {
            anchors.verticalCenter: parent.verticalCenter
            size: 24
            ink: root.c.text
            hoverFill: Theme.withAlpha(root.c.text, 0.06)
        }

        Row {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2
            visible: SystemTray.items.values.length > 0

            // the icons kept off the bar (Ctrl+click moves one back)
            Item {
                visible: BarItems.trayHidden > 0
                width: 24
                height: 24
                anchors.verticalCenter: parent.verticalCenter

                Rectangle {
                    anchors.fill: parent
                    radius: 12
                    color: root.showing("tray") ? root.c.raised : moreMouse.containsMouse ? Theme.withAlpha(root.c.text, 0.06) : "transparent"
                }

                PhosphorIcon {
                    anchors.centerIn: parent
                    name: "caret_left"
                    rotation: -90
                    size: 14
                    color: root.c.text
                }

                MouseArea {
                    id: moreMouse

                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: root.toggle("tray")
                }
            }

            Repeater {
                model: SystemTray.items.values

                TrayIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    shown: BarItems.trayPinned(modelData.id)
                    tint: Prefs.trayTint ? root.c.text : "transparent"
                    onPinToggled: BarItems.trayToggle(modelData.id)
                }
            }
        }

        // Recording: Nothing's red.
        Row {
            visible: Toggles.recording
            anchors.verticalCenter: parent.verticalCenter
            spacing: 5

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 8
                height: 8
                radius: 4
                color: N.red
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "REC"
                font.family: "Space Grotesk"
                font.pixelSize: 11
                font.weight: Font.Bold
                font.letterSpacing: 1.5
                color: N.red
            }
        }

        Item {
            width: 28
            height: 28
            anchors.verticalCenter: parent.verticalCenter

            Rectangle {
                anchors.fill: parent
                radius: 14
                color: root.showing("notifications") ? root.c.raised : bellMouse.containsMouse ? Theme.withAlpha(root.c.text, 0.06) : "transparent"
            }

            PhosphorIcon {
                anchors.centerIn: parent
                name: Notifs.dnd ? "bell_slash" : "bell"
                size: 16
                color: root.c.text
            }

            Rectangle {
                visible: Notifs.count > 0
                x: parent.width - width - 5
                y: 5
                width: 6
                height: 6
                radius: 3
                color: N.red
            }

            MouseArea {
                id: bellMouse

                anchors.fill: parent
                hoverEnabled: true
                onClicked: root.toggle("notifications")
            }
        }

        Item {
            width: statusRow.implicitWidth + 18
            height: 26
            anchors.verticalCenter: parent.verticalCenter

            Rectangle {
                anchors.fill: parent
                radius: 13
                color: root.showing("controls") ? root.c.on : statusMouse.containsMouse ? Theme.withAlpha(root.c.text, 0.06) : "transparent"
                border.width: root.showing("controls") ? 0 : 1
                border.color: root.c.line
            }

            Row {
                id: statusRow

                anchors.centerIn: parent
                spacing: 7

                readonly property color ink: root.showing("controls") ? root.c.onInk : root.c.text

                PhosphorIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    name: Toggles.airplane ? "airplane_tilt" : Toggles.wifi ? "wifi_high" : "wifi_slash"
                    size: 15
                    color: statusRow.ink
                }

                DotText {
                    visible: Battery.present
                    anchors.verticalCenter: parent.verticalCenter
                    text: Battery.percent + (Battery.charging ? "+" : "%")
                    size: 14
                    color: Battery.percent <= 15 && !Battery.charging ? N.red : statusRow.ink
                }
            }

            MouseArea {
                id: statusMouse

                anchors.fill: parent
                hoverEnabled: true
                onClicked: root.toggle("controls")
            }
        }
    }
}
