import QtQuick
import qs.common
import qs.services

// The bar's visualiser: bars pulsing out from the middle, newest level in
// the centre (Media.levels)
Row {
    id: root

    property color color: Theme.primary
    property int maxHeight: 16

    spacing: 2

    Repeater {
        // distance from the centre: 3 2 1 0 1 2 3
        model: [3, 2, 1, 0, 1, 2, 3]

        Rectangle {
            required property int modelData

            anchors.verticalCenter: parent.verticalCenter
            width: 3
            height: Math.max(3, (Media.levels[modelData] ?? 0) * root.maxHeight * (1 - modelData * 0.12))
            radius: Theme.cr(1.5)
            color: root.color
            // no easing, so it redraws only per reading (20 a second)
        }
    }
}
