import QtQuick
import qs.common

// A thick slider: a rounded track filled to the level, an icon at the
// fill's start and a percentage at the end. Drag, click, or scroll ±5 %
// (`wheelAdjusts` off on scrolling pages). `iconClicked` is for mute.
Item {
    id: root

    property real value: 0
    property string icon: ""
    property color fill: Theme.primary
    property color fillContent: Theme.primaryContent
    property bool muted: false
    property bool wheelAdjusts: true
    // what the end of the track says (a percentage unless set)
    property string valueText: Math.round(value * 100) + "%"

    // a new level, 0–1
    signal moved(real value)
    signal iconClicked

    function set(v) {
        root.moved(Math.max(0, Math.min(1, v)));
    }

    implicitWidth: 240
    implicitHeight: 34

    Rectangle {
        id: track

        anchors.fill: parent
        radius: Theme.cr(height / 2)
        color: Theme.surfaceContainerHighest
        clip: true

        Rectangle {
            width: Math.max(track.height, track.width * Math.min(1, root.value))
            height: track.height
            radius: track.radius
            color: root.muted ? Theme.outline : root.fill
            Behavior on width {
                enabled: !drag.pressed
                NumberAnimation { duration: Theme.fast; easing.type: Easing.OutCubic }
            }
        }

        Icon {
            id: icon
            x: 12
            anchors.verticalCenter: parent.verticalCenter
            text: root.icon
            font.pixelSize: 16
            color: root.fillContent
        }

        Label {
            anchors.right: parent.right
            anchors.rightMargin: 14
            anchors.verticalCenter: parent.verticalCenter
            text: root.muted ? "Muted" : root.valueText
            font.pixelSize: Theme.smallSize
            color: root.value > 0.86 && !root.muted ? root.fillContent : Theme.textMuted
        }
    }

    MouseArea {
        id: drag

        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onPressed: m => {
            if (m.x < 36)
                root.iconClicked();
            else
                root.set(m.x / width);
        }
        onPositionChanged: m => {
            if (pressed && m.x >= 36)
                root.set(m.x / width);
        }
        onWheel: w => {
            if (root.wheelAdjusts)
                root.set(root.value + (w.angleDelta.y > 0 ? 0.05 : -0.05));
            else
                w.accepted = false;
        }
    }
}
