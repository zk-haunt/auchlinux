import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.capture
import qs.common
import "cy.js" as C

// The cypher style's chrome (loaded by shell.qml while it's the style): the
// top HUD (CypherBar), the desktop HUD (CypherHud), the panels (CardHost), the
// deck launcher (DeckMenu) and the recording marks (RecHud, below). Menus, OSD
// and popups are the shell's own in this style's tokens.
Scope {
    Variants {
        model: Quickshell.screens

        Scope {
            id: perScreen

            required property ShellScreen modelData

            CypherBar {
                id: bar
                modelData: perScreen.modelData
            }

            CypherHud {
                modelData: perScreen.modelData
            }

            CardHost {
                modelData: perScreen.modelData
                bars: [bar]
            }

            DeckMenu {
                modelData: perScreen.modelData
            }

            RecHud {
                modelData: perScreen.modelData
            }
        }
    }

    // The recording HUD: while anything records (capture/Recorder.qml), red corner
    // brackets and a REC tag with time and STOP (a click stops it). Round an area
    // they sit outside it, out of the video; round a whole screen, near the edges.
    // (no_screen_share would paint the window black in the video, so not used.)
    component RecHud: PanelWindow {
        id: root

        required property ShellScreen modelData

        readonly property var area: Recorder.area
        // this screen's place in the layout
        readonly property var mon: Hyprland.monitorFor(modelData)
        readonly property real sx: mon?.x ?? 0
        readonly property real sy: mon?.y ?? 0
        // recorded here: the area's middle on this screen, the screen named, or
        // (a whole screen, none named) the focused one
        readonly property bool here: {
            if (!Recorder.recording)
                return false;
            if (area) {
                const cx = area.x + area.w / 2, cy = area.y + area.h / 2;
                return cx >= sx && cx < sx + modelData.width && cy >= sy && cy < sy + modelData.height;
            }
            if (Recorder.output !== "")
                return Recorder.output === modelData.name;
            return Quickshell.screens.length === 1 || Hyprland.focusedMonitor?.name === modelData.name;
        }
        // the frame: just outside an area, else a little in from the screen's edges
        // (under the HUD strip at the top)
        readonly property real fx: area ? area.x - sx - 8 : 14
        readonly property real fy: area ? area.y - sy - 8 : C.barHeight + 8
        readonly property real fw: area ? area.w + 16 : modelData.width - 28
        readonly property real fh: area ? area.h + 16 : modelData.height - C.barHeight - 22
        property bool blink: true

        screen: modelData
        visible: here
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        mask: Region {
            item: tag
        }
        WlrLayershell.namespace: "auch-rechud"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        Timer {
            interval: 600
            running: root.visible
            repeat: true
            onTriggered: root.blink = !root.blink
        }

        // the brackets at the frame's corners
        Repeater {
            model: 4

            Item {
                required property int index
                readonly property bool r: index % 2 === 1
                readonly property bool b: index >= 2

                x: r ? root.fx + root.fw - width : root.fx
                y: b ? root.fy + root.fh - height : root.fy
                width: 44
                height: 44

                Rectangle { x: parent.r ? parent.width - 44 : 0; y: parent.b ? parent.height - 3 : 0; width: 44; height: 3; color: C.red }
                Rectangle { x: parent.r ? parent.width - 3 : 0; y: parent.b ? parent.height - 44 : 0; width: 3; height: 44; color: C.red }
            }
        }

        // the tag: above an area's top left if there's room, else inside it
        Item {
            id: tag

            x: Math.max(4, root.fx)
            y: root.area && root.fy - height - 6 > 4 ? root.fy - height - 6 : root.fy + 10
            width: tagRow.implicitWidth + 24
            height: 32

            Rectangle {
                anchors.fill: parent
                color: C.a(C.bg, 0.85)
                border.width: 1
                border.color: C.red
            }

            Row {
                id: tagRow

                anchors.centerIn: parent
                spacing: 10

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 11
                    height: 11
                    radius: 6
                    color: C.red
                    opacity: root.blink ? 1 : 0.15
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "REC  " + Recorder.clock(Recorder.seconds)
                    font.family: C.mono
                    font.pixelSize: 14
                    font.letterSpacing: 2
                    color: C.red
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.area ? root.area.w + "×" + root.area.h : (root.modelData.width + "×" + root.modelData.height)
                    font.family: C.mono
                    font.pixelSize: 11
                    color: C.dim
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "■ STOP"
                    font.family: C.mono
                    font.pixelSize: 13
                    font.letterSpacing: 1
                    color: stopMouse.containsMouse ? C.text : C.cyan

                    MouseArea {
                        id: stopMouse
                        anchors.fill: parent
                        anchors.margins: -6
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Recorder.stop()
                    }
                }
            }
        }
    }
}
