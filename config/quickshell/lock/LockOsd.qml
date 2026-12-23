import QtQuick
import qs.common
import qs.desktop
import qs.services
import qs.styles.cypher as CypherStyle

// OSD on the lock (the desktop's can't show over it; keys still work,
// bound `locked`): volume, brightness, mic, night light, Caps Lock, drawn in
// the look's style. Driven by Notifs.osd; fades after Prefs.osdMs.
Item {
    id: root

    property string style: "onmeds"
    property string kind: ""
    property string text: ""
    property int value: -1
    property bool shown: false

    readonly property bool muted: text === "Muted"
    readonly property bool off: muted || text === "Off"
    readonly property bool levelled: value >= 0
    readonly property real level: Math.max(0, Math.min(1, value / 100))
    readonly property string symbol: kind === "brightness" ? "brightness_6"
        : kind === "nightlight" ? "nightlight"
        : kind === "microphone" ? (off ? "mic_off" : "mic")
        : kind === "caps" ? "keyboard_capslock"
        : kind === "volume" ? (muted || value === 0 ? "volume_off" : value < 50 ? "volume_down" : "volume_up")
        : "info"
    // levelless text: On, Off, night light warmth
    readonly property string word: kind === "caps" ? "Caps Lock " + text.toLowerCase() : text

    Connections {
        target: Notifs
        function onOsd(kind, icon, label, text, value) {
            root.kind = kind;
            root.text = text;
            root.value = value;
            root.shown = true;
            hide.restart();
        }
    }

    Timer {
        id: hide
        interval: Prefs.osdMs
        onTriggered: root.shown = false
    }

    // ── onmeds: top pill ──
    Rectangle {
        visible: root.style === "onmeds" && opacity > 0
        anchors.horizontalCenter: parent.horizontalCenter
        y: 28
        width: 320
        height: 56
        radius: 28
        color: Theme.surfaceContainerHigh
        opacity: root.shown ? 1 : 0
        Behavior on opacity {
            NumberAnimation { duration: Theme.fast }
        }

        Symbol {
            id: mIcon
            anchors.left: parent.left
            anchors.leftMargin: 18
            anchors.verticalCenter: parent.verticalCenter
            name: root.symbol
            size: 22
            fill: 1
            color: root.off ? Theme.error : Theme.primary
        }

        Rectangle {
            visible: root.levelled
            anchors.left: mIcon.right
            anchors.leftMargin: 14
            anchors.right: mValue.left
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            height: 8
            radius: 4
            color: Theme.surfaceContainerHighest

            Rectangle {
                width: parent.width * root.level
                height: parent.height
                radius: 4
                color: root.muted ? Theme.error : Theme.primary
            }
        }

        Text {
            id: mValue
            anchors.right: parent.right
            anchors.rightMargin: 18
            anchors.verticalCenter: parent.verticalCenter
            text: root.levelled ? root.value : ""
            font.family: Theme.font
            font.pixelSize: 15
            color: Theme.text
        }

        Text {
            visible: !root.levelled
            anchors.left: mIcon.right
            anchors.leftMargin: 14
            anchors.verticalCenter: parent.verticalCenter
            text: root.word
            font.family: Theme.font
            font.pixelSize: 15
            color: Theme.text
        }
    }

    // ── spyms: bottom flyout ──
    Rectangle {
        visible: root.style === "spyms" && opacity > 0
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 96
        width: 196
        height: 46
        radius: 8
        color: Qt.rgba(0.17, 0.17, 0.17, 0.96)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.08)
        opacity: root.shown ? 1 : 0
        Behavior on opacity {
            NumberAnimation { duration: 150 }
        }

        Symbol {
            id: wIcon
            anchors.left: parent.left
            anchors.leftMargin: 14
            anchors.verticalCenter: parent.verticalCenter
            name: root.symbol
            size: 18
            color: "white"
        }

        Rectangle {
            visible: root.levelled
            anchors.left: wIcon.right
            anchors.leftMargin: 12
            anchors.right: wValue.left
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            height: 4
            radius: 2
            color: Qt.rgba(1, 1, 1, 0.5)

            Rectangle {
                width: parent.width * root.level
                height: parent.height
                radius: 2
                color: Theme.primary
            }
        }

        Text {
            id: wValue
            anchors.right: parent.right
            anchors.rightMargin: 14
            anchors.verticalCenter: parent.verticalCenter
            text: root.levelled ? root.value : root.word
            font.family: "Selawik"
            font.pixelSize: 13
            color: "white"
        }
    }

    // ── aluminium: bottom-right bubble ──
    Rectangle {
        visible: root.style === "aluminium" && opacity > 0
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.rightMargin: 16
        anchors.bottomMargin: 72
        width: 340
        height: 64
        radius: 32
        color: Qt.rgba(0.12, 0.12, 0.14, 0.92)
        opacity: root.shown ? 1 : 0
        Behavior on opacity {
            NumberAnimation { duration: Theme.fast }
        }

        Rectangle {
            id: gTrack
            visible: root.levelled
            anchors.fill: parent
            anchors.margins: 10
            radius: height / 2
            color: Qt.rgba(1, 1, 1, 0.1)

            Rectangle {
                width: Math.max(height, parent.width * root.level)
                height: parent.height
                radius: height / 2
                color: root.muted ? Theme.error : Theme.primary
            }
        }

        Symbol {
            x: root.levelled ? 24 : 22
            anchors.verticalCenter: parent.verticalCenter
            name: root.symbol
            size: 22
            fill: 1
            color: root.levelled && !root.muted ? Theme.primaryContent : "white"
        }

        Text {
            visible: !root.levelled
            x: 58
            anchors.verticalCenter: parent.verticalCenter
            text: root.word
            font.family: "Google Sans Flex"
            font.pixelSize: 15
            color: "white"
        }
    }

    // ── tahoe: top-right glass pill ──
    Rectangle {
        visible: root.style === "tahoe" && opacity > 0
        anchors.right: parent.right
        anchors.rightMargin: 14
        y: 46
        width: 290
        height: 52
        radius: 16
        color: Qt.rgba(0.15, 0.15, 0.17, 0.72)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.14)
        opacity: root.shown ? 1 : 0
        Behavior on opacity {
            NumberAnimation { duration: 180 }
        }

        Text {
            id: macTitle
            x: 14
            y: 8
            text: root.kind === "brightness" ? "Display" : root.kind === "volume" ? "Sound" : root.kind === "microphone" ? "Microphone" : root.kind === "nightlight" ? "Night Shift" : "Keyboard"
            font.family: "Inter"
            font.pixelSize: 11
            font.weight: Font.DemiBold
            color: Qt.rgba(1, 1, 1, 0.75)
        }

        Rectangle {
            visible: root.levelled
            x: 14
            y: 28
            width: parent.width - 28
            height: 14
            radius: 7
            color: Qt.rgba(1, 1, 1, 0.16)

            Rectangle {
                width: Math.max(height, parent.width * root.level)
                height: parent.height
                radius: 7
                color: "white"
            }

            Symbol {
                x: 2
                anchors.verticalCenter: parent.verticalCenter
                name: root.symbol
                size: 11
                fill: 1
                color: "#555"
            }
        }

        Text {
            visible: !root.levelled
            x: 14
            y: 26
            text: root.word
            font.family: "Inter"
            font.pixelSize: 13
            color: "white"
        }
    }

    // ── pacman: bar at the left, dot digits ──
    Rectangle {
        visible: root.style === "pacman" && opacity > 0
        x: 14
        anchors.verticalCenter: parent.verticalCenter
        width: 54
        height: root.levelled ? 236 : 112
        radius: 27
        color: "#0E0E0E"
        border.width: 1
        border.color: "#2A2A2A"
        clip: true
        opacity: root.shown ? 1 : 0
        Behavior on opacity {
            NumberAnimation { duration: 200 }
        }

        Rectangle {
            visible: root.levelled
            anchors.bottom: parent.bottom
            width: parent.width
            height: Math.max(parent.width, parent.height * root.level)
            radius: parent.radius
            color: root.muted || root.value > 100 ? "#D71921" : "white"
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 16
            text: root.muted ? "MUTE" : root.levelled ? String(root.value) : root.text.toUpperCase()
            font.family: "Doto"
            font.pixelSize: text.length > 3 ? 12 : 17
            font.variableAxes: ({ "ROND": 100, "wght": 800 })
            renderType: Text.NativeRendering
            color: root.levelled && root.value >= 88 && !root.muted ? "black" : root.muted ? "#D71921" : "white"
        }

        Symbol {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 16
            name: root.symbol
            size: 20
            fill: 1
            color: !root.levelled ? (root.off ? "#D71921" : "white") : root.muted ? "white" : "black"
        }
    }

    // ── cypher: cut-corner frame at the top ──
    Item {
        visible: root.style === "cypher" && opacity > 0
        anchors.horizontalCenter: parent.horizontalCenter
        y: 70
        width: 460
        height: 58
        opacity: root.shown ? 1 : 0
        Behavior on opacity {
            NumberAnimation { duration: 120 }
        }

        CypherStyle.CypherShape {
            anchors.fill: parent
            cut: 10
            fill: "#e60a0a0f"
            stroke: root.off ? "#ff2d3d" : "#2de2ff"
            strokeWidth: 1.5
        }

        Text {
            id: cyWord
            x: 18
            anchors.verticalCenter: parent.verticalCenter
            width: 110
            text: (root.levelled ? root.kind : root.word).toUpperCase()
            elide: Text.ElideRight
            font.family: "Share Tech Mono"
            font.pixelSize: 13
            font.letterSpacing: 2
            color: root.off ? "#ff2d3d" : "#2de2ff"
        }

        Row {
            visible: root.levelled
            anchors.left: cyWord.right
            anchors.leftMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            spacing: 3

            Repeater {
                model: 20

                Rectangle {
                    required property int index
                    width: 9
                    height: 16
                    color: index < Math.round(root.level * 20) ? (root.muted ? "#ff2d3d" : "#2de2ff") : "#1a2de2ff"
                }
            }
        }

        Text {
            anchors.right: parent.right
            anchors.rightMargin: 18
            anchors.verticalCenter: parent.verticalCenter
            visible: root.levelled
            text: root.muted ? "MUTE" : String(root.value)
            font.family: "Oxanium"
            font.pixelSize: 24
            font.weight: Font.Bold
            color: root.muted ? "#ff2d3d" : "#e6e8ef"
        }
    }
}
