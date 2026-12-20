import QtQuick
import qs.common
import qs.widgets

// A round button in the bar's centre, flanking the clock. It opens its card
// (Bus.card = `card`) and stays lit in the accent while that card is open
// (or whenever `active` says, for a card routed into another one); without a
// card it just says `clicked`.
Item {
    id: root

    property string icon
    property string card
    property color iconColor: Theme.text
    property string badge: ""
    property bool badgeDot: false
    property color badgeColor: Theme.primary
    property color badgeTextColor: Theme.primaryContent
    property string tooltip: ""
    property bool active: card !== "" && Bus.card === card

    signal clicked
    signal rightClicked

    implicitWidth: Theme.barHeight
    implicitHeight: Theme.barHeight

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: root.active ? Theme.primary : Theme.barLines ? "transparent" : Theme.islandFill
        border.color: root.active || Theme.barLines ? "transparent" : Theme.islandBorder
        border.width: 1
        Behavior on color {
            ColorAnimation { duration: Theme.normal }
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: mouse.pressed ? Theme.pressLayer : Theme.hoverLayer
        opacity: mouse.containsMouse && !root.active ? 1 : 0
        Behavior on opacity {
            NumberAnimation { duration: Theme.fast }
        }
    }

    Icon {
        anchors.centerIn: parent
        text: root.icon
        color: root.active ? Theme.primaryContent : root.iconColor
    }

    Badge {
        visible: root.badge !== "" && !root.active
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.rightMargin: -4
        anchors.topMargin: -2
        text: root.badge
        dot: root.badgeDot
        color: root.badgeColor
        textColor: root.badgeTextColor
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        // the frame looks: resting here opens the card (Bus.hoverEnter)
        onContainsMouseChanged: {
            if (root.card === "")
                return;
            if (containsMouse)
                Bus.hoverEnter(root.card);
            else
                Bus.hoverLeave(root.card);
        }
        onClicked: m => {
            if (m.button === Qt.RightButton)
                root.rightClicked();
            else if (root.card !== "")
                Bus.clickCard(root.card);
            else
                root.clicked();
        }
    }

    Tooltip {
        target: root
        text: root.tooltip
        hovered: mouse.containsMouse && !root.active
    }
}
