import QtQuick
import qs.timer
import qs.desktop.sticker.kit

// The timer as a sticker: a scalloped badge with a ring for what's left and
// the time; a click starts or pauses it (the timer, or the pomodoro or
// stopwatch while one of those is showing; timer/TimerState.qml).
Item {
    id: root

    property var config
    property bool covered: false
    readonly property string seed: config?.id ?? "timer"
    readonly property string kind: TimerState.showing !== "" ? TimerState.showing : "timer"
    readonly property real total: kind === "pomodoro" ? TimerState.phaseLength : kind === "timer" ? TimerState.timerSet : 60000
    readonly property real remaining: kind === "pomodoro" ? TimerState.pomoRemaining : kind === "timer" ? TimerState.timerRemaining : TimerState.watchElapsed % 60000
    readonly property bool running: kind === "pomodoro" ? TimerState.pomoRunning : kind === "timer" ? TimerState.timerRunning : TimerState.watchRunning

    Tone {
        id: tone
        hue: root.running ? Theme.green : Theme.red
    }

    Cut {
        id: badge

        width: Math.min(root.width, root.height) * 0.96
        height: width
        anchors.centerIn: parent
        shape: "cookie"
        lobes: 9
        depth: 0.05
        fill: tone.fill
        seed: root.seed

        Ring {
            anchors.fill: parent
            anchors.margins: badge.side * 0.13
            thickness: badge.side * 0.07
            fraction: root.total > 0 ? Math.max(0, Math.min(1, root.remaining / root.total)) : 0
            color: tone.deep
            track: tone.track
        }

        Column {
            anchors.centerIn: parent
            spacing: 0

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.kind === "stopwatch" ? TimerState.clock(TimerState.watchElapsed) : TimerState.clock(root.remaining)
                font.family: Theme.fontFamily
                font.pixelSize: badge.side * 0.17
                font.weight: Font.Black
                color: tone.deep
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: (root.kind === "pomodoro" ? TimerState.phaseName(TimerState.phase) : root.kind === "timer" ? "Timer" : "Stopwatch").toUpperCase()
                font.family: Theme.fontFamily
                font.pixelSize: badge.side * 0.065
                font.weight: Font.Bold
                color: tone.deep
                opacity: 0.75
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
}
