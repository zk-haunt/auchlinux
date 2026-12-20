import QtQuick
import Quickshell
import Quickshell.Services.UPower
import qs.common
import qs.services
import qs.timer
import qs.widgets

// The pills in the middle of the bar, in one file: BarContent.qml uses them
// as Pills.MediaPill, Pills.TimerPill and Pills.ClockPill. Each is an inline
// component with its own ids; nothing makes a Pills itself.
QtObject {
    // The way into the music card from the bar, while there is something to
    // play. Playing: the visualiser (the title is in the music card); paused:
    // a few seconds after (Media.lately): just a music note, so the visualiser
    // doesn't sit there flat but the player can still be reached and resumed.
    // Nothing at all to play: hidden. Click for the music card, right-click to
    // play or pause.
    component MediaPill: Item {
        id: root

        readonly property bool active: Bus.card === "media"
        // The visualiser while music plays (or has only just paused); on a bar
        // at the side always the note, in a square.
        readonly property bool bars: Media.lately && !Theme.barVertical

        implicitWidth: Theme.barVertical ? Theme.barHeight : (bars ? visualizer.implicitWidth : note.implicitWidth) + 28
        implicitHeight: Theme.barHeight
        visible: (Media.present || active) && !Bus.minimal

        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: root.active ? Theme.primary : Theme.barLines ? "transparent" : Theme.islandFill
            border.color: root.active || Theme.barLines ? "transparent" : Theme.islandBorder
            border.width: 1
            Behavior on color {
                ColorAnimation { duration: Theme.normal }
            }
        }

        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: mouse.pressed ? Theme.pressLayer : Theme.hoverLayer
            opacity: mouse.containsMouse && !root.active ? 1 : 0
            Behavior on opacity {
                NumberAnimation { duration: Theme.fast }
            }
        }

        Visualizer {
            id: visualizer

            anchors.centerIn: parent
            visible: root.bars
            color: root.active ? Theme.primaryContent : Theme.primary
            opacity: Media.playing ? 1 : 0.5
        }

        Icon {
            id: note

            anchors.centerIn: parent
            visible: !root.bars
            text: "\u{F075A}"
            font.pixelSize: 15
            color: root.active ? Theme.primaryContent : Theme.primary
        }

        MouseArea {
            id: mouse
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            onClicked: m => {
                if (m.button === Qt.RightButton)
                    Media.player?.togglePlaying();
                else
                    Bus.toggleCard("media");
            }
        }
    }

    // In the bar, before the clock, while a timer, the stopwatch or a pomodoro
    // runs or sits paused part way (TimerState.showing): its icon and the time.
    // A click opens the clock's card on its Timer tab, a right-click pauses it
    // or starts it again.
    component TimerPill: Rectangle {
        id: root

        readonly property string mode: TimerState.showing
        readonly property bool running: mode === "pomodoro" ? TimerState.pomoRunning : mode === "timer" ? TimerState.timerRunning : TimerState.watchRunning
        readonly property bool active: Bus.card === "calendar" && Bus.cardPage === "timer"
        readonly property string time: mode === "pomodoro" ? TimerState.clock(TimerState.pomoRemaining)
            : mode === "timer" ? TimerState.clock(TimerState.timerRemaining)
            : TimerState.elapsed(TimerState.watchElapsed)
        readonly property color content: active ? Theme.primaryContent : Theme.text

        visible: mode !== ""
        // on a bar at the side just the icon; the time is in the tooltip
        implicitWidth: Theme.barVertical ? Theme.barHeight : row.implicitWidth + 28
        implicitHeight: Theme.barHeight
        radius: height / 2
        color: active ? Theme.primary : Theme.barLines ? "transparent" : Theme.islandFill
        border.color: active || Theme.barLines ? "transparent" : Theme.islandBorder
        border.width: 1
        Behavior on color {
            ColorAnimation { duration: Theme.normal }
        }

        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: mouse.pressed ? Theme.pressLayer : Theme.hoverLayer
            opacity: mouse.containsMouse && !root.active ? 1 : 0
            Behavior on opacity {
                NumberAnimation { duration: Theme.fast }
            }
        }

        Row {
            id: row

            anchors.centerIn: parent
            spacing: 6

            // the mode's icon (as on the Timer tab), a coffee cup on a break,
            // the pause sign while paused
            Icon {
                anchors.verticalCenter: parent.verticalCenter
                text: !root.running ? "\u{F03E4}"
                    : root.mode === "pomodoro" ? (TimerState.phase === "focus" ? "\u{F051F}" : "\u{F06CA}")
                    : root.mode === "timer" ? "\u{F13AB}" : "\u{F051B}"
                font.pixelSize: 13
                color: root.active ? root.content : root.running ? Theme.primary : Theme.textMuted
            }

            Label {
                anchors.verticalCenter: parent.verticalCenter
                visible: !Theme.barVertical
                text: root.time
                font.family: Theme.monoFont
                font.pixelSize: 12
                font.weight: Font.Bold
                color: root.active || root.running ? root.content : Theme.textMuted
            }
        }

        MouseArea {
            id: mouse
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            onClicked: m => {
                if (m.button !== Qt.RightButton)
                    Bus.toggleCard("timer");
                else if (root.mode === "pomodoro")
                    TimerState.togglePomo();
                else if (root.mode === "timer")
                    TimerState.toggleTimer();
                else
                    TimerState.toggleWatch();
            }
        }

        Tooltip {
            target: root
            text: (root.mode === "pomodoro" ? TimerState.phaseName(TimerState.phase) + ", round " + TimerState.round + " of " + TimerState.roundsPerLong
                : root.mode === "timer" ? "Timer" : "Stopwatch")
                + (Theme.barVertical ? " · " + root.time : "")
                + (root.running ? " · right-click to pause" : " · paused, right-click to go on")
            hovered: mouse.containsMouse && !root.active
        }
    }

    // The clock, and the clock's card under it (cards/Planner.qml) on its
    // Calendar tab. Before the time, the pending updates while there are any
    // (click: update, as Super+U; right-click: check again). After the time,
    // small status icons for what is switched on: caffeine, silent mode, and a
    // dot for the battery: red when it runs low, green while
    // charging. Anywhere else on the pill opens the calendar.
    component ClockPill: Item {
        id: root

        // lit on the Calendar tab, and on the Timer tab unless the timer pill is
        // there to light up instead; the To Do tab lights its own button
        readonly property bool active: Bus.card === "calendar" && (Bus.cardPage === "calendar" || Bus.cardPage === "timer" && TimerState.showing === "")
        readonly property UPowerDevice battery: UPower.displayDevice
        readonly property int percent: battery && battery.energyCapacity > 0 ? Math.round(battery.energy / battery.energyCapacity * 100) : Math.round((battery?.percentage ?? 0) * 100)
        readonly property bool low: (battery?.isPresent ?? false) && UPower.onBattery && percent <= 15
        readonly property bool charging: (battery?.isPresent ?? false) && battery.state === UPowerDeviceState.Charging

        // on a bar at the side: a column, the hours over the minutes
        readonly property bool vertical: Theme.barVertical

        implicitWidth: vertical ? Theme.barHeight : row.implicitWidth + 32
        implicitHeight: vertical ? row.implicitHeight + 20 : Theme.barHeight

        SystemClock {
            id: clock
            precision: Prefs.clockSeconds ? SystemClock.Seconds : SystemClock.Minutes
        }

        // The Settings app's Appearance page: 24 h or 12 h, seconds, the date in front.
        readonly property string timeFormat: (Prefs.clockDate ? "ddd d MMM  " : "")
            + (Prefs.clock24h ? "HH:mm" : "h:mm") + (Prefs.clockSeconds ? ":ss" : "") + (Prefs.clock24h ? "" : " " + Prefs.ampm)

        // Pending updates (hypr/scripts/system/updates.sh): the icon and how many.
        ScriptStatus {
            id: updates
            name: "updates"
            command: [Paths.script("system/updates.sh"), "--status"]
            interval: 300
            active: !Bus.minimal
        }

        Rectangle {
            anchors.fill: parent
            radius: Math.min(width, height) / 2
            color: root.active ? Theme.primary : Theme.barLines ? "transparent" : Theme.islandFill
            border.color: root.active || Theme.barLines ? "transparent" : Theme.islandBorder
            border.width: 1
            Behavior on color {
                ColorAnimation { duration: Theme.normal }
            }
        }

        Rectangle {
            anchors.fill: parent
            radius: Math.min(width, height) / 2
            color: mouse.pressed ? Theme.pressLayer : Theme.hoverLayer
            opacity: mouse.containsMouse && !root.active ? 1 : 0
            Behavior on opacity {
                NumberAnimation { duration: Theme.fast }
            }
        }

        // a row, or a column at the side; it centres what's in it
        Grid {
            id: row

            // Over the pill's own click area, so the updates button gets its
            // clicks; everywhere else falls through to it.
            z: 1
            anchors.centerIn: parent
            // one column at the side, else one row (only this changes, so a switch
            // never passes through a 1 × 1 grid), as many columns as there are
            // parts showing: an empty column still left its gap at the end, which
            // put everything off the middle
            columns: root.vertical ? 1 : Math.max(1, [updatesButton, caffeineIcon, dndIcon, batteryDot].filter(i => i.visible).length + 1)
            horizontalItemAlignment: Grid.AlignHCenter
            verticalItemAlignment: Grid.AlignVCenter
            spacing: root.vertical ? 6 : 8

            // Updates, while there are any.
            Item {
                id: updatesButton

                readonly property int count: Number(updates.count) || 0

                visible: count > 0 && !Bus.minimal
                // the badge sits off the icon's top right corner, clear of it, as
                // on the bar's round buttons
                width: updatesIcon.implicitWidth + updatesBadge.implicitWidth - 1
                height: updatesIcon.implicitHeight

                Icon {
                    id: updatesIcon

                    anchors.verticalCenter: parent.verticalCenter
                    text: "\u{F0BAF}"   // pac-man, the bar's own (updates.sh sends the menu's)
                    font.pixelSize: Theme.iconSize
                    color: root.active ? Theme.primaryContent : updatesArea.containsMouse ? Theme.primary : Theme.text
                }

                Badge {
                    id: updatesBadge

                    visible: !root.active
                    x: updatesIcon.implicitWidth - 1
                    y: updatesIcon.y - 8
                    text: updatesButton.count
                }

                MouseArea {
                    id: updatesArea
                    anchors.fill: parent
                    anchors.margins: -5
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: m => {
                        if (m.button === Qt.RightButton)
                            updates.refresh();
                        else
                            Run.app([Paths.script("system/updates.sh"), "upgrade"]);
                    }
                }

                Tooltip {
                    target: updatesButton
                    text: (updatesButton.count === 1 ? "1 update" : updatesButton.count + " updates") + " · click to update, right-click to check again"
                    hovered: updatesArea.containsMouse
                }
            }

            Label {
                text: root.vertical ? Qt.formatDateTime(Timeworld.shown(clock.date), Prefs.clock24h ? "HH" : "h") + "\n" + Qt.formatDateTime(Timeworld.shown(clock.date), "mm")
                    : Qt.formatDateTime(Timeworld.shown(clock.date), root.timeFormat)
                horizontalAlignment: Text.AlignHCenter
                lineHeight: root.vertical ? 0.9 : 1
                // dot-matrix (Settings → Appearance → Clock), else the theme's
                font.family: Prefs.clockDots && Qt.fontFamilies().includes("Doto") ? "Doto" : Theme.font
                font.variableAxes: Prefs.clockDots ? ({ "ROND": 100, "wght": 900 }) : ({})
                font.pixelSize: Prefs.clockDots ? (root.vertical ? 15 : 17) : root.vertical ? 13 : 14
                font.weight: Font.Bold
                font.letterSpacing: Prefs.clockDots ? 1 : 0
                color: root.active ? Theme.primaryContent : Theme.text
            }

            Icon {
                id: caffeineIcon

                visible: Toggles.caffeine
                text: "\u{F0176}"
                font.pixelSize: Theme.iconSize
                color: root.active ? Theme.primaryContent : Theme.primary
            }

            Icon {
                id: dndIcon

                visible: Notifs.dnd
                text: "\u{F009B}"
                font.pixelSize: Theme.iconSize
                color: root.active ? Theme.primaryContent : Theme.primary
            }

            Rectangle {
                id: batteryDot

                visible: root.low || root.charging
                width: 7
                height: 7
                radius: 3.5
                color: root.low ? Theme.error : Theme.success
            }
        }

        MouseArea {
            id: mouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: Bus.clickCard("calendar")
            // the frame looks: resting here opens the clock's card
            onContainsMouseChanged: containsMouse ? Bus.hoverEnter("calendar") : Bus.hoverLeave("calendar")
        }

        Tooltip {
            target: root
            text: Timeworld.clockCity ? Timeworld.clockCity + ": " + Qt.formatDateTime(Timeworld.shown(clock.date), "dddd d MMMM, " + root.timeFormat) + "\nHere: " + Qt.formatDateTime(clock.date, "dddd d MMMM, " + root.timeFormat) : Qt.formatDateTime(clock.date, "dddd d MMMM yyyy")
            hovered: mouse.containsMouse && !root.active && !updatesArea.containsMouse
        }
    }
}
