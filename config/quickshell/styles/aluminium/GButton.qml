import QtQuick
import qs.common

// A Material 3 button: a pill (round when it's as wide as it is tall) with
// a state layer: lighter on hover, a little more while pressed. `fill` is
// its colour at rest ("transparent" for an icon button); `checked` fills it
// with the accent. Holds whatever is put in it.
Rectangle {
    id: root

    property bool checked: false
    property color fill: "transparent"
    readonly property bool hovered: mouse.containsMouse
    readonly property bool pressed: mouse.pressed
    // What draws on it should take this colour: on the accent while checked.
    readonly property color ink: checked ? Theme.primaryContent : Theme.text
    default property alias content: holder.data

    signal clicked(var mouse)
    signal wheel(var event)

    implicitWidth: 40
    implicitHeight: 40
    radius: height / 2
    color: checked ? Theme.primary : fill
    Behavior on color {
        ColorAnimation { duration: Theme.fast }
    }

    // The state layer, in the colour of what's drawn on it.
    Rectangle {
        anchors.fill: parent
        radius: parent.radius
        color: root.ink
        opacity: root.pressed ? 0.12 : root.hovered ? 0.08 : 0
        Behavior on opacity {
            NumberAnimation { duration: 90 }
        }
    }

    Item {
        id: holder

        anchors.fill: parent
    }

    MouseArea {
        id: mouse

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onClicked: m => root.clicked(m)
        onWheel: e => root.wheel(e)
    }
}
