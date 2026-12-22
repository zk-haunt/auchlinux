import QtQuick
import qs.common

// A capsule slider for quick settings (aluminium, tahoe): the fill never
// narrower than the icon's circle; the style's icon goes in as children.
// Drag, click, or scroll 5 %. `value` runs 0 to `to`; moved(v) reports a
// change and the owner sets `value`.
Item {
    id: root

    property real value: 0
    property real to: 1
    property bool enabled: true
    property color trackColor: Theme.surfaceContainerHighest
    property color fillColor: Theme.primary
    property real disabledOpacity: 0.5
    // the hand cursor (aluminium); tahoe keeps the arrow
    property bool pointer: true
    default property alias content: track.data

    signal moved(real v)

    readonly property real ratio: Math.max(0, Math.min(1, value / to))

    implicitHeight: 30

    function setFrom(x) {
        root.moved(Math.max(0, Math.min(1, x / track.width)) * root.to);
    }

    Rectangle {
        id: track

        anchors.fill: parent
        radius: height / 2
        color: root.trackColor
        opacity: root.enabled ? 1 : root.disabledOpacity
        clip: true

        Rectangle {
            width: Math.max(parent.height, parent.width * root.ratio)
            height: parent.height
            radius: height / 2
            color: root.fillColor
            Behavior on width {
                enabled: !drag.pressed
                NumberAnimation { duration: 120 }
            }
        }
    }

    MouseArea {
        id: drag

        anchors.fill: parent
        enabled: root.enabled
        cursorShape: root.pointer ? Qt.PointingHandCursor : Qt.ArrowCursor
        onPressed: m => root.setFrom(m.x)
        onPositionChanged: m => {
            if (pressed)
                root.setFrom(m.x);
        }
        onWheel: w => root.moved(Math.max(0, Math.min(root.to, root.value + (w.angleDelta.y > 0 ? 0.05 : -0.05) * root.to)))
    }
}
