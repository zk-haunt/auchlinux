import QtQuick
import qs.common

// On/off switch per Settings look (Look.qml): onmeds filled track; spyms
// Fluent; pixel Material 3 (knob grows, check when on); mac white knob with a
// shadow; pacman white on, dark and hairlined off.
Rectangle {
    id: root

    property bool checked: false
    readonly property bool fluent: Theme.settings.fluentSwitch
    readonly property bool m3: Look.pixel
    readonly property bool mac: Look.mac
    readonly property bool nd: Look.pacman
    readonly property bool outlined: (fluent || m3 || nd) && !checked

    signal toggled

    width: fluent ? 40 : m3 ? 52 : mac ? 38 : 44
    height: fluent ? 20 : m3 ? 32 : mac ? 22 : 24
    radius: height / 2
    color: checked ? Look.accent
        : fluent ? "transparent"
        : m3 ? Theme.surfaceContainerHighest
        : mac ? Theme.withAlpha(Theme.text, 0.18)
        : nd ? Look.nd.raised
        : Theme.tileFillHigh
    border.width: outlined ? (m3 ? 2 : 1) : 0
    border.color: nd ? Look.nd.line : m3 ? Theme.outline : Theme.withAlpha(Theme.text, 0.6)
    Behavior on color {
        ColorAnimation { duration: Theme.fast }
    }

    Rectangle {
        id: knob

        readonly property real size: root.fluent ? 12
            : root.m3 ? (root.checked ? 24 : 16)
            : 18
        readonly property real inset: (root.height - size) / 2

        width: size
        height: size
        radius: size / 2
        anchors.verticalCenter: parent.verticalCenter
        x: root.checked ? parent.width - width - (root.m3 ? 4 : inset) : (root.m3 ? 8 : inset)
        color: root.mac ? "white"
            : root.checked ? Look.accentInk
            : root.fluent ? Theme.withAlpha(Theme.text, 0.8)
            : root.m3 ? Theme.outline
            : root.nd ? Look.nd.muted
            : Theme.textMuted
        border.width: root.mac ? 0.5 : 0
        border.color: Qt.rgba(0, 0, 0, 0.15)
        Behavior on x {
            NumberAnimation { duration: Theme.fast; easing.type: Easing.OutCubic }
        }
        Behavior on width {
            NumberAnimation { duration: Theme.fast }
        }

        // pixel: the check on the knob
        Text {
            visible: root.m3 && root.checked
            anchors.centerIn: parent
            text: "\u{F012C}"
            font.family: Theme.iconFont
            font.pixelSize: 14
            color: Theme.primary
        }
    }

    // mac: the knob's shadow
    Rectangle {
        visible: root.mac
        z: -1
        x: knob.x
        y: knob.y + 1
        width: knob.width
        height: knob.height
        radius: knob.radius
        color: Qt.rgba(0, 0, 0, 0.18)
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.toggled()
    }
}
