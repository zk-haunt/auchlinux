import QtQuick
import qs.common

// A control in an island: an icon, an optional value, an optional badge,
// and whatever `leading` draws first (a gauge). Hover and press tint the
// pill; `active` fills it.
Item {
    id: root

    property string icon: ""
    property string text: ""
    property Component leading: null
    property bool active: false
    property color activeFill: Theme.primaryContainer
    property color activeContent: Theme.primaryContainerContent
    property color iconColor: active ? activeContent : Theme.text
    property color textColor: active ? activeContent : Theme.text
    property string badge: ""
    property color badgeColor: Theme.primary
    property color badgeTextColor: Theme.primaryContent
    // faded: there, but off (no phone, VPN down)
    property bool dim: false
    property string tooltip: ""
    property bool clickable: true
    readonly property bool hovered: mouse.containsMouse
    property alias label: label

    signal clicked(int button)
    // +1 per wheel notch up, -1 down (touchpad summed into notches)
    signal scrolled(int steps)

    implicitWidth: Math.max(Theme.itemHeight, content.implicitWidth + (text !== "" ? 18 : 10))
    implicitHeight: Theme.itemHeight

    Rectangle {
        anchors.fill: parent
        radius: Theme.cr(height / 2)
        color: root.active ? root.activeFill : "transparent"
        Behavior on color {
            ColorAnimation { duration: Theme.fast }
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: Theme.cr(height / 2)
        color: mouse.pressed ? Theme.pressLayer : Theme.hoverLayer
        opacity: root.clickable && root.hovered ? 1 : 0
        Behavior on opacity {
            NumberAnimation { duration: Theme.fast }
        }
    }

    Row {
        id: content
        anchors.centerIn: parent
        spacing: 6
        opacity: root.dim ? 0.45 : 1

        Loader {
            anchors.verticalCenter: parent.verticalCenter
            active: root.leading !== null
            visible: active
            sourceComponent: root.leading
        }

        Icon {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.icon !== ""
            text: root.icon
            color: root.iconColor
            Behavior on color {
                ColorAnimation { duration: Theme.fast }
            }
        }

        Label {
            id: label
            anchors.verticalCenter: parent.verticalCenter
            visible: root.text !== ""
            text: root.text
            color: root.textColor
        }
    }

    Badge {
        visible: root.badge !== ""
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.rightMargin: -3
        anchors.topMargin: -3
        text: root.badge
        color: root.badgeColor
        textColor: root.badgeTextColor
    }

    MouseArea {
        id: mouse

        property real wheelSum: 0

        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        cursorShape: root.clickable ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: m => root.clicked(m.button)
        onWheel: w => {
            wheelSum += w.angleDelta.y;
            while (Math.abs(wheelSum) >= 120) {
                const step = wheelSum > 0 ? 1 : -1;
                wheelSum -= step * 120;
                root.scrolled(step);
            }
        }
    }

    Tooltip {
        target: root
        text: root.tooltip
        hovered: root.hovered
    }
}
