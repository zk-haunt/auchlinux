import QtQuick
import qs.common
import qs.timer
import qs.desktop

// The timer as an hourglass: the sand above is what's left, falling while
// it runs; the time under it. A click starts or pauses it (the timer, or the
// pomodoro or stopwatch while one of those is showing).
Item {
    id: root

    property var config
    property bool covered: false
    readonly property string kind: TimerState.showing !== "" ? TimerState.showing : "timer"
    readonly property real total: kind === "pomodoro" ? TimerState.phaseLength : kind === "timer" ? TimerState.timerSet : 60000
    readonly property real remaining: kind === "pomodoro" ? TimerState.pomoRemaining : kind === "timer" ? TimerState.timerRemaining : TimerState.watchElapsed % 60000
    readonly property bool running: kind === "pomodoro" ? TimerState.pomoRunning : kind === "timer" ? TimerState.timerRunning : TimerState.watchRunning

    WidgetCard {}

    Hourglass {
        id: glass
        anchors.horizontalCenter: parent.horizontalCenter
        y: root.height * 0.08
        size: root.height * 0.62
        fraction: root.total > 0 ? Math.max(0, Math.min(1, root.remaining / root.total)) : 0
        running: root.running && !root.covered
    }

    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: glass.bottom
        anchors.topMargin: root.height * 0.04

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.kind === "stopwatch" ? TimerState.clock(TimerState.watchElapsed) : TimerState.clock(root.remaining)
            font.family: Theme.monoFont
            font.pixelSize: root.height * 0.1
            font.weight: Font.Bold
            color: Theme.text
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.kind === "pomodoro" ? TimerState.phaseName(TimerState.phase) : root.kind === "timer" ? "Timer" : "Stopwatch"
            font.family: Theme.font
            font.pixelSize: root.height * 0.05
            color: Theme.textMuted
        }
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            if (root.kind === "pomodoro")
                TimerState.togglePomo();
            else if (root.kind === "timer")
                TimerState.toggleTimer();
            else
                TimerState.toggleWatch();
        }
    }
}
