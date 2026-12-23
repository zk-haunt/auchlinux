import QtQuick
import QtQuick.Shapes
import Quickshell.Io
import Quickshell.Services.UPower
import qs.common
import qs.services
import qs.widgets
import qs.styles.cypher
import "../styles/cypher/cy.js" as C

// Cypher lock look (draws only): a code breaker in HUD frames. A hex ring
// round a decoding clock turns per key and spins while checking; the password
// shows as made-up hex pairs (never your letters); ACCESS DENIED shakes.
// Frame: user and machine, glance info, media, power words.
// Fonts: Oxanium, Share Tech Mono (install-fonts.sh cypher).
Item {
    id: look

    required property Item surface
    readonly property var ctx: surface.context
    // made up per lock, they reveal nothing
    readonly property int salt: Math.floor(Math.random() * 65536)
    readonly property int typed: ctx.text.length
    // red for a moment after a wrong password
    property bool denied: false
    property string host: ""

    // hex pair for position `i` (unrelated to the character)
    function pair(i) {
        const v = ((i + 1) * 2654435761 + salt * 40503) >>> 0;
        return ((v >>> 13) & 0xff).toString(16).toUpperCase().padStart(2, "0");
    }

    FileView {
        path: "/etc/hostname"
        printErrors: false
        onLoaded: look.host = text().trim()
    }

    Connections {
        target: look.ctx
        function onFailed() {
            look.denied = true;
            deniedTimer.restart();
            shakeAnim.restart();
        }
    }

    Timer {
        id: deniedTimer
        interval: 1800
        onTriggered: look.denied = false
    }

    // tint and scan lines (drawn once)
    Rectangle {
        anchors.fill: parent
        color: C.a(C.bg, 0.45)
    }

    Canvas {
        anchors.fill: parent
        onPaint: {
            const g = getContext("2d");
            g.clearRect(0, 0, width, height);
            g.fillStyle = "rgba(0, 0, 0, 0.22)";
            for (let y = 0; y < height; y += 3)
                g.fillRect(0, y, width, 1);
        }
    }

    component Mono: Text {
        font.family: C.mono
        font.pixelSize: 12
        font.letterSpacing: 1
        color: C.dim
    }

    component Bracket: Item {
        id: br

        property bool atRight: false
        property bool atBottom: false

        width: 30
        height: 30

        Rectangle { x: br.atRight ? br.width - 30 : 0; y: br.atBottom ? br.height - 2 : 0; width: 30; height: 2; color: C.cyan }
        Rectangle { x: br.atRight ? br.width - 2 : 0; y: br.atBottom ? br.height - 30 : 0; width: 2; height: 30; color: C.cyan }
    }

    // ── The frame ─────────────────────────────────────────────────────────
    Bracket { x: 22; y: 22 }
    Bracket { x: look.width - 52; y: 22; atRight: true }
    Bracket { x: 22; y: look.height - 52; atBottom: true }
    Bracket { x: look.width - 52; y: look.height - 52; atRight: true; atBottom: true }

    // "Locked", your own words, or nothing
    CipherText {
        x: 64
        y: 30
        visible: Prefs.lockLine
        plain: "// " + (Prefs.lockLineText !== "" ? Prefs.lockLineText.toUpperCase() : "SESSION ENCRYPTED")
        font.pixelSize: 13
        font.letterSpacing: 3
        color: C.red
    }

    Mono {
        anchors.right: parent.right
        anchors.rightMargin: 64
        y: 30
        text: "USER " + look.surface.user.toUpperCase() + (look.host ? "  ·  NODE " + look.host.toUpperCase() : "") + (look.surface.layout ? "  ·  KEYMAP " + look.surface.layout : "")
        font.pixelSize: 13
        color: C.a(C.cyan, 0.85)
    }

    // the weather, the battery, the messages
    Column {
        anchors.right: parent.right
        anchors.rightMargin: 64
        y: 58
        spacing: 4
        visible: Prefs.lockGlance

        Mono {
            anchors.right: parent.right
            visible: Weather.ready
            text: "WX  " + Weather.temp + "°  " + Weather.condition.toUpperCase()
            color: C.text
        }
        Mono {
            anchors.right: parent.right
            visible: Battery.present
            text: "PWR " + Battery.percent + "%" + (UPower.onBattery ? "" : "  CHARGING")
            color: Battery.present && Battery.percent <= 15 && UPower.onBattery ? C.red : C.green
        }
        Mono {
            anchors.right: parent.right
            visible: Prefs.lockNotifications !== "off" && Notifs.count > 0
            text: "MSG " + Notifs.count + " WAITING"
            color: C.yellow
        }
    }

    // ── The ring and the clock ────────────────────────────────────────────
    Item {
        id: ring

        readonly property real r: 220

        width: 2 * r + 40
        height: width
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.max(70, look.height * 0.43 - height / 2)

        // the ticks: every fifth one longer
        Repeater {
            model: 72

            Item {
                required property int index

                anchors.fill: parent
                rotation: index * 5

                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: parent.height / 2 - ring.r + 30
                    width: 2
                    height: index % 6 === 0 ? 12 : 5
                    color: C.a(look.denied ? C.red : C.cyan, index % 6 === 0 ? 0.7 : 0.35)
                }
            }
        }

        // hex digits: a notch per key, spinning while checking
        Item {
            id: spinner

            anchors.fill: parent

            RotationAnimation on rotation {
                running: look.ctx.busy
                loops: Animation.Infinite
                from: 0
                to: 360
                duration: 1400
            }

            Item {
                id: wheel

                anchors.fill: parent
                rotation: look.typed * 11.25

                Behavior on rotation {
                    NumberAnimation { duration: 320; easing.type: Easing.OutCubic }
                }

                Repeater {
                    model: 48

                    Item {
                        id: digit

                        required property int index
                        // three more lit per character
                        readonly property bool lit: index < Math.min(48, look.typed * 3)

                        anchors.fill: parent
                        rotation: index * 7.5

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: parent.height / 2 - ring.r - 6
                            text: ((digit.index * 7 + look.typed * 3 + look.salt) % 16).toString(16).toUpperCase()
                            font.family: C.mono
                            font.pixelSize: 15
                            color: look.denied ? C.red : digit.lit ? C.cyan : C.a(C.cyan, 0.3)
                        }
                    }
                }
            }
        }

        // inner circle and the checking arc
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                fillColor: C.a(C.bg, 0.55)
                strokeColor: C.a(look.denied ? C.red : C.cyan, 0.45)
                strokeWidth: 1.5
                PathAngleArc {
                    centerX: ring.width / 2
                    centerY: ring.height / 2
                    radiusX: ring.r - 44
                    radiusY: ring.r - 44
                    startAngle: 0
                    sweepAngle: 360
                }
            }
        }

        Shape {
            id: busyArc

            anchors.fill: parent
            visible: look.ctx.busy
            preferredRendererType: Shape.CurveRenderer

            RotationAnimation on rotation {
                running: busyArc.visible
                loops: Animation.Infinite
                from: 0
                to: -360
                duration: 900
            }

            ShapePath {
                fillColor: "transparent"
                strokeColor: C.yellow
                strokeWidth: 4
                capStyle: ShapePath.FlatCap
                PathAngleArc {
                    centerX: ring.width / 2
                    centerY: ring.height / 2
                    radiusX: ring.r - 44
                    radiusY: ring.r - 44
                    startAngle: -90
                    sweepAngle: 70
                }
            }
        }

        // the time and the date, decoding into place
        CipherText {
            id: timeCode
            visible: false
            plain: Qt.formatTime(look.surface.now, Prefs.clock24h ? "HH:mm" : "h:mm")
        }

        Column {
            anchors.centerIn: parent
            spacing: 2

            GlowText {
                anchors.horizontalCenter: parent.horizontalCenter
                text: timeCode.shownText
                font.pixelSize: 128
                lineHeight: 0.85
                color: look.denied ? C.red : C.cyan
                glow: 0.6
            }

            CipherText {
                anchors.horizontalCenter: parent.horizontalCenter
                plain: Qt.formatDate(look.surface.now, "ddd dd MMM yyyy").toUpperCase()
                font.pixelSize: 16
                font.letterSpacing: 4
                color: C.yellow
            }
        }
    }

    // ── The key ───────────────────────────────────────────────────────────
    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: ring.bottom
        anchors.topMargin: 10
        spacing: 10

        CipherText {
            anchors.horizontalCenter: parent.horizontalCenter
            plain: look.ctx.action === "poweroff" ? "KEY TO SHUT DOWN" : look.ctx.action === "reboot" ? "KEY TO RESTART" : "ENTER DECRYPTION KEY"
            font.pixelSize: 13
            font.letterSpacing: 4
            color: look.ctx.action !== "unlock" ? C.red : C.a(C.red, 0.85)
        }

        Item {
            id: field

            width: 500
            height: 58
            anchors.horizontalCenter: parent.horizontalCenter

            transform: Translate { id: shake }
            SequentialAnimation {
                id: shakeAnim
                NumberAnimation { target: shake; property: "x"; to: -12; duration: 45 }
                NumberAnimation { target: shake; property: "x"; to: 12; duration: 70 }
                NumberAnimation { target: shake; property: "x"; to: -6; duration: 60 }
                NumberAnimation { target: shake; property: "x"; to: 0; duration: 50 }
            }

            CypherShape {
                anchors.fill: parent
                cut: 12
                fill: look.denied ? C.a(C.red, 0.16) : C.a(C.bg, 0.82)
                stroke: look.denied || look.ctx.action !== "unlock" ? C.red : look.surface.typing ? C.cyan : C.a(C.cyan, 0.5)
                strokeWidth: 1.5
            }

            Text {
                id: prompt
                x: 20
                anchors.verticalCenter: parent.verticalCenter
                text: ">"
                font.family: C.mono
                font.pixelSize: 20
                color: C.red
            }

            // typed as hex pairs, newest scrambling
            CipherText {
                id: pairs

                // pairs that fit before go (~33 px each)
                readonly property int fits: 10

                anchors.left: prompt.right
                anchors.leftMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                onShow: false
                // only the newest pair scrambles
                keep: Math.max(0, plain.length - 2)
                plain: {
                    if (look.typed === 0)
                        return "";
                    const from = Math.max(0, look.typed - fits);
                    const out = [];
                    for (let i = from; i < look.typed; i++)
                        out.push(look.pair(i));
                    return (from > 0 ? "… " : "") + out.join(" ");
                }
                font.pixelSize: 20
                font.letterSpacing: 1
                color: C.cyan
            }

            Text {
                anchors.left: prompt.right
                anchors.leftMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                visible: look.typed === 0
                text: look.ctx.busy ? "DECRYPTING…" : "AWAITING KEY"
                font.family: C.mono
                font.pixelSize: 16
                font.letterSpacing: 2
                color: look.ctx.busy ? C.yellow : C.dim
            }

            // the cursor
            Rectangle {
                id: cursor

                anchors.left: look.typed > 0 ? pairs.right : prompt.right
                anchors.leftMargin: look.typed > 0 ? 8 : 12
                anchors.verticalCenter: parent.verticalCenter
                visible: look.typed > 0 && look.surface.typing && !look.ctx.busy
                width: 11
                height: 24
                color: C.red

                Timer {
                    running: cursor.visible
                    repeat: true
                    interval: 530
                    onTriggered: cursor.opacity = cursor.opacity > 0 ? 0 : 1
                }
            }

            // go
            Item {
                anchors.right: parent.right
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                width: 44
                height: 38

                CypherShape {
                    anchors.fill: parent
                    cut: 7
                    fill: goMouse.containsMouse || look.ctx.action !== "unlock" ? C.a(C.red, 0.35) : C.a(C.red, 0.14)
                    stroke: C.red
                }
                Icon {
                    anchors.centerIn: parent
                    text: look.ctx.action === "poweroff" ? "\u{F0425}" : look.ctx.action === "reboot" ? "\u{F0709}" : "\u{F0054}"
                    font.pixelSize: 18
                    color: C.text
                }
                MouseArea {
                    id: goMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: look.ctx.tryUnlock()
                }
            }
        }

        // what happened: ACCESS DENIED, Caps Lock
        CipherText {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: plain !== ""
            plain: look.denied ? "ACCESS DENIED" + (look.surface.note ? "  ·  " + look.surface.note.toUpperCase() : "") : look.surface.note.toUpperCase()
            font.pixelSize: 13
            font.letterSpacing: 3
            color: look.denied || look.surface.noteIsError ? C.red : C.yellow
        }
    }

    // ── Bottom left: what's playing ───────────────────────────────────────
    Column {
        x: 64
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 60
        spacing: 4
        visible: Media.present

        Mono {
            text: (Media.playing ? "▶ NOW PLAYING" : "‖ PAUSED") + "  //"
            font.pixelSize: 11
            font.letterSpacing: 2
            color: C.red
        }

        Text {
            width: 420
            elide: Text.ElideRight
            text: (Media.player?.trackTitle || "") + (Media.player?.trackArtist ? "  ·  " + Media.player.trackArtist : "")
            font.family: C.font
            font.pixelSize: 20
            font.weight: Font.Bold
            color: C.cyan
        }

        Row {
            spacing: 8

            Repeater {
                model: [
                    { act: "previous", glyph: "\u{F04AE}" },
                    { act: "toggle", glyph: Media.playing ? "\u{F03E4}" : "\u{F040A}" },
                    { act: "next", glyph: "\u{F04AD}" }
                ]

                Item {
                    id: mb

                    required property var modelData

                    width: 40
                    height: 32

                    CypherShape {
                        anchors.fill: parent
                        cut: 6
                        fill: mbMouse.containsMouse ? C.a(C.cyan, 0.2) : C.a(C.bg, 0.7)
                        stroke: C.a(C.cyan, 0.6)
                    }
                    Icon {
                        anchors.centerIn: parent
                        text: mb.modelData.glyph
                        font.pixelSize: 18
                        color: C.cyan
                    }
                    MouseArea {
                        id: mbMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            const p = Media.player;
                            if (p) {
                                if (mb.modelData.act === "toggle")
                                    p.togglePlaying();
                                else if (mb.modelData.act === "next")
                                    p.next();
                                else
                                    p.previous();
                            }
                            look.surface.focusInput();
                        }
                    }
                }
            }
        }
    }

    // ── Bottom right: the power words ─────────────────────────────────────
    Row {
        anchors.right: parent.right
        anchors.rightMargin: 64
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 60
        spacing: 10

        Repeater {
            model: [["sleep", "SLEEP"], ["reboot", "RESTART"], ["poweroff", "POWER OFF"]]

            Item {
                id: pw

                required property var modelData
                readonly property bool chosen: look.ctx.action === modelData[0] || (modelData[0] === "sleep" && look.ctx.sleepArmed)

                width: word.implicitWidth + 30
                height: 34

                CypherShape {
                    anchors.fill: parent
                    cut: 8
                    fill: pw.chosen ? C.a(C.red, 0.45) : pwMouse.containsMouse ? C.a(C.red, 0.18) : C.a(C.bg, 0.7)
                    stroke: pw.chosen ? C.red : C.a(C.red, 0.6)
                }
                Text {
                    id: word
                    anchors.centerIn: parent
                    text: "[ " + pw.modelData[1] + " ]"
                    font.family: C.mono
                    font.pixelSize: 12
                    font.letterSpacing: 1
                    color: pw.chosen ? C.text : C.red
                }
                MouseArea {
                    id: pwMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (pw.modelData[0] === "sleep")
                            look.ctx.suspend();
                        else
                            look.ctx.choose(pw.modelData[0]);
                        look.surface.wake();
                    }
                }
            }
        }
    }
}
