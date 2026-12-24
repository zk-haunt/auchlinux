import QtQuick
import Quickshell
import qs.common
import qs.widgets

// Moon phase (our own code, computed locally): lit shape, name, % lit, days
// to full and new moon; from the 6 Jan 2000 new moon and the mean synodic
// month (within ~half a day). Styles: card, plain.
Item {
    id: root

    property var config
    property bool covered: false
    readonly property bool plain: (config?.style ?? "card") === "plain"
    readonly property real month: 29.530588853
    readonly property real age: {
        const known = Date.UTC(2000, 0, 6, 18, 14);
        const d = (clock.date.getTime() - known) / 86400000;
        return ((d % month) + month) % month;
    }
    readonly property real phase: age / month          // 0 new, 0.5 full
    readonly property real lit: (1 - Math.cos(2 * Math.PI * phase)) / 2
    readonly property string phaseName: age < 1.84 ? "New moon" : age < 5.53 ? "Waxing crescent" : age < 9.23 ? "First quarter"
        : age < 12.92 ? "Waxing gibbous" : age < 16.61 ? "Full moon" : age < 20.30 ? "Waning gibbous" : age < 24.00 ? "Last quarter"
        : age < 27.69 ? "Waning crescent" : "New moon"
    readonly property real toFull: ((month / 2 - age) % month + month) % month
    readonly property real toNew: month - age

    SystemClock {
        id: clock
        enabled: !root.covered
        precision: SystemClock.Hours
    }

    WidgetCard {
        visible: !root.plain
    }

    Row {
        anchors.centerIn: parent
        spacing: Math.round(root.height * 0.12)

        Canvas {
            id: disc

            readonly property real size: Math.min(root.height * 0.72, root.width * 0.4)
            width: size
            height: size
            onPaint: {
                const g = getContext("2d");
                g.reset();
                const r = width / 2 - 1, c = width / 2;
                // the dark disc
                g.fillStyle = Theme.withAlpha(Theme.text, 0.12);
                g.beginPath();
                g.arc(c, c, r, 0, 2 * Math.PI);
                g.fill();
                // lit limb, then the terminator ellipse
                const s = root.phase < 0.5 ? 1 : -1;
                const k = Math.cos(2 * Math.PI * root.phase);   // 1 new, -1 full
                g.fillStyle = "#ece6d6";
                g.beginPath();
                for (let i = 0; i <= 48; i++) {
                    const a = Math.PI * i / 48;
                    const x = c + s * r * Math.sin(a), y = c - r * Math.cos(a);
                    if (i === 0)
                        g.moveTo(x, y);
                    else
                        g.lineTo(x, y);
                }
                for (let i = 48; i >= 0; i--) {
                    const a = Math.PI * i / 48;
                    g.lineTo(c + s * k * r * Math.sin(a), c - r * Math.cos(a));
                }
                g.closePath();
                g.fill();
                // a few seas
                g.fillStyle = "rgba(0, 0, 0, 0.07)";
                for (const [x, y, s] of [[0.38, 0.35, 0.16], [0.6, 0.55, 0.12], [0.45, 0.66, 0.09]]) {
                    g.beginPath();
                    g.arc(x * width, y * width, s * width, 0, 2 * Math.PI);
                    g.fill();
                }
            }
            Connections {
                target: root
                function onPhaseChanged() {
                    disc.requestPaint();
                }
            }
        }

        Column {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2

            Label {
                text: root.phaseName
                font.pixelSize: Math.max(13, root.height * 0.15)
                font.weight: Font.DemiBold
                color: root.plain ? "white" : Theme.text
            }
            Label {
                text: Math.round(root.lit * 100) + "% lit"
                font.pixelSize: Math.max(11, root.height * 0.1)
                color: root.plain ? Qt.rgba(1, 1, 1, 0.8) : Theme.textMuted
            }
            Label {
                text: (root.toFull < root.toNew ? "Full in " + Math.round(root.toFull) + " days" : "New in " + Math.round(root.toNew) + " days")
                font.pixelSize: Math.max(11, root.height * 0.1)
                color: root.plain ? Qt.rgba(1, 1, 1, 0.8) : Theme.textMuted
            }
        }
    }
}
