import QtQuick
import Quickshell
import Quickshell.Io
import qs.common
import qs.services
import qs.widgets
import qs.pets

// The pet on the bar (services/Pet.qml), beside the clock: Bubble, a small
// ball with eyes. Its pupils, eyes and a lean follow the pointer anywhere on
// the screen. It blinks, hops when patted, fed or played with, and sleeps at
// night or after a nap (eyes shut, a z). A click opens its hub (PetPanel.qml,
// Bus.card "pet"); a right click pats it. Settings → Appearance → "A pet on
// the bar", and Pets.
//
// The pointer comes from hypr/scripts/shell/cursor-watch.py (about 15 times a
// second, a line only when it moves), run only while the pet is awake and
// on screen.
//
// Another of the family out (Dot, Sprout, Ember, Sol, Drift, or an egg) is
// drawn by pets/PetCreature.qml (impasto's), with the same hop, breath, lean
// and pointer-following eyes. Bubble has no mouth.
Item {
    id: root

    property real size: Theme.barHeight - 8
    // in its hub (PetPanel.qml): a click pats it instead of opening the hub
    property bool patOnClick: false
    // false while its window is away (the hub's copy, with the card shut)
    property bool shown: true
    readonly property bool still: Pet.asleep || Notifs.fullscreen || !visible || !shown
    readonly property bool haunt: Pet.kind === "haunt"
    // our moods in impasto's words, for its drawings
    readonly property string creatureMood: ({ happy: "beaming", hungry: "peckish", bored: "lonely", asleep: "asleep" })[Pet.mood] ?? "content"

    implicitWidth: size * 1.5
    implicitHeight: Theme.barHeight

    // where it looks: -1..1 each way (right and down positive), towards the
    // pointer, nearer the edge the farther the pointer is
    property real lookX: 0
    property real lookY: 0
    property bool blink: false
    property bool happy: false

    Behavior on lookX {
        SmoothedAnimation { velocity: 6 }
    }
    Behavior on lookY {
        SmoothedAnimation { velocity: 6 }
    }

    // the pointer, from Hyprland, in the layout's coordinates
    function look(px, py) {
        const win = root.QsWindow.window;
        if (!win)
            return;
        const scr = win.screen;
        const c = ball.mapToItem(null, ball.width / 2, ball.height / 2);
        const dx = px - ((scr?.x ?? 0) + c.x);
        const dy = py - ((scr?.y ?? 0) + c.y);
        const d = Math.sqrt(dx * dx + dy * dy);
        if (d < 1) {
            lookX = 0;
            lookY = 0;
            return;
        }
        // eases out: a little way off already looks most of the way
        const reach = Math.tanh(d / 260);
        lookX = dx / d * reach;
        lookY = dy / d * reach;
    }

    // a line "x, y" each time the pointer moves
    Process {
        running: !root.still
        command: ["python3", Paths.script("shell/cursor-watch.py")]
        stdout: SplitParser {
            onRead: line => {
                const m = line.match(/^\s*(-?\d+(?:\.\d+)?),\s*(-?\d+(?:\.\d+)?)/);
                if (m)
                    root.look(Number(m[1]), Number(m[2]));
            }
        }
    }

    onStillChanged: if (still) {
        lookX = 0;
        lookY = 0;
    }

    Timer {
        interval: 3200 + Math.random() * 2500
        repeat: true
        running: !Pet.asleep && root.visible
        onTriggered: {
            interval = 2600 + Math.random() * 3500;
            root.blink = true;
            unblink.restart();
        }
    }

    Timer {
        id: unblink
        interval: 130
        onTriggered: root.blink = false
    }

    Timer {
        id: unhappy
        interval: 1300
        onTriggered: root.happy = false
    }

    Connections {
        target: Pet
        function onHopped() {
            root.happy = true;
            unhappy.restart();
            hop.restart();
        }
    }

    Item {
        id: ball

        width: root.size
        height: root.size
        y: (root.height - height) / 2 + 1
        x: (root.width - width) / 2

        property real lift: 0
        readonly property real breath: breathing.value

        // a few breaths now and then, not all the time: a breath that never
        // stops redraws the bar every frame for as long as it shows (a few
        // percent of a core, all day). Two breaths every 12 s, and right away
        // when the pointer comes onto it; stepped 15 times a second
        // (widgets/Breath.qml), not every frame.
        Breath {
            id: breathing
            loops: 2
            duration: Pet.asleep ? 4800 : 3000
        }
        Timer {
            interval: 12000
            repeat: true
            triggeredOnStart: true
            running: root.visible && !Notifs.fullscreen
            onTriggered: if (!breathing.running) breathing.start()
        }

        SequentialAnimation {
            id: hop
            NumberAnimation { target: ball; property: "lift"; to: 1; duration: 150; easing.type: Easing.OutQuad }
            NumberAnimation { target: ball; property: "lift"; to: 0; duration: 280; easing.type: Easing.OutBounce }
        }

        transform: [
            Scale {
                origin.x: ball.width / 2
                origin.y: ball.height
                xScale: 1 + ball.breath * 0.03
                yScale: 1 - ball.breath * 0.025
            },
            Translate {
                y: -ball.lift * root.size * 0.35
            },
            // leaning a touch towards where it looks
            Rotation {
                origin.x: ball.width / 2
                origin.y: ball.height
                angle: root.lookX * 7
            }
        ]

        // the bar's own colour, the face in the accent: a little island of
        // its own, its outline as strong as the workspaces' (a thin island
        // edge is lost on a ball this small, and the bar behind it may be the
        // same colour)
        Rectangle {
            anchors.fill: parent
            visible: root.haunt
            radius: width / 2
            color: Theme.islandFill
            border.color: Theme.withAlpha(Theme.textMuted, 0.55)
            border.width: 1.5
        }

        // another of the family
        Loader {
            anchors.centerIn: parent
            width: root.size * 1.2
            height: width
            active: !root.haunt
            sourceComponent: PetCreature {
                size: root.size * 1.2
                kind: Pet.kindOf(Pet.kind)
                coat: Pet.coats[Pet.kind] ?? "#cba6f7"
                mood: root.creatureMood
                egg: Pet.egg
                blink: root.blink ? 0.15 : 1
                lookX: root.lookX
                lookY: root.lookY
            }
        }

        // the eyes, looking where the pointer is: the white moves a little,
        // the pupil inside it most of the way to its edge (2026-11-25, as
        // Drift's eyes: a solid eye sliding about barely showed on the bar)
        Repeater {
            model: root.haunt ? 2 : 0

            Item {
                id: eye

                required property int index
                readonly property real w: root.size * 0.22
                x: ball.width * (index === 0 ? 0.32 : 0.62) - w / 2 + root.lookX * root.size * 0.03
                y: ball.height * 0.33 + root.lookY * root.size * 0.03
                width: w
                height: root.size * 0.29

                Rectangle {
                    id: white
                    anchors.centerIn: parent
                    visible: !Pet.asleep && !root.blink && !root.happy
                    width: parent.width
                    height: parent.height
                    radius: width / 2
                    color: Theme.primary

                    // the pupil, the ball's own colour
                    Rectangle {
                        readonly property real p: white.width * 0.58
                        width: p
                        height: p
                        radius: p / 2
                        x: (white.width - p) / 2 * (1 + root.lookX * 0.95)
                        y: (white.height - p) / 2 * (1 + root.lookY * 0.95)
                        color: Theme.islandFill
                    }
                }

                // shut or happy: a little arc
                Canvas {
                    anchors.fill: parent
                    visible: Pet.asleep || root.blink || root.happy
                    property bool up: root.happy
                    property color ink: Theme.primary
                    onUpChanged: requestPaint()
                    onInkChanged: requestPaint()
                    onVisibleChanged: requestPaint()
                    onPaint: {
                        const c = getContext("2d");
                        c.reset();
                        c.strokeStyle = ink;
                        c.lineWidth = Math.max(1.5, width * 0.35);
                        c.lineCap = "round";
                        c.beginPath();
                        if (up)
                            c.arc(width / 2, height * 0.75, width * 0.45, Math.PI * 1.15, Math.PI * 1.85);
                        else
                            c.arc(width / 2, height * 0.3, width * 0.45, Math.PI * 0.15, Math.PI * 0.85);
                        c.stroke();
                    }
                }
            }
        }
    }

    // asleep: a z drifting up
    Text {
        visible: Pet.asleep
        x: ball.x + ball.width * 0.9
        text: "z"
        color: Theme.text
        font.pixelSize: root.size * 0.45
        font.weight: Font.Bold

        SequentialAnimation on y {
            loops: Animation.Infinite
            running: Pet.asleep && root.visible
            NumberAnimation { from: root.height * 0.45; to: -2; duration: 1800; easing.type: Easing.OutSine }
        }
        SequentialAnimation on opacity {
            loops: Animation.Infinite
            running: Pet.asleep && root.visible
            NumberAnimation { from: 0; to: 1; duration: 400 }
            NumberAnimation { to: 0; duration: 1400 }
        }
    }

    MouseArea {
        id: petArea
        onContainsMouseChanged: if (containsMouse && !breathing.running) breathing.start()
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        hoverEnabled: true
        onClicked: event => {
            if (event.button === Qt.RightButton || root.patOnClick)
                Pet.pat();
            else
                Bus.toggleCard("pet");
        }
    }

    Tooltip {
        target: root
        text: Pet.egg ? Pet.name + ": hatches at its first meal or game\n“" + Pet.line + "”" : Pet.name + ": " + Pet.mood + "\n“" + Pet.line + "”"
        hovered: petArea.containsMouse && Bus.card !== "pet"
    }
}
