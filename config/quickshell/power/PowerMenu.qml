import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.UPower
import Quickshell.Wayland
import qs.common
import qs.widgets

// The power menu (Super+Backspace): tiles on a dimmed, blurred screen
// (layer "auch-power"), or the Jarvis HUD (Prefs.powerLook). Esc or a click
// off it closes it; actions are in Session.qml.
PanelWindow {
    id: root

    required property ShellScreen modelData

    readonly property bool open: Bus.card === "power" && (Quickshell.screens.length === 1 || Hyprland.focusedMonitor?.name === modelData.name)
    readonly property bool jarvis: Prefs.powerLook === "jarvis"

    screen: modelData
    visible: open || shade.opacity > 0.01
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.namespace: "auch-power"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    Rectangle {
        id: shade

        anchors.fill: parent
        color: root.jarvis ? Qt.rgba(0.01, 0.02, 0.03, 0.84) : Theme.withAlpha(Theme.surfaceContainerLowest, 0.55)
        opacity: root.open ? 1 : 0

        Behavior on opacity {
            NumberAnimation { duration: Theme.normal; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.emphasized }
        }

        MouseArea {
            anchors.fill: parent
            onClicked: Bus.card = ""
        }

        PowerView {
            anchors.centerIn: parent
            visible: !root.jarvis
            open: root.open && !root.jarvis
            scale: root.open ? 1 : 0.96
            onCloseRequested: Bus.card = ""

            Behavior on scale {
                NumberAnimation { duration: Theme.normal; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.emphasized }
            }

            MouseArea {
                anchors.fill: parent
                z: -1
            }
        }

        Loader {
            anchors.fill: parent
            active: root.jarvis && root.visible
            focus: true

            sourceComponent: JarvisView {
                open: root.open
                onCloseRequested: Bus.card = ""
            }
        }
    }

    // The tiles: a greeting with the uptime, then one tile per action.
    //   ←/→ Tab move  Enter do it  L U O R S that tile  Esc close
    // All but Lock need a second press within 4 s; with packages or downloads
    // underway (Session.warnings) it warns and the second press goes anyway.
    component PowerView: Item {
        id: view

        property bool open: false
        property int current: 0
        // the pointer picks only once it really moves
        property point hoverFrom: Qt.point(NaN, NaN)
        property bool hoverArmed: false
        // the tile waiting for its second press, or ""
        property string armed: ""

        readonly property var tiles: [
            { id: "lock", label: "Lock", key: "L", icon: "\u{F033E}", confirm: false },
            { id: "suspend", label: "Suspend", key: "U", icon: "\u{F0904}", confirm: true },
            { id: "hibernate", label: "Hibernate", key: "H", icon: "\u{F0717}", confirm: true, hidden: !Session.canHibernate },
            { id: "logout", label: "Log out", key: "O", icon: "\u{F0343}", confirm: true },
            { id: "restart", label: "Restart", key: "R", icon: "\u{F0709}", confirm: true },
            { id: "shutdown", label: "Shut down", key: "S", icon: "\u{F0425}", confirm: true }
        ].filter(t => !t.hidden)

        readonly property UPowerDevice battery: UPower.displayDevice

        signal closeRequested

        function greeting() {
            const h = new Date().getHours();
            return h < 5 ? "Good night" : h < 12 ? "Good morning" : h < 17 ? "Good afternoon" : h < 22 ? "Good evening" : "Good night";
        }

        function activate(i) {
            const t = tiles[i];
            if (!t)
                return;
            current = i;
            if (t.confirm && armed !== t.id) {
                armed = t.id;
                disarm.restart();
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

        onOpenChanged: {
            if (open) {
                current = 0;
                armed = "";
                hoverFrom = Qt.point(NaN, NaN);
                hoverArmed = false;
                Session.refresh();
                keys.forceActiveFocus();
            }
        }

        Timer {
            id: disarm
            interval: 4000
            onTriggered: view.armed = ""
        }

        implicitWidth: tilesRow.implicitWidth
        implicitHeight: column.implicitHeight

        Column {
            id: column

            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 28

            // ── Greeting ──────────────────────────────────────────────────
            Column {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 6

                Label {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: view.greeting() + ", " + (Quickshell.env("USER") || "you")
                    font.pixelSize: 30
                    font.weight: Font.DemiBold
                    color: Theme.text
                }

                Label {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: {
                        const parts = ["Up " + Session.uptimeText()];
                        if (view.battery?.isPresent)
                            parts.push(Math.round(view.battery.percentage * 100) + "% battery" + (UPower.onBattery ? "" : ", plugged in"));
                        return parts.join("  ·  ");
                    }
                    font.pixelSize: 13
                    font.weight: Font.Normal
                    color: Theme.textMuted
                }
            }

            // ── What leaving would cut short ──────────────────────────────
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: Session.warnings.length > 0
                width: Math.min(560, warnColumn.implicitWidth + 40)
                height: warnColumn.implicitHeight + 20
                radius: Theme.box(18)
                color: Theme.withAlpha(Theme.error, 0.16)
                border.width: 1
                border.color: Theme.withAlpha(Theme.error, 0.5)

                Column {
                    id: warnColumn
                    anchors.centerIn: parent
                    spacing: 4

                    Repeater {
                        model: Session.warnings

                        Row {
                            required property var modelData
                            spacing: 8

                            Icon {
                                anchors.verticalCenter: parent.verticalCenter
                                text: modelData.kind === "packages" ? "\u{F03D3}" : "\u{F01DA}"
                                font.pixelSize: 15
                                color: Theme.error
                            }

                            Label {
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.min(implicitWidth, 480)
                                text: modelData.text
                                wrapMode: Text.WordWrap
                                font.pixelSize: 12
                            }
                        }
                    }
                }
            }

            // ── Tiles ─────────────────────────────────────────────────────
            Row {
                id: tilesRow

                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 16

                Repeater {
                    model: view.tiles

                    Rectangle {
                        id: tile

                        required property var modelData
                        required property int index
                        readonly property bool selected: index === view.current
                        readonly property bool isArmed: view.armed === modelData.id

                        width: 132
                        height: 148
                        radius: Theme.box(30)
                        color: isArmed ? Theme.errorContainer : selected ? Theme.primary : tileArea.containsMouse ? Theme.withAlpha(Theme.surfaceContainerHigh, 0.95) : Theme.withAlpha(Theme.surfaceContainer, 0.88)
                        border.width: 1
                        border.color: Theme.islandBorder
                        scale: tileArea.pressed ? 0.96 : 1

                        Behavior on color {
                            ColorAnimation { duration: Theme.fast }
                        }
                        Behavior on scale {
                            NumberAnimation { duration: Theme.fast }
                        }

                        readonly property color ink: isArmed ? Theme.errorContainerContent : selected ? Theme.primaryContent : Theme.text

                        Column {
                            anchors.centerIn: parent
                            spacing: 12

                            Icon {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: tile.modelData.icon
                                font.pixelSize: 40
                                color: tile.ink
                            }

                            Label {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: tile.isArmed ? (Session.warnings.length > 0 && ["logout", "restart", "shutdown"].includes(tile.modelData.id) ? "Anyway?" : "Press again") : tile.modelData.label
                                font.pixelSize: 14
                                font.weight: Font.DemiBold
                                color: tile.ink
                            }
                        }

                        Rectangle {
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 12
                            width: 20
                            height: 20
                            radius: Theme.box(6)
                            color: Theme.withAlpha(tile.ink, 0.14)

                            Label {
                                anchors.centerIn: parent
                                text: tile.modelData.key
                                font.pixelSize: 10
                                font.weight: Font.Bold
                                color: tile.ink
                            }
                        }

                        // the 4 s to press again
                        Rectangle {
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 14
                            anchors.horizontalCenter: parent.horizontalCenter
                            height: 3
                            radius: 1.5
                            color: tile.ink
                            opacity: 0.6
                            visible: tile.isArmed
                            width: 0

                            NumberAnimation on width {
                                running: tile.isArmed
                                from: 72
                                to: 0
                                duration: 4000
                            }
                        }

                        MouseArea {
                            id: tileArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: view.hover(tile.index, mapToItem(null, mouseX, mouseY))
                            onPositionChanged: mouse => view.hover(tile.index, mapToItem(null, mouse.x, mouse.y))
                            onClicked: view.activate(tile.index)
                            // a double-click's second half isn't a confirm
                            onDoubleClicked: {}
                        }
                    }
                }
            }

            // ── Small print ───────────────────────────────────────────────
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 18

                // restart into the firmware setup, after a confirm
                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: Session.canFirmware
                    text: view.armed === "firmware" ? "Click again to restart into UEFI setup" : "Restart into UEFI setup"
                    font.pixelSize: 12
                    font.weight: Font.Normal
                    color: view.armed === "firmware" ? Theme.error : firmwareArea.containsMouse ? Theme.text : Theme.textMuted

                    MouseArea {
                        id: firmwareArea
                        anchors.fill: parent
                        anchors.margins: -6
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onDoubleClicked: {}
                        onClicked: {
                            if (view.armed === "firmware") {
                                view.armed = "";
                                view.closeRequested();
                                Session.run("firmware", true);
                            } else {
                                view.armed = "firmware";
                                disarm.restart();
                            }
                        }
                    }
                }

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "esc to cancel"
                    font.pixelSize: 12
                    font.weight: Font.Normal
                    color: Theme.withAlpha(Theme.textMuted, 0.7)
                }
            }
        }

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
    }
}
