import QtQuick
import qs.common
import qs.widgets

// A setting: icon, name, a line about it, the control on the right; wide
// controls (chips, sliders) go in `below`, full width.
Item {
    id: root

    property string icon
    property string title
    property string text
    default property alias control: slot.data
    property alias below: belowSlot.data
    // Section.qml asks this to know a row from anything else.
    readonly property bool settingRow: true

    // Settings' search went to this row: it lights up for a moment
    function flash() {
        flashing.restart();
    }

    width: parent.width
    implicitHeight: Math.max(Theme.settings.row, top.height + (belowSlot.visibleChildren.length ? belowSlot.childrenRect.height + 10 : 0) + 24)

    // hairline above all but a section's first row (Look.dividers)
    Rectangle {
        visible: Look.dividers && !Theme.settings.cards && root.y > 0
        x: Look.mac ? 12 : 0
        width: parent.width - (Look.mac ? 24 : 0)
        height: 1
        color: Look.divider
    }

    Rectangle {
        id: glow
        anchors.fill: parent
        radius: Theme.r(12)
        color: Theme.withAlpha(Theme.primary, 0.16)
        border.width: 1
        border.color: Theme.withAlpha(Theme.primary, 0.5)
        opacity: 0

        SequentialAnimation {
            id: flashing
            NumberAnimation { target: glow; property: "opacity"; to: 1; duration: 160 }
            PauseAnimation { duration: 1100 }
            NumberAnimation { target: glow; property: "opacity"; to: 0; duration: 700 }
        }
    }

    // its own card where rows are cards (spyms)
    Rectangle {
        anchors.fill: parent
        visible: Theme.settings.cards
        radius: Theme.r(8)
        color: Theme.tileFill
        border.width: 1
        border.color: Theme.withAlpha(Theme.text, 0.06)
    }

    Item {
        id: top

        x: 16
        y: 12
        width: parent.width - 32
        height: Math.max(texts.implicitHeight, slot.childrenRect.height, 34)

        Icon {
            id: icon
            anchors.verticalCenter: parent.verticalCenter
            visible: root.icon !== "" && Look.rowIcons
            width: visible ? 26 : 0
            text: root.icon
            font.pixelSize: Look.pixel ? 19 : 17
            color: Look.rowIcon
        }

        Column {
            id: texts

            anchors.left: icon.right
            anchors.leftMargin: icon.visible ? (Look.pixel ? 16 : 12) : 0
            anchors.right: slot.left
            anchors.rightMargin: 14
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2

            Label {
                width: parent.width
                text: root.title
                elide: Text.ElideRight
                font.pixelSize: Look.pixel ? 14 : 13
                font.weight: Look.mac ? Font.Normal : Look.pixel ? Font.Medium : Font.DemiBold
                color: Look.text
            }

            Label {
                width: parent.width
                visible: root.text !== ""
                text: root.text
                wrapMode: Text.WordWrap
                font.pixelSize: Theme.smallSize
                font.weight: Font.Normal
                color: Look.muted
            }
        }

        Item {
            id: slot

            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: childrenRect.width
            height: childrenRect.height
        }
    }

    Item {
        id: belowSlot

        x: 16 + (icon.visible ? (Look.pixel ? 42 : 38) : 0)
        y: top.y + top.height + 10
        width: parent.width - x - 16
        height: childrenRect.height
    }
}
