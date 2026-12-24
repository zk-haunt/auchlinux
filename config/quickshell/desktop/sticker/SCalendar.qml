import QtQuick
import qs.common as Our
import qs.services
import qs.desktop.sticker.kit

// The date as a sticker: a soft square with the weekday and the day, a dot
// with how many to-dos are open, and the month and the next thing on a tag
// beside it when there's room.
Item {
    id: root

    property var config
    property bool covered: false
    readonly property string seed: config?.id ?? "calendar"
    readonly property bool wide: width > height * 1.35
    property date today: new Date()
    readonly property var next: CalendarDays.upcoming(1)[0] ?? null

    Timer {
        interval: 60000
        running: !root.covered
        repeat: true
        onTriggered: root.today = new Date()
    }

    Tone {
        id: tone
        hue: Theme.pink
    }

    Cut {
        id: page

        width: Math.min(root.height, root.width) * 0.92
        height: width
        x: root.wide ? root.height * 0.04 : (root.width - width) / 2
        y: (root.height - height) / 2
        shape: "soft"
        fill: tone.fill
        seed: root.seed

        Column {
            anchors.centerIn: parent
            spacing: -page.side * 0.05

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Qt.formatDate(root.today, "dddd").toUpperCase()
                font.family: Theme.fontFamily
                font.pixelSize: page.side * 0.1
                font.weight: Font.Bold
                font.letterSpacing: page.side * 0.01
                color: tone.deep
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.today.getDate()
                font.family: Theme.fontFamily
                font.pixelSize: page.side * 0.46
                font.weight: Font.Black
                color: tone.deep
            }
        }
    }

    // the to-dos still open
    Dot {
        visible: Todo.open.length > 0
        width: page.side * 0.28
        height: width
        x: page.x + page.width - width * 0.7
        y: page.y - height * 0.25
        seed: root.seed + "dot"
        hue: Theme.blue
        glyph: String(Todo.open.length)
        onClicked: {
            Our.Bus.cardPage = "todo";
            Our.Bus.card = "calendar";
        }
    }

    Tag {
        visible: root.wide
        seed: root.seed + "tag"
        hue: tone.hue
        reading: Qt.formatDate(root.today, "MMMM")
        note: root.next ? (root.next.date.toDateString() === root.today.toDateString() ? "Today" : Qt.formatDate(root.next.date, "ddd d")) + "  ·  " + root.next.title
            : Todo.open.length ? Todo.open.length + " to do" : "Nothing to do"
        size: Math.max(0.8, Math.min(1.5, root.height / 150))
        room: root.width - page.width - root.height * 0.16
        x: page.x + page.width + root.height * 0.08
        anchors.verticalCenter: parent.verticalCenter
    }
}
