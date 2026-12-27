import QtQuick
import qs.common

// macOS glass: a translucent fill (Hyprland blurs "auch-" layers), a hairline
// border and a brighter top line. With blur off (game mode, gaming and
// powersaver workflows: Style.blur) it's nearly solid, so it stays readable.
Rectangle {
    id: root

    // How much of the fill shows: the glass's thickness.
    property real thickness: Theme.dark ? 0.55 : 0.62

    // Settings → Appearance → Dock's glass: "clear" lets more of what's behind show
    // (a glass made nearly solid on purpose, 0.9 and up, stays so)
    readonly property real shown: Prefs.macGlass === "clear" && thickness < 0.9 ? thickness * 0.62 : thickness

    color: Theme.withAlpha(Theme.dark ? Theme.surfaceContainer : Theme.surface, Style.blur ? shown : Math.max(thickness, 0.95))
    border.width: 1
    border.color: Theme.dark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0, 0, 0, 0.08)

    // The top highlight, between the corners.
    Rectangle {
        x: root.radius * 0.7
        y: 1
        width: parent.width - 2 * x
        height: 1
        color: Qt.rgba(1, 1, 1, Theme.dark ? 0.16 : 0.5)
    }
}
