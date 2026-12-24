import QtQuick
import qs.common
import qs.services

// Visualiser (services/Media.qml's 16 readings) as accent bars:
//   bars    from the bottom, newest right
//   mirror  from the middle, newest centre
// Fades after music stops; shown in the editor; holds still when covered.
Item {
    id: root

    opacity: Media.lately || WidgetStore.editing !== "" ? 1 : 0
    Behavior on opacity {
        NumberAnimation { duration: Theme.normal }
    }

    property var config
    property bool covered: false
    readonly property string style: config?.style ?? "bars"
    readonly property bool mirror: style === "mirror"
    // mirror: 15 16 … 1 0 1 … 16 15 from the centre; bars: oldest first.
    readonly property var order: mirror ? [15, 13, 11, 9, 7, 5, 3, 1, 0, 2, 4, 6, 8, 10, 12, 14] : [15, 14, 13, 12, 11, 10, 9, 8, 7, 6, 5, 4, 3, 2, 1, 0]
    readonly property real barW: (width - (order.length - 1) * gap) / order.length
    readonly property real gap: Math.max(3, width / 80)

    Repeater {
        model: root.order

        delegate: Rectangle {
            required property int modelData
            required property int index
            readonly property real level: root.covered ? 0.04 : Math.max(0.04, Media.levels[modelData] ?? 0)

            x: index * (root.barW + root.gap)
            width: root.barW
            height: Math.max(width, level * root.height)
            y: root.mirror ? (root.height - height) / 2 : root.height - height
            radius: width / 2
            color: Theme.primary
            opacity: 0.55 + 0.45 * level

            Behavior on height {
                NumberAnimation { duration: 80 }
            }
        }
    }
}
