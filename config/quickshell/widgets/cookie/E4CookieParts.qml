import QtQuick
import "E4CookieShape.js" as Shape

// The parts of end-4's cookie clock, put together by E4CookieClock.qml as
// E4CookieParts.Dial and so on. Each says which dots-hyprland file it's
// ported from. Sizes are theirs, in pixels of a 230 px clock, times `k`.
QtObject {
    // how the clock moves a size or position: 300 ms, emphasised; ported from
    // end-4's dots-hyprland (GPL-3.0), modules/common/Appearance.qml
    component Move: NumberAnimation {
        alwaysRunToEnd: true
        duration: 300
        easing.type: Easing.BezierSpline
        easing.bezierCurve: [0.05, 0, 2 / 15, 0.06, 1 / 6, 0.4, 5 / 24, 0.82, 0.25, 1, 1, 1]
    }

    // the same ease for a hand, always clockwise; ported from end-4's dots-hyprland (GPL-3.0),
    // modules/ii/background/widgets/clock/HourHand.qml
    component Turn: RotationAnimation {
        direction: RotationAnimation.Clockwise
        duration: 300
        easing.type: Easing.BezierSpline
        easing.bezierCurve: [0.05, 0, 2 / 15, 0.06, 1 / 6, 0.4, 5 / 24, 0.82, 0.25, 1, 1, 1]
    }

    // a Loader that fades as `shown` changes and holds nothing while hidden;
    // ported from end-4's dots-hyprland (GPL-3.0),
    // modules/common/widgets/FadeLoader.qml
    component Fade: Loader {
        id: root

        property bool shown: true
        property alias fade: opacityBehavior.enabled

        opacity: shown ? 1 : 0
        visible: opacity > 0
        active: opacity > 0

        Behavior on opacity {
            id: opacityBehavior

            NumberAnimation {
                alwaysRunToEnd: true
                duration: 200
                easing.type: Easing.BezierSpline
                easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1]
            }
        }
    }

    // Fills an outline (E4CookieShape.js) with an optional soft shadow, drawn
    // only when it changes, so turning it costs nothing. Ported from end-4's
    // dots-hyprland (GPL-3.0), modules/common/widgets/MaterialCookie.qml, and
    // rounded-polygon-qmljs (Apache-2.0), ShapeCanvas.qml. Changed here: the
    // shadow is stroked bands, not a shader; `morph` blends radii on a 350 ms
    // spring. The outline sits `inset` inside the canvas for the shadow.
    component Outline: Canvas {
        id: root

        property var outline: []
        property color color: "white"
        property color shadowColor: "transparent"
        // the shadow's blur spread (standard deviation), px
        property real shadowSigma: 0
        property real inset: 0
        property bool morph: false

        // a point per degree is plenty for a morph
        readonly property int steps: 360
        readonly property bool morphing: spring.running
        property real progress: 1
        property var previous: []
        property var fromRadii: []
        property var toRadii: []

        readonly property var looks: [outline, color, shadowColor, shadowSigma, inset, width, height, morphing]

        onLooksChanged: requestPaint()
        onProgressChanged: requestPaint()
        onVisibleChanged: if (visible) requestPaint()

        onOutlineChanged: {
            if (root.morph && root.previous.length > 0 && root.outline.length > 0) {
                // from what's on screen, if a morph is still going
                const now = root.morphing ? root.toRadii.map((r, i) => root.fromRadii[i] + (r - root.fromRadii[i]) * root.progress) : Shape.radii(root.previous, root.steps);
                root.fromRadii = now;
                root.toRadii = Shape.radii(root.outline, root.steps);
                root.progress = 0;
                spring.restart();
            }
            root.previous = root.outline;
        }

        NumberAnimation {
            id: spring

            target: root
            property: "progress"
            from: 0
            to: 1
            duration: 350
            easing.type: Easing.BezierSpline
            easing.bezierCurve: [0.42, 1.67, 0.21, 0.9, 1, 1]
        }

        onPaint: {
            const ctx = getContext("2d");
            ctx.reset();
            if (root.outline.length === 0 || width <= 0)
                return;
            const size = Math.min(width, height) - 2 * root.inset;
            const x0 = (width - size) / 2, y0 = (height - size) / 2;
            ctx.beginPath();
            if (root.morphing) {
                const p = root.progress;
                for (let i = 0; i < root.steps; i++) {
                    const a = 2 * Math.PI * i / root.steps;
                    const r = Math.max(0.02, root.fromRadii[i] + (root.toRadii[i] - root.fromRadii[i]) * p);
                    const x = x0 + (0.5 + r * Math.cos(a)) * size, y = y0 + (0.5 + r * Math.sin(a)) * size;
                    if (i === 0)
                        ctx.moveTo(x, y);
                    else
                        ctx.lineTo(x, y);
                }
            } else {
                const at = (c, i) => [x0 + c[i] * size, y0 + c[i + 1] * size];
                const first = at(root.outline[0], 0);
                ctx.moveTo(first[0], first[1]);
                for (const c of root.outline) {
                    const a = at(c, 2), b = at(c, 4), e = at(c, 6);
                    ctx.bezierCurveTo(a[0], a[1], b[0], b[1], e[0], e[1]);
                }
            }
            ctx.closePath();
            if (root.shadowSigma > 0 && root.shadowColor.a > 0) {
                // the blur: the outline stroked wider in falling alpha (0.35 sigma bands
                // out to 2.1); shadowBlur cost 30 to 230 ms a paint
                const band = 0.35 * root.shadowSigma, bands = 6, peak = root.shadowColor.a;
                const phi = x => 0.5 * (1 + Math.tanh(0.7978845608 * (x + 0.044715 * x * x * x)));
                const cover = j => peak * (1 - phi((j - 0.5) * 0.35));
                ctx.lineJoin = "round";
                for (let j = bands; j >= 1; j--) {
                    const here = cover(j), outer = j < bands ? cover(j + 1) : 0;
                    ctx.strokeStyle = Qt.rgba(root.shadowColor.r, root.shadowColor.g, root.shadowColor.b, 1 - (1 - here) / (1 - outer));
                    ctx.lineWidth = 2 * j * band;
                    ctx.stroke();
                }
            }
            ctx.fillStyle = root.color;
            ctx.fill();
        }
    }

    // a date bubble: a pentagon or pill with text; ported from end-4's dots-hyprland (GPL-3.0),
    // modules/ii/background/widgets/clock/dateIndicator/BubbleDate.qml
    component Bubble: Item {
        id: root

        property var outline: []
        property color fill: "grey"
        property color ink: "white"
        property string text: ""
        property string fontFamily: ""
        property real fontSize: 30

        Outline {
            anchors.fill: parent
            outline: root.outline
            color: root.fill
        }

        Text {
            anchors.centerIn: parent
            text: root.text
            color: root.ink
            font.family: root.fontFamily
            font.pixelSize: Math.max(1, Math.round(root.fontSize))
            font.weight: Font.Black
            renderType: Text.NativeRendering
            verticalAlignment: Text.AlignVCenter
        }
    }

    // the date in one of end-4's styles: day and month bubbles, the day on a
    // label, or round the edge; ported from end-4's dots-hyprland (GPL-3.0),
    // modules/ii/background/widgets/clock/dateIndicator/
    component DateIndicator: Item {
        id: root

        property var date: new Date()
        property string style: "bubble"
        property bool seconds: true
        property real k: 1
        // their fonts: the day and month's, and the edge date's
        property string expressive: ""
        property string title: ""

        property color info: "white"
        property color dayFill: "grey"
        property color dayInk: "white"
        property color monthFill: "grey"
        property color monthInk: "white"
        property color labelFill: "grey"
        property color labelInk: "white"

        readonly property real bubbleSize: 64
        readonly property var pentagon: Shape.pentagon()
        readonly property var pill: Shape.pill()

        // round the edge
        Fade {
            anchors.fill: parent
            shown: root.style === "border"

            sourceComponent: Item {
                id: ring

                readonly property real angleStep: 12 * Math.PI / 180
                readonly property string words: Qt.formatDateTime(root.date, "ddd dd")

                rotation: root.seconds ? 6 * root.date.getSeconds() + 180 - 12 * words.length / 2 : 0

                Repeater {
                    model: ring.words.length

                    Text {
                        required property int index

                        readonly property real angle: index * ring.angleStep - Math.PI / 2

                        x: ring.width / 2 + 90 * root.k * Math.cos(angle) - width / 2
                        y: ring.height / 2 + 90 * root.k * Math.sin(angle) - height / 2
                        rotation: angle * 180 / Math.PI + 90
                        text: ring.words.charAt(index)
                        color: root.info
                        font.family: root.title
                        font.pixelSize: Math.max(1, Math.round(30 * root.k))
                        font.variableAxes: ({ "wght": 550 })
                    }
                }
            }
        }

        // the day, on a label to the right
        Fade {
            id: labelLoader

            anchors.verticalCenter: parent.verticalCenter
            anchors.right: parent.right
            anchors.rightMargin: (40 - labelLoader.opacity * 30) * root.k
            shown: root.style === "rect"

            sourceComponent: Rectangle {
                implicitWidth: 45 * root.k * labelLoader.opacity
                implicitHeight: 30 * root.k * labelLoader.opacity
                radius: 12 * root.k
                color: root.labelFill

                Text {
                    anchors.centerIn: parent
                    text: Qt.formatDateTime(root.date, "dd")
                    color: root.labelInk
                    font.family: root.expressive
                    font.pixelSize: Math.max(1, Math.round(20 * root.k))
                    font.weight: Font.Black
                    renderType: Text.NativeRendering
                    verticalAlignment: Text.AlignVCenter
                }
            }
        }

        // the day
        Fade {
            id: dayLoader

            anchors.left: parent.left
            anchors.top: parent.top
            shown: root.style === "bubble"

            sourceComponent: Bubble {
                width: root.bubbleSize * root.k * dayLoader.opacity
                height: width
                outline: root.pentagon
                fill: root.dayFill
                ink: root.dayInk
                text: Qt.formatDateTime(root.date, "d")
                fontFamily: root.expressive
                fontSize: 30 * root.k
            }
        }

        // the month
        Fade {
            id: monthLoader

            anchors.right: parent.right
            anchors.bottom: parent.bottom
            shown: root.style === "bubble"

            sourceComponent: Bubble {
                width: root.bubbleSize * root.k * monthLoader.opacity
                height: width
                outline: root.pill
                fill: root.monthFill
                ink: root.monthInk
                text: Qt.formatDateTime(root.date, "MM")
                fontFamily: root.expressive
                fontSize: 30 * root.k
            }
        }
    }

    // round the face: twelve dots, a tick per minute, or 3 6 9 12, sliding
    // in as they fade; ported from end-4's dots-hyprland (GPL-3.0),
    // modules/ii/background/widgets/clock/minuteMarks/
    component Dial: Item {
        id: root

        property string style: "full"
        property real k: 1
        property color color: "white"
        property string fontFamily: ""

        // twelve dots
        Fade {
            id: dotsLoader

            anchors.fill: parent
            anchors.margins: 10 * root.k
            shown: root.style === "dots"

            sourceComponent: Item {
                Repeater {
                    model: 12

                    Item {
                        required property int index

                        anchors.fill: parent
                        rotation: 30 * index

                        Rectangle {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.leftMargin: (46 - dotsLoader.opacity * 34) * root.k
                            width: 12 * root.k
                            height: width
                            radius: width / 2
                            color: root.color
                        }
                    }
                }
            }
        }

        // 3, 6, 9 and 12, each upright
        Fade {
            id: numbersLoader

            anchors.fill: parent
            shown: root.style === "numbers"

            sourceComponent: Item {
                Repeater {
                    model: 4

                    Item {
                        id: slot

                        required property int index

                        anchors.fill: parent
                        rotation: 90 * (index + 1)

                        Item {
                            anchors.top: parent.top
                            anchors.topMargin: (20 - 10 * numbersLoader.opacity) * root.k
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: 80 * root.k
                            height: width

                            Text {
                                anchors.centerIn: parent
                                rotation: -slot.rotation
                                text: 3 * (slot.index + 1)
                                color: root.color
                                font.family: root.fontFamily
                                font.pixelSize: Math.max(1, Math.round(80 * root.k))
                                font.weight: Font.Black
                                font.variableAxes: ({ "wght": 700 })
                                renderType: Text.NativeRendering
                            }
                        }
                    }
                }
            }
        }

        // a tick for each minute, a longer one for each hour
        Fade {
            id: linesLoader

            anchors.fill: parent
            anchors.margins: 10 * root.k
            shown: root.style === "full"

            sourceComponent: Item {
                Repeater {
                    model: 12

                    Item {
                        required property int index

                        anchors.fill: parent
                        rotation: 30 * index

                        Rectangle {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.leftMargin: (46 - linesLoader.opacity * 34) * root.k
                            width: 18 * root.k
                            height: 4 * root.k
                            radius: height / 2
                            color: root.color
                        }
                    }
                }

                Repeater {
                    model: 60

                    Item {
                        required property int index

                        anchors.fill: parent
                        rotation: 6 * index

                        Rectangle {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.leftMargin: (46 - linesLoader.opacity * 34) * root.k
                            width: 7 * root.k
                            height: 2 * root.k
                            radius: height / 2
                            color: root.color
                        }
                    }
                }
            }
        }
    }

    // the disc with a bar per hour (dots or ticks dial); ported from end-4's dots-hyprland (GPL-3.0),
    // modules/ii/background/widgets/clock/HourMarks.qml
    // (the clock animates `discSize`)
    component HourMarks: Item {
        id: root

        property real k: 1
        property real discSize: 135
        property color color: "white"
        property color markColor: "grey"

        readonly property real markLength: 12
        readonly property real markWidth: 4
        readonly property real padding: 8

        Rectangle {
            anchors.centerIn: parent
            width: root.discSize * root.k
            height: width
            radius: width / 2
            color: root.color

            Repeater {
                model: 12

                Item {
                    required property int index

                    anchors.fill: parent
                    rotation: 30 * index

                    Rectangle {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: root.padding * root.k
                        width: root.markLength * root.k
                        height: root.markWidth * root.k
                        radius: height / 2
                        color: root.markColor
                    }
                }
            }
        }
    }

    // the hour hand: a pill, filled or hollow, or a bar ("classic");
    // ported from end-4's dots-hyprland (GPL-3.0),
    // modules/ii/background/widgets/clock/HourHand.qml
    component HourHand: Item {
        id: root

        required property int clockHour
        required property int clockMinute
        property real k: 1
        property string style: "fill"
        property color color: "white"

        readonly property real handLength: 72
        readonly property real handWidth: 20

        // the fill goes clear as the hand turns hollow
        property real fillAlpha: root.style === "hollow" ? 0 : 1
        Behavior on fillAlpha {
            Move {}
        }

        rotation: -90 + 30 * (root.clockHour + root.clockMinute / 60)
        Behavior on rotation {
            Turn {}
        }

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            x: (parent.width - root.handWidth * root.k) / 2 - (root.style === "classic" ? 15 * root.k : 0)
            width: root.handLength * root.k
            height: (root.style === "classic" ? 8 : root.handWidth) * root.k
            radius: (root.style === "classic" ? 2 : root.handWidth / 2) * root.k
            color: Qt.rgba(root.color.r, root.color.g, root.color.b, root.fillAlpha)
            border.color: root.color
            border.width: 4 * root.k

            Behavior on x {
                Move {}
            }
        }
    }

    // the minute hand: thin, medium or bold pill, or a bar ("classic");
    // ported from end-4's dots-hyprland (GPL-3.0),
    // modules/ii/background/widgets/clock/MinuteHand.qml
    component MinuteHand: Item {
        id: root

        required property int clockMinute
        property real k: 1
        property string style: "medium"
        property color color: "white"

        readonly property real handLength: 95
        readonly property real handWidth: root.style === "bold" ? 20 : root.style === "medium" ? 12 : 5

        rotation: -90 + 6 * root.clockMinute
        Behavior on rotation {
            Turn {}
        }

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            x: parent.width / 2 - root.handWidth * root.k / 2 - (root.style === "classic" ? 15 * root.k : 0)
            width: root.handLength * root.k
            height: root.handWidth * root.k
            radius: root.style === "classic" ? 2 * root.k : height / 2
            color: root.color

            Behavior on height {
                Move {}
            }

            Behavior on x {
                Move {}
            }
        }
    }

    // the second hand: a dot, a line, or a line with a bead ("classic");
    // ported from end-4's dots-hyprland (GPL-3.0),
    // modules/ii/background/widgets/clock/SecondHand.qml. `glide` turns it smoothly (only while
    // the cookie turns, when every frame is redrawn anyway)
    component SecondHand: Item {
        id: root

        required property int clockSecond
        property real k: 1
        property string style: "dot"
        property color color: "white"
        property bool glide: false

        readonly property real handWidth: 2
        readonly property real handLength: 95
        readonly property real dotSize: 20

        rotation: 6 * root.clockSecond + 90
        Behavior on rotation {
            enabled: root.glide

            RotationAnimation {
                direction: RotationAnimation.Clockwise
                duration: 1000
                easing.type: Easing.InOutQuad
            }
        }

        Rectangle {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: (10 + (root.style === "dot" ? root.dotSize : 0)) * root.k
            implicitWidth: (root.style === "dot" ? root.dotSize : root.handLength) * root.k
            implicitHeight: (root.style === "dot" ? root.dotSize : root.handWidth) * root.k
            radius: Math.min(width, height) / 2
            color: root.color

            Behavior on implicitHeight {
                Move {}
            }

            Behavior on implicitWidth {
                Move {}
            }
        }

        // the bead, on the classic hand
        Rectangle {
            anchors.left: parent.left
            anchors.leftMargin: 40 * root.k
            anchors.verticalCenter: parent.verticalCenter
            implicitWidth: (root.style === "classic" ? 14 : 0) * root.k
            implicitHeight: implicitWidth
            radius: width / 2
            color: root.color
            visible: width > 0

            Behavior on implicitWidth {
                Move {}
            }
        }
    }

    // the time in the middle, hours over minutes (and am/pm), smaller with the
    // hour marks' disc; ported from end-4's dots-hyprland (GPL-3.0),
    // modules/ii/background/widgets/clock/TimeColumn.qml
    component TimeColumn: Column {
        id: root

        property real k: 1
        property string hours: "10"
        property string minutes: "09"
        property string ampm: ""
        property bool onDisc: false
        property color color: "white"
        property string fontFamily: ""

        spacing: -16 * root.k

        TimeLine {
            column: root
            text: root.hours
        }

        TimeLine {
            column: root
            text: root.minutes
        }

        // am and pm are set lighter, as end-4's text is for letters
        TimeLine {
            column: root
            visible: root.ampm !== ""
            small: true
            text: root.ampm
            font.variableAxes: ({ "wght": 450 })
        }
    }

    // one line of TimeColumn, in its size and colours
    component TimeLine: Text {
        property Item column
        property bool small: false
        property real numberSize: column.onDisc ? (small ? 20 : 40) : (small ? 26 : 68)

        anchors.horizontalCenter: parent.horizontalCenter
        color: column.color
        font.family: column.fontFamily
        font.pixelSize: Math.max(1, Math.round(numberSize * column.k))
        font.weight: Font.Bold
        renderType: Text.NativeRendering
        verticalAlignment: Text.AlignVCenter

        Behavior on numberSize {
            Move {}
        }
    }
}
