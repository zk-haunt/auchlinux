import QtQuick
import QtQuick.Effects
import qs.common
import "fluent.js" as F

// One of a bare flyout's cards (Flyout.bare), on the flyout's surface: the
// wallpaper-tinted acrylic, radius 8, a hairline outline, a soft shadow:
// holding whatever is put in it.
Rectangle {
    default property alias content: holder.data

    radius: F.radius
    color: Theme.withAlpha(Theme.surfaceContainer, 0.98)
    border.width: 1
    border.color: Theme.withAlpha(Theme.text, F.fill.stroke)
    layer.enabled: true
    layer.effect: MultiEffect {
        shadowEnabled: true
        shadowBlur: 0.6
        shadowColor: Qt.rgba(0, 0, 0, 0.45)
        shadowVerticalOffset: 4
    }

    Item {
        id: holder
        anchors.fill: parent
    }
}
