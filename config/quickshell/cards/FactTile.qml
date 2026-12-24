import QtQuick
import qs.common
import qs.widgets

// A small fact on the battery and memory pages: an icon, a value and a caption.
Rectangle {
    id: fact

    property string icon
    property string value
    property string caption

    height: 74
    radius: Theme.cr(18)
    color: Theme.tileFill
    border.width: Theme.tileEdge
    border.color: Theme.tileEdgeColor

    Column {
        anchors.centerIn: parent
        spacing: 3

        Icon {
            anchors.horizontalCenter: parent.horizontalCenter
            text: fact.icon
            font.pixelSize: 16
            color: Theme.primary
        }

        Label {
            anchors.horizontalCenter: parent.horizontalCenter
            text: fact.value
            font.pixelSize: 14
            font.weight: Font.Bold
        }

        Label {
            anchors.horizontalCenter: parent.horizontalCenter
            text: fact.caption
            font.pixelSize: 9
            font.weight: Font.Bold
            font.letterSpacing: 1
            font.capitalization: Font.AllUppercase
            color: Theme.textMuted
        }
    }
}
