import QtQuick
import qs.common
import qs.services
import qs.widgets

// What's playing on the lock: cover, title, artist, prev/play/next without
// unlocking (`used` returns the keyboard). With Prefs.lockLyrics, the line
// being sung (after impasto); the card grows upwards.
Rectangle {
    id: media

    readonly property var player: Media.player

    signal used

    // "" when none
    readonly property bool reading: visible && Prefs.lockLyrics
    readonly property string line: reading && Lyrics.phase === "ok" && Lyrics.synced && Lyrics.cur >= 0
        ? (Lyrics.lines[Lyrics.cur]?.text ?? "").trim() : ""
    // kept between lines so the card doesn't fold
    readonly property bool sung: reading && Lyrics.phase === "ok" && Lyrics.synced && (media.player?.isPlaying ?? false)

    // counted once, whatever the order
    property bool lyricsCounted: false
    function countLyrics(on) {
        if (on !== lyricsCounted) {
            Lyrics.users += on ? 1 : -1;
            lyricsCounted = on;
        }
    }
    onReadingChanged: countLyrics(reading)
    Component.onCompleted: countLyrics(reading)
    Component.onDestruction: countLyrics(false)

    visible: Media.present
    width: 420
    height: 88 + (sung ? 40 : 0)
    clip: true

    Behavior on height {
        NumberAnimation {
            duration: 220
            easing.type: Easing.OutCubic
        }
    }
    radius: 24
    color: Qt.rgba(0, 0, 0, 0.32)
    border.width: 1
    border.color: Qt.rgba(1, 1, 1, 0.14)

    // clicks go to the player, not the sign-in
    MouseArea {
        anchors.fill: parent
    }

    // top 88 px: cover, title, buttons
    Item {
        id: head

        width: parent.width
        height: 88
    }

    Rectangle {
        id: cover

        x: 12
        anchors.verticalCenter: head.verticalCenter
        width: 64
        height: 64
        radius: 14
        color: Qt.rgba(1, 1, 1, 0.12)
        clip: true

        Icon {
            anchors.centerIn: parent
            text: "\u{F075A}"
            font.pixelSize: 26
            color: Qt.rgba(1, 1, 1, 0.7)
        }

        Image {
            anchors.fill: parent
            source: media.player?.trackArtUrl ?? ""
            sourceSize.width: 128
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            visible: status === Image.Ready
        }
    }

    Column {
        anchors.left: cover.right
        anchors.leftMargin: 14
        anchors.right: buttons.left
        anchors.rightMargin: 10
        anchors.verticalCenter: head.verticalCenter
        spacing: 2

        Label {
            width: parent.width
            text: media.player?.trackTitle || "Nothing playing"
            elide: Text.ElideRight
            font.pixelSize: 14
            font.weight: Font.Bold
            color: "white"
        }

        Label {
            width: parent.width
            text: media.player?.trackArtist ?? ""
            visible: text !== ""
            elide: Text.ElideRight
            font.pixelSize: 12
            color: Qt.rgba(1, 1, 1, 0.7)
        }
    }

    Row {
        id: buttons

        anchors.right: parent.right
        anchors.rightMargin: 12
        anchors.verticalCenter: head.verticalCenter
        spacing: 4

        Repeater {
            model: [
                { act: "previous", icon: "\u{F04AE}" },
                { act: "toggle", icon: "" },
                { act: "next", icon: "\u{F04AD}" }
            ]

            Rectangle {
                id: mbtn

                required property var modelData
                readonly property bool main: modelData.act === "toggle"
                readonly property bool can: main ? (media.player?.canTogglePlaying ?? false)
                    : modelData.act === "next" ? (media.player?.canGoNext ?? false) : (media.player?.canGoPrevious ?? false)

                anchors.verticalCenter: parent.verticalCenter
                width: main ? 46 : 38
                height: width
                radius: width / 2
                opacity: can ? 1 : 0.35
                color: main ? Theme.primary : mArea.containsMouse ? Qt.rgba(1, 1, 1, 0.16) : "transparent"

                Icon {
                    anchors.centerIn: parent
                    text: mbtn.main ? (media.player?.isPlaying ? "\u{F03E4}" : "\u{F040A}") : mbtn.modelData.icon
                    font.pixelSize: mbtn.main ? 20 : 18
                    color: mbtn.main ? Theme.primaryContent : "white"
                }

                MouseArea {
                    id: mArea
                    anchors.fill: parent
                    enabled: mbtn.can
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (mbtn.main)
                            media.player.togglePlaying();
                        else if (mbtn.modelData.act === "next")
                            media.player.next();
                        else
                            media.player.previous();
                        media.used();
                    }
                }
            }
        }
    }

    Rectangle {
        x: 18
        y: 88
        width: parent.width - 36
        height: 1
        visible: media.sung
        color: Qt.rgba(1, 1, 1, 0.12)
    }

    Label {
        id: lyric

        x: 18
        y: 89
        width: parent.width - 36
        height: 38
        visible: media.sung
        text: media.line || "\u266A"
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideRight
        font.pixelSize: 14
        font.italic: true
        font.weight: Font.Medium
        color: Qt.rgba(1, 1, 1, media.line ? 0.92 : 0.5)

        onTextChanged: fadeIn.restart()

        NumberAnimation {
            id: fadeIn

            target: lyric
            property: "opacity"
            from: 0.15
            to: 1
            duration: 260
        }
    }
}
