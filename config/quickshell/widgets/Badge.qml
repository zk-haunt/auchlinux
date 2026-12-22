import QtQuick
import qs.common

// A small count on the corner of a control (updates waiting, notes, alerts),
// or with `dot` just a dot.
Rectangle {
    id: root

    property alias text: label.text
    property color textColor: Theme.primaryContent
    property bool dot: false

    implicitWidth: dot ? height : Math.max(height, label.implicitWidth + 7)
    height: dot ? 10 : 14
    radius: Theme.cr(height / 2)
    color: Theme.primary
    border.color: Theme.surfaceContainer
    border.width: 1.5

    Label {
        id: label
        visible: !root.dot
        anchors.centerIn: parent
        font.pixelSize: 9
        font.weight: Font.Bold
        color: root.textColor
    }
}
