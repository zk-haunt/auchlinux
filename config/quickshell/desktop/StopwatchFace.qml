import QtQuick
import qs.common
import qs.widgets

// A stopwatch with laps (after vitrum-shell's widget list; our own code):
// the time to the hundredth, Start / Stop, Lap and Reset, and the last laps
// with how long each took. It counts on while windows cover it.
Item {
    id: root

    property var config
    property bool covered: false
    property double started: 0       // when it last started, ms (0: not running)
    property double banked: 0        // ms counted before that
    property var laps: []            // [ms at each lap]
    property double now: Date.now()
    readonly property bool running: started > 0
    readonly property double elapsed: banked + (running ? now - started : 0)

    function fmt(ms) {
        const cs = Math.floor(ms / 10) % 100, s = Math.floor(ms / 1000) % 60, m = Math.floor(ms / 60000) % 60, h = Math.floor(ms / 3600000);
        const p = n => String(n).padStart(2, "0");
        return (h ? h + ":" + p(m) : p(m)) + ":" + p(s) + "." + p(cs);
    }

    Timer {
        interval: 33
        running: root.running && !root.covered
        repeat: true
        onTriggered: root.now = Date.now()
    }

    WidgetCard {}

    Column {
        anchors.centerIn: parent
        width: parent.width - 32
        spacing: 8

        Label {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.fmt(root.elapsed)
            font.family: Theme.monoFont
            font.pixelSize: Math.min(root.width * 0.14, root.height * 0.2)
            font.weight: Font.Bold
            color: root.running ? Theme.primary : Theme.text
        }

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 6

            BarButton {
                icon: root.running ? "\u{F03E4}" : "\u{F040A}"
                text: root.running ? "Stop" : "Start"
                active: root.running
                onClicked: {
                    root.now = Date.now();
                    if (root.running) {
                        root.banked += root.now - root.started;
                        root.started = 0;
                    } else {
                        root.started = root.now;
                    }
                }
            }
            BarButton {
                icon: "\u{F023B}"
                text: "Lap"
                dim: !root.running
                onClicked: if (root.running) root.laps = root.laps.concat([root.elapsed])
            }
            BarButton {
                icon: "\u{F0450}"
                text: "Reset"
                dim: root.elapsed === 0
                onClicked: {
                    root.started = 0;
                    root.banked = 0;
                    root.laps = [];
                }
            }
        }

        // the last laps, newest first: its number, its own time, the total
        Repeater {
            model: root.laps.map((t, i) => ({ n: i + 1, total: t, own: t - (i ? root.laps[i - 1] : 0) })).reverse().slice(0, Math.max(0, Math.floor((root.height - 130) / 20)))

            Row {
                required property var modelData
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 18

                Label {
                    width: 54
                    text: "Lap " + modelData.n
                    font.pixelSize: 12
                    color: Theme.textMuted
                }
                Label {
                    text: root.fmt(modelData.own)
                    font.family: Theme.monoFont
                    font.pixelSize: 12
                }
                Label {
                    text: root.fmt(modelData.total)
                    font.family: Theme.monoFont
                    font.pixelSize: 12
                    color: Theme.textMuted
                }
            }
        }
    }
}
