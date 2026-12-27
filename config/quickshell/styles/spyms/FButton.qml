import QtQuick
import qs.common
import "fluent.js" as F

// A Windows button: see-through until hovered, when a light plate shows
// (radius 4, a hairline outline); dimmer while pressed, its content a touch
// smaller; the plate stays while `checked` (its flyout is open, its window
// in front). Holds whatever is put in it, centred.
Item {
    id: root

    property bool checked: false
    property int radius: F.controlRadius
    // The plate's inset from the button's edges (the taskbar's 40 × 40 plate
    // in a 44 × 48 button).
    property real inset: 0
    readonly property bool hovered: mouse.containsMouse
    readonly property bool pressed: mouse.pressed
    default property alias content: holder.data

    signal clicked(var mouse)
    signal wheel(var event)

    // Callers size it; content is centred in it by them.
    implicitWidth: 32
    implicitHeight: 32

    Rectangle {
        anchors.fill: parent
        anchors.margins: root.inset
        radius: root.radius
        color: root.pressed ? Theme.withAlpha(Theme.text, F.fill.pressed)
            : root.hovered ? Theme.withAlpha(Theme.text, F.fill.hover)
            : root.checked ? Theme.withAlpha(Theme.text, F.fill.rest)
            : "transparent"
        border.width: root.hovered || root.checked ? 1 : 0
        border.color: Theme.withAlpha(Theme.text, F.fill.stroke)
        Behavior on color {
            ColorAnimation { duration: 80 }
        }
    }

    Item {
        id: holder

        anchors.fill: parent
        scale: root.pressed ? 0.92 : 1
        Behavior on scale {
            NumberAnimation { duration: root.pressed ? 150 : 200; easing.type: Easing.OutCubic }
        }
    }

    MouseArea {
        id: mouse

        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onClicked: m => root.clicked(m)
        onWheel: e => root.wheel(e)
    }
}
