import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Widgets
import Quickshell.Hyprland
import qs.common
import qs.widgets

// Workspaces: the first Prefs.workspaces (4 by default, set in Settings →
// Appearance) always, plus every other workspace that exists on this monitor,
// in number order. Four styles (Prefs.workspaceStyle), none stretching the
// active one:
//   pills    "Numbers" in Settings: numbered discs, the active one a filled
//            accent disc, ones with windows a tinted disc, empty ones just
//            their number (an old "numbers" setting gets these too)
//   dots     no numbers: a big accent dot, smaller tinted ones with windows,
//            rings for empty ones
//   stars    (after elifouts' Space look) a workspace is a star: a faint
//            outline when empty, a filled one with windows, the active one
//            big and glowing; each window past the first a small moon
//            circling it (only the active one's turn)
//   minimo   the dots, with Minimo (the desktop's little character) standing
//            on the active one, hopping over to the next as you change
// With Prefs.workspaceIcons a workspace with windows shows its first app's
// icon instead of its number (tinted to the disc's colours with
// Prefs.workspaceIconTint); empty ones keep their number.
// Click to go there; scroll over the island to step through them.
Island {
    id: root

    required property string monitorName
    readonly property string style: ["dots", "stars", "minimo"].includes(Prefs.workspaceStyle) ? Prefs.workspaceStyle : "pills"
    // where the active one sits along the row, for Minimo's hop
    property real lastX: -1

    readonly property var ids: {
        const s = new Set();
        for (let i = 1; i <= Prefs.workspaces; i++)
            s.add(i);
        for (const ws of Hyprland.workspaces.values) {
            if (ws.id > 0 && (!ws.monitor || ws.monitor.name === root.monitorName))
                s.add(ws.id);
        }
        return Array.from(s).sort((a, b) => a - b);
    }
    readonly property int activeId: Hyprland.workspaces.values.find(w => w.active && w.monitor?.name === root.monitorName)?.id ?? -1

    function switchTo(id) {
        // Not the active one: with workspace_back_and_forth on (hyprland.lua)
        // that would jump back to the previous workspace.
        if (id === root.activeId)
            return;
        Hyprland.dispatch(Hyprland.usingLua ? `hl.dsp.focus({ workspace = ${id} })` : `workspace ${id}`);
    }

    function step(by) {
        const i = ids.indexOf(activeId);
        const next = ids[(Math.max(0, i) - by + ids.length) % ids.length];
        if (next !== undefined)
            switchTo(next);
    }

    spacing: 4

    Repeater {
        model: root.ids

        delegate: Item {
            id: pill

            required property int modelData
            readonly property HyprlandWorkspace ws: Hyprland.workspaces.values.find(w => w.id === modelData) ?? null
            readonly property bool active: modelData === root.activeId
            readonly property bool occupied: ws !== null && ws.toplevels.values.length > 0
            readonly property bool urgent: ws?.urgent ?? false
            // the first app's id, for its icon
            readonly property string appId: {
                const t = ws?.toplevels.values[0];
                return t ? (t.wayland?.appId ?? t.lastIpcObject?.class ?? "") : "";
            }
            readonly property bool showIcon: Prefs.workspaceIcons && root.style === "pills" && appId !== ""
            readonly property int windows: ws?.toplevels.values.length ?? 0
            readonly property bool small: root.style === "dots" || root.style === "minimo"
            readonly property color ink: pill.urgent ? Theme.errorContainerContent
                : pill.active ? Theme.primaryContent
                : pill.occupied ? Theme.secondaryContainerContent : Theme.withAlpha(Theme.textMuted, 0.6)

            width: pill.small ? 16 : root.style === "stars" ? 22 : Theme.itemHeight
            height: Theme.itemHeight

            // Minimo's hop: from where the last active one was to here
            onActiveChanged: if (active && root.style === "minimo") {
                if (root.lastX >= 0 && root.lastX !== pill.x) {
                    hop.from = root.lastX - pill.x;
                    hop.restart();
                }
                root.lastX = pill.x;
            }
            Component.onCompleted: if (active) root.lastX = pill.x

            Rectangle {
                anchors.fill: parent
                visible: root.style === "pills"
                radius: height / 2
                color: pill.urgent ? Theme.errorContainer
                    : pill.active ? Theme.primary
                    : pill.occupied ? Theme.secondaryContainer : "transparent"
                Behavior on color {
                    ColorAnimation { duration: Theme.normal }
                }
            }

            // dots
            Rectangle {
                anchors.centerIn: parent
                visible: pill.small
                width: pill.active ? 12 : pill.occupied || pill.urgent ? 9 : 8
                height: width
                radius: width / 2
                color: pill.urgent ? Theme.error : pill.active ? Theme.primary : pill.occupied ? Theme.secondary : "transparent"
                border.width: pill.active || pill.occupied || pill.urgent ? 0 : 1.5
                border.color: Theme.withAlpha(Theme.textMuted, 0.55)
                Behavior on width {
                    NumberAnimation { duration: Theme.fast; easing.type: Easing.OutCubic }
                }
            }

            // stars: a four-pointed star, its glow, and moons for the windows
            Item {
                anchors.centerIn: parent
                visible: root.style === "stars"
                width: parent.width
                height: parent.height

                Rectangle {
                    anchors.centerIn: parent
                    visible: pill.active
                    width: 22
                    height: 22
                    radius: 11
                    color: Theme.withAlpha(Theme.primary, 0.22)
                }

                Canvas {
                    id: star

                    property real r: pill.active ? 8 : pill.occupied || pill.urgent ? 6 : 4.5
                    readonly property color ink: pill.urgent ? Theme.error : pill.active ? Theme.primary : pill.occupied ? Theme.secondary : Theme.withAlpha(Theme.textMuted, 0.6)
                    readonly property bool filled: pill.active || pill.occupied || pill.urgent

                    anchors.centerIn: parent
                    width: 20
                    height: 20
                    onRChanged: requestPaint()
                    onInkChanged: requestPaint()
                    onFilledChanged: requestPaint()
                    onPaint: {
                        const g = getContext("2d");
                        g.reset();
                        const c = width / 2, r = star.r, w = r * 0.28;
                        g.beginPath();
                        g.moveTo(c, c - r);
                        g.quadraticCurveTo(c + w, c - w, c + r, c);
                        g.quadraticCurveTo(c + w, c + w, c, c + r);
                        g.quadraticCurveTo(c - w, c + w, c - r, c);
                        g.quadraticCurveTo(c - w, c - w, c, c - r);
                        g.closePath();
                        if (star.filled) {
                            g.fillStyle = star.ink;
                            g.fill();
                        } else {
                            g.strokeStyle = star.ink;
                            g.lineWidth = 1.2;
                            g.stroke();
                        }
                    }

                    Behavior on r {
                        NumberAnimation { duration: Theme.fast; easing.type: Easing.OutCubic }
                    }
                }

                // the moons: one per window past the first
                Item {
                    id: orbit

                    anchors.centerIn: parent
                    width: 20
                    height: 20

                    // only with the stars on: hidden, it still redrew the
                    // bar every frame while a workspace had two windows
                    RotationAnimation on rotation {
                        running: root.style === "stars" && pill.active && pill.windows > 1 && root.visible
                        loops: Animation.Infinite
                        from: 0
                        to: 360
                        duration: 9000
                    }

                    Repeater {
                        model: Math.min(4, Math.max(0, pill.windows - 1))

                        Rectangle {
                            required property int index
                            readonly property real a: index / Math.min(4, Math.max(1, pill.windows - 1)) * 2 * Math.PI
                            x: orbit.width / 2 + Math.cos(a) * 9.5 - 1.5
                            y: orbit.height / 2 + Math.sin(a) * 9.5 - 1.5
                            width: 3
                            height: 3
                            radius: 1.5
                            color: pill.active ? Theme.primary : Theme.secondary
                        }
                    }
                }
            }

            // Minimo on the active one: a small ball with two eyes, hopping
            // in from the last one (the arc: across, up and down)
            Item {
                id: minimo

                property real dx: 0
                property real lift: 0

                visible: root.style === "minimo" && pill.active
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.horizontalCenterOffset: dx
                // standing on the dot (8 to 12 px round, in the middle)
                y: Math.round(parent.height / 2 - 6 - height + 2) - lift
                width: 12
                height: 11
                z: 2

                Rectangle {
                    anchors.fill: parent
                    radius: 6
                    color: Theme.text
                }
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 3
                    spacing: 3

                    Repeater {
                        model: 2

                        Rectangle {
                            width: 2
                            height: blink.on ? 1 : 3
                            radius: 1
                            color: Theme.surface
                        }
                    }
                }

                Timer {
                    id: blink
                    property bool on: false
                    interval: on ? 140 : 3200 + Math.random() * 2500
                    running: minimo.visible
                    repeat: true
                    onTriggered: on = !on
                }
            }

            ParallelAnimation {
                id: hop

                property real from: 0

                NumberAnimation { target: minimo; property: "dx"; from: hop.from; to: 0; duration: 420; easing.type: Easing.InOutQuad }
                SequentialAnimation {
                    NumberAnimation { target: minimo; property: "lift"; from: 0; to: 6; duration: 210; easing.type: Easing.OutQuad }
                    NumberAnimation { target: minimo; property: "lift"; to: 0; duration: 210; easing.type: Easing.InQuad }
                }
            }

            Rectangle {
                anchors.fill: parent
                radius: height / 2
                color: mouse.pressed ? Theme.pressLayer : Theme.hoverLayer
                opacity: mouse.containsMouse && !pill.active ? 1 : 0
                Behavior on opacity {
                    NumberAnimation { duration: Theme.fast }
                }
            }

            Label {
                anchors.centerIn: parent
                visible: root.style === "pills" && !pill.showIcon
                text: pill.ws?.name || String(pill.modelData)
                font.weight: pill.active ? Font.Bold : Font.DemiBold
                color: pill.ink
            }

            // the app's icon, in its own colours or tinted to the disc's
            IconImage {
                id: appIcon
                anchors.centerIn: parent
                visible: pill.showIcon && !Prefs.workspaceIconTint
                implicitSize: 15
                asynchronous: true
                source: {
                    AppInfo.generation;
                    return pill.showIcon ? AppInfo.icon(pill.appId) : "";
                }
            }

            MultiEffect {
                anchors.fill: appIcon
                visible: pill.showIcon && Prefs.workspaceIconTint
                source: appIcon
                colorization: 1
                colorizationColor: pill.ink
                brightness: 0.4
            }

            MouseArea {
                id: mouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.switchTo(pill.modelData)
            }
        }
    }

    WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        property real sum: 0
        onWheel: event => {
            sum += event.angleDelta.y;
            if (Math.abs(sum) >= 120) {
                root.step(sum > 0 ? 1 : -1);
                sum = 0;
            }
        }
    }
}
