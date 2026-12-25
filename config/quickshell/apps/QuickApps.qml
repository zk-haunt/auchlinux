import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.common
import QtQuick.Shapes
import Quickshell.Widgets
import qs.widgets

// Quick apps (Super+R): the screen dims and blurs, favourite apps as big
// tiles (QuickAppsView below). Esc or a click off the tiles closes.
// Layer "auch-apps" (blurred by hyprland.lua).
PanelWindow {
    id: root

    required property ShellScreen modelData

    readonly property bool open: Bus.card === "apps" && (Quickshell.screens.length === 1 || Hyprland.focusedMonitor?.name === modelData.name)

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
    WlrLayershell.namespace: "auch-apps"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    Rectangle {
        id: shade

        anchors.fill: parent
        color: Theme.withAlpha(Theme.surfaceContainerLowest, 0.5)
        opacity: root.open ? 1 : 0

        Behavior on opacity {
            NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
        }

        MouseArea {
            anchors.fill: parent
            onClicked: Bus.card = ""
        }

        QuickAppsView {
            anchors.centerIn: parent
            open: root.open
            scale: root.open ? 1 : 0.96
            onCloseRequested: Bus.card = ""

            Behavior on scale {
                NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
            }

            // clicks between tiles stay here
            MouseArea {
                anchors.fill: parent
                z: -1
            }
        }
    }

    // A big tile per favourite (icon, name, number), or with Prefs.quickAppsLook
    // "ring" round icons on a ring with a marker toward the pointer.
    //   1-9          open that app    Enter, click  open the selected
    //   Left/Right, Tab  move         Esc           close
    // Apps are desktop entry ids; uninstalled ones are skipped.
    component QuickAppsView: Item {
        id: view

        property bool open: false
        property int current: 0
        // only real pointer movement picks
        property point hoverFrom: Qt.point(NaN, NaN)
        property bool hoverArmed: false

        // edited in Settings > Services
        readonly property var favourites: Prefs.favourites

        // installed ones: { id, name, icon }
        readonly property var apps: {
            AppInfo.generation;
            return favourites.map(id => ({ id: id, entry: DesktopEntries.byId(id) }))
                .filter(a => a.entry)
                .map(a => ({ id: a.id, name: a.entry.name, icon: Quickshell.iconPath(a.entry.icon, "application-x-executable") }));
        }

        readonly property bool ring: Prefs.quickAppsLook === "ring"
        // style shapes: corners, and cypher's outlined tiles and HUD heading
        readonly property bool cypher: Style.current === "cypher"
        // ring radius: room for every icon
        readonly property real radius: Math.max(150, apps.length * 92 / (2 * Math.PI))

        signal closeRequested

        function launch(i) {
            const a = apps[i];
            if (!a)
                return;
            closeRequested();
            Run.desktop(a.id);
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
            current = i;
        }

        function move(by) {
            if (apps.length)
                current = (current + by + apps.length) % apps.length;
        }

        onOpenChanged: {
            if (open) {
                current = 0;
                hoverFrom = Qt.point(NaN, NaN);
                hoverArmed = false;
                keys.forceActiveFocus();
            }
        }

        implicitWidth: Math.max(ring ? ringBox.width : tilesRow.implicitWidth, hintRow.implicitWidth)
        implicitHeight: column.implicitHeight

        Column {
            id: column

            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 26

            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                text: view.cypher ? "// QUICK APPS" : "Quick apps"
                font.family: view.cypher ? "Share Tech Mono" : Theme.font
                font.pixelSize: view.cypher ? 20 : 26
                font.weight: Font.DemiBold
                color: Theme.text
            }

            Row {
                id: tilesRow

                anchors.horizontalCenter: parent.horizontalCenter
                visible: !view.ring
                spacing: 16

                Repeater {
                    model: view.apps

                    Rectangle {
                        id: tile

                        required property var modelData
                        required property int index
                        readonly property bool selected: index === view.current

                        width: 132
                        height: 148
                        radius: Theme.r(30)
                        color: selected ? Theme.withAlpha(Theme.primaryContainer, 0.95) : tileArea.containsMouse ? Theme.withAlpha(Theme.surfaceContainerHigh, 0.95) : Theme.withAlpha(Theme.surfaceContainer, 0.88)
                        border.width: selected ? 2 : 1
                        border.color: selected ? Theme.primary : Theme.tileEdge ? Theme.tileEdgeColor : Theme.islandBorder
                        scale: tileArea.pressed ? 0.96 : selected ? 1.04 : 1

                        Behavior on color {
                            ColorAnimation { duration: Theme.fast }
                        }
                        Behavior on scale {
                            NumberAnimation { duration: Theme.fast; easing.type: Easing.OutCubic }
                        }

                        readonly property color ink: selected ? Theme.primaryContainerContent : Theme.text

                        Column {
                            anchors.centerIn: parent
                            spacing: 14

                            IconImage {
                                anchors.horizontalCenter: parent.horizontalCenter
                                implicitSize: 56
                                source: tile.modelData.icon
                                asynchronous: true
                            }

                            Label {
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: Math.min(implicitWidth, tile.width - 20)
                                text: tile.modelData.name
                                elide: Text.ElideRight
                                font.pixelSize: 14
                                font.weight: Font.DemiBold
                                color: tile.ink
                            }
                        }

                        // its number
                        Rectangle {
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 12
                            visible: tile.index < 9
                            width: 20
                            height: 20
                            radius: Theme.r(6)
                            color: Theme.withAlpha(tile.ink, 0.14)

                            Label {
                                anchors.centerIn: parent
                                text: tile.index + 1
                                font.pixelSize: 10
                                font.weight: Font.Bold
                                color: tile.ink
                            }
                        }

                        MouseArea {
                            id: tileArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: view.hover(tile.index, mapToItem(null, mouseX, mouseY))
                            onPositionChanged: mouse => view.hover(tile.index, mapToItem(null, mouse.x, mouse.y))
                            onClicked: view.launch(tile.index)
                        }
                    }
                }
            }

            // ── the ring ──────────────────────────────────────────────────────
            Item {
                id: ringBox

                readonly property real r: view.radius
                readonly property real step: view.apps.length ? 360 / view.apps.length : 360
                // the track the marker runs on, inside the icons
                readonly property real inner: r - 62

                anchors.horizontalCenter: parent.horizontalCenter
                visible: view.ring
                width: (r + 56) * 2
                height: width

                // nearest app to the pointer's direction (the middle closes)
                MouseArea {
                    id: ringArea

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    function pick(x, y) {
                        const dx = x - width / 2, dy = y - height / 2;
                        if (Math.hypot(dx, dy) < 52 || !view.apps.length)
                            return -1;
                        const a = (Math.atan2(dy, dx) * 180 / Math.PI + 90 + 360 + ringBox.step / 2) % 360;
                        return Math.floor(a / ringBox.step) % view.apps.length;
                    }
                    onPositionChanged: mouse => {
                        const i = pick(mouse.x, mouse.y);
                        if (i >= 0)
                            view.hover(i, mapToItem(null, mouse.x, mouse.y));
                    }
                    onClicked: mouse => {
                        const i = pick(mouse.x, mouse.y);
                        if (i < 0)
                            view.closeRequested();
                        else
                            view.launch(i);
                    }
                }

                // inner track with the marker turned to the selection
                Shape {
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer

                    ShapePath {
                        fillColor: "transparent"
                        strokeColor: Theme.withAlpha(Theme.text, 0.12)
                        strokeWidth: 2
                        PathAngleArc {
                            centerX: ringBox.width / 2
                            centerY: ringBox.height / 2
                            radiusX: ringBox.inner
                            radiusY: ringBox.inner
                            startAngle: 0
                            sweepAngle: 360
                        }
                    }
                }

                Item {
                    anchors.fill: parent
                    visible: view.apps.length > 0
                    rotation: view.current * ringBox.step

                    Behavior on rotation {
                        RotationAnimation { duration: Theme.fast; direction: RotationAnimation.Shortest; easing.type: Easing.OutCubic }
                    }

                    Shape {
                        anchors.fill: parent
                        preferredRendererType: Shape.CurveRenderer

                        ShapePath {
                            fillColor: "transparent"
                            strokeColor: Theme.primary
                            strokeWidth: 5
                            capStyle: view.cypher ? ShapePath.FlatCap : ShapePath.RoundCap
                            PathAngleArc {
                                centerX: ringBox.width / 2
                                centerY: ringBox.height / 2
                                radiusX: ringBox.inner
                                radiusY: ringBox.inner
                                startAngle: -90 - Math.min(16, ringBox.step / 4)
                                sweepAngle: Math.min(32, ringBox.step / 2)
                            }
                        }
                    }
                }

                Repeater {
                    model: view.ring ? view.apps : []

                    Rectangle {
                        id: bubble

                        required property var modelData
                        required property int index
                        readonly property bool selected: index === view.current
                        readonly property real angle: (index * ringBox.step - 90) * Math.PI / 180

                        x: ringBox.width / 2 + Math.cos(angle) * ringBox.r - width / 2
                        y: ringBox.height / 2 + Math.sin(angle) * ringBox.r - height / 2
                        width: 76
                        height: 76
                        radius: Theme.pill(height)
                        color: selected ? Theme.withAlpha(Theme.primaryContainer, 0.95) : Theme.withAlpha(Theme.surfaceContainer, 0.9)
                        border.width: selected ? 2 : 1
                        border.color: selected ? Theme.primary : Theme.tileEdge ? Theme.tileEdgeColor : Theme.islandBorder
                        scale: selected ? 1.12 : 1

                        Behavior on scale {
                            NumberAnimation { duration: Theme.fast; easing.type: Easing.OutCubic }
                        }
                        Behavior on color {
                            ColorAnimation { duration: Theme.fast }
                        }

                        IconImage {
                            anchors.centerIn: parent
                            implicitSize: 42
                            source: bubble.modelData.icon
                            asynchronous: true
                        }

                        // its number
                        Rectangle {
                            visible: bubble.index < 9
                            anchors.right: parent.right
                            anchors.top: parent.top
                            width: 20
                            height: 20
                            radius: Theme.pill(height)
                            color: bubble.selected ? Theme.primary : Theme.withAlpha(Theme.surfaceContainerHigh, 0.95)

                            Label {
                                anchors.centerIn: parent
                                text: bubble.index + 1
                                font.pixelSize: 10
                                font.weight: Font.Bold
                                color: bubble.selected ? Theme.primaryContent : Theme.text
                            }
                        }
                    }
                }

                // middle: x closes; the selected name under it
                Rectangle {
                    anchors.centerIn: parent
                    width: 64
                    height: 64
                    radius: Theme.pill(height)
                    color: middleArea.containsMouse ? Theme.withAlpha(Theme.surfaceContainerHigh, 0.95) : Theme.withAlpha(Theme.surfaceContainer, 0.9)
                    border.width: 1
                    border.color: Theme.islandBorder

                    Icon {
                        anchors.centerIn: parent
                        text: "\u{F0156}"
                        font.pixelSize: 24
                        color: Theme.text
                    }

                    MouseArea {
                        id: middleArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: view.closeRequested()
                    }
                }

                Label {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: parent.height / 2 + 44
                    width: Math.min(implicitWidth, ringBox.r * 1.3)
                    horizontalAlignment: Text.AlignHCenter
                    text: view.apps[view.current]?.name ?? ""
                    elide: Text.ElideRight
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                    color: Theme.text
                }
            }

            Row {
                id: hintRow

                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 12

                Label {
                    id: hint

                    anchors.verticalCenter: parent.verticalCenter
                    text: view.apps.length ? "1\u2013" + Math.min(9, view.apps.length) + " or click to open  ·  ↵ the selected one  ·  esc to cancel" : "None of the quick apps is installed (Settings → Services)"
                    font.pixelSize: 12
                    font.weight: Font.Normal
                    color: Theme.withAlpha(Theme.textMuted, 0.8)
                }

                // tiles or ring
                BarButton {
                    anchors.verticalCenter: parent.verticalCenter
                    implicitHeight: 28
                    icon: view.ring ? "\u{F0570}" : "\u{F0766}"
                    tooltip: view.ring ? "Show them as tiles" : "Show them on a ring"
                    onClicked: Prefs.quickAppsLook = view.ring ? "tiles" : "ring"
                }
            }
        }

        Item {
            id: keys

            focus: view.open

            Keys.onPressed: event => {
                if (event.key === Qt.Key_Escape) {
                    view.closeRequested();
                } else if (event.key === Qt.Key_Right || event.key === Qt.Key_Tab || event.key === Qt.Key_Down) {
                    view.move(1);
                } else if (event.key === Qt.Key_Left || event.key === Qt.Key_Backtab || event.key === Qt.Key_Up) {
                    view.move(-1);
                } else if (event.isAutoRepeat) {
                    // a held key opens one copy
                } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                    view.launch(view.current);
                } else if (event.key >= Qt.Key_1 && event.key <= Qt.Key_9 && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) {
                    view.launch(event.key - Qt.Key_1);
                } else {
                    return;
                }
                event.accepted = true;
            }
        }
    }
}
