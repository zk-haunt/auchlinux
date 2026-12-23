import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import qs.common
import qs.services
import qs.widgets

// Eclipse lock look (draws only), redrawn from minflair's Modules/LockScreen
// (GPL-3.0): accent-minute clock, media pill or quote, and a card with
// avatar, name@machine and password dots. eclipse's saved colours
// (~/.cache/auch/eclipse/colorscheme.json) or its defaults; Geist font.
Item {
    id: look

    required property Item surface
    readonly property var ctx: surface.context
    readonly property int typed: ctx.text.length

    // palette (defaults until the file is read)
    property color bg: "#030107"
    property color fg: "#d1d1d1"
    property color accent: "#a77ef5"
    property color accentComplementary: "#f57eb6"
    readonly property color muted: Qt.rgba(fg.r, fg.g, fg.b, 0.4)
    readonly property color border: Qt.rgba(fg.r, fg.g, fg.b, 0.1)
    readonly property color overlayBase: Qt.rgba(fg.r * 0.3 + accent.r * 0.7, fg.g * 0.3 + accent.g * 0.7, fg.b * 0.3 + accent.b * 0.7, 1)
    readonly property color bgSecondary: Qt.rgba(overlayBase.r, overlayBase.g, overlayBase.b, 0.06)
    readonly property string font: "Geist"

    property string host: ""
    property bool failed: false
    property bool ready: false

    FileView {
        path: Paths.home + "/.cache/auch/eclipse/colorscheme.json"
        printErrors: false
        onLoaded: {
            try {
                const c = JSON.parse(text());
                for (const k of ["bg", "fg", "accent", "accentComplementary"])
                    if (/^#[0-9a-fA-F]{6,8}$/.test(c[k] ?? ""))
                        look[k] = c[k];
            } catch (e) {}
        }
    }

    FileView {
        path: "/etc/hostname"
        printErrors: false
        onLoaded: look.host = text().trim()
    }

    Connections {
        target: look.ctx
        function onFailed() {
            look.failed = true;
            shakeAnim.restart();
        }
    }

    onTypedChanged: if (typed > 0) failed = false
    Component.onCompleted: ready = true

    Timer {
        id: blink
        property bool on: true
        interval: 500
        running: true
        repeat: true
        onTriggered: on = !on
    }

    // dim over the blurred picture
    Rectangle {
        anchors.fill: parent
        color: look.bg
        opacity: 0.7
    }

    Column {
        id: centre

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: -16
        spacing: 24

        // ── The clock ─────────────────────────────────────────────────────
        Column {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 14
            opacity: look.ready ? 1 : 0
            transform: Translate { y: look.ready ? 0 : -20; Behavior on y { NumberAnimation { duration: 550; easing.type: Easing.OutBack; easing.overshoot: 1.08 } } }
            Behavior on opacity { NumberAnimation { duration: 500; easing.type: Easing.OutCubic } }

            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 8

                Text {
                    text: Prefs.clock24h ? Qt.formatTime(look.surface.now, "HH") : String(look.surface.now.getHours() % 12 || 12).padStart(2, "0")
                    font.family: look.font
                    font.pixelSize: 84
                    font.weight: Font.DemiBold
                    color: look.fg
                }
                Text {
                    text: ":"
                    font.family: look.font
                    font.pixelSize: 84
                    font.weight: Font.Light
                    color: look.accent
                    opacity: blink.on ? 1 : 0.25
                    Behavior on opacity { NumberAnimation { duration: 250 } }
                }
                Text {
                    text: Qt.formatTime(look.surface.now, "mm")
                    font.family: look.font
                    font.pixelSize: 84
                    font.weight: Font.Light
                    color: look.accent
                }
                Text {
                    visible: Prefs.clockSeconds
                    anchors.baseline: parent.children[0].baseline
                    text: Qt.formatTime(look.surface.now, ":ss")
                    font.family: look.font
                    font.pixelSize: 40
                    font.weight: Font.Light
                    color: look.muted
                }
                Text {
                    visible: !Prefs.clock24h
                    anchors.baseline: parent.children[0].baseline
                    leftPadding: 8
                    text: look.surface.now.getHours() >= 12 ? "PM" : "AM"
                    font.family: look.font
                    font.pixelSize: 24
                    font.weight: Font.Bold
                    color: look.accent
                }
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Qt.formatDate(look.surface.now, "ddd · dd MMM · yyyy").toUpperCase()
                font.family: look.font
                font.pixelSize: 12
                font.letterSpacing: 3
                font.bold: true
                color: look.muted
            }

            // what's playing: a pill
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: Media.present && ((Media.player?.trackTitle ?? "") !== "" || (Media.player?.trackArtist ?? "") !== "")
                width: Math.min(nowRow.implicitWidth + 20, 400)
                height: 32
                radius: 16
                color: Qt.rgba(look.bg.r, look.bg.g, look.bg.b, 0.45)
                border.width: 1
                border.color: look.border

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 2
                    radius: height / 2
                    color: look.bgSecondary
                }

                Row {
                    id: nowRow

                    anchors.centerIn: parent
                    spacing: 12

                    // four bars, moving while playing
                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2

                        Repeater {
                            model: 4

                            Rectangle {
                                required property int index
                                anchors.verticalCenter: parent.verticalCenter
                                width: 2
                                radius: 1
                                height: Media.playing ? 3 + 9 * Math.min(1, (Media.levels[index * 3] ?? 0)) : 3
                                color: look.accent
                                Behavior on height { NumberAnimation { duration: 120 } }
                            }
                        }
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(implicitWidth, 340)
                        elide: Text.ElideRight
                        text: {
                            const p = Media.player;
                            const artist = (p?.trackArtist ?? "").trim(), title = (p?.trackTitle ?? "").trim();
                            return artist ? artist + "  ·  " + title : title;
                        }
                        font.family: look.font
                        font.pixelSize: 12
                        color: look.fg
                    }
                }
            }

            // else the quote
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: !Media.present && Prefs.clockQuoteOn && Prefs.clockQuote !== ""
                width: Math.min(implicitWidth, 440)
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: "“" + Prefs.clockQuote + "”"
                font.family: look.font
                font.pixelSize: 11
                font.italic: true
                color: look.muted
            }
        }

        // ── The card ──────────────────────────────────────────────────────
        Item {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 380
            height: card.implicitHeight + 40
            opacity: look.ready ? 1 : 0
            transform: [
                Translate { id: shake },
                Translate { y: look.ready ? 0 : 24; Behavior on y { NumberAnimation { duration: 550; easing.type: Easing.OutBack; easing.overshoot: 1.15 } } }
            ]
            Behavior on opacity { NumberAnimation { duration: 350; easing.type: Easing.OutCubic } }

            SequentialAnimation {
                id: shakeAnim
                NumberAnimation { target: shake; property: "x"; to: -14; duration: 50 }
                NumberAnimation { target: shake; property: "x"; to: 14; duration: 50 }
                NumberAnimation { target: shake; property: "x"; to: -10; duration: 50 }
                NumberAnimation { target: shake; property: "x"; to: 10; duration: 50 }
                NumberAnimation { target: shake; property: "x"; to: 0; duration: 50 }
            }

            Rectangle {
                anchors.fill: parent
                radius: 24
                color: Qt.rgba(look.bg.r, look.bg.g, look.bg.b, 0.45)
                border.width: 1
                border.color: look.failed ? look.accentComplementary : look.surface.typing ? look.accent : look.border
                Behavior on border.color { ColorAnimation { duration: 150 } }

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 2
                    radius: parent.radius
                    color: look.bgSecondary
                }
            }

            Column {
                id: card

                x: 20
                y: 20
                width: parent.width - 40
                spacing: 16

                // who
                Row {
                    spacing: 14

                    Rectangle {
                        width: 52
                        height: 52
                        radius: 26
                        color: "transparent"
                        border.width: 1.5
                        border.color: look.accent

                        Rectangle {
                            id: face

                            anchors.centerIn: parent
                            width: 44
                            height: 44
                            radius: 22
                            color: look.bg

                            Image {
                                id: faceImage
                                anchors.fill: parent
                                source: "file://" + Paths.home + "/.face"
                                sourceSize.width: 88
                                fillMode: Image.PreserveAspectCrop
                                visible: false
                                asynchronous: true
                            }

                            // mask as a hidden child, not inline in maskSource: an unparented
                            // inline item crashed the shell when deleted after its window
                            Rectangle {
                                id: faceShape

                                anchors.fill: parent
                                radius: face.radius
                                color: "white"
                                visible: false
                                layer.enabled: true
                            }

                            MultiEffect {
                                anchors.fill: parent
                                visible: faceImage.status === Image.Ready
                                source: faceImage
                                maskEnabled: true
                                maskThresholdMin: 0.5
                                maskSpreadAtMin: 1
                                maskSource: faceShape
                            }

                            Text {
                                anchors.centerIn: parent
                                visible: faceImage.status !== Image.Ready
                                text: look.surface.user.charAt(0).toUpperCase()
                                font.family: look.font
                                font.pixelSize: 16
                                font.bold: true
                                color: look.accent
                            }
                        }
                    }

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2

                        Text {
                            text: look.surface.user
                            font.family: look.font
                            font.pixelSize: 14
                            font.bold: true
                            color: look.fg
                        }
                        Text {
                            text: "@" + (look.host || "arch")
                            font.family: look.font
                            font.pixelSize: 11
                            color: look.muted
                        }
                    }
                }

                // the password
                Rectangle {
                    width: parent.width
                    height: 46
                    radius: 16
                    color: look.bgSecondary
                    border.width: look.surface.typing ? 2 : 1
                    border.color: look.failed ? look.accentComplementary : look.surface.typing ? look.accent : look.border
                    Behavior on border.color { ColorAnimation { duration: 150 } }

                    Icon {
                        id: lockIcon
                        x: 14
                        anchors.verticalCenter: parent.verticalCenter
                        text: "\u{F033E}"
                        font.pixelSize: 16
                        color: look.failed ? look.accentComplementary : look.surface.typing ? look.accent : look.muted
                    }

                    Item {
                        anchors.left: lockIcon.right
                        anchors.leftMargin: 12
                        anchors.right: go.left
                        anchors.rightMargin: 8
                        height: parent.height
                        clip: true

                        // empty: cursor and hint
                        Row {
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 6
                            visible: look.typed === 0 && !look.ctx.busy

                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 2
                                height: 16
                                radius: 1
                                color: look.accent
                                visible: look.surface.typing
                                opacity: blink.on ? 1 : 0
                                Behavior on opacity { NumberAnimation { duration: 150 } }
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: look.ctx.action === "poweroff" ? "Type password to shut down..." : look.ctx.action === "reboot" ? "Type password to restart..." : "Type password to unlock..."
                                font.family: look.font
                                font.pixelSize: 12
                                color: look.muted
                                opacity: look.surface.typing ? 0.9 : 0.6
                            }
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: look.ctx.busy
                            text: "Verifying..."
                            font.family: look.font
                            font.pixelSize: 12
                            font.bold: true
                            color: look.accent
                        }

                        // the dots and the cursor
                        Row {
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 8
                            visible: look.typed > 0 && !look.ctx.busy

                            Repeater {
                                model: Math.min(look.typed, 24)

                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 8
                                    height: 8
                                    radius: 4
                                    color: look.accent
                                }
                            }

                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 2
                                height: 14
                                radius: 1
                                color: look.accent
                                visible: look.surface.typing
                                opacity: blink.on ? 1 : 0
                                Behavior on opacity { NumberAnimation { duration: 150 } }
                            }
                        }
                    }

                    // spinner while checking, arrow once typed
                    Item {
                        id: go

                        anchors.right: parent.right
                        anchors.rightMargin: 9
                        anchors.verticalCenter: parent.verticalCenter
                        width: 28
                        height: 28

                        Icon {
                            anchors.centerIn: parent
                            visible: look.ctx.busy
                            text: "\u{F0450}"
                            font.pixelSize: 16
                            color: look.accent
                            RotationAnimation on rotation {
                                running: look.ctx.busy
                                loops: Animation.Infinite
                                from: 0
                                to: 360
                                duration: 1000
                            }
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: 14
                            visible: !look.ctx.busy
                            color: look.ctx.action !== "unlock" ? look.accentComplementary : look.accent
                            opacity: look.typed > 0 ? 0.9 : 0
                            Behavior on opacity { NumberAnimation { duration: 150 } }

                            Icon {
                                anchors.centerIn: parent
                                text: look.ctx.action === "poweroff" ? "\u{F0425}" : look.ctx.action === "reboot" ? "\u{F0709}" : "\u{F14DE}"
                                font.pixelSize: 13
                                color: look.bg
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: if (look.typed > 0) look.ctx.tryUnlock()
                            }
                        }
                    }
                }

                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: look.failed ? "Incorrect password. Please try again."
                        : look.ctx.busy ? "Verifying credentials..."
                        : look.surface.note !== "" ? look.surface.note
                        : "Press Enter to unlock · Esc to clear"
                    font.family: look.font
                    font.pixelSize: 11
                    color: look.failed || look.surface.noteIsError ? look.accentComplementary : look.muted
                    Behavior on color { ColorAnimation { duration: 150 } }
                }
            }

            MouseArea {
                anchors.fill: parent
                z: -1
                onClicked: look.surface.focusInput()
            }
        }
    }
}
