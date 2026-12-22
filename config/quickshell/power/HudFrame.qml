import QtQuick
import qs.common

// A HUD panel for the Jarvis power menu: a hairline frame with corner
// ticks and a spaced-capitals title over a rule; content sits `pad` inside.
Item {
    id: root

    property string title: ""
    // the colours: the ticks and title, the frame and rule
    property color ink: "#e4eef2"
    property color line: Qt.rgba(0.89, 0.93, 0.95, 0.16)
    property real pad: 16
    property real tick: 12
    default property alias content: holder.data

    implicitWidth: holder.childrenRect.width + 2 * pad
    implicitHeight: heading.height + holder.childrenRect.height + 2 * pad + 10

    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0.02, 0.04, 0.05, 0.35)
        border.width: 1
        border.color: root.line
    }

    // the corner ticks
    Repeater {
        model: 4

        Item {
            required property int index
            readonly property bool atRight: index % 2 === 1
            readonly property bool atBottom: index >= 2
            x: atRight ? root.width - root.tick : 0
            y: atBottom ? root.height - root.tick : 0
            width: root.tick
            height: root.tick

            Rectangle {
                y: parent.atBottom ? parent.height - 2 : 0
                width: parent.width
                height: 2
                color: root.ink
            }

            Rectangle {
                x: parent.atRight ? parent.width - 2 : 0
                width: 2
                height: parent.height
                color: root.ink
            }
        }
    }

    Item {
        id: heading

        x: root.pad
        y: root.pad - 2
        width: root.width - 2 * root.pad
        height: titleText.height + 8

        Rectangle {
            width: 6
            height: 6
            anchors.verticalCenter: titleText.verticalCenter
            rotation: 45
            color: root.ink
        }

        Text {
            id: titleText
            x: 14
            text: root.title
            color: root.ink
            font.family: Theme.monoFont
            font.pixelSize: 11
            font.weight: Font.DemiBold
            font.letterSpacing: 3
        }

        Rectangle {
            anchors.bottom: parent.bottom
            width: parent.width
            height: 1
            color: root.line
        }
    }

    Item {
        id: holder

        x: root.pad
        y: heading.y + heading.height + 10
        width: root.width - 2 * root.pad
    }
}
