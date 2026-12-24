import QtQuick
import QtQuick.Shapes
import Quickshell
import qs.common
import qs.services
import qs.widgets

// Stats card battery page: level and charger state, time left, energy,
// electrical numbers, a week of history. Unreported fields are hidden.
Column {
    id: root

    readonly property real half: (width - 10) / 2
    readonly property string chip: Battery.charging ? "Charging" : Battery.full ? "Full" : Battery.pluggedIn ? "Plugged" : "On battery"
    // under the %: the charge limit, else what it's doing
    readonly property string mode: Battery.threshold > 0 && Battery.threshold < 100 ? `Conservative · stops at ${Battery.threshold}%`
        : Battery.charging ? (Battery.timeText(Battery.seconds) ? Battery.timeText(Battery.seconds) + " to full" : "Charging")
        : Battery.pluggedIn ? (Battery.status === "Not charging" ? "On AC · not charging" : "On AC")
        : (Battery.timeText(Battery.seconds) ? Battery.timeText(Battery.seconds) + " left" : "Discharging")
    readonly property bool low: Battery.percent <= 15 && !Battery.pluggedIn

    signal back

    spacing: 12

    // With `when`, as in CpuDetails.qml: only the copy showing this page.
    Binding {
        when: root.visible && Bus.showing("system")
        target: Battery
        property: "watched"
        value: true
    }

    // ── Header ────────────────────────────────────────────────────────────
    Item {
        width: parent.width
        height: 30

        BarButton {
            id: backButton
            anchors.verticalCenter: parent.verticalCenter
            icon: "\u{F0141}"
            text: "Battery"
            onClicked: root.back()
        }

        Label {
            anchors.right: parent.right
            anchors.left: backButton.right
            anchors.leftMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            horizontalAlignment: Text.AlignRight
            text: [Battery.maker, Battery.model, Battery.technology].filter(s => s).join(" · ")
            elide: Text.ElideLeft
            font.pixelSize: 10
            font.weight: Font.Normal
            color: Theme.textMuted
        }
    }

    // ── Level ─────────────────────────────────────────────────────────────
    Rectangle {
        width: parent.width
        height: 112
        radius: Theme.cr(22)
        color: Theme.tileFill
        border.color: Theme.withAlpha(Theme.primary, 0.25)
        border.width: 1

        Rectangle {
            id: disc
            x: 18
            y: 20
            width: 46
            height: 46
            radius: Theme.cr(23)
            color: root.low ? Theme.errorContainer : Theme.withAlpha(Theme.primary, 0.16)

            Icon {
                anchors.centerIn: parent
                text: Battery.charging || Battery.pluggedIn ? "\u{F140B}" : "\u{F0079}"
                font.pixelSize: 22
                color: root.low ? Theme.errorContainerContent : Theme.primary
            }
        }

        Row {
            id: headline
            anchors.left: disc.right
            anchors.leftMargin: 16
            y: 14
            spacing: 14

            Label {
                text: Battery.percent + "%"
                font.pixelSize: 34
                font.weight: Font.Bold
                color: root.low ? Theme.error : Theme.text
            }

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: chipLabel.implicitWidth + 22
                height: 22
                radius: Theme.cr(11)
                color: root.low ? Theme.error : Theme.primary

                Label {
                    id: chipLabel
                    anchors.centerIn: parent
                    text: root.chip
                    font.pixelSize: 9
                    font.weight: Font.Bold
                    font.letterSpacing: 1
                    font.capitalization: Font.AllUppercase
                    color: root.low ? Theme.errorContent : Theme.primaryContent
                }
            }
        }

        Label {
            anchors.left: headline.left
            y: 58
            text: root.mode
            font.pixelSize: 10
            font.weight: Font.Bold
            font.letterSpacing: 1.2
            font.capitalization: Font.AllUppercase
            color: Theme.textMuted
        }

        WavyBar {
            x: 18
            y: 86
            width: parent.width - 36
            value: Battery.percent / 100
            color: root.low ? Theme.error : Theme.primary
            animate: Battery.charging && root.visible
        }
    }

    // ── Time and energy (cycles where the firmware counts them) ───────────
    Row {
        spacing: 10

        FactTile {
            visible: Battery.cycles > 0
            width: (root.width - 20) / 3
            icon: "\u{F0450}"
            value: String(Battery.cycles)
            caption: "Cycles"
        }

        FactTile {
            width: Battery.cycles > 0 ? (root.width - 20) / 3 : root.half
            icon: "\u{F0954}"
            value: Battery.timeText(Battery.seconds) || (Battery.full ? "Full" : "\u2014")
            caption: Battery.charging ? "To full" : Battery.pluggedIn ? "Remaining" : "Left"
        }

        FactTile {
            width: Battery.cycles > 0 ? (root.width - 20) / 3 : root.half
            icon: "\u{F140B}"
            value: Battery.energyNow > 0 ? `${Battery.energyNow.toFixed(1)} / ${Battery.energyFull.toFixed(1)} Wh` : "\u2014"
            caption: "Stored"
        }
    }

    // ── Electrical ────────────────────────────────────────────────────────
    Rectangle {
        width: parent.width
        height: 48
        radius: Theme.cr(18)
        color: Theme.tileFill
        border.width: Theme.tileEdge
        border.color: Theme.tileEdgeColor

        Row {
            anchors.centerIn: parent
            spacing: 22

            Repeater {
                model: [
                    ["Voltage", Battery.volts > 0 ? Battery.volts.toFixed(1) + " V" : ""],
                    [Battery.charging ? "Charging" : "Drawing", Battery.watts >= 0 ? Battery.watts.toFixed(1) + " W" : ""],
                    ["Health", Battery.health > 0 ? Battery.health + "%" : ""],
                    ["Temp", Battery.celsius > 0 ? Battery.celsius.toFixed(1) + "°C" : ""],
                    ["Design", Battery.energyDesign > 0 ? Battery.energyDesign.toFixed(1) + " Wh" : ""]
                ].filter(r => r[1])

                Row {
                    required property var modelData
                    spacing: 6

                    Label {
                        text: modelData[0]
                        font.pixelSize: 11
                        font.weight: Font.Normal
                        color: Theme.textMuted
                    }

                    Label {
                        text: modelData[1]
                        font.pixelSize: 12
                        font.weight: Font.Bold
                    }
                }
            }
        }
    }

    // ── The last 7 days ───────────────────────────────────────────────────
    Rectangle {
        width: parent.width
        height: 132
        radius: Theme.cr(18)
        color: Theme.tileFill
        border.width: Theme.tileEdge
        border.color: Theme.tileEdgeColor
        visible: Battery.history.length > 1

        Label {
            x: 16
            y: 12
            text: "Last 7 days"
            font.pixelSize: 10
            font.weight: Font.Bold
            font.letterSpacing: 1.6
            font.capitalization: Font.AllUppercase
            color: Theme.primary
        }

        Label {
            anchors.right: parent.right
            anchors.rightMargin: 16
            y: 11
            readonly property var values: Battery.history.map(p => p.v)
            text: values.length ? `${Math.round(Math.min(...values))}% \u2013 ${Math.round(Math.max(...values))}%` : ""
            font.pixelSize: 10
            font.weight: Font.Normal
            color: Theme.textMuted
        }

        Item {
            id: chart

            readonly property real t1: Battery.history.length ? Battery.history[Battery.history.length - 1].t : 0
            readonly property real t0: t1 - 7 * 86400

            function px(t) {
                return Math.max(0, Math.min(1, (t - t0) / (t1 - t0))) * width;
            }

            function py(v) {
                return height - Math.max(0, Math.min(100, v)) / 100 * height;
            }

            // drawn as steps: each reading holds until the next
            readonly property var line: {
                const pts = [];
                const h = Battery.history.filter(p => p.t >= t0 - 86400);
                for (let i = 0; i < h.length; i++) {
                    if (i > 0)
                        pts.push(Qt.point(px(h[i].t), py(h[i - 1].v)));
                    pts.push(Qt.point(px(h[i].t), py(h[i].v)));
                }
                if (pts.length)
                    pts.push(Qt.point(width, pts[pts.length - 1].y));
                return pts;
            }
            // same line closed at the bottom for the shading (one polyline)
            readonly property var area: line.length ? [Qt.point(line[0].x, height)].concat(line, [Qt.point(width, height)]) : []

            x: 16
            y: 34
            width: parent.width - 32
            height: parent.height - 58

            // 0, 50 and 100 % guides.
            Repeater {
                model: [0, 50, 100]

                Rectangle {
                    required property int modelData
                    y: chart.py(modelData)
                    width: chart.width
                    height: 1
                    color: Theme.withAlpha(Theme.text, 0.06)
                }
            }

            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer

                ShapePath {
                    strokeColor: "transparent"
                    fillColor: Theme.withAlpha(Theme.primary, 0.14)
                    PathPolyline {
                        path: chart.area
                    }
                }

                ShapePath {
                    strokeColor: Theme.primary
                    strokeWidth: 2
                    fillColor: "transparent"
                    joinStyle: ShapePath.RoundJoin
                    PathPolyline {
                        path: chart.line
                    }
                }
            }

            // Day initials under the chart, oldest left.
            Repeater {
                model: 7

                Label {
                    required property int index
                    readonly property date day: new Date((chart.t0 + (index + 0.5) * 86400) * 1000)
                    x: (index + 0.5) / 7 * chart.width - width / 2
                    y: chart.height + 6
                    text: day.toLocaleDateString(Qt.locale("en_GB"), "ddd")
                    font.pixelSize: 9
                    font.weight: Font.Normal
                    color: Theme.textMuted
                }
            }
        }
    }
}
