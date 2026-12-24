import QtQuick
import QtQuick.Effects
import Quickshell
import qs.common
import qs.services
import qs.widgets

// Calendar widget: Monday first, today marked.
//   card       on a card
//   minimal    on the wallpaper
//   page       tear-off page, big date (square)
//   aluminium  tonal card, round day cells (square)
//   mono       monospace near-black block
//   pacman     dot-matrix on black, red today (square)
// Scroll changes month; clicking the name or a minute idle returns.
Item {
    id: root

    property var config
    // the desktop under windows (services/DesktopCover.qml): paused
    property bool covered: false
    readonly property string style: config?.style ?? "card"
    readonly property bool onWall: style === "minimal"

    property int offset: 0
    readonly property date today: clock.date
    readonly property date first: new Date(today.getFullYear(), today.getMonth() + offset, 1)
    readonly property int lead: (first.getDay() + 6) % 7

    // Eight rows: the month's name, the weekdays, six weeks.
    readonly property real pad: Math.min(width, height) * 0.07
    readonly property real cellW: (width - 2 * pad) / 7
    readonly property real cellH: (height - 2 * pad) / 8
    readonly property real cell: Math.min(cellW, cellH)

    SystemClock {
        id: clock
        enabled: !root.covered
        precision: SystemClock.Minutes
    }

    Timer {
        id: back
        interval: 60000
        onTriggered: root.offset = 0
    }

    WheelHandler {
        enabled: root.style !== "page"
        onWheel: event => {
            root.offset += event.angleDelta.y > 0 ? -1 : 1;
            back.restart();
        }
    }

    WidgetCard {
        visible: root.style === "card" || root.style === "page"
    }

    // ── card, minimal ─────────────────────────────────────────────────────
    Column {
        anchors.centerIn: parent
        visible: root.style === "card" || root.style === "minimal"
        layer.enabled: root.onWall
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowBlur: 0.7
            shadowColor: Qt.rgba(0, 0, 0, 0.6)
            shadowVerticalOffset: 2
        }

        Item {
            width: 7 * root.cellW
            height: root.cellH

            Label {
                anchors.left: parent.left
                anchors.leftMargin: root.cellW * 0.2
                anchors.verticalCenter: parent.verticalCenter
                text: Qt.formatDate(root.first, root.first.getFullYear() === root.today.getFullYear() ? "MMMM" : "MMMM yyyy")
                font.pixelSize: root.cell * 0.4
                font.weight: Font.Bold
                font.letterSpacing: root.cell * 0.04
                font.capitalization: Font.AllUppercase
                color: root.onWall ? "white" : Theme.text
            }

            // Away from this month: the way back.
            Icon {
                anchors.right: parent.right
                anchors.rightMargin: root.cellW * 0.25
                anchors.verticalCenter: parent.verticalCenter
                visible: root.offset !== 0
                text: "\u{F00F6}"
                font.pixelSize: root.cell * 0.42
                color: root.onWall ? "white" : Theme.primary
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: root.offset !== 0 ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: root.offset = 0
            }
        }

        Grid {
            columns: 7

            Repeater {
                model: ["M", "T", "W", "T", "F", "S", "S"]

                Label {
                    required property string modelData
                    required property int index
                    width: root.cellW
                    height: root.cellH
                    horizontalAlignment: Text.AlignHCenter
                    text: modelData
                    font.pixelSize: root.cell * 0.3
                    font.weight: Font.Bold
                    color: root.onWall ? Qt.rgba(1, 1, 1, index === 6 ? 1 : 0.7)
                        : index === 6 ? Theme.primary : Theme.textMuted
                }
            }

            Repeater {
                model: 42

                Item {
                    id: day

                    required property int index
                    readonly property date date: new Date(root.first.getFullYear(), root.first.getMonth(), 1 - root.lead + index)
                    readonly property bool inMonth: date.getMonth() === root.first.getMonth()
                    readonly property bool isToday: date.toDateString() === root.today.toDateString()
                    readonly property bool sunday: index % 7 === 6
                    // a holiday, your event or an observance (services/CalendarDays.qml)
                    readonly property string mark: inMonth ? CalendarDays.kindOf(date) : ""

                    width: root.cellW
                    height: root.cellH

                    Rectangle {
                        anchors.centerIn: parent
                        width: root.cell * 0.88
                        height: width
                        radius: width / 2
                        visible: day.isToday
                        color: root.onWall ? "transparent" : Theme.primary
                        border.width: root.onWall ? 2 : 0
                        border.color: "white"
                    }

                    Label {
                        anchors.centerIn: parent
                        text: day.date.getDate()
                        font.pixelSize: root.cell * 0.38
                        font.weight: day.isToday || (day.sunday && day.inMonth) ? Font.Bold : Font.Medium
                        color: root.onWall ? Qt.rgba(1, 1, 1, day.inMonth ? 1 : 0.35)
                            : day.isToday ? Theme.primaryContent
                            : !day.inMonth ? Theme.withAlpha(Theme.textMuted, 0.3)
                            : day.mark === "holiday" ? Theme.tertiary
                            : day.sunday ? Theme.primary : Theme.text
                    }

                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        width: Math.max(3, root.cell * 0.09)
                        height: width
                        radius: width / 2
                        visible: day.mark !== ""
                        color: root.onWall ? "white" : day.mark === "holiday" ? Theme.tertiary : day.mark === "event" ? Theme.primary : Theme.textMuted
                    }
                }
            }
        }
    }

    // ── page ──────────────────────────────────────────────────────────────
    Item {
        anchors.fill: parent
        visible: root.style === "page"

        Rectangle {
            id: band

            width: parent.width
            height: parent.height * 0.28
            radius: Math.min(28, root.height / 4)
            color: Theme.primary

            // Square under the band: only its top corners are round.
            Rectangle {
                anchors.bottom: parent.bottom
                width: parent.width
                height: parent.radius
                color: parent.color
            }

            Label {
                anchors.centerIn: parent
                text: Qt.formatDate(root.today, "MMMM")
                font.pixelSize: band.height * 0.36
                font.weight: Font.Bold
                font.letterSpacing: band.height * 0.04
                font.capitalization: Font.AllUppercase
                color: Theme.primaryContent
            }
        }

        Column {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: band.height / 2
            spacing: 0

            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.today.getDate()
                font.pixelSize: root.height * 0.38
                font.weight: Font.Bold
                color: Theme.text
            }

            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Qt.formatDate(root.today, "dddd")
                font.pixelSize: Math.max(10, root.height * 0.08)
                font.weight: Font.DemiBold
                color: Theme.primary
            }
        }
    }

    // ── aluminium ────────────────────────────────────────────────────────
    Rectangle {
        anchors.fill: parent
        visible: root.style === "aluminium"
        radius: Math.min(28, height / 6)
        color: Theme.surfaceContainer

        Column {
            anchors.centerIn: parent

            Item {
                width: 7 * root.cellW
                height: root.cellH

                Label {
                    x: root.cellW * 0.25
                    anchors.verticalCenter: parent.verticalCenter
                    text: Qt.formatDate(root.first, root.first.getFullYear() === root.today.getFullYear() ? "MMMM" : "MMMM yyyy")
                    font.family: "Google Sans Flex"
                    font.pixelSize: root.cell * 0.5
                    font.variableAxes: ({ "ROND": 100, "wght": 500 })
                    color: Theme.text
                }

                Symbol {
                    anchors.right: parent.right
                    anchors.rightMargin: root.cellW * 0.25
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.offset !== 0
                    name: "today"
                    size: root.cell * 0.5
                    color: Theme.primary
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: root.offset !== 0 ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: root.offset = 0
                }
            }

            Grid {
                columns: 7

                Repeater {
                    model: ["M", "T", "W", "T", "F", "S", "S"]

                    Label {
                        required property string modelData
                        width: root.cellW
                        height: root.cellH
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        text: modelData
                        font.family: "Google Sans Flex"
                        font.pixelSize: root.cell * 0.32
                        font.weight: Font.Medium
                        color: Theme.textMuted
                    }
                }

                Repeater {
                    model: 42

                    Item {
                        id: gday

                        required property int index
                        readonly property date date: new Date(root.first.getFullYear(), root.first.getMonth(), 1 - root.lead + index)
                        readonly property bool inMonth: date.getMonth() === root.first.getMonth()
                        readonly property bool isToday: date.toDateString() === root.today.toDateString()

                        width: root.cellW
                        height: root.cellH

                        Rectangle {
                            anchors.centerIn: parent
                            width: root.cell * 0.86
                            height: width
                            radius: width / 2
                            color: gday.isToday ? Theme.primary : "transparent"
                        }

                        Label {
                            anchors.centerIn: parent
                            text: gday.date.getDate()
                            font.family: "Google Sans Flex"
                            font.pixelSize: root.cell * 0.36
                            font.weight: gday.isToday ? Font.DemiBold : Font.Normal
                            color: gday.isToday ? Theme.primaryContent : gday.inMonth ? Theme.text : Theme.withAlpha(Theme.text, 0.3)
                        }
                    }
                }
            }
        }
    }

    // ── mono ──────────────────────────────────────────────────────────────
    Item {
        anchors.fill: parent
        visible: root.style === "mono"

        WidgetCard.MonoBox {}

        Column {
            anchors.centerIn: parent

            Label {
                width: 7 * root.cellW
                height: root.cellH
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                text: Qt.formatDate(root.first, "MMMM yyyy")
                font.family: Theme.monoFont
                font.pixelSize: root.cell * 0.46
                font.weight: Font.Bold
                color: Theme.primary

                MouseArea {
                    anchors.fill: parent
                    cursorShape: root.offset !== 0 ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: root.offset = 0
                }
            }

            Grid {
                columns: 7

                Repeater {
                    model: ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]

                    Label {
                        required property string modelData
                        width: root.cellW
                        height: root.cellH
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        text: modelData
                        font.family: Theme.monoFont
                        font.pixelSize: root.cell * 0.3
                        font.weight: Font.Bold
                        color: Theme.tertiary
                    }
                }

                Repeater {
                    model: 42

                    Item {
                        id: mday

                        required property int index
                        readonly property date date: new Date(root.first.getFullYear(), root.first.getMonth(), 1 - root.lead + index)
                        readonly property bool inMonth: date.getMonth() === root.first.getMonth()
                        readonly property bool isToday: date.toDateString() === root.today.toDateString()

                        width: root.cellW
                        height: root.cellH

                        Rectangle {
                            anchors.centerIn: parent
                            width: root.cell * 0.82
                            height: width
                            radius: 6
                            visible: mday.isToday
                            color: Theme.secondary
                        }

                        Label {
                            anchors.centerIn: parent
                            visible: mday.inMonth
                            text: mday.date.getDate()
                            font.family: Theme.monoFont
                            font.pixelSize: root.cell * 0.36
                            font.weight: Font.Bold
                            color: mday.isToday ? Theme.surfaceContainerLowest : Theme.text
                        }
                    }
                }
            }
        }
    }

    // ── pacman ────────────────────────────────────────────────────────────
    Item {
        anchors.fill: parent
        visible: root.style === "pacman"

        WidgetCard.PacmanBox {}

        Column {
            anchors.centerIn: parent

            Text {
                width: 7 * root.cellW
                height: root.cellH
                leftPadding: root.cellW * 0.25
                verticalAlignment: Text.AlignVCenter
                text: Qt.formatDate(root.first, "MMMM").toUpperCase()
                font.family: "Doto"
                font.pixelSize: root.cell * 0.5
                font.variableAxes: ({ "ROND": 100, "wght": 800 })
                renderType: Text.NativeRendering
                color: Theme.dark ? "white" : "black"

                MouseArea {
                    anchors.fill: parent
                    onClicked: root.offset = 0
                }
            }

            Grid {
                columns: 7

                Repeater {
                    model: ["M", "T", "W", "T", "F", "S", "S"]

                    Text {
                        required property string modelData
                        width: root.cellW
                        height: root.cellH
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        text: modelData
                        font.family: "Space Grotesk"
                        font.pixelSize: root.cell * 0.3
                        font.weight: Font.Bold
                        color: Theme.dark ? "#8C8C8C" : "#6E6E6E"
                    }
                }

                Repeater {
                    model: 42

                    Item {
                        id: nday

                        required property int index
                        readonly property date date: new Date(root.first.getFullYear(), root.first.getMonth(), 1 - root.lead + index)
                        readonly property bool inMonth: date.getMonth() === root.first.getMonth()
                        readonly property bool isToday: date.toDateString() === root.today.toDateString()

                        width: root.cellW
                        height: root.cellH

                        Rectangle {
                            anchors.centerIn: parent
                            width: root.cell * 0.84
                            height: width
                            radius: width / 2
                            visible: nday.isToday
                            color: "#D71921"
                        }

                        Text {
                            anchors.centerIn: parent
                            text: nday.date.getDate()
                            font.family: "Space Grotesk"
                            font.pixelSize: root.cell * 0.36
                            font.weight: nday.isToday ? Font.Bold : Font.Normal
                            color: nday.isToday ? "white" : !nday.inMonth ? Qt.rgba(0.5, 0.5, 0.5, 0.4) : Theme.dark ? "white" : "black"
                        }
                    }
                }
            }
        }
    }
}
