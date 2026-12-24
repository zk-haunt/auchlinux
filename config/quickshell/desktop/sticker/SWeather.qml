import QtQuick
import qs.common as Our
import qs.services
import qs.desktop.sticker.kit

// The weather as a sticker: a soft blob with the sky's glyph and the
// temperature, and what it's doing, where, and the day's high and low on a
// tag beside it when there's room.
Item {
    id: root

    property var config
    property bool covered: false
    readonly property string seed: config?.id ?? "weather"
    readonly property bool wide: width > height * 1.35
    readonly property bool clear: /clear|sun/i.test(Weather.condition)

    Tone {
        id: tone
        hue: root.clear ? Theme.yellow : Theme.blue
    }

    Cut {
        id: blob

        width: Math.min(root.height, root.width) * 0.96
        height: width
        x: root.wide ? root.height * 0.02 : (root.width - width) / 2
        y: (root.height - height) / 2
        shape: "cookie"
        lobes: 5
        depth: 0.07
        turn: 0.3
        fill: tone.fill
        seed: root.seed

        Column {
            anchors.centerIn: parent
            spacing: -blob.side * 0.03

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Weather.ready ? Weather.icon : "\u{F0595}"
                font.family: Our.Theme.iconFont
                font.pixelSize: blob.side * 0.2
                color: tone.deep
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Weather.ready ? Weather.temp + "°" : "…"
                font.family: Theme.fontFamily
                font.pixelSize: blob.side * 0.3
                font.weight: Font.Black
                color: tone.deep
            }
        }
    }

    Tag {
        visible: root.wide
        seed: root.seed + "tag"
        hue: tone.hue
        reading: Weather.ready ? Weather.condition : "No weather yet"
        note: Weather.ready ? (Weather.place ? Weather.place + "  ·  " : "") + Weather.high + "° / " + Weather.low + "°" : ""
        size: Math.max(0.8, Math.min(1.5, root.height / 150))
        room: root.width - blob.width - root.height * 0.12
        x: blob.x + blob.width + root.height * 0.06
        anchors.verticalCenter: parent.verticalCenter
    }
}
