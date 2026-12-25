pragma Singleton
import QtQuick
import Quickshell
import qs.common
import "../styles/pacman/nd.js" as N

// The Settings app's look per style (Theme.settings.look): colours and shapes
// for its frame and parts.
//   onmeds  wallpaper tones, rows sharing a tile
//   spyms   Windows 11: rows as cards, an accent bar
//   pixel   ChromeOS: pill nav, big cards, dividers, Material 3 switches
//   mac     System Settings: coloured sidebar tiles, hairlined boxes, no row icons
//   pacman  black and white: dot-matrix title, dark cards, no wallpaper colour
Singleton {
    id: root

    readonly property string name: Theme.settings.look ?? "onmeds"
    readonly property bool spyms: name === "spyms"
    readonly property bool pixel: name === "pixel"
    readonly property bool mac: name === "mac"
    readonly property bool pacman: name === "pacman"
    readonly property var nd: N.palette(Theme.dark)

    readonly property color text: pacman ? nd.text : Theme.text
    readonly property color muted: pacman ? nd.muted : Theme.textMuted
    // picked or on: a switch, the chosen chip, a main button
    readonly property color accent: pacman ? nd.on : Theme.primary
    readonly property color accentInk: pacman ? nd.onInk : Theme.primaryContent

    // onmeds: the page on its own lighter rounded panel (as end-4's)
    readonly property bool panel: !spyms && !pixel && !mac && !pacman
    readonly property color panelFill: panel ? Theme.surfaceContainerLow : "transparent"
    readonly property real panelRadius: Theme.r(24)

    // with a panel the frame is the plain surface, one step from panel and tiles
    readonly property color windowFill: pacman ? nd.bg : mac ? Theme.surface : pixel ? Theme.surfaceContainerLow : panel ? Theme.surface : Theme.surfaceContainerLowest
    readonly property color sidebarFill: pacman ? nd.bg : mac ? Theme.surfaceContainerLow : pixel || panel ? "transparent" : Theme.settings.sidebar ? Theme.surfaceContainerLow : "transparent"
    // a section's tile (or each row's card); on a panel the window's colour
    readonly property color cardFill: pacman ? nd.surface : mac ? Theme.withAlpha(Theme.text, 0.045) : pixel ? Theme.surfaceContainerHigh : panel ? Theme.surface : Theme.tileFill
    readonly property color cardBorder: pacman ? nd.line : mac ? Theme.withAlpha(Theme.text, 0.09) : "transparent"
    readonly property real cardRadius: pacman ? 20 : mac ? 10 : pixel ? 24 : Theme.r(18)
    // lines between rows (none where there's a gap)
    readonly property bool dividers: mac || pixel || pacman
    readonly property color divider: pacman ? nd.line : Theme.withAlpha(Theme.text, mac ? 0.08 : 0.07)
    // row icons: none in mac, white in pacman, grey in pixel
    readonly property bool rowIcons: !mac
    readonly property color rowIcon: pacman ? nd.text : pixel ? Theme.textMuted : Theme.primary

    // the current page in the sidebar
    readonly property color navFill: pacman ? nd.on : mac ? Theme.primary : pixel ? Theme.primaryContainer : Theme.secondaryContainer
    readonly property color navInk: pacman ? nd.onInk : mac ? Theme.primaryContent : pixel ? Theme.primaryContainerContent : Theme.secondaryContainerContent

    // mac: a tile colour per page, in sidebar order
    readonly property var macTiles: ["#8E8E93", "#0A84FF", "#AF52DE", "#636366", "#8E8E93", "#FF9F0A", "#30B0C7", "#FF3B30", "#5856D6", "#34C759", "#8E8E93"]
}
