import QtQuick
import Quickshell
import qs.common
import qs.services
import qs.widgets

// Music card: cover, title, artist, wavy progress, controls.
Row {
    id: root

    readonly property var player: Media.player
    // shown: its card or hub tab in onmeds; embedding hosts set it
    property bool open: Bus.showing("media")

    function time(s) {
        s = Math.max(0, Math.floor(s));
        return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0");
    }

    spacing: 16

    // MPRIS doesn't push the position; ask for it while it can be seen.
    Timer {
        interval: 1000
        running: root.open && (root.player?.isPlaying ?? false)
        repeat: true
        triggeredOnStart: true
        onTriggered: root.player?.positionChanged()
    }

    Rectangle {
        width: 104
        height: 104
        radius: Theme.cr(22)
        color: Theme.tileFillHigh
        border.width: Theme.tileEdge
        border.color: Theme.tileEdgeColor
        clip: true

        Icon {
            anchors.centerIn: parent
            text: "\u{F075A}"
            font.pixelSize: 38
            color: Media.artAccent
        }

        Image {
            anchors.fill: parent
            source: root.player?.trackArtUrl ?? ""
            fillMode: Image.PreserveAspectCrop
            visible: status === Image.Ready
            asynchronous: true
        }
    }

    Column {
        width: parent.width - 120
        spacing: 4

        Label {
            width: parent.width
            text: root.player?.identity ?? ""
            elide: Text.ElideRight
            font.pixelSize: 10
            font.weight: Font.Bold
            font.letterSpacing: 1.5
            font.capitalization: Font.AllUppercase
            color: Media.artAccent
        }

        Label {
            width: parent.width
            text: root.player?.trackTitle || "Nothing playing"
            elide: Text.ElideRight
            font.pixelSize: 15
            font.weight: Font.Bold
        }

        Label {
            width: parent.width
            text: root.player?.trackArtist ?? ""
            elide: Text.ElideRight
            font.weight: Font.Normal
            color: Theme.textMuted
        }

        // current lyric line while open (services/Lyrics.qml)
        Text {
            id: lyricLine

            readonly property bool live: root.open
            // counted once, whatever the order
            property bool lyricsCounted: false
            function countLyrics(on) {
                if (on !== lyricsCounted) {
                    Lyrics.users += on ? 1 : -1;
                    lyricsCounted = on;
                }
            }
            onLiveChanged: countLyrics(live)
            Component.onCompleted: countLyrics(live)
            Component.onDestruction: countLyrics(false)

            width: parent.width
            visible: Lyrics.phase === "ok" && Lyrics.synced && Lyrics.cur >= 0 && (Lyrics.lines[Lyrics.cur]?.text ?? "") !== ""
            textFormat: Text.StyledText
            elide: Text.ElideRight
            maximumLineCount: 1
            font.family: Theme.font
            font.pixelSize: 12
            font.weight: Font.DemiBold
            text: visible ? Lyrics.karaoke(Lyrics.lines, Lyrics.cur, Lyrics.pos + 0.2, Media.artAccent, Theme.textMuted) : ""
        }

        Item {
            width: parent.width
            height: 26
            visible: (root.player?.lengthSupported ?? false) && (root.player?.length ?? 0) > 0

            WavyBar {
                id: wavy
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - times.width - 10
                value: seek.pressed ? seek.frac : (root.player?.position ?? 0) / Math.max(1, root.player?.length ?? 1)
                animate: root.open && (root.player?.isPlaying ?? false) && !seek.pressed
                color: Media.artAccent
            }

            // seek: press or drag (applies on release), or wheel 10 s per notch
            MouseArea {
                id: seek

                readonly property real frac: Math.max(0, Math.min(1, mouseX / Math.max(1, width)))

                anchors.left: wavy.left
                anchors.right: wavy.right
                anchors.verticalCenter: wavy.verticalCenter
                height: 22
                enabled: root.player?.canSeek ?? false
                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                preventStealing: true
                onReleased: if (root.player?.canSeek) root.player.position = frac * root.player.length
                onWheel: w => {
                    if (!root.player?.canSeek)
                        return;
                    const to = root.player.position + (w.angleDelta.y > 0 ? 10 : -10);
                    root.player.position = Math.max(0, Math.min(root.player.length - 1, to));
                }
            }

            Label {
                id: times
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: root.time(seek.pressed ? seek.frac * (root.player?.length ?? 0) : root.player?.position ?? 0) + " / " + root.time(root.player?.length ?? 0)
                font.pixelSize: 10
                font.weight: seek.pressed ? Font.Bold : Font.Normal
                color: seek.pressed ? Media.artAccent : Theme.textMuted
            }
        }

        Row {
            spacing: 6

            BarButton {
                implicitWidth: 36
                implicitHeight: 36
                icon: "\u{F04AE}"
                visible: root.player?.canGoPrevious ?? false
                onClicked: root.player.previous()
            }

            BarButton {
                implicitWidth: 44
                implicitHeight: 36
                icon: root.player?.isPlaying ? "\u{F03E4}" : "\u{F040A}"
                active: true
                activeFill: Media.artAccent
                activeContent: Media.artInk
                onClicked: root.player?.togglePlaying()
            }

            BarButton {
                implicitWidth: 36
                implicitHeight: 36
                icon: "\u{F04AD}"
                visible: root.player?.canGoNext ?? false
                onClicked: root.player.next()
            }

            BarButton {
                implicitWidth: 36
                implicitHeight: 36
                icon: "\u{F03CC}"
                visible: root.player?.canRaise ?? false
                tooltip: "Show the player"
                onClicked: {
                    Bus.card = "";
                    root.player.raise();
                }
            }
        }
    }
}
