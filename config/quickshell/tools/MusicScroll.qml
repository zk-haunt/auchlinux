import QtQuick
import qs.common
import qs.widgets

// A list that scrolls within its given height (never grows the page), with
// a MusicScrollbar; `empty` shows when there is nothing.
Item {
    id: root

    property alias model: list.model
    property alias delegate: list.delegate
    property alias view: list
    property string empty: ""

    ListView {
        id: list

        anchors.fill: parent
        anchors.rightMargin: bar.visible ? 14 : 0
        clip: true
        spacing: 6
        boundsBehavior: Flickable.StopAtBounds

        SmoothWheel {
            flickable: list
        }
    }

    MusicScrollbar {
        id: bar

        flickable: list
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
    }

    Label {
        visible: list.count === 0 && root.empty !== ""
        width: parent.width
        text: root.empty
        wrapMode: Text.Wrap
        font.pixelSize: 11
        font.weight: Font.Normal
        color: Theme.textMuted
    }
}
