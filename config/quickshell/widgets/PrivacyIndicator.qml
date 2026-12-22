import QtQuick
import qs.common
import qs.services

// The privacy dots (services/Privacy.qml): a pill with an icon for the
// microphone, camera or screen while in use, in macOS's colours or one
// `accent`; hover names the apps, a click opens the mixer.
Rectangle {
    id: root

    // one colour for every icon, or "" for each its own
    property color accent: "transparent"
    property real size: 14
    property color fill: Theme.withAlpha(Theme.text, 0.08)

    readonly property var kinds: [
        { on: Privacy.mic.length > 0, icon: "\u{F036C}", color: "#FF9F0A" },
        { on: Privacy.camera.length > 0, icon: "\u{F0567}", color: "#30D158" },
        { on: Privacy.screen.length > 0, icon: "\u{F1483}", color: "#BF5AF2" }
    ].filter(k => k.on)

    visible: Privacy.active
    implicitWidth: row.implicitWidth + size
    implicitHeight: size + 12
    radius: height / 2
    color: fill

    Row {
        id: row

        anchors.centerIn: parent
        spacing: root.size * 0.35

        Repeater {
            model: root.kinds

            Icon {
                required property var modelData
                anchors.verticalCenter: parent.verticalCenter
                text: modelData.icon
                font.pixelSize: root.size
                color: root.accent.a > 0 ? root.accent : modelData.color
            }
        }
    }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            Bus.mixerTab = "inputs";
            Bus.show("mixer");
        }
    }

    Tooltip {
        target: root
        // app names come from outside: escaped
        text: Markup.esc(Privacy.summary)
        hovered: area.containsMouse
    }
}
