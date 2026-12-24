import QtQuick
import Quickshell
import Quickshell.Io
import qs.common
import qs.widgets

// Water tracker (after ii-p3drovfx, our own code): click adds a glass,
// right-click removes; resets daily; goal = text (default 8). water.json.
Item {
    id: root

    property var config
    property bool covered: false
    readonly property int goal: Math.max(1, Math.min(20, parseInt(config?.text ?? "") || 8))
    property var saved: ({})
    readonly property string today: { clock.date; return Qt.formatDate(new Date(), "yyyy-MM-dd"); }
    readonly property int count: saved.date === today ? (saved.count ?? 0) : 0
    readonly property real level: Math.min(1, count / goal)

    function add(by) {
        saved = { date: today, count: Math.max(0, count + by) };
        file.setText(JSON.stringify(saved));
    }

    SystemClock {
        id: clock
        enabled: !root.covered
        precision: SystemClock.Hours
    }

    FileView {
        id: file
        path: Paths.home + "/.local/state/auch/water.json"
        printErrors: false
        onLoaded: {
            try {
                root.saved = JSON.parse(text());
            } catch (e) {
                root.saved = {};
            }
        }
    }

    WidgetCard {}

    Row {
        anchors.centerIn: parent
        spacing: Math.round(root.height * 0.12)

        // the glass: narrower at the foot, the water in it with a light wave
        Item {
            id: glass

            width: Math.min(root.height * 0.42, root.width * 0.3)
            height: width * 1.45

            Canvas {
                id: drawn
                anchors.fill: parent
                property real wave: 0
                onPaint: {
                    const g = getContext("2d");
                    g.reset();
                    const w = width, h = height, foot = w * 0.16;
                    const shape = () => {
                        g.beginPath();
                        g.moveTo(2, 2);
                        g.lineTo(w - 2, 2);
                        g.lineTo(w - 2 - foot, h - 2);
                        g.lineTo(2 + foot, h - 2);
                        g.closePath();
                    };
                    g.save();
                    shape();
                    g.clip();
                    const top = h - 2 - (h - 6) * root.level;
                    g.fillStyle = Theme.withAlpha(Theme.primary, 0.75);
                    g.beginPath();
                    g.moveTo(0, h);
                    for (let x = 0; x <= w; x += 2)
                        g.lineTo(x, top + Math.sin(x / w * 6.28 + wave) * (root.level > 0 && root.level < 1 ? 2.5 : 0));
                    g.lineTo(w, h);
                    g.closePath();
                    g.fill();
                    g.restore();
                    shape();
                    g.lineWidth = 2.5;
                    g.strokeStyle = Theme.withAlpha(Theme.text, 0.6);
                    g.stroke();
                }
                Connections {
                    target: root
                    function onLevelChanged() {
                        drawn.requestPaint();
                    }
                }
                NumberAnimation on wave {
                    running: !root.covered && root.level > 0 && root.level < 1
                    from: 0
                    to: 6.283
                    duration: 2600
                    loops: Animation.Infinite
                }
                onWaveChanged: requestPaint()
            }

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape: Qt.PointingHandCursor
                onClicked: m => root.add(m.button === Qt.RightButton ? -1 : 1)
            }
        }

        Column {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2

            Label {
                text: root.count + " / " + root.goal
                font.pixelSize: Math.max(16, root.height * 0.2)
                font.weight: Font.Bold
                color: root.count >= root.goal ? Theme.primary : Theme.text
            }
            Label {
                text: root.count >= root.goal ? "Done for today" : "glasses today"
                font.pixelSize: 12
                color: Theme.textMuted
            }
            Label {
                text: "Click: one more"
                font.pixelSize: 11
                color: Theme.textMuted
            }
        }
    }
}
