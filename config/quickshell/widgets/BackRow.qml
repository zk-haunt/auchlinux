import QtQuick
import qs.common

// "‹ Back to Controls": one step back to the card this one came from
// (Bus.trail), shown while there is one
Item {
    id: root

    // shown only while it can go back
    property bool allowed: true

    // wanted, unlike `visible` (false while a parent is hidden, which looped
    // a sizing)
    readonly property bool wanted: allowed && Bus.trail.length > 0

    width: parent ? parent.width : 300
    height: wanted ? 30 : 0
    visible: wanted

    BarButton {
        anchors.verticalCenter: parent.verticalCenter
        icon: "\u{F0141}"
        text: "Back to " + Bus.backName()
        onClicked: Bus.back()
    }
}
