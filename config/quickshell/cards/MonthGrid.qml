import QtQuick
import Quickshell
import qs.common
import qs.services
import qs.widgets

// A month: today ringed, Sundays and holidays coloured, dots on days with
// something (services/CalendarDays.qml), the next item below. Wheel turns.
// In the clock card and the right drawer.
Column {
    id: root

    // months from this one; set it to 0 to come back
    property int offset: 0
    readonly property date today: clock.date
    readonly property date first: new Date(today.getFullYear(), today.getMonth() + offset, 1)
    readonly property int lead: (first.getDay() + 6) % 7

    spacing: 6

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    Item {
        width: grid.width
        height: 26

        Row {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            Icon {
                anchors.verticalCenter: parent.verticalCenter
                text: "\u{F00F0}"
                font.pixelSize: 15
                color: Theme.textMuted
            }

            Label {
                anchors.verticalCenter: parent.verticalCenter
                text: Qt.formatDate(root.first, "MMMM yyyy")
                font.pixelSize: 12
                font.weight: Font.Bold
                font.letterSpacing: 1.5
                font.capitalization: Font.AllUppercase
            }
        }

        Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter

            BarButton {
                icon: "\u{F0141}"
                iconColor: Theme.textMuted
                onClicked: root.offset--
            }

            BarButton {
                icon: "\u{F0142}"
                iconColor: Theme.textMuted
                onClicked: root.offset++
            }
        }
    }

    Grid {
        id: grid

        columns: 7

        Repeater {
            model: ["M", "T", "W", "T", "F", "S", "S"]

            Label {
                required property string modelData
                required property int index
                width: 38
                height: 24
                horizontalAlignment: Text.AlignHCenter
                text: modelData
                font.pixelSize: 10
                font.weight: Font.Bold
                color: index === 6 ? Theme.primary : Theme.textMuted
            }
        }

        Repeater {
            model: 42

            Item {
                id: cell

                required property int index
                readonly property date day: new Date(root.first.getFullYear(), root.first.getMonth(), 1 - root.lead + index)
                readonly property bool inMonth: day.getMonth() === root.first.getMonth()
                readonly property bool isToday: day.toDateString() === root.today.toDateString()
                readonly property bool sunday: index % 7 === 6
                // a holiday, your event or an observance (services/CalendarDays.qml)
                readonly property string mark: inMonth ? CalendarDays.kindOf(day) : ""

                width: 38
                height: 30

                Rectangle {
                    anchors.centerIn: parent
                    width: 28
                    height: 28
                    radius: Theme.cr(14)
                    color: "transparent"
                    border.color: Theme.primary
                    border.width: 2
                    visible: cell.isToday
                }

                Label {
                    anchors.centerIn: parent
                    text: cell.day.getDate()
                    font.weight: cell.isToday || (cell.sunday && cell.inMonth) || cell.mark === "holiday" ? Font.Bold : Font.Medium
                    color: !cell.inMonth ? Theme.withAlpha(Theme.textMuted, 0.3)
                        : cell.mark === "holiday" ? Theme.tertiary
                        : cell.sunday ? Theme.primary : Theme.text
                }

                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 1
                    width: 4
                    height: 4
                    radius: Theme.cr(2)
                    visible: cell.mark !== ""
                    color: cell.mark === "holiday" ? Theme.tertiary : cell.mark === "event" ? Theme.primary : Theme.textMuted
                }

                MouseArea {
                    id: cellHover
                    anchors.fill: parent
                    hoverEnabled: cell.mark !== ""
                    acceptedButtons: Qt.NoButton
                }

                Tooltip {
                    target: cell
                    // titles come from calendars: escaped, never markup
                    text: Markup.esc(CalendarDays.says(cell.day))
                    hovered: cellHover.containsMouse && cell.mark !== ""
                }
            }
        }

        WheelHandler {
            onWheel: event => root.offset += event.angleDelta.y > 0 ? -1 : 1
        }
    }

    // what's next: the nearest holiday or event of yours
    Label {
        readonly property var next: CalendarDays.upcoming(1)[0] ?? null
        width: grid.width
        visible: next !== null
        text: next ? (next.date.toDateString() === root.today.toDateString() ? "Today" : Qt.formatDate(next.date, "ddd d MMM")) + "  ·  " + next.title + (next.time ? "  " + next.time : "") : ""
        elide: Text.ElideRight
        horizontalAlignment: Text.AlignHCenter
        font.pixelSize: 11
        font.weight: Font.DemiBold
        color: next?.kind === "holiday" ? Theme.tertiary : Theme.primary
    }
}
