import QtQuick
import qs.common

// Thin scroll thumb for a Flickable/ListView: drag it or click the track;
// shown only while the content overflows. The wheel stays the view's.
Item {
    id: root

    required property Flickable flickable

    readonly property real range: Math.max(1, flickable.contentHeight - flickable.height)
    readonly property real thumbHeight: Math.max(30, Math.min(height, height * flickable.height / Math.max(1, flickable.contentHeight)))
    readonly property real travel: Math.max(1, height - thumbHeight)
    readonly property bool dragging: grab.pressed

    // the pointer moved the view
    signal dragged

    visible: flickable.contentHeight > flickable.height + 1
    width: 12

    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        width: 4
        height: parent.height
        radius: 2
        color: Theme.withAlpha(Theme.text, 0.07)
    }

    Rectangle {
        id: thumb

        anchors.horizontalCenter: parent.horizontalCenter
        width: grab.containsMouse || grab.pressed ? 6 : 4
        height: root.thumbHeight
        y: root.travel * Math.max(0, Math.min(1, (root.flickable.contentY - root.flickable.originY) / root.range))
        radius: width / 2
        color: grab.pressed ? Theme.primary : Theme.withAlpha(Theme.primary, grab.containsMouse ? 0.85 : 0.6)

        Behavior on width {
            NumberAnimation { duration: Theme.fast }
        }
    }

    MouseArea {
        id: grab

        // where on the thumb it was taken, so it doesn't jump under the pointer
        property real hold: 0

        function follow(my) {
            const f = Math.max(0, Math.min(1, (my - hold) / root.travel));
            root.flickable.contentY = root.flickable.originY + f * root.range;
            root.dragged();
        }

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onPressed: m => {
            hold = m.y >= thumb.y && m.y <= thumb.y + thumb.height ? m.y - thumb.y : thumb.height / 2;
            follow(m.y);
        }
        onPositionChanged: m => {
            if (pressed)
                follow(m.y);
        }
    }
}
