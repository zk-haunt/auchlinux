import QtQuick
import qs.common
import qs.widgets

// An action button ("Reset", "Try it"): a tinted pill, accent when `primary`
// (white in pacman, a rounded rectangle in mac; Look.qml).
Rectangle {
    id: root

    property string icon
    property string text
    property bool primary: false

    signal clicked

    width: row.implicitWidth + 28
    height: 34
    radius: Look.mac ? 7 : Theme.pill(height)
    color: primary ? Look.accent : mouse.containsMouse ? Theme.tileFillHigh : Theme.tileFill
    border.width: Look.pacman && !primary ? 1 : 0
    border.color: Look.cardBorder
    Behavior on color {
        ColorAnimation { duration: Theme.fast }
    }

    Row {
        id: row

        anchors.centerIn: parent
        spacing: 8

        Icon {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.icon !== ""
            text: root.icon
            font.pixelSize: 14
            color: root.primary ? Look.accentInk : Look.text
        }

        Label {
            anchors.verticalCenter: parent.verticalCenter
            text: root.text
            font.weight: Font.DemiBold
            color: root.primary ? Look.accentInk : Look.text
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
