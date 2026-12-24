import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs.common
import qs.services
import qs.widgets

// Bubbles (our own drawing): a ball with eyes that breathes, blinks, follows
// the pointer, dances to music, reacts to notifications and clicks, sleeps
// when you're away. Style = colour ("theme" follows the accent); dancing
// toggles in the editor or by double-click (config.dance). Covered by
// windows it rests (full-screen window: anything moving redraws it all).
Item {
    id: root

    property var config
    // the desktop under windows (services/DesktopCover.qml): paused
    property bool covered: false
    property string liveOn: ""

    readonly property var colours: ({
            dark: "#16161a",
            light: "#f2f0ec",
            pink: "#f2a5bf",
            mint: "#8fd8b4",
            sky: "#8ac6f0",
            lavender: "#b8a6f0",
            peach: "#f5b48a"
        })
    readonly property string style: config?.style ?? "theme"
    readonly property color body: style === "theme" ? Theme.primary : (colours[style] ?? colours.dark)
    // body lightness picks eye colours
    readonly property real lum: 0.2126 * body.r + 0.7152 * body.g + 0.0722 * body.b
    readonly property bool dark: lum < 0.3
    readonly property bool pale: lum > 0.82
    readonly property color eyeWhite: pale ? "#1c1b20" : "#fbfaf7"
    readonly property color pupil: pale ? "#fbfaf7" : "#16161a"
    // the lines of shut and happy eyes
    readonly property color ink: dark ? "#f6f4f0" : "#1c1b20"
    readonly property real size: Math.min(width, height) * 0.86

    // where the pointer is, as a direction from Bubbles (-1..1 each way)
    property real lookX: 0
    property real lookY: 0
    property bool blinking: false
    property bool winking: false
    property bool happy: false
    property bool surprised: false
    readonly property bool asleep: idle.isIdle
    readonly property bool dances: config?.dance ?? true
    readonly property bool dancing: dances && Media.playing && !asleep
    // the music's loudness now, for the bounce (only while it dances)
    readonly property real beat: dancing && !covered && Media.levels.length ? Math.min(1, Media.levels.slice(0, 4).reduce((a, b) => a + b, 0) / 4 * 3) : 0

    IdleMonitor {
        id: idle
        timeout: 120
        respectInhibitors: true
    }

    // pointer from cursor-watch.py (shared with the pet), minus this screen's
    // offset; only while shown, awake and uncovered
    function look(px, py) {
        const p = root.mapToItem(null, root.width / 2, root.height / 2);
        const scr = Quickshell.screens.find(s => s.name === root.liveOn);
        const mon = Hyprland.focusedMonitor?.lastIpcObject ?? {};
        const dx = px - ((scr?.x ?? mon.x ?? 0) + p.x), dy = py - ((scr?.y ?? mon.y ?? 0) + p.y);
        const d = Math.max(1, Math.hypot(dx, dy));
        const reach = Math.min(1, d / 300);
        root.lookX = dx / d * reach;
        root.lookY = dy / d * reach;
    }

    Process {
        running: root.visible && root.liveOn !== "" && !root.asleep && !Notifs.fullscreen && !root.covered
        command: ["python3", Paths.script("shell/cursor-watch.py")]
        stdout: SplitParser {
            onRead: line => {
                const m = line.match(/^\s*(-?\d+(?:\.\d+)?),\s*(-?\d+(?:\.\d+)?)/);
                if (m)
                    root.look(Number(m[1]), Number(m[2]));
            }
        }
    }

    // blinking, now and then a wink
    Timer {
        id: blinkTimer
        interval: 3000 + Math.random() * 3000
        repeat: true
        running: !root.asleep && !root.covered
        onTriggered: {
            interval = 2500 + Math.random() * 4000;
            if (Math.random() < 0.12)
                root.winking = true;
            else
                root.blinking = true;
            unblink.restart();
        }
    }

    Timer {
        id: unblink
        interval: 140
        onTriggered: {
            root.blinking = false;
            root.winking = false;
        }
    }

    Timer {
        id: unhappy
        interval: 1400
        onTriggered: root.happy = false
    }

    Timer {
        id: unsurprised
        interval: 1600
        onTriggered: root.surprised = false
    }

    Connections {
        target: Notifs
        function onArrived(n) {
            if (!root.asleep) {
                root.surprised = true;
                unsurprised.restart();
            }
        }
    }

    // ── Bubbles ───────────────────────────────────────────────────────────
    Item {
        id: ball

        width: root.size
        height: root.size
        anchors.centerIn: parent

        // breathing, a bounce to music, a hop when clicked
        readonly property real breath: breathing.value
        property real hop: 0
        property real dance: 0

        // stepped 15 times a second (widgets/Breath.qml), not every frame
        Breath {
            id: breathing
            running: root.visible && !root.covered
            duration: root.asleep ? 5200 : 3400
        }

        SequentialAnimation on dance {
            loops: Animation.Infinite
            running: root.dancing && root.visible && !root.covered
            NumberAnimation { to: 1; duration: 230; easing.type: Easing.OutQuad }
            NumberAnimation { to: 0; duration: 230; easing.type: Easing.InQuad }
        }

        SequentialAnimation {
            id: hopAnim
            NumberAnimation { target: ball; property: "hop"; to: 1; duration: 160; easing.type: Easing.OutQuad }
            NumberAnimation { target: ball; property: "hop"; to: 0; duration: 260; easing.type: Easing.OutBounce }
        }

        transform: [
            Scale {
                origin.x: ball.width / 2
                origin.y: ball.height
                xScale: 1 + ball.breath * 0.02 - ball.dance * 0.03 * root.beat
                yScale: 1 - ball.breath * 0.015 + ball.dance * 0.05 * root.beat
            },
            Translate {
                y: -ball.hop * root.size * 0.12 - ball.dance * root.size * 0.06 * (0.4 + root.beat)
            },
            Rotation {
                origin.x: ball.width / 2
                origin.y: ball.height
                angle: root.dancing ? (ball.dance - 0.5) * 8 * (0.4 + root.beat) : root.lookX * 3
            }
        ]

        // its shadow on the desktop
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            y: parent.height * 0.94
            width: parent.width * 0.7 * (1 - ball.hop * 0.3)
            height: parent.height * 0.08
            radius: height / 2
            color: Qt.rgba(0, 0, 0, 0.22)
        }

        // the ball, lit from the top left
        Rectangle {
            anchors.fill: parent
            radius: width / 2
            gradient: Gradient {
                GradientStop { position: 0; color: root.dark ? Qt.lighter(root.body, 1.9) : root.pale ? root.body : Qt.lighter(root.body, 1.16) }
                GradientStop { position: 0.55; color: root.body }
                GradientStop { position: 1; color: Qt.darker(root.body, root.pale ? 1.12 : 1.38) }
            }
        }

        Rectangle {
            x: parent.width * 0.2
            y: parent.height * 0.12
            width: parent.width * 0.26
            height: parent.height * 0.14
            radius: height / 2
            rotation: -28
            color: Qt.rgba(1, 1, 1, root.pale ? 0.6 : root.dark ? 0.10 : 0.28)
        }

        // the eyes
        Repeater {
            model: 2

            Item {
                id: eye

                required property int index
                readonly property bool shut: root.asleep || root.blinking || (root.winking && index === 1)
                readonly property real w: root.size * (root.surprised ? 0.2 : 0.17)
                readonly property real h: root.size * (root.surprised ? 0.28 : 0.24)

                // eyes shift toward the pointer
                x: ball.width * (index === 0 ? 0.33 : 0.67) - w / 2 + root.lookX * root.size * 0.06
                y: ball.height * 0.42 - h / 2 + root.lookY * root.size * 0.06
                width: w
                height: h

                Behavior on x {
                    NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
                }
                Behavior on y {
                    NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
                }

                // open eye: pupil toward the pointer, and a glint
                Rectangle {
                    id: white

                    anchors.centerIn: parent
                    visible: !eye.shut && !root.happy
                    width: parent.width
                    height: parent.height
                    radius: width / 2
                    color: root.eyeWhite
                    border.width: root.dark || root.pale ? 0 : Math.max(1, width * 0.06)
                    border.color: Qt.darker(root.body, 1.5)

                    Rectangle {
                        id: pupilDot

                        readonly property real roomX: (white.width - width) / 2 * 0.78
                        readonly property real roomY: (white.height - height) / 2 * 0.78

                        x: (white.width - width) / 2 + root.lookX * roomX
                        y: (white.height - height) / 2 + root.lookY * roomY
                        width: white.width * 0.5
                        height: width
                        radius: width / 2
                        color: root.pupil

                        Behavior on x {
                            NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
                        }
                        Behavior on y {
                            NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
                        }

                        Rectangle {
                            x: parent.width * 0.18
                            y: parent.height * 0.16
                            width: parent.width * 0.32
                            height: width
                            radius: width / 2
                            color: root.pale ? "#1c1b20" : "#ffffff"
                            opacity: 0.85
                        }
                    }
                }

                // shut (blinking, asleep) or happy (^ ^): a curved line
                Canvas {
                    readonly property bool smile: root.happy

                    anchors.fill: parent
                    visible: eye.shut || root.happy
                    onVisibleChanged: requestPaint()
                    onSmileChanged: requestPaint()
                    onWidthChanged: requestPaint()
                    onPaint: {
                        const ctx = getContext("2d");
                        ctx.reset();
                        ctx.strokeStyle = root.ink;
                        ctx.lineWidth = Math.max(2, width * 0.22);
                        ctx.lineCap = "round";
                        ctx.beginPath();
                        if (root.happy)
                            ctx.arc(width / 2, height * 0.62, width * 0.38, Math.PI * 1.1, Math.PI * 1.9);
                        else
                            ctx.arc(width / 2, height * 0.35, width * 0.38, Math.PI * 0.15, Math.PI * 0.85);
                        ctx.stroke();
                    }
                }
            }
        }

        // asleep: z's drifting up
        Repeater {
            model: root.asleep && !root.covered ? 3 : 0

            Text {
                id: zee

                required property int index
                x: ball.width * 0.78 + index * root.size * 0.07
                text: "z"
                color: Theme.text
                font.pixelSize: root.size * (0.12 + index * 0.04)
                font.weight: Font.Bold

                SequentialAnimation on y {
                    loops: Animation.Infinite
                    PauseAnimation { duration: zee.index * 500 }
                    NumberAnimation { from: ball.height * 0.25; to: -ball.height * 0.1; duration: 1800; easing.type: Easing.OutSine }
                }

                SequentialAnimation on opacity {
                    loops: Animation.Infinite
                    PauseAnimation { duration: zee.index * 500 }
                    NumberAnimation { from: 0; to: 1; duration: 400 }
                    NumberAnimation { to: 0; duration: 1400 }
                }
            }
        }
    }

    // a click: happy, a hop; a double-click: dancing to music on or off
    MouseArea {
        anchors.fill: parent
        enabled: root.liveOn !== ""
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            root.happy = true;
            unhappy.restart();
            hopAnim.restart();
        }
        onDoubleClicked: {
            if (!root.config?.id)
                return;
            WidgetStore.update(root.liveOn, root.config.id, { dance: !root.dances });
            said.text = root.dances ? "No dancing" : "Dances to music";
            said.opacity = 1;
            saidFade.restart();
        }
    }

    // what a double-click changed, for a moment under it
    Text {
        id: said

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.bottom
        anchors.topMargin: 2
        opacity: 0
        color: Theme.text
        font.pixelSize: 12
        font.weight: Font.DemiBold
        style: Text.Outline
        styleColor: Qt.rgba(0, 0, 0, 0.35)

        Behavior on opacity {
            NumberAnimation { duration: 400 }
        }
    }

    Timer {
        id: saidFade
        interval: 1400
        onTriggered: said.opacity = 0
    }
}
