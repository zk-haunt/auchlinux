import QtQuick
import qs.common
import "fluent.js" as F

// A Windows 11 toast (notifications/Popups.qml, above the taskbar at the
// bottom right): the notification centre's card (NotifyCenter.NotifItem) on a flyout's
// acrylic, 8 px corners and a hairline edge.
Rectangle {
    id: root

    required property var notification
    readonly property bool hovered: item.hovered

    implicitHeight: item.implicitHeight
    radius: F.radius
    color: Theme.withAlpha(Theme.surfaceContainer, 0.98)
    border.width: 1
    border.color: Theme.withAlpha(Theme.text, F.fill.stroke)

    NotifyCenter.NotifItem {
        id: item

        width: parent.width
        notification: root.notification
        // The toast is the surface: the card's own fill and edge would draw
        // a second box inside it.
        color: "transparent"
        border.width: 0

        Timer {
            interval: 30000
            running: true
            repeat: true
            onTriggered: item.now = Date.now()
        }
    }
}
