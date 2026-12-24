import QtQuick
import qs.services
import qs.desktop
import qs.desktop.sticker.kit

// What plays, as a sticker: the cover cut round with a white edge, the
// title and the artist on a tag, and round keys (previous, play, next) as
// little dots when there's room; a play dot on the cover when not.
Item {
    id: root

    property var config
    property bool covered: false
    readonly property string seed: config?.id ?? "music"
    readonly property bool wide: width > height * 1.35
    readonly property var player: Media.player
    readonly property bool playing: player?.isPlaying ?? false

    Tone {
        id: tone
        hue: Media.artAccent
    }

    Cut {
        id: disc

        width: Math.min(root.height, root.width) * 0.94
        height: width
        x: root.wide ? root.height * 0.03 : (root.width - width) / 2
        y: (root.height - height) / 2
        shape: "circle"
        fill: tone.fill
        seed: root.seed

        Text {
            anchors.centerIn: parent
            visible: art.status !== Image.Ready
            text: "\u{F075A}"
            font.family: Theme.fontMono
            font.pixelSize: disc.side * 0.3
            color: tone.deep
        }

        Image {
            id: art
            anchors.fill: parent
            anchors.margins: disc.edge
            source: root.player?.trackArtUrl ?? ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            sourceSize.width: 320
            visible: status === Image.Ready
            layer.enabled: true
            layer.effect: RoundMask {
                circle: true
            }
        }
    }

    Dot {
        visible: !root.wide && root.player !== null
        width: disc.side * 0.3
        height: width
        x: disc.x + disc.width - width * 0.85
        y: disc.y + disc.height - height * 0.85
        seed: root.seed + "play"
        hue: Theme.accent
        glyph: root.playing ? "\u{F03E4}" : "\u{F040A}"
        onClicked: root.player?.togglePlaying()
    }

    Column {
        visible: root.wide
        x: disc.x + disc.width + root.height * 0.06
        anchors.verticalCenter: parent.verticalCenter
        spacing: root.height * 0.06

        Tag {
            seed: root.seed + "tag"
            hue: tone.hue
            reading: root.player?.trackTitle || "Nothing playing"
            note: root.player?.trackArtist ?? ""
            size: Math.max(0.8, Math.min(1.4, root.height / 160))
            room: root.width - disc.width - root.height * 0.14
        }

        Row {
            visible: root.player !== null
            x: root.height * 0.04
            spacing: root.height * 0.05

            Repeater {
                model: [["\u{F04AE}", "previous"], [root.playing ? "\u{F03E4}" : "\u{F040A}", "toggle"], ["\u{F04AD}", "next"]]

                Dot {
                    required property var modelData
                    width: root.height * (modelData[1] === "toggle" ? 0.3 : 0.24)
                    height: width
                    seed: root.seed + modelData[1]
                    hue: modelData[1] === "toggle" ? Theme.accent : Theme.stickerPaper
                    glyph: modelData[0]
                    onClicked: modelData[1] === "toggle" ? root.player?.togglePlaying() : modelData[1] === "next" ? root.player?.next() : root.player?.previous()
                }
            }
        }
    }
}
