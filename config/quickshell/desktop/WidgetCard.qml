import QtQuick
import qs.common

// The glass behind a widget's "card" styles: the bar's island colours, a
// little more see-through (Hyprland blurs the wallpaper behind it).
Rectangle {
    anchors.fill: parent
    radius: Math.min(28, height / 4)
    color: Theme.withAlpha(Theme.surfaceContainerLowest, 0.72)
    border.width: 1
    border.color: Theme.islandBorder

    // Block for "mono" widgets: near-black, solid, 12 px corners.
    component MonoBox: Rectangle {
        anchors.fill: parent
        radius: 12
        color: Theme.withAlpha(Theme.surfaceContainerLowest, 0.94)
    }

    // The card behind the "pacman" widgets: solid black (white in light mode),
    // a hairline border, 28 px corners: Nothing OS's home-screen widgets.
    component PacmanBox: Rectangle {
        anchors.fill: parent
        radius: Math.min(28, height / 4)
        color: Theme.dark ? Qt.rgba(0, 0, 0, 0.94) : Qt.rgba(1, 1, 1, 0.94)
        border.width: 1
        border.color: Theme.dark ? "#2A2A2A" : "#D4D4D4"
    }
}
