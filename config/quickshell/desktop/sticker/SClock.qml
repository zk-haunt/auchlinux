import QtQuick
import qs.common as Our
import qs.desktop.sticker.kit

// The clock as a sticker: a scalloped face with two hands, and the time and
// the day on a tag beside it when there's room.
Item {
    id: root

    property var config
    property bool covered: false
    readonly property string seed: config?.id ?? "clock"
    readonly property bool wide: width > height * 1.35
    property date now: new Date()

    Timer {
        interval: 5000
        running: !root.covered
        repeat: true
        triggeredOnStart: true
        onTriggered: root.now = new Date()
    }

    Tone {
        id: tone
        hue: Theme.blue
    }

    Cut {
        id: face

        width: Math.min(root.height, root.width) * 0.96
        height: width
        x: root.wide ? root.height * 0.02 : (root.width - width) / 2
        y: (root.height - height) / 2
        shape: "cookie"
        lobes: 12
        depth: 0.055
        fill: tone.fill
        seed: root.seed

        Repeater {
            model: 12

            Rectangle {
                required property int index
                width: face.side * (index % 3 ? 0.03 : 0.045)
                height: width
                radius: width / 2
                color: tone.deep
                opacity: index % 3 ? 0.4 : 0.85
                x: face.width / 2 + Math.sin(index * Math.PI / 6) * face.side * 0.32 - width / 2
                y: face.height / 2 - Math.cos(index * Math.PI / 6) * face.side * 0.32 - height / 2
            }
        }

        // the hours
        Rectangle {
            width: face.side * 0.06
            height: face.side * 0.22
            radius: width / 2
            color: tone.deep
            x: face.width / 2 - width / 2
            y: face.height / 2 - height + width / 2
            transformOrigin: Item.Bottom
            rotation: (root.now.getHours() % 12 + root.now.getMinutes() / 60) * 30
        }
        // the minutes
        Rectangle {
            width: face.side * 0.04
            height: face.side * 0.32
            radius: width / 2
            color: Qt.darker(Theme.red, 1.15)
            x: face.width / 2 - width / 2
            y: face.height / 2 - height + width / 2
            transformOrigin: Item.Bottom
            rotation: root.now.getMinutes() * 6
        }
        Rectangle {
            anchors.centerIn: parent
            width: face.side * 0.09
            height: width
            radius: width / 2
            color: Theme.stickerPaper
            border.width: face.side * 0.02
            border.color: tone.deep
        }
    }

    Tag {
        visible: root.wide
        seed: root.seed + "tag"
        hue: Theme.accent
        reading: Qt.formatTime(root.now, Our.Prefs.clock24h ? "HH:mm" : "h:mm AP")
        note: Qt.formatDate(root.now, "dddd d MMMM")
        size: Math.max(0.8, Math.min(1.6, root.height / 150))
        room: root.width - face.width - root.height * 0.12
        x: face.x + face.width + root.height * 0.06
        anchors.verticalCenter: parent.verticalCenter
    }
}
