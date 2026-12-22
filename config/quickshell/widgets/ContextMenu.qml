import QtQuick
import qs.common

// A right-click menu drawn inside a panel, not a window of its own. Fill the
// parent; popup(x, y, items) opens it; a pick or any other click closes it.
//   items: { text, run, enabled? } or { separator: true }
Item {
    id: root

    property var items: []
    property bool open: false
    property real atX: 0
    property real atY: 0
    property color fill: Theme.surfaceContainerHigh
    property color line: Theme.withAlpha(Theme.text, 0.12)
    property color ink: Theme.text
    property color mutedInk: Theme.textMuted
    property color hoverFill: Theme.primary
    property color hoverInk: Theme.primaryContent
    property real radius: Theme.r(12)
    property real rowRadius: Theme.r(8)
    property string fontFamily: Theme.font

    function popup(x, y, list) {
        root.items = list;
        root.atX = x;
        root.atY = y;
        root.open = true;
    }

    anchors.fill: parent
    z: 1000
    visible: open

    // anywhere else: close, and swallow the click
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onClicked: root.open = false
        onWheel: root.open = false
    }

    Rectangle {

        x: Math.max(4, Math.min(root.atX, root.width - width - 4))
        y: Math.max(4, Math.min(root.atY, root.height - height - 4))
        width: 220
        height: column.implicitHeight + 10
        radius: root.radius
        color: root.fill
        border.width: 1
        border.color: root.line

        Column {
            id: column

            x: 5
            y: 5
            width: parent.width - 10

            Repeater {
                model: root.items

                delegate: Item {
                    id: row

                    required property var modelData
                    readonly property bool separator: modelData.separator === true
                    readonly property bool enabled: !separator && modelData.enabled !== false

                    width: column.width
                    height: separator ? 9 : 32

                    Rectangle {
                        visible: row.separator
                        x: 8
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 16
                        height: 1
                        color: root.line
                    }

                    Rectangle {
                        visible: !row.separator
                        anchors.fill: parent
                        radius: root.rowRadius
                        color: mouse.containsMouse && row.enabled ? root.hoverFill : "transparent"
                    }

                    Text {
                        visible: !row.separator
                        x: 12
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 24
                        text: row.modelData.text ?? ""
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        font.family: root.fontFamily
                        font.pixelSize: 13
                        color: !row.enabled ? root.mutedInk : mouse.containsMouse ? root.hoverInk : root.ink
                    }

                    MouseArea {
                        id: mouse

                        anchors.fill: parent
                        enabled: !row.separator
                        hoverEnabled: true
                        onClicked: {
                            if (!row.enabled)
                                return;
                            root.open = false;
                            row.modelData.run?.();
                        }
                    }
                }
            }
        }
    }
}
