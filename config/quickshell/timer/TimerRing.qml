import QtQuick
import QtQuick.Shapes
import qs.common
import qs.widgets

// The planner's Timer tab (after end-4's): timer, stopwatch and pomodoro in a
// ring, with quick lengths. Shares TimerState with the timer card.
Column {
    id: root

    // opens on what runs or is paused; set once
    property string tab: "timer"
    Component.onCompleted: tab = TimerState.showing || "timer"
    readonly property bool pomo: tab === "pomodoro"
    readonly property bool countdown: tab === "timer"
    readonly property bool running: pomo ? TimerState.pomoRunning : countdown ? TimerState.timerRunning : TimerState.watchRunning
    readonly property real progress: pomo ? TimerState.pomoRemaining / Math.max(1, TimerState.phaseLength) : countdown ? TimerState.timerRemaining / Math.max(1, TimerState.timerSet) : (TimerState.watchElapsed % 60000) / 60000

    spacing: 14

    // ── Pomodoro | Stopwatch ──────────────────────────────────────────────
    Row {
        width: parent.width

        Repeater {
            model: [["timer", "\u{F13AB}", "Timer"], ["stopwatch", "\u{F051B}", "Stopwatch"], ["pomodoro", "\u{F051F}", "Pomodoro"]]

            Item {
                id: tabItem

                required property var modelData
                readonly property bool current: root.tab === modelData[0]

                width: parent.width / 3
                height: 40

                Row {
                    anchors.centerIn: parent
                    spacing: 8

                    Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        text: tabItem.modelData[1]
                        font.pixelSize: 16
                        color: tabItem.current ? Theme.primary : Theme.textMuted
                    }

                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        text: tabItem.modelData[2]
                        color: tabItem.current ? Theme.primary : Theme.textMuted
                    }
                }

                Rectangle {
                    anchors.bottom: parent.bottom
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: tabItem.current ? parent.width * 0.7 : 0
                    height: 3
                    radius: Theme.cr(1.5)
                    color: Theme.primary
                    Behavior on width {
                        NumberAnimation {
                            duration: Theme.fast
                            easing.type: Easing.OutCubic
                        }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.tab = tabItem.modelData[0]
                }
            }
        }
    }

    // ── The ring ──────────────────────────────────────────────────────────
    Item {
        anchors.horizontalCenter: parent.horizontalCenter
        width: 220
        height: 220

        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeColor: Theme.tileFillHigh
                strokeWidth: 10
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                PathAngleArc {
                    centerX: 110
                    centerY: 110
                    radiusX: 100
                    radiusY: 100
                    startAngle: -90
                    sweepAngle: 360
                }
            }

            ShapePath {
                strokeColor: Theme.primary
                strokeWidth: 10
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                PathAngleArc {
                    centerX: 110
                    centerY: 110
                    radiusX: 100
                    radiusY: 100
                    startAngle: -90
                    sweepAngle: 360 * Math.max(0.0001, root.progress)
                }
            }
        }

        Column {
            anchors.centerIn: parent
            spacing: 2

            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.pomo ? TimerState.clock(TimerState.pomoRemaining) : root.countdown ? TimerState.clock(TimerState.timerRemaining) : TimerState.elapsed(TimerState.watchElapsed)
                font.pixelSize: 46
                font.weight: Font.Normal
            }

            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.pomo ? TimerState.phaseName(TimerState.phase) : root.countdown ? (TimerState.timerRunning ? "Timer" : TimerState.timerLeft < TimerState.timerSet ? "Paused" : "Pick a length below") : (TimerState.laps.length ? TimerState.laps.length + " laps" : "Stopwatch")
                font.pixelSize: 15
                font.weight: Font.Normal
                color: Theme.textMuted
            }
        }

        Rectangle {
            visible: root.pomo
            x: parent.width - width - 6
            y: parent.height - height - 6
            width: 34
            height: 34
            radius: Theme.cr(17)
            color: Theme.tileFillHigh
            border.width: Theme.tileEdge
            border.color: Theme.tileEdgeColor

            Label {
                anchors.centerIn: parent
                text: TimerState.round
                font.pixelSize: 14
            }
        }
    }

    // ── Start / Pause, Reset (and Lap for the stopwatch) ──────────────────
    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 10

        Rectangle {
            width: startLabel.implicitWidth + 44
            height: 42
            radius: Theme.pill(height)
            color: Theme.primaryContainer
            scale: startArea.pressed ? 0.96 : 1
            Behavior on scale {
                NumberAnimation {
                    duration: Theme.fast
                }
            }

            Label {
                id: startLabel
                anchors.centerIn: parent
                text: root.running ? "Pause" : "Start"
                color: Theme.primaryContainerContent
            }

            MouseArea {
                id: startArea
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.pomo ? TimerState.togglePomo() : root.countdown ? TimerState.toggleTimer() : TimerState.toggleWatch()
            }
        }

        Rectangle {
            visible: root.tab === "stopwatch"
            width: lapLabel.implicitWidth + 36
            height: 42
            radius: Theme.pill(height)
            color: lapArea.containsMouse ? Theme.tileFillHigh : "transparent"
            opacity: TimerState.watchRunning ? 1 : 0.4

            Label {
                id: lapLabel
                anchors.centerIn: parent
                text: "Lap"
                color: Theme.textMuted
            }

            MouseArea {
                id: lapArea
                anchors.fill: parent
                hoverEnabled: true
                enabled: TimerState.watchRunning
                cursorShape: Qt.PointingHandCursor
                onClicked: TimerState.lap()
            }
        }

        Rectangle {
            width: resetLabel.implicitWidth + 36
            height: 42
            radius: Theme.pill(height)
            color: resetArea.containsMouse ? Theme.tileFillHigh : "transparent"

            Label {
                id: resetLabel
                anchors.centerIn: parent
                text: "Reset"
                color: Theme.textMuted
            }

            MouseArea {
                id: resetArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.pomo ? TimerState.resetPomo() : root.countdown ? TimerState.resetTimer() : TimerState.resetWatch()
            }
        }
    }

    // ── Quick lengths: the timer's, or the pomodoro's focus / break ───────
    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        visible: !root.running && root.tab !== "stopwatch"
        spacing: 6

        Repeater {
            model: root.countdown ? [["1 min", 1], ["5 min", 5], ["10 min", 10], ["15 min", 15], ["25 min", 25], ["1 h", 60]] : [["25 / 5", 25, 5, 15], ["50 / 10", 50, 10, 20], ["15 / 3", 15, 3, 10]]

            Choice {
                required property var modelData
                text: modelData[0]
                selected: root.countdown ? TimerState.timerSet === modelData[1] * 60000 : TimerState.focusMin === modelData[1] && TimerState.breakMin === modelData[2]
                onClicked: root.countdown ? TimerState.setTimer(modelData[1] * 60000) : TimerState.setPomoLengths(modelData[1], modelData[2], modelData[3])
            }
        }
    }
}
