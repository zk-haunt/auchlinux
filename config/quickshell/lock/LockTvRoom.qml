import QtQuick
import QtQuick.Effects
import Quickshell.Io
import qs.common
import qs.services
import qs.widgets

// TV room lock look (draws only; after an r/unixporn rice): a night room
// with shelf, poster, hi-fi and lamp around a CRT that switches on. Its
// screen shows the wallpaper (or cover), time and password box; a wrong
// password fills it with static. Colours from the wallpaper.
Item {
    id: look

    required property Item surface
    readonly property var ctx: surface.context
    readonly property int typed: ctx.text.length
    property bool denied: false
    // screen on as the look shows
    property real power: 0
    readonly property real tvW: Math.min(width * 0.42, 760)
    readonly property real tvH: tvW * 0.78
    readonly property color wood: Qt.darker(Qt.tint("#3a2a1e", Theme.withAlpha(Theme.primary, 0.12)), 1.0)

    Connections {
        target: look.ctx
        function onFailed() {
            look.denied = true;
            deniedTimer.restart();
        }
    }

    Timer {
        id: deniedTimer
        interval: 900
        onTriggered: look.denied = false
    }

    onVisibleChanged: {
        power = 0;
        if (visible)
            switchOn.restart();
    }

    NumberAnimation {
        id: switchOn
        target: look
        property: "power"
        from: 0
        to: 1
        duration: 700
        easing.type: Easing.OutCubic
    }

    // ── the room ──────────────────────────────────────────────────────────
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.tint("#120d0a", Theme.withAlpha(Theme.primary, 0.08)) }
            GradientStop { position: 0.72; color: Qt.tint("#1d1510", Theme.withAlpha(Theme.tertiary, 0.08)) }
            GradientStop { position: 0.721; color: "#0b0807" }
            GradientStop { position: 1; color: "#070505" }
        }
    }

    // lamp glow, and the TV's on the wall
    Rectangle {
        x: look.width * 0.68
        y: look.height * 0.05
        width: look.width * 0.5
        height: width
        radius: width / 2
        opacity: 0.22
        gradient: Gradient {
            GradientStop { position: 0; color: "#ffcf8a" }
            GradientStop { position: 1; color: "transparent" }
        }
    }
    Rectangle {
        anchors.centerIn: tv
        width: look.tvW * 1.7
        height: look.tvH * 1.5
        radius: width / 2
        opacity: 0.07 * look.power
        color: Theme.primary
        layer.enabled: true
        layer.effect: MultiEffect {
            blurEnabled: true
            blur: 1
            blurMax: 64
        }
    }

    // ── the shelf, left: books and tapes ─────────────────────────────────
    Item {
        id: shelf

        x: look.width * 0.05
        y: look.height * 0.2
        width: look.width * 0.2
        height: look.height * 0.52

        Repeater {
            model: 3

            Item {
                id: board

                required property int index
                y: (index + 1) * shelf.height / 3 - 10
                width: shelf.width
                height: 10

                Rectangle {
                    anchors.fill: parent
                    color: look.wood
                    radius: 2
                }

                // what stands on it
                Row {
                    anchors.bottom: parent.top
                    x: 10 + board.index * 14
                    spacing: 3

                    Repeater {
                        model: 9 - board.index * 2

                        Rectangle {
                            required property int index
                            readonly property var inks: [Theme.primary, Theme.secondary, Theme.tertiary, "#7a5a44", "#4a5a6a", "#6a4a5a", Theme.primaryContainer, "#8a7a5a"]
                            width: 11 + (index * 7 + board.index * 5) % 9
                            height: shelf.height / 3 - 34 - (index * 13 + board.index * 7) % 26
                            radius: 1
                            color: Qt.darker(inks[(index + board.index * 3) % inks.length], 1.5)
                            border.width: 1
                            border.color: Qt.rgba(0, 0, 0, 0.4)

                            Rectangle {
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: parent.height * 0.18
                                width: parent.width - 4
                                height: 2
                                color: Qt.rgba(1, 1, 1, 0.18)
                            }
                        }
                    }
                }

                // tapes at the end of the middle board
                Column {
                    visible: board.index === 1
                    anchors.bottom: parent.top
                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    spacing: 2

                    Repeater {
                        model: 4

                        Rectangle {
                            required property int index
                            width: shelf.width * 0.32
                            height: 16
                            radius: 2
                            color: "#151515"
                            border.width: 1
                            border.color: "#2a2a2a"

                            Rectangle {
                                anchors.centerIn: parent
                                width: parent.width * 0.6
                                height: 8
                                color: index % 2 ? Qt.lighter(Theme.tertiary, 1.1) : "#e8e0d0"
                                opacity: 0.8
                            }
                        }
                    }
                }
            }
        }
    }

    // ── the poster and the hi-fi, right ───────────────────────────────────
    Rectangle {
        id: poster

        x: look.width * 0.75
        y: look.height * 0.14
        width: look.width * 0.15
        height: width * 1.4
        rotation: 2.5
        color: "#d8d0c0"
        border.width: 1
        border.color: "#000000"

        Image {
            anchors.fill: parent
            anchors.margins: 8
            anchors.bottomMargin: 34
            source: Wallpapers.thumb(Wallpapers.current)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            opacity: 0.85
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 7
            text: Qt.formatDate(look.surface.now, "MMMM").toUpperCase()
            font.family: Theme.font
            font.pixelSize: 15
            font.weight: Font.Black
            font.letterSpacing: 4
            color: "#2a2018"
        }
    }

    Rectangle {
        x: look.width * 0.74
        y: look.height * 0.72 - height
        width: look.width * 0.17
        height: width * 0.32
        radius: 4
        color: "#1a1716"
        border.width: 1
        border.color: "#302a26"

        Row {
            anchors.centerIn: parent
            spacing: parent.width * 0.3

            Repeater {
                model: 2

                Rectangle {
                    width: look.width * 0.05
                    height: width
                    radius: width / 2
                    color: "#0d0b0a"
                    border.width: 3
                    border.color: "#2a2422"

                    Rectangle {
                        anchors.centerIn: parent
                        width: parent.width * 0.3
                        height: width
                        radius: width / 2
                        color: "#24201e"
                    }
                }
            }
        }
        // lit while playing
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 8
            width: 6
            height: 6
            radius: 3
            color: Media.playing ? Theme.primary : "#3a3330"
        }
    }

    // ── the television ────────────────────────────────────────────────────
    Rectangle {
        id: tv

        anchors.horizontalCenter: parent.horizontalCenter
        y: look.height * 0.72 - height + look.tvH * 0.04
        width: look.tvW
        height: look.tvH
        radius: 26
        gradient: Gradient {
            GradientStop { position: 0; color: "#3a332e" }
            GradientStop { position: 1; color: "#211d1a" }
        }
        border.width: 2
        border.color: "#4a423c"

        // its legs
        Repeater {
            model: 2

            Rectangle {
                required property int index
                x: index ? tv.width * 0.78 : tv.width * 0.16
                y: tv.height - 2
                width: 16
                height: look.tvH * 0.06
                color: "#1a1715"
            }
        }

        // the knobs, at the side
        Column {
            anchors.right: parent.right
            anchors.rightMargin: tv.width * 0.045
            anchors.verticalCenter: parent.verticalCenter
            spacing: 18

            Repeater {
                model: 2

                Rectangle {
                    width: tv.width * 0.06
                    height: width
                    radius: width / 2
                    color: "#15120f"
                    border.width: 2
                    border.color: "#5a5048"

                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 3
                        width: 3
                        height: parent.height / 2 - 3
                        color: "#8a7a6a"
                    }
                }
            }

            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 8
                height: 8
                radius: 4
                color: look.power > 0.5 ? "#ff5040" : "#401814"
            }
        }

        // the screen
        Rectangle {
            id: screen

            x: tv.width * 0.06
            y: tv.height * 0.08
            width: tv.width * 0.76
            height: tv.height * 0.84
            radius: 34
            color: "#050505"
            clip: true

            Item {
                id: picture

                anchors.fill: parent
                // switch-on: a bright line opening up
                transform: Scale {
                    origin.x: picture.width / 2
                    origin.y: picture.height / 2
                    xScale: Math.min(1, look.power * 2.2)
                    yScale: Math.max(0.01, (look.power - 0.35) / 0.65)
                }

                Image {
                    anchors.fill: parent
                    source: Media.present && Media.art ? Media.art : Wallpapers.thumb(Wallpapers.current)
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    opacity: 0.55
                }

                // time and password
                Column {
                    anchors.centerIn: parent
                    spacing: 10

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: Qt.formatTime(look.surface.now, Prefs.clock24h ? "HH:mm" : "h:mm")
                        font.family: Theme.font
                        font.pixelSize: Math.round(screen.height * 0.22)
                        font.weight: Font.Bold
                        color: "#f4f0ff"
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: look.ctx.action === "poweroff" ? "PASSWORD TO SWITCH OFF" : look.ctx.action === "reboot" ? "PASSWORD TO RESTART" : look.ctx.busy ? "CHECKING…" : look.denied ? "WRONG PASSWORD" : "ENTER PASSWORD"
                        font.family: Theme.monoFont
                        font.pixelSize: 15
                        font.letterSpacing: 3
                        color: look.denied ? "#ff7a6a" : "#e8e4f0"
                    }
                    // a dot per character
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: screen.width * 0.56
                        height: 42
                        radius: 8
                        color: Qt.rgba(0, 0, 0, 0.45)
                        border.width: 2
                        border.color: look.denied ? "#ff7a6a" : Theme.withAlpha(Theme.primary, 0.8)

                        Row {
                            anchors.centerIn: parent
                            spacing: 8

                            Repeater {
                                model: Math.min(look.typed, 18)

                                Rectangle {
                                    width: 10
                                    height: 10
                                    radius: 5
                                    color: "#f4f0ff"
                                }
                            }
                        }
                        Text {
                            anchors.centerIn: parent
                            visible: look.typed === 0
                            text: look.surface.note !== "" ? look.surface.note : "▶"
                            font.family: Theme.monoFont
                            font.pixelSize: 13
                            color: look.surface.noteIsError ? "#ff7a6a" : "#c8c4d0"
                        }
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        visible: Media.present
                        text: "♪ " + (Media.player?.trackTitle || "") + (Media.player?.trackArtist ? "  ·  " + Media.player.trackArtist : "")
                        width: Math.min(implicitWidth, screen.width * 0.8)
                        elide: Text.ElideRight
                        font.family: Theme.monoFont
                        font.pixelSize: 12
                        color: "#d8d4e0"
                    }
                }

                // static after a wrong password
                Canvas {
                    id: noise
                    anchors.fill: parent
                    visible: look.denied
                    onVisibleChanged: if (visible) requestPaint()
                    onPaint: {
                        const g = getContext("2d");
                        g.clearRect(0, 0, width, height);
                        for (let i = 0; i < 2600; i++) {
                            const v = Math.floor(Math.random() * 255);
                            g.fillStyle = "rgba(" + v + "," + v + "," + v + ",0.55)";
                            g.fillRect(Math.random() * width, Math.random() * height, 3, 2);
                        }
                    }
                    Timer {
                        interval: 60
                        running: noise.visible
                        repeat: true
                        onTriggered: noise.requestPaint()
                    }
                }
            }

            // scan lines and the glass's dark edge
            Canvas {
                anchors.fill: parent
                onPaint: {
                    const g = getContext("2d");
                    g.clearRect(0, 0, width, height);
                    g.fillStyle = "rgba(0, 0, 0, 0.28)";
                    for (let y = 0; y < height; y += 3)
                        g.fillRect(0, y, width, 1);
                    const v = g.createRadialGradient(width / 2, height / 2, Math.min(width, height) * 0.3, width / 2, height / 2, Math.max(width, height) * 0.62);
                    v.addColorStop(0, "rgba(0,0,0,0)");
                    v.addColorStop(1, "rgba(0,0,0,0.75)");
                    g.fillStyle = v;
                    g.fillRect(0, 0, width, height);
                }
            }
            // the glass's shine
            Rectangle {
                x: parent.width * 0.08
                y: parent.height * 0.06
                width: parent.width * 0.45
                height: parent.height * 0.22
                radius: height / 2
                rotation: -8
                opacity: 0.06
                color: "#ffffff"
            }
        }
    }

    // ── power: remote buttons, bottom right ──
    Row {
        anchors.right: parent.right
        anchors.rightMargin: look.width * 0.06
        anchors.bottom: parent.bottom
        anchors.bottomMargin: look.height * 0.06
        spacing: 10

        Repeater {
            model: [["sleep", "\u{F04B2}", "Sleep"], ["reboot", "\u{F0709}", "Restart"], ["poweroff", "\u{F0425}", "Power off"]]

            Rectangle {
                id: rb

                required property var modelData
                readonly property bool chosen: look.ctx.action === modelData[0] || (modelData[0] === "sleep" && look.ctx.sleepArmed)

                width: 44
                height: 44
                radius: 22
                color: chosen ? "#a83a30" : rbMouse.containsMouse ? "#3a332e" : "#211d1a"
                border.width: 1
                border.color: "#4a423c"

                Icon {
                    anchors.centerIn: parent
                    text: rb.modelData[1]
                    font.pixelSize: 18
                    color: "#e8e0d8"
                }

                MouseArea {
                    id: rbMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (rb.modelData[0] === "sleep")
                            look.ctx.suspend();
                        else
                            look.ctx.choose(rb.modelData[0]);
                        look.surface.wake();
                    }
                }
            }
        }
    }
}
