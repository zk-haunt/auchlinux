import QtQuick
import qs.common

// A pill to pick one of a few values: caffeine lengths, night light presets;
// with `icon`, a glyph before the text.
Rectangle {
    id: choice

    property string text
    property string icon: ""
    property bool selected: false
    // The picked one's colours (the Settings app's look gives its own).
    property color fill: Theme.primary
    property color fillContent: Theme.primaryContent

    signal clicked

    width: content.implicitWidth + 26
    height: 32
    radius: Theme.pill(height)
    color: selected ? choice.fill : choiceMouse.containsMouse ? Theme.tileFillHigh : Theme.tileFill

    Behavior on color {
        ColorAnimation { duration: Theme.fast }
    }

    Row {
        id: content

        anchors.centerIn: parent
        spacing: 6

        Icon {
            anchors.verticalCenter: parent.verticalCenter
            visible: choice.icon !== ""
            text: choice.icon
            font.pixelSize: 14
            color: choice.selected ? choice.fillContent : Theme.text
        }

        Label {
            anchors.verticalCenter: parent.verticalCenter
            text: choice.text
            font.pixelSize: 11
            font.weight: Font.DemiBold
            color: choice.selected ? choice.fillContent : Theme.text
        }
    }

    MouseArea {
        id: choiceMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: choice.clicked()
    }
}
