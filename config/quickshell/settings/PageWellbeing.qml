import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.common
import qs.services
import qs.timer
import qs.widgets

// Settings > Wellbeing: 7 days of screen time (active solid, idle paler cap
// per bar; click a day; Today/Yesterday/This week), apps, breaks, bedtime.
SettingsPage {
    id: page

    // A day ("2026-10-23"), or "week".
    property string picked: ""
    readonly property string pick: picked || Wellbeing.todayKey
    readonly property bool wholeWeek: pick === "week"

    readonly property var week: {
        Wellbeing.days;
        return Wellbeing.week();
    }
    readonly property real weekMax: Math.max(3600, ...week.map(d => d.active + d.idle))
    readonly property var shown: week.find(d => d.key === pick) ?? null
    readonly property real activeTotal: wholeWeek ? week.reduce((a, d) => a + d.active, 0) : shown?.active ?? 0
    readonly property real idleTotal: wholeWeek ? week.reduce((a, d) => a + d.idle, 0) : shown?.idle ?? 0
    readonly property int daysUsed: week.filter(d => d.active > 0).length
    readonly property var apps: {
        Wellbeing.days;
        return Wellbeing.apps(wholeWeek ? "" : pick).slice(0, 10);
    }

    function dayName(d) {
        const diff = Math.round((new Date().setHours(0, 0, 0, 0) - new Date(d).setHours(0, 0, 0, 0)) / 86400000);
        return diff === 0 ? "Today" : diff === 1 ? "Yesterday" : Qt.formatDate(d, "dddd d MMMM");
    }

    readonly property string pickName: wholeWeek ? "This week" : shown ? dayName(shown.day) : "Today"
    readonly property string yesterdayKey: week.length > 1 ? week[week.length - 2].key : ""

    title: "Wellbeing"
    subtitle: "How you spend time at the screen over the last 7 days, and a nudge to take breaks. Kept on this machine only, for 7 days."

    Section {
        title: "Screen time"
        note: Prefs.screenTime ? "Active: you're using it (a playing video counts). Idle: on, but no key or mouse for 2 minutes, locked included; asleep counts as neither." : ""

        SettingRow {
            icon: "\u{F0954}"
            title: "Count screen time"

            Toggle {
                checked: Prefs.screenTime
                onToggled: Prefs.screenTime = !Prefs.screenTime
            }
        }

        SettingRow {
            visible: Prefs.screenTime
            title: page.pickName
            text: "Idle " + Wellbeing.format(page.idleTotal)
                + (page.wholeWeek && page.daysUsed > 0 ? " · about " + Wellbeing.format(page.activeTotal / page.daysUsed) + " a day" : "")

            Label {
                text: Wellbeing.format(page.activeTotal)
                font.pixelSize: 22
                font.weight: Font.Bold
                color: Theme.primary
            }

            below: Column {
                width: parent.width
                spacing: 12

                // 7 bars, today right: active below, idle on top, hours over it
                Row {
                    width: parent.width
                    height: 130
                    spacing: 8

                    Repeater {
                        model: page.week

                        delegate: Item {
                            id: bar

                            required property var modelData
                            required property int index
                            readonly property bool isToday: index === page.week.length - 1
                            readonly property bool chosen: page.wholeWeek || modelData.key === page.pick
                            readonly property real room: height - 42

                            width: (parent.width - 6 * 8) / 7
                            height: parent.height

                            readonly property real activeH: bar.modelData.active > 0 ? Math.max(4, bar.room * bar.modelData.active / page.weekMax) : 0
                            readonly property real idleH: bar.room * bar.modelData.idle / page.weekMax

                            // one rounded bar; its two parts meet with no gap
                            ClippingRectangle {
                                id: column
                                anchors.bottom: dayLabel.top
                                anchors.bottomMargin: 6
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: Math.min(parent.width, 36)
                                height: Math.max(4, bar.activeH + bar.idleH)
                                radius: Theme.r(8)
                                color: "transparent"

                                Rectangle {
                                    anchors.bottom: parent.bottom
                                    width: parent.width
                                    height: parent.height
                                    color: Theme.withAlpha(Theme.text, bar.chosen ? 0.16 : 0.08)
                                }

                                Rectangle {
                                    anchors.bottom: parent.bottom
                                    width: parent.width
                                    height: bar.activeH
                                    color: bar.chosen ? Theme.primary : Theme.withAlpha(Theme.primary, 0.4)
                                }
                            }

                            Label {
                                anchors.bottom: column.top
                                anchors.bottomMargin: 2
                                anchors.horizontalCenter: parent.horizontalCenter
                                visible: bar.modelData.active >= 60
                                text: Math.round(bar.modelData.active / 360) / 10 + "h"
                                font.pixelSize: 10
                                font.weight: Font.Normal
                                color: Theme.textMuted
                            }

                            Label {
                                id: dayLabel
                                anchors.bottom: parent.bottom
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: Qt.formatDate(bar.modelData.day, "ddd")
                                font.pixelSize: Theme.smallSize
                                font.weight: bar.chosen && !page.wholeWeek ? Font.Bold : Font.Normal
                                color: bar.chosen && !page.wholeWeek ? Theme.text : Theme.textMuted
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: page.picked = bar.modelData.key
                            }
                        }
                    }
                }

                Item {
                    width: parent.width
                    height: 32

                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 6

                        Choice {
                            text: "Today"
                            selected: page.pick === Wellbeing.todayKey
                            onClicked: page.picked = ""
                        }

                        Choice {
                            visible: page.yesterdayKey !== ""
                            text: "Yesterday"
                            selected: page.pick === page.yesterdayKey
                            onClicked: page.picked = page.yesterdayKey
                        }

                        Choice {
                            text: "This week"
                            selected: page.wholeWeek
                            onClicked: page.picked = "week"
                        }
                    }

                    Row {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 14

                        Repeater {
                            model: [{ label: "Active", color: Theme.primary }, { label: "Idle", color: Theme.withAlpha(Theme.text, 0.16) }]

                            delegate: Row {
                                required property var modelData
                                spacing: 6

                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 10
                                    height: 10
                                    radius: 3
                                    color: modelData.color
                                }

                                Label {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: modelData.label
                                    font.pixelSize: Theme.smallSize
                                    font.weight: Font.Normal
                                    color: Theme.textMuted
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    Section {
        title: "Apps · " + page.pickName
        visible: Prefs.screenTime

        SettingRow {
            visible: page.apps.length === 0
            title: "Nothing counted"
            text: page.wholeWeek ? "No screen time in the last 7 days yet." : "No screen time on this day."
        }

        Repeater {
            model: page.apps

            delegate: SettingRow {
                id: app

                required property var modelData

                icon: " "
                title: AppInfo.name(modelData.app) || modelData.app
                text: Wellbeing.format(modelData.seconds) + " · " + Math.round(100 * modelData.seconds / Math.max(1, page.activeTotal)) + "%"

                Image {
                    parent: app
                    x: 18
                    y: (58 - height) / 2
                    width: 24
                    height: 24
                    sourceSize.width: 48
                    sourceSize.height: 48
                    source: AppInfo.icon(app.modelData.app)
                }

                Rectangle {
                    width: 160
                    height: 8
                    radius: 4
                    color: Theme.tileFillHigh

                    Rectangle {
                        width: parent.width * app.modelData.seconds / Math.max(1, page.apps[0]?.seconds ?? 1)
                        height: parent.height
                        radius: parent.radius
                        color: Theme.primary
                    }
                }
            }
        }
    }

    Section {
        title: "Focus mode"
        note: "Start a pomodoro from the tools card (Timer). Silent mode you turn on yourself is never switched off by it."

        SettingRow {
            icon: "\u{F009B}"
            title: "Silent while focusing"
            text: TimerState.silencedByFocus ? "Focusing now: notifications are silent until the break." : "During a pomodoro focus, notifications collect quietly; the break brings them back."

            Toggle {
                checked: Prefs.focusSilent
                onToggled: Prefs.focusSilent = !Prefs.focusSilent
            }
        }

        SettingRow {
            icon: "\u{F075A}"
            title: "A sound while focusing"
            text: (TimerState.noiseOn ? "Playing now. " : "") + "Rain, a café or brown noise while a pomodoro's focus runs; the break, a pause or a reset stops it. Also the Pomodoro tab's chips. Rain and café are fetched once (about 3 MB, from Blanket's free sounds); brown noise is made here."

            Toggle {
                checked: Prefs.focusNoise
                onToggled: Prefs.focusNoise = !Prefs.focusNoise
            }
        }

        SettingRow {
            visible: Prefs.focusNoise
            title: "Which"
            text: "Listen plays six seconds of it."

            below: Flow {
                width: parent.width
                spacing: 6

                Repeater {
                    model: TimerState.noiseKinds

                    Choice {
                        required property var modelData
                        text: modelData.label
                        icon: modelData.icon
                        selected: Prefs.focusNoiseKind === modelData.value
                        onClicked: Prefs.focusNoiseKind = modelData.value
                    }
                }

                ActionButton {
                    icon: "\u{F040A}"
                    text: "Listen"
                    onClicked: TimerState.previewNoise(Prefs.focusNoiseKind)
                }
            }
        }

        SettingRow {
            visible: Prefs.focusNoise
            title: "Volume"
            text: "Its own, under the system volume."

            Stepper {
                value: Prefs.focusNoiseVolume
                from: 5
                to: 100
                step: 5
                text: value + "%"
                onStepped: v => Prefs.focusNoiseVolume = v
            }
        }
    }

    // ── Bedtime (services/Wellbeing.qml) ────────────────────────────────────
    Section {
        title: "Bedtime"
        note: "From your bedtime, for the six hours after, the screens dim to a warm dark and a card says so; 15 more minutes puts it off, Done for tonight lets it go until the next night."

        SettingRow {
            icon: "\u{F0594}"
            title: "Remind me at bedtime"

            Toggle {
                checked: Prefs.bedtime?.on === true
                onToggled: Prefs.bedtime = Object.assign({}, Prefs.bedtime ?? {}, { on: !(Prefs.bedtime?.on === true) })
            }

            below: Row {
                visible: Prefs.bedtime?.on === true
                spacing: 10

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "At"
                    color: Theme.textMuted
                }

                TimeField {
                    anchors.verticalCenter: parent.verticalCenter
                    time: Prefs.bedtime?.at ?? "23:30"
                    onEdited: t => Prefs.bedtime = Object.assign({}, Prefs.bedtime ?? {}, { at: t })
                }
            }
        }
    }

    Section {
        title: "Breaks"
        note: "Five minutes away from the keyboard counts as a break and starts the count again."

        SettingRow {
            icon: "\u{F0208}"
            title: "Rest your eyes (20-20-20)"
            text: (Prefs.eyeBreaks ? (Wellbeing.eyeResting ? "Resting now. " : "Next in " + Math.max(1, Math.ceil((1200 - Wellbeing.eyeStreak) / 60)) + " min. ") : "")
                + "Every 20 minutes at the screen, 20 seconds looking at something about 6 m away, counted down on the bar's island (a notification where there's no island). Not during fullscreen; a minute away starts the 20 minutes again."

            Toggle {
                checked: Prefs.eyeBreaks
                onToggled: Prefs.eyeBreaks = !Prefs.eyeBreaks
            }
        }

        SettingRow {
            icon: "\u{F051F}"
            title: "Remind me to take a break"
            text: Prefs.breakMinutes > 0 ? "After " + Prefs.breakMinutes + " minutes at the screen without one" + (Wellbeing.streak >= 60 ? " · now " + Math.floor(Wellbeing.streak / 60) + " min" : "") + "." : "Off."

            below: Chips {
                options: [0, 20, 30, 45, 60, 90].map(m => ({ label: m ? m + " min" : "Off", value: m }))
                value: Prefs.breakMinutes
                onPicked: m => Prefs.breakMinutes = m
            }
        }
    }

    Section {
        SettingRow {
            title: "Forget the screen time"
            text: "Deletes the 7 days kept."

            ActionButton {
                text: "Clear"
                onClicked: Wellbeing.clearAll()
            }
        }
    }
}
