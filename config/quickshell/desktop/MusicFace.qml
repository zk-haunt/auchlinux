import QtQuick
import Quickshell
import Quickshell.Services.Mpris
import qs.common
import qs.services
import qs.widgets

// Music widget (services/Media.qml):
//   card     cover, title, artist, progress, controls
//   compact  cover, title, play/pause
//   mono     on the near-black block
//   capsule  record player (MusicCapsule, below)
Item {
    id: root

    property var config
    // the desktop under windows (services/DesktopCover.qml): paused
    property bool covered: false
    readonly property string style: config?.style ?? "card"
    readonly property var player: Media.player
    readonly property real pad: Math.min(16, height * 0.12)
    readonly property bool mono: style === "mono"
    readonly property bool capsule: style === "capsule"
    // The card's parts: progress and previous / next.
    readonly property bool full: style === "card" || mono

    WidgetCard {
        visible: !root.mono && !root.capsule
    }

    WidgetCard.MonoBox {
        visible: root.mono
    }

    // MPRIS doesn't push the position: ask while something plays.
    Timer {
        interval: 1000
        running: (root.full || root.capsule) && (root.player?.isPlaying ?? false) && !root.covered
        repeat: true
        onTriggered: root.player?.positionChanged()
    }

    Loader {
        anchors.fill: parent
        active: root.capsule
        sourceComponent: Component {
            MusicCapsule {
                covered: root.covered
            }
        }
    }

    Rectangle {
        id: cover

        visible: !root.capsule
        x: root.pad
        y: root.pad
        width: root.height - 2 * root.pad
        height: width
        radius: root.mono ? 4 : Math.min(18, width / 5)
        color: Theme.tileFillHigh

        Icon {
            anchors.centerIn: parent
            text: "\u{F075A}"
            font.pixelSize: parent.width * 0.4
            color: Theme.textMuted
        }

        Image {
            anchors.fill: parent
            source: root.player?.trackArtUrl ?? ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            sourceSize.width: 256
            visible: status === Image.Ready
            layer.enabled: true
            layer.effect: RoundMask {
                radius: cover.radius
            }
        }
    }

    Column {
        visible: !root.capsule
        anchors.left: cover.right
        anchors.leftMargin: root.pad
        anchors.right: parent.right
        anchors.rightMargin: root.pad
        anchors.verticalCenter: parent.verticalCenter
        spacing: 4

        Label {
            width: parent.width
            text: root.player?.trackTitle || "Nothing playing"
            elide: Text.ElideRight
            font.family: root.mono ? Theme.monoFont : Theme.font
            font.pixelSize: Math.max(12, root.height * 0.13)
            font.weight: Font.Bold
            color: root.player ? Theme.text : Theme.textMuted
        }

        Label {
            width: parent.width
            visible: root.player !== null
            text: root.player?.trackArtist ?? ""
            elide: Text.ElideRight
            font.family: root.mono ? Theme.monoFont : Theme.font
            font.pixelSize: Math.max(10, root.height * 0.095)
            font.weight: root.mono ? Font.Bold : Font.Normal
            color: root.mono ? Theme.tertiary : Theme.textMuted
        }

        Item {
            width: 1
            height: 4
            visible: root.full
        }

        Rectangle {
            width: parent.width
            height: root.mono ? 6 : 4
            radius: height / 2
            visible: root.full && root.player !== null && (root.player?.lengthSupported ?? false)
            color: root.mono ? Theme.withAlpha(Theme.text, 0.18) : Theme.tileFillHigh

            Rectangle {
                width: parent.width * (faceSeek.pressed ? faceSeek.frac : Math.min(1, (root.player?.position ?? 0) / Math.max(1, root.player?.length ?? 1)))
                height: parent.height
                radius: parent.radius
                color: root.mono ? Theme.secondary : Media.artAccent
            }

            // press or drag to seek (on release), the wheel for 10 s a notch
            MouseArea {
                id: faceSeek

                readonly property real frac: Math.max(0, Math.min(1, mouseX / Math.max(1, width)))

                anchors.fill: parent
                anchors.topMargin: -8
                anchors.bottomMargin: -8
                enabled: (root.player?.canSeek ?? false) && WidgetStore.editing === ""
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
        }

        Row {
            spacing: 6
            visible: root.player !== null

            BarButton {
                visible: root.full
                implicitHeight: 30
                icon: "\u{F04AE}"
                onClicked: root.player?.previous()
            }

            BarButton {
                implicitHeight: 30
                implicitWidth: 44
                icon: root.player?.isPlaying ? "\u{F03E4}" : "\u{F040A}"
                active: true
                activeFill: Theme.primary
                activeContent: Theme.primaryContent
                onClicked: root.player?.togglePlaying()
            }

            BarButton {
                visible: root.full
                implicitHeight: 30
                icon: "\u{F04AD}"
                onClicked: root.player?.next()
            }
        }
    }

    // Music widget "capsule" (after Persona-Quickshell, our own drawing): a
    // record player in a pill; the cover is the label, it spins while playing,
    // the arm lifts on pause. Title, artist, seek groove, three keys.
    component MusicCapsule: Item {
        id: root

        property var player: Media.player
        // the desktop under windows: the record stops turning
        property bool covered: false

        readonly property bool playing: player?.isPlaying ?? false
        readonly property real pad: Math.round(Math.max(8, height * 0.09))
        readonly property real disc: height - 2 * pad
        readonly property color accent: Media.artAccent

        // the body: the widgets' glass, as a capsule
        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: Theme.withAlpha(Theme.surfaceContainerLowest, 0.74)
            border.width: 1
            border.color: Theme.islandBorder

            // the cover's colour, coming in from the record's side
            Rectangle {
                anchors.fill: parent
                anchors.margins: 1
                radius: height / 2
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: Theme.withAlpha(root.accent, 0.2) }
                    GradientStop { position: 0.6; color: Theme.withAlpha(root.accent, 0) }
                }
            }

            // a shine on the top half
            Rectangle {
                anchors.fill: parent
                anchors.margins: 1
                radius: height / 2
                gradient: Gradient {
                    GradientStop { position: 0; color: Qt.rgba(1, 1, 1, Theme.dark ? 0.07 : 0.3) }
                    GradientStop { position: 0.5; color: Qt.rgba(1, 1, 1, 0) }
                }
            }
        }

        // the record
        Item {
            id: deck

            x: root.pad
            y: root.pad
            width: root.disc
            height: root.disc

            Item {
                id: record

                anchors.fill: parent

                Rectangle {
                    anchors.fill: parent
                    radius: width / 2
                    color: "#161616"
                    border.width: 1
                    border.color: Qt.rgba(1, 1, 1, 0.08)
                }

                // the grooves
                Repeater {
                    model: 5

                    Rectangle {
                        required property int index
                        anchors.centerIn: parent
                        width: record.width * (0.9 - index * 0.075)
                        height: width
                        radius: width / 2
                        color: "transparent"
                        border.width: 1
                        border.color: Qt.rgba(1, 1, 1, index % 2 ? 0.035 : 0.06)
                    }
                }

                // the label: the cover, or the accent and a note
                Rectangle {
                    id: label

                    anchors.centerIn: parent
                    width: record.width * 0.48
                    height: width
                    radius: width / 2
                    color: root.accent

                    Icon {
                        anchors.centerIn: parent
                        visible: art.status !== Image.Ready
                        text: "\u{F075A}"
                        font.pixelSize: parent.width * 0.4
                        color: Media.artInk
                    }

                    Image {
                        id: art

                        anchors.fill: parent
                        source: root.player?.trackArtUrl ?? ""
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        sourceSize.width: 256
                        visible: status === Image.Ready
                        layer.enabled: true
                        layer.effect: RoundMask {
                            circle: true
                        }
                    }
                }

                // the spindle
                Rectangle {
                    anchors.centerIn: parent
                    width: Math.max(4, record.width * 0.05)
                    height: width
                    radius: width / 2
                    color: "#d8d8d8"
                    border.width: 1
                    border.color: "#161616"
                }
            }

            // 20 rpm, held on pause
            NumberAnimation {
                target: record
                property: "rotation"
                from: 0
                to: 360
                duration: 3000
                loops: Animation.Infinite
                running: true
                paused: !root.playing || root.covered
            }

            // the light on the vinyl: it stays put while the record turns
            Rectangle {
                anchors.fill: parent
                radius: width / 2
                rotation: -40
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.3; color: Qt.rgba(1, 1, 1, 0) }
                    GradientStop { position: 0.5; color: Qt.rgba(1, 1, 1, 0.07) }
                    GradientStop { position: 0.7; color: Qt.rgba(1, 1, 1, 0) }
                }
            }

            // arm on the grooves while playing, aside when not
            Item {
                id: arm

                x: deck.width * 0.93
                y: deck.height * 0.04
                rotation: root.playing ? 16 : -16

                Behavior on rotation {
                    NumberAnimation {
                        duration: 450
                        easing.type: Easing.OutCubic
                    }
                }

                Rectangle {
                    x: -width / 2
                    width: Math.max(2, deck.width * 0.03)
                    height: deck.height * 0.54
                    radius: width / 2
                    color: Theme.dark ? "#cfcfcf" : "#8a8a8a"

                    // the head at the end
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        width: parent.width * 2.6
                        height: width * 1.5
                        radius: 2
                        color: parent.color
                    }
                }

                // the pivot
                Rectangle {
                    x: -width / 2
                    y: -width / 2
                    width: Math.max(8, deck.width * 0.11)
                    height: width
                    radius: width / 2
                    color: Theme.dark ? "#3a3a3a" : "#d0d0d0"
                    border.width: 1
                    border.color: Theme.dark ? "#cfcfcf" : "#8a8a8a"
                }
            }
        }

        // the speaker at the end: two rows of holes
        Grid {
            anchors.verticalCenter: parent.verticalCenter
            x: parent.width - root.height * 0.26 - width / 2
            columns: 2
            spacing: Math.max(3, root.height * 0.03)

            Repeater {
                model: 8

                Rectangle {
                    width: Math.max(3, root.height * 0.028)
                    height: width
                    radius: width / 2
                    color: root.playing ? Theme.withAlpha(root.accent, 0.75) : Theme.withAlpha(Theme.textMuted, 0.3)

                    Behavior on color {
                        ColorAnimation {
                            duration: 300
                        }
                    }
                }
            }
        }

        Column {
            id: info

            anchors.left: deck.right
            anchors.leftMargin: root.pad + root.disc * 0.14
            anchors.right: parent.right
            anchors.rightMargin: root.height * 0.44
            anchors.verticalCenter: parent.verticalCenter
            spacing: Math.max(2, root.height * 0.03)

            Label {
                width: parent.width
                text: root.player?.trackTitle || "Nothing playing"
                elide: Text.ElideRight
                font.pixelSize: Math.max(12, root.height * 0.125)
                font.weight: Font.Bold
                color: root.player ? Theme.text : Theme.textMuted
            }

            Label {
                width: parent.width
                visible: root.player !== null
                text: root.player?.trackArtist ?? ""
                elide: Text.ElideRight
                font.pixelSize: Math.max(10, root.height * 0.09)
                color: Theme.textMuted
            }

            Item {
                width: 1
                height: Math.max(2, root.height * 0.03)
            }

            // seek: press/drag (on release) or wheel 10 s a notch
            Rectangle {
                width: parent.width
                height: 4
                radius: 2
                visible: root.player !== null && (root.player?.lengthSupported ?? false)
                color: Theme.tileFillHigh

                Rectangle {
                    width: parent.width * (seek.pressed ? seek.frac : Math.min(1, (root.player?.position ?? 0) / Math.max(1, root.player?.length ?? 1)))
                    height: parent.height
                    radius: parent.radius
                    color: root.accent
                }

                MouseArea {
                    id: seek

                    readonly property real frac: Math.max(0, Math.min(1, mouseX / Math.max(1, width)))

                    anchors.fill: parent
                    anchors.topMargin: -8
                    anchors.bottomMargin: -8
                    enabled: (root.player?.canSeek ?? false) && WidgetStore.editing === ""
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
            }

            Item {
                width: 1
                height: Math.max(2, root.height * 0.03)
            }

            Row {
                spacing: Math.max(6, root.height * 0.06)
                visible: root.player !== null

                Key {
                    anchors.verticalCenter: parent.verticalCenter
                    size: Math.max(24, root.height * 0.22)
                    icon: "\u{F04AE}"
                    fill: Theme.tileFillHigh
                    ink: Theme.text
                    onClicked: root.player?.previous()
                }

                Key {
                    anchors.verticalCenter: parent.verticalCenter
                    size: Math.max(30, root.height * 0.28)
                    icon: root.playing ? "\u{F03E4}" : "\u{F040A}"
                    fill: root.accent
                    ink: Media.artInk
                    onClicked: root.player?.togglePlaying()
                }

                Key {
                    anchors.verticalCenter: parent.verticalCenter
                    size: Math.max(24, root.height * 0.22)
                    icon: "\u{F04AD}"
                    fill: Theme.tileFillHigh
                    ink: Theme.text
                    onClicked: root.player?.next()
                }
            }
        }
    }

    // a round key that gives a little under the finger
    component Key: Item {
        id: key

        property real size: 30
        property string icon
        property color fill
        property color ink
        signal clicked

        width: size
        height: size

        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: key.fill
            scale: keyMouse.pressed ? 0.9 : 1

            Behavior on scale {
                NumberAnimation {
                    duration: 90
                }
            }

            // a raised top
            Rectangle {
                anchors.fill: parent
                radius: width / 2
                gradient: Gradient {
                    GradientStop { position: 0; color: Qt.rgba(1, 1, 1, keyMouse.containsMouse ? 0.22 : 0.14) }
                    GradientStop { position: 0.55; color: Qt.rgba(1, 1, 1, 0) }
                }
            }

            Icon {
                anchors.centerIn: parent
                text: key.icon
                font.pixelSize: key.size * 0.5
                color: key.ink
            }
        }

        MouseArea {
            id: keyMouse

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: key.clicked()
        }
    }
}
