import QtQuick
import QtQuick.Shapes
import Quickshell
import qs.common
import qs.services
import qs.timer
import qs.widgets

// Timer widget (timer/TimerState.qml): what runs as a ring; click starts or
// pauses. Styles: card, plain.
Item {
    id: root

    property var config
    readonly property string style: config?.style ?? "card"
    readonly property bool plain: style === "plain"
    readonly property color ink: plain ? (!probe.known || probe.dark ? "white" : "#16161a") : Theme.text

    // plain: ink follows the picture (WallpaperProbe; after iNiR)
    WallpaperProbe {
        id: probe

        readonly property var monitor: QsWindow.window?.screen ?? null

        path: root.plain ? Wallpapers.picture : ""
        screen: monitor ? Qt.size(monitor.width, monitor.height) : Qt.size(1920, 1080)
        patch: Qt.rect((root.config?.x ?? 0) * screen.width, (root.config?.y ?? 0) * screen.height, root.width, root.height)
    }
    // what it shows: what runs, else the last picked here
    property string pick: "timer"
    readonly property string kind: TimerState.showing !== "" ? TimerState.showing : pick
    readonly property real total: kind === "pomodoro" ? TimerState.phaseLength : kind === "timer" ? TimerState.timerSet : 60000
    readonly property real remaining: kind === "pomodoro" ? TimerState.pomoRemaining : kind === "timer" ? TimerState.timerRemaining : TimerState.watchElapsed % 60000
    readonly property bool running: kind === "pomodoro" ? TimerState.pomoRunning : kind === "timer" ? TimerState.timerRunning : TimerState.watchRunning

    function toggle() {
        if (kind === "pomodoro")
            TimerState.togglePomo();
        else if (kind === "timer")
            TimerState.toggleTimer();
        else
            TimerState.toggleWatch();
    }

    WidgetCard {
        visible: !root.plain
    }

    Item {
        id: dial

        readonly property real size: Math.min(root.width, root.height - 40) * 0.8

        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.max(10, (root.height - 40 - size) / 2)
        width: size
        height: size

        // the ring: what's left of it, from the top
        Shape {
            id: ring

            readonly property real stroke: Math.max(4, dial.size * 0.06)
            readonly property real progress: root.total > 0 ? Math.max(0, Math.min(1, root.remaining / root.total)) : 0

            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeColor: Theme.withAlpha(root.ink, 0.14)
                strokeWidth: ring.stroke
                fillColor: "transparent"
                PathAngleArc {
                    centerX: dial.size / 2
                    centerY: dial.size / 2
                    radiusX: (dial.size - ring.stroke) / 2
                    radiusY: radiusX
                    startAngle: 0
                    sweepAngle: 360
                }
            }

            ShapePath {
                strokeColor: root.plain ? "white" : Theme.primary
                strokeWidth: ring.stroke
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                PathAngleArc {
                    centerX: dial.size / 2
                    centerY: dial.size / 2
                    radiusX: (dial.size - ring.stroke) / 2
                    radiusY: radiusX
                    startAngle: -90
                    sweepAngle: 360 * ring.progress
                }
            }
        }

        Column {
            anchors.centerIn: parent
            spacing: 0

            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.kind === "stopwatch" ? TimerState.clock(TimerState.watchElapsed) : TimerState.clock(root.remaining)
                font.pixelSize: Math.max(14, dial.size * 0.2)
                font.weight: Font.Bold
                font.features: { "tnum": 1 }
                color: root.ink
            }

            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.kind === "pomodoro" ? TimerState.phaseName(TimerState.phase) : root.kind === "timer" ? "Timer" : "Stopwatch"
                font.pixelSize: Math.max(10, dial.size * 0.08)
                color: Theme.withAlpha(root.ink, 0.65)
            }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.toggle()
        }
    }

    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 8
        spacing: 4

        Repeater {
            model: [["timer", "\u{F051B}"], ["pomodoro", "\u{F0E2F}"], ["stopwatch", "\u{F04F5}"]]

            BarButton {
                required property var modelData
                icon: modelData[1]
                active: root.kind === modelData[0]
                onClicked: root.pick = modelData[0]
            }
        }
    }
}
