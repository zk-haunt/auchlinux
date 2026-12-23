import QtQuick
import QtQuick.Effects
import qs.common
import qs.widgets

// The Music page's now-playing tile: cover, title, controls, volume and a
// seekable progress line; one short row when idle. `page` owns the state.
Rectangle {
    id: root

    required property var page

    readonly property var info: page.info

    width: parent ? parent.width : 0
    height: page.playing ? 106 : 60
    radius: 20
    color: Theme.tileFill

    Rectangle {
        id: idleDisc

        visible: !root.page.playing
        x: 14
        anchors.verticalCenter: parent.verticalCenter
        width: 38
        height: 38
        radius: 19
        color: Theme.primaryContainer

        Icon {
            anchors.centerIn: parent
            text: "\u{F0388}"
            font.pixelSize: 18
            color: Theme.primaryContainerContent
        }
    }

    Column {
        visible: !root.page.playing
        anchors.left: idleDisc.right
        anchors.leftMargin: 12
        anchors.right: replay.visible ? replay.left : parent.right
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2

        Label {
            width: parent.width
            text: "Nothing playing"
            elide: Text.ElideRight
            font.pixelSize: 15
            font.weight: Font.Bold
        }

        Label {
            width: parent.width
            text: root.page.recent.length ? "Last: " + root.page.recent[0].title : "Search YouTube, or open a playlist"
            elide: Text.ElideRight
            font.pixelSize: 11
            font.weight: Font.Normal
            color: Theme.textMuted
        }
    }

    BarButton {
        id: replay

        visible: !root.page.playing && root.page.recent.length > 0
        anchors.right: parent.right
        anchors.rightMargin: 14
        anchors.verticalCenter: parent.verticalCenter
        implicitHeight: 30
        icon: "\u{F040A}"
        text: "Play again"
        onClicked: root.page.play(root.page.recent[0].url, root.page.recent[0].title)
    }

    Item {
        id: cover

        visible: root.page.playing
        x: 12
        y: 12
        width: 60
        height: 60

        Rectangle {
            anchors.fill: parent
            radius: 12
            color: Theme.primaryContainer

            Icon {
                anchors.centerIn: parent
                text: "\u{F0388}"
                font.pixelSize: 24
                color: Theme.primaryContainerContent
            }
        }

        Image {
            id: art

            anchors.fill: parent
            source: root.page.playing && root.info.id ? "https://i.ytimg.com/vi/" + root.info.id + "/mqdefault.jpg" : ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            visible: false
        }

        Rectangle {
            id: artMask

            anchors.fill: parent
            radius: 12
            visible: false
            layer.enabled: true
        }

        MultiEffect {
            anchors.fill: parent
            source: art
            maskEnabled: true
            maskSource: artMask
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1
            opacity: art.status === Image.Ready ? 1 : 0
        }
    }

    Column {
        visible: root.page.playing
        anchors.left: cover.right
        anchors.leftMargin: 12
        anchors.right: addNow.left
        anchors.rightMargin: 6
        y: 10
        spacing: 1

        Label {
            width: parent.width
            text: root.info.title || "Playing"
            elide: Text.ElideRight
            font.pixelSize: 14
            font.weight: Font.Bold
        }

        Label {
            width: parent.width
            text: root.info.count > 1 ? (root.info.playlist ? root.info.playlist + " · " : "Queue · ") + root.info.index + " of " + root.info.count : "YouTube"
            elide: Text.ElideRight
            font.pixelSize: 11
            font.weight: Font.Normal
            color: Theme.textMuted
        }
    }

    BarButton {
        id: addNow

        visible: root.page.playing
        anchors.right: parent.right
        anchors.rightMargin: 10
        y: 8
        implicitHeight: 28
        icon: "\u{F0412}"
        tooltip: "Add this song to a playlist"
        onClicked: root.page.pending = { title: root.info.title, url: "now" }
    }

    Row {
        visible: root.page.playing
        x: 84
        y: 44
        spacing: 4

        Repeater {
            model: [
                { icon: "\u{F04AE}", act: "prev", big: false },
                { icon: root.page.paused ? "\u{F040A}" : "\u{F03E4}", act: "pause", big: true },
                { icon: "\u{F04AD}", act: "next", big: false },
                { icon: "\u{F04DB}", act: "stop", big: false }
            ]

            Rectangle {
                id: ctl

                required property var modelData

                anchors.verticalCenter: parent.verticalCenter
                width: modelData.big ? 40 : 32
                height: width
                radius: width / 2
                color: modelData.big ? Theme.primaryContainer : (ctlMouse.containsMouse ? Theme.tileFillHigh : "transparent")

                Icon {
                    anchors.centerIn: parent
                    text: ctl.modelData.icon
                    font.pixelSize: ctl.modelData.big ? 20 : 16
                    color: ctl.modelData.big ? Theme.primaryContainerContent : Theme.text
                }

                MouseArea {
                    id: ctlMouse

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.page.run([ctl.modelData.act])
                }
            }
        }
    }

    Slider {
        visible: root.page.playing
        x: 84 + 148 + 12
        y: 46
        width: root.width - x - 12
        height: 34
        icon: "\u{F057E}"
        value: Math.min(1, root.page.vol / 100)
        wheelAdjusts: false
        onMoved: v => root.page.setVolume(v * 100)
    }

    Label {
        id: posText

        visible: root.page.playing
        x: 14
        y: 85
        width: 34
        text: root.page.clock(root.page.pos)
        font.pixelSize: 10
        font.weight: Font.Normal
        color: Theme.textMuted
    }

    Item {
        visible: root.page.playing
        x: 50
        y: 82
        width: root.width - 100
        height: 18

        WavyBar {
            anchors.fill: parent
            value: root.info.duration > 0 ? root.page.pos / root.info.duration : 0
            animate: root.page.live && root.page.playing && !root.page.paused
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: m => root.page.seekTo(m.x / width * root.info.duration)
        }
    }

    Label {
        visible: root.page.playing
        anchors.right: parent.right
        anchors.rightMargin: 14
        y: 85
        width: 34
        horizontalAlignment: Text.AlignRight
        text: root.info.duration > 0 ? root.page.clock(root.info.duration) : "live"
        font.pixelSize: 10
        font.weight: Font.Normal
        color: Theme.textMuted
    }
}
