import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.common
import qs.services
import qs.widgets

// Pinned picture (services/PinnedPicture.qml) on the Overlay layer, over
// fullscreen games too. Drag moves; scroll or the corner resizes; on hover a
// strip sets opacity, click-through, hide, remove. Click-through takes no
// input: Super+Alt+Shift+I, the game bar or >pin bring it back. Never takes
// the keyboard.
PanelWindow {
    id: root

    required property ShellScreen modelData

    readonly property bool here: PinnedPicture.shown && PinnedPicture.screen === modelData.name
    readonly property var st: PinnedPicture.state
    // place and width, kept on screen
    readonly property real picW: Math.max(120, Math.min(width - 16, st.w ?? 420))
    readonly property real ratio: pic.status === Image.Ready && pic.implicitWidth > 0 ? pic.implicitHeight / pic.implicitWidth : 0.75
    readonly property real picH: Math.min(height - 16, picW * ratio)
    readonly property real homeX: (st.x ?? -1) < 0 ? width - picW - 32 : st.x
    readonly property real homeY: (st.y ?? -1) < 0 ? 80 : st.y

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
        item: PinnedPicture.through ? null : frame
    }
    WlrLayershell.namespace: "auch-pinned-picture"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    Item {
        id: frame

        x: Math.max(0, Math.min(root.width - width, root.homeX))
        y: Math.max(0, Math.min(root.height - height, root.homeY))
        width: root.picW
        height: root.picH

        Image {
            id: pic

            anchors.fill: parent
            source: PinnedPicture.path !== "" ? "file://" + PinnedPicture.path : ""
            fillMode: Image.PreserveAspectFit
            asynchronous: true
            smooth: true
            mipmap: true
            cache: false
            opacity: PinnedPicture.alpha
        }

        // thin edge on hover
        Rectangle {
            anchors.fill: parent
            color: "transparent"
            radius: 6
            border.width: hover.hovered || move.pressed ? 2 : 0
            border.color: Theme.primary
        }

        HoverHandler {
            id: hover
            enabled: !PinnedPicture.through
        }

        // drag moves, scroll resizes
        MouseArea {
            id: move

            property point from
            property point start

            anchors.fill: parent
            enabled: !PinnedPicture.through
            acceptedButtons: Qt.LeftButton
            cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
            onPressed: m => {
                from = mapToItem(null, m.x, m.y);
                start = Qt.point(frame.x, frame.y);
            }
            onPositionChanged: m => {
                if (!pressed)
                    return;
                const p = mapToItem(null, m.x, m.y);
                frame.x = Math.max(0, Math.min(root.width - frame.width, start.x + p.x - from.x));
                frame.y = Math.max(0, Math.min(root.height - frame.height, start.y + p.y - from.y));
            }
            onReleased: {
                PinnedPicture.update({ x: Math.round(frame.x), y: Math.round(frame.y) });
                // back to the saved place
                frame.x = Qt.binding(() => Math.max(0, Math.min(root.width - frame.width, root.homeX)));
                frame.y = Qt.binding(() => Math.max(0, Math.min(root.height - frame.height, root.homeY)));
            }
            onWheel: w => PinnedPicture.update({ w: Math.round(Math.max(120, Math.min(root.width - 16, root.picW + (w.angleDelta.y > 0 ? 40 : -40)))) })
        }

        // corner: drag to resize
        Rectangle {
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: -6
            width: 18
            height: 18
            radius: 9
            visible: hover.hovered || grip.pressed
            color: Theme.primary
            border.width: 3
            border.color: Theme.primaryContent

            MouseArea {
                id: grip

                property real fromX
                property real startW

                anchors.fill: parent
                anchors.margins: -6
                cursorShape: Qt.SizeFDiagCursor
                onPressed: m => {
                    fromX = mapToItem(null, m.x, m.y).x;
                    startW = root.picW;
                }
                onPositionChanged: m => {
                    if (pressed)
                        PinnedPicture.update({ w: Math.round(Math.max(120, Math.min(root.width - frame.x - 8, startW + mapToItem(null, m.x, m.y).x - fromX))) });
                }
            }
        }

        // hover strip: opacity, click-through, hide, remove
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 8
            width: strip.implicitWidth + 12
            height: 36
            radius: 18
            visible: hover.hovered && !move.pressed
            color: Theme.withAlpha(Theme.surfaceContainer, 0.92)
            border.width: 1
            border.color: Theme.islandBorder

            Row {
                id: strip

                anchors.centerIn: parent
                spacing: 2

                BarButton {
                    implicitHeight: 28
                    icon: "\u{F0374}"
                    tooltip: "More see-through"
                    onClicked: PinnedPicture.setAlpha(PinnedPicture.alpha - 0.15)
                }
                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 40
                    horizontalAlignment: Text.AlignHCenter
                    text: Math.round(PinnedPicture.alpha * 100) + "%"
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                }
                BarButton {
                    implicitHeight: 28
                    icon: "\u{F0415}"
                    tooltip: "Less see-through"
                    onClicked: PinnedPicture.setAlpha(PinnedPicture.alpha + 0.15)
                }
                BarButton {
                    implicitHeight: 28
                    icon: "\u{F0CFD}"
                    tooltip: "Clicks pass through it (Super+Alt+Shift+I brings them back)"
                    onClicked: PinnedPicture.toggleThrough()
                }
                BarButton {
                    implicitHeight: 28
                    icon: "\u{F0209}"
                    tooltip: "Hide (Super+Alt+I shows it again)"
                    onClicked: PinnedPicture.toggle()
                }
                BarButton {
                    implicitHeight: 28
                    icon: "\u{F0156}"
                    tooltip: "Take it down"
                    onClicked: PinnedPicture.remove()
                }
            }
        }
    }
}
