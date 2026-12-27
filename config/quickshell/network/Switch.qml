import QtQuick
import qs.common

// The Wi-Fi and Bluetooth cards' on/off switch: settings/Toggle.qml's
// default look, without the per-style ones Settings has.
Rectangle {
    id: root

    property bool checked: false

    signal toggled

    width: 44
    height: 24
    radius: Theme.cr(12)
    color: checked ? Theme.primary : Theme.tileFillHigh
    Behavior on color {
        ColorAnimation { duration: Theme.fast }
    }

    Rectangle {
        width: 18
        height: 18
        radius: Theme.cr(9)
        anchors.verticalCenter: parent.verticalCenter
        x: root.checked ? parent.width - width - 3 : 3
        color: root.checked ? Theme.primaryContent : Theme.textMuted
        Behavior on x {
            NumberAnimation { duration: Theme.fast; easing.type: Easing.OutCubic }
        }
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.toggled()
    }
}
