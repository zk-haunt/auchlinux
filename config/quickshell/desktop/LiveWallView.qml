import QtQuick
import qs.common

// "Space" live wallpaper picture (livewall.frag), also small in Settings.
//   mood    dusk, mist, rose, night or theme
//   seed    which world
//   pan     slide in screen heights (a step per workspace)
//   moving  animate; still = free
Item {
    id: root

    property string mood: "dusk"
    property real seed: 1
    property real pan: 0
    property bool moving: true
    // seconds of movement so far
    property real time: 0
    property bool stars: true
    property bool shooting: true
    property bool ships: true
    property bool trees: true
    // extras: rocks, bases, traveller, near scene ("hills", "sea", "city")
    property bool rocks: true
    property bool traveller: true
    property string scene: "hills"

    readonly property var moods: ({
            dusk: { top: "#1a2132", low: "#e3b46e", moon: "#f4e4c4", moonAlpha: 0.42, far: "#8e8774", near: "#172036", light: "#fff2d8" },
            mist: { top: "#1b2426", low: "#a7c6b6", moon: "#d8e8de", moonAlpha: 0.34, far: "#6a8a80", near: "#18212e", light: "#eafff5" },
            rose: { top: "#171430", low: "#e489c6", moon: "#ead6ea", moonAlpha: 0.38, far: "#a06d9b", near: "#1b1f36", light: "#fff0fa" },
            night: { top: "#04060d", low: "#1c2d4e", moon: "#cad7f0", moonAlpha: 0.5, far: "#2a3a5c", near: "#03050a", light: "#ffffff" }
        })
    // the shell's colours (matugen), for "theme"
    readonly property var themed: ({
            top: Qt.darker(Theme.surfaceContainerLowest, 1.35),
            low: Qt.tint(Theme.primary, Qt.rgba(0.05, 0.05, 0.08, 0.3)),
            moon: Qt.lighter(Theme.primary, 1.45),
            moonAlpha: 0.4,
            far: Qt.tint(Theme.primary, Qt.rgba(0.12, 0.12, 0.15, 0.55)),
            near: Qt.darker(Theme.surfaceContainerLowest, 1.15),
            light: "#ffffff"
        })
    readonly property var palette: mood === "theme" ? themed : (moods[mood] ?? moods.dusk)

    Timer {
        interval: 33
        repeat: true
        running: root.moving && root.visible
        onTriggered: root.time += 0.033
    }

    ShaderEffect {
        anchors.fill: parent

        readonly property size size: Qt.size(width, height)
        readonly property real time: root.time
        readonly property real pan: root.pan
        readonly property real seed: root.seed
        readonly property color skyTop: root.palette.top
        readonly property color skyLow: root.palette.low
        readonly property color moonTint: root.palette.moon
        readonly property real moonAmount: root.palette.moonAlpha
        readonly property color hillFar: root.palette.far
        readonly property color hillNear: root.palette.near
        readonly property color light: root.palette.light
        readonly property real grain: Prefs.grain > 0 && Prefs.grainWhere === "wallpaper" ? Math.min(1, Prefs.grain * 1.6) : 0
        readonly property vector4d flags: Qt.vector4d(root.stars ? 1 : 0, root.shooting ? 1 : 0, root.ships ? 1 : 0, root.trees ? 1 : 0)
        readonly property vector4d flags2: Qt.vector4d(root.rocks ? 1 : 0, root.traveller ? 1 : 0, root.scene === "sea" ? 1 : root.scene === "city" ? 2 : 0, 0)

        fragmentShader: Qt.resolvedUrl("livewall.frag.qsb")
    }
}
