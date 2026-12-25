import QtQuick
import Quickshell
import qs.common
import qs.services
import qs.widgets

// Settings → General (after end-4): earbang protection, battery warnings,
// notifications, sidebar policies, sounds, time and work safety. The watches
// themselves are services/Watchers.qml.
SettingsPage {
    id: page

    title: "General"
    subtitle: "Volume, the battery, notifications, the sidebar's tabs, sounds, the time and work safety."

    SystemClock {
        id: clock
        precision: SystemClock.Seconds
    }

    Section {
        title: "Audio"

        SettingRow {
            icon: "\u{F02CB}"
            title: "Earbang protection"
            text: "A sudden jump in volume (a new device, an app setting 100 %) is cut to a small step, and it stays under the limit below. Off: it goes up to 150 %."

            Toggle {
                checked: Prefs.earbang
                onToggled: Prefs.earbang = !Prefs.earbang
            }
        }

        SettingRow {
            title: "Largest jump"

            Stepper {
                enabled: Prefs.earbang
                value: Prefs.earbangStep
                from: 1
                to: 50
                suffix: " %"
                onStepped: v => Prefs.earbangStep = v
            }
        }

        SettingRow {
            title: "Volume limit"
            text: "The most anything turns it up to: the volume keys, the sliders, apps. Past 100 % it gets louder but can distort."

            Stepper {
                enabled: Prefs.earbang
                value: Prefs.volumeLimit
                from: 10
                to: 150
                step: 5
                suffix: " %"
                onStepped: v => Prefs.volumeLimit = v
            }
        }
    }

    Section {
        title: "Battery"

        SettingRow {
            icon: "\u{F0083}"
            title: "Low warning"

            Stepper {
                value: Prefs.batteryLow
                from: 5
                to: 50
                suffix: " %"
                onStepped: v => Prefs.batteryLow = v
            }
        }

        SettingRow {
            icon: "\u{F10CD}"
            title: "Critical warning"

            Stepper {
                value: Prefs.batteryCritical
                from: 1
                to: 30
                suffix: " %"
                onStepped: v => Prefs.batteryCritical = v
            }
        }

        SettingRow {
            icon: "\u{F04B2}"
            title: "Suspend by itself"
            text: "When the battery gets this low, unplugged."

            Row {
                spacing: 12

                Toggle {
                    anchors.verticalCenter: parent.verticalCenter
                    checked: Prefs.batterySuspend
                    onToggled: Prefs.batterySuspend = !Prefs.batterySuspend
                }

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "at"
                    color: Theme.textMuted
                }

                Stepper {
                    enabled: Prefs.batterySuspend
                    value: Prefs.batterySuspendAt
                    from: 1
                    to: 20
                    suffix: " %"
                    onStepped: v => Prefs.batterySuspendAt = v
                }
            }
        }

        SettingRow {
            icon: "\u{F0084}"
            title: "Charged note"
            text: "A note when it's charged this far, so it can come off the charger."

            Stepper {
                value: Prefs.batteryFull
                from: 50
                to: 101
                text: value > 100 ? "Off" : value + " %"
                onStepped: v => Prefs.batteryFull = v
            }
        }
    }

    // ── Notifications (it was a page of its own) ──────────────────────────
    Section {
        title: "Notifications"
        note: "An app can ask for its own time, and urgent ones stay until you close them."

        SettingRow {
            icon: "\u{F009B}"
            title: "Silent"
            text: "Hold popups back; notifications still collect in the card."

            Toggle {
                checked: Notifs.dnd
                onToggled: Notifs.dnd = !Notifs.dnd
            }
        }

        SettingRow {
            icon: "\u{F1483}"
            title: "Silent while sharing the screen"
            text: "A meeting or a stream won't show your popups; they wait in the card. Off again when the sharing ends."

            Toggle {
                checked: Prefs.shareDnd
                onToggled: Prefs.shareDnd = !Prefs.shareDnd
            }
        }

        SettingRow {
            icon: "\u{F051B}"
            title: "How long a popup stays"

            below: Chips {
                options: [4, 6, 8, 10, 15, 20].map(s => ({ label: s + " s", value: s }))
                value: Prefs.popupSeconds
                onPicked: s => Prefs.popupSeconds = s
            }
        }

        SettingRow {
            title: "Low-priority ones"
            text: "Things like “download finished”."

            below: Chips {
                options: [2, 3, 5, 8].map(s => ({ label: s + " s", value: s }))
                value: Prefs.popupLowSeconds
                onPicked: s => Prefs.popupLowSeconds = s
            }
        }

        SettingRow {
            icon: "\u{F0293}"
            title: "While a window is fullscreen"
            text: Prefs.fullscreenPopups === "hold" ? "A game or a film: popups wait, and the last three show when it leaves fullscreen. Urgent ones still show. Volume and brightness show as a small pill at the top."
                : Prefs.fullscreenPopups === "normal" ? "Popups and volume show as always, over the game or film."
                : "A game or a film: popups shrink to one slim line at the top for a few seconds, and volume and brightness to a small pill."

            below: Chips {
                options: [{ label: "Slim line", value: "small" }, { label: "Wait until it ends", value: "hold" }, { label: "As always", value: "normal" }]
                value: Notifs.fullscreenMode
                onPicked: v => Prefs.fullscreenPopups = v
            }
        }

        // after dux-shell's: hours when popups wait, as in silent mode
        SettingRow {
            icon: "\u{F0594}"
            title: "Quiet hours"
            text: (Prefs.quietHours?.on ? (Notifs.quietNow ? "Quiet now: " : "") : "Off. ") + "Between these times popups wait in the list as in silent mode; urgent ones still show."

            Toggle {
                checked: Prefs.quietHours?.on ?? false
                onToggled: Prefs.quietHours = Object.assign({ from: "22:00", to: "07:00" }, Prefs.quietHours ?? {}, { on: !(Prefs.quietHours?.on ?? false) })
            }

            below: Row {
                visible: Prefs.quietHours?.on ?? false
                spacing: 10

                TimeField {
                    anchors.verticalCenter: parent.verticalCenter
                    time: Prefs.quietHours?.from ?? "22:00"
                    onEdited: t => Prefs.quietHours = Object.assign({}, Prefs.quietHours ?? {}, { from: t })
                }
                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "to"
                    color: Theme.textMuted
                }
                TimeField {
                    anchors.verticalCenter: parent.verticalCenter
                    time: Prefs.quietHours?.to ?? "07:00"
                    onEdited: t => Prefs.quietHours = Object.assign({}, Prefs.quietHours ?? {}, { to: t })
                }
            }
        }

        // the apps muted, quieted or blocked (a popup's right-click)
        SettingRow {
            icon: "\u{F009B}"
            title: "Apps' rules"
            text: Object.keys(Prefs.notifRules ?? {}).length ? "Right-click a popup to add one; × takes one away." : "None. Right-click a popup to mute its app for an hour or four, stop its popups, or block it."

            below: Column {
                width: parent ? parent.width : 300
                spacing: 6

                Repeater {
                    model: Object.keys(Prefs.notifRules ?? {}).sort()

                    Row {
                        id: ruleRow

                        required property string modelData
                        readonly property var rule: (Prefs.notifRules ?? {})[modelData]
                        spacing: 10

                        Label {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 170
                            elide: Text.ElideRight
                            text: ruleRow.modelData
                            font.weight: Font.DemiBold
                        }
                        Label {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 200
                            text: (ruleRow.rule?.mode === "off" ? "Blocked" : "No popups") + (ruleRow.rule?.until ? " until " + Qt.formatTime(new Date(ruleRow.rule.until), Prefs.clock24h ? "HH:mm" : "h:mm ap") : "")
                            color: Theme.textMuted
                        }
                        BarButton {
                            implicitHeight: 28
                            icon: "\u{F0156}"
                            tooltip: "Take this rule away"
                            onClicked: Notifs.setRule(ruleRow.modelData, "", 0)
                        }
                    }
                }
            }
        }

        // after end-4's "force a monitor"
        SettingRow {
            icon: "\u{F0379}"
            title: "Popups on"
            text: Quickshell.screens.length < 2
                ? "The screen you're on. With a second screen, pick one here and they always show there (back to the one you're on while it's unplugged)."
                : Prefs.notifScreen !== "" && !Quickshell.screens.some(s => s.name === Prefs.notifScreen)
                ? Prefs.notifScreen + " isn't connected: they show on the screen you're on until it is."
                : "Always on the screen picked, or on the one you're on."

            below: Chips {
                options: [{ label: "The one I'm on", value: "" }].concat(Quickshell.screens.map(s => ({ label: s.name + (s.model ? "  ·  " + s.model : ""), value: s.name })))
                    .concat(Prefs.notifScreen !== "" && !Quickshell.screens.some(s => s.name === Prefs.notifScreen) ? [{ label: Prefs.notifScreen + " (unplugged)", value: Prefs.notifScreen }] : [])
                value: Prefs.notifScreen
                onPicked: v => Prefs.notifScreen = v
            }
        }
    }

    Section {
        title: "Notification history"

        SettingRow {
            icon: "\u{F009A}"
            title: Notifs.count === 0 ? "Nothing here" : Notifs.count === 1 ? "1 notification" : Notifs.count + " notifications"
            text: "In the notifications card (the bell)."

            Row {
                spacing: 8

                ActionButton {
                    text: "Send a test"
                    onClicked: Quickshell.execDetached(["notify-send", "-a", "Settings", "-i", "preferences-system-notifications", "A test notification", "This is how they look."])
                }

                ActionButton {
                    text: "Clear all"
                    onClicked: Notifs.clearAll()
                }
            }
        }
    }

    // ── Offline mode (quick-toggles.sh offline) ───────────────────────────
    Section {
        title: "Offline mode"

        SettingRow {
            icon: "\u{F0164}"
            title: "Send nothing out"
            text: "The shell and its scripts make no request: the weather and the update checks keep what they had, and lyrics, Shazam, Google Lens, the public IP and the Anime tab say so instead. Your apps and the network stay as they are. Also a quick settings tile."

            Toggle {
                checked: Toggles.offline
                onToggled: Toggles.flip("offline")
            }
        }
    }

    // ── Hot corners (desktop/HotCorners.qml) ───────────────────────────────
    Section {
        title: "Hot corners"
        note: "Push the pointer into a corner and hold it there a moment. Never while a window is fullscreen; leave the corner before it fires again. The scroll ones do nothing on a hold: scroll with the pointer in the corner, up for more."

        Repeater {
            model: [["topLeft", "Top left", "\u{F005B}"], ["topRight", "Top right", "\u{F005C}"], ["bottomLeft", "Bottom left", "\u{F0042}"], ["bottomRight", "Bottom right", "\u{F0043}"]]

            SettingRow {
                id: cornerRow

                required property var modelData

                icon: modelData[2]
                title: modelData[1]

                below: Chips {
                    options: [
                        { label: "Nothing", value: "none" }, { label: "Overview", value: "overview" },
                        { label: "Launcher", value: "launcher" }, { label: "Quick settings", value: "controls" },
                        { label: "Notifications", value: "notifications" }, { label: "Windows", value: "windows" },
                        { label: "Power menu", value: "power" }, { label: "Lock", value: "lock" },
                        { label: "Night light", value: "nightlight" }, { label: "Silent", value: "dnd" },
                        { label: "Scroll: volume", value: "volume" }, { label: "Scroll: brightness", value: "brightness" }
                    ]
                    value: (Prefs.hotCorners ?? {})[cornerRow.modelData[0]] ?? "none"
                    onPicked: v => {
                        const all = Object.assign({}, Prefs.hotCorners ?? {});
                        all[cornerRow.modelData[0]] = v;
                        Prefs.hotCorners = all;
                    }
                }
            }
        }

        SettingRow {
            icon: "\u{F051B}"
            title: "Hold for"

            below: Chips {
                options: [0, 100, 200, 400, 700].map(ms => ({ label: ms === 0 ? "At once" : ms + " ms", value: ms }))
                value: Prefs.hotCornerDelay
                onPicked: ms => Prefs.hotCornerDelay = ms
            }
        }
    }

    Section {
        title: "Policies"

        SettingRow {
            icon: "\u{F09D1}"
            title: "AI"
            text: "The left sidebar's Intelligence tab (Super+A). Local only: just Ollama's models, so nothing you write leaves this machine."

            below: Chips {
                options: [
                    { label: "No", value: "no", icon: "\u{F0156}" },
                    { label: "Yes", value: "yes", icon: "\u{F012C}" },
                    { label: "Local only", value: "local", icon: "\u{F0379}" }
                ]
                value: Prefs.aiPolicy
                onPicked: v => Prefs.aiPolicy = v
            }
        }

        SettingRow {
            icon: "\u{F02F9}"
            title: "Anime"
            text: "The sidebar's Anime tab. Closet (as end-4's): the tab is off the tab bar but still there, Ctrl+Tab in the sidebar or /anime in the chat box opens it; and safe-rated only."

            below: Chips {
                options: [
                    { label: "No", value: "no", icon: "\u{F0156}" },
                    { label: "Yes", value: "yes", icon: "\u{F012C}" },
                    { label: "Closet", value: "closet", icon: "\u{F0209}" }
                ]
                value: Prefs.animePolicy
                onPicked: v => Prefs.animePolicy = v
            }
        }
    }

    Section {
        title: "Sounds"

        SettingRow {
            icon: "\u{F051B}"
            title: "Timer and pomodoro"
            text: "When a timer runs out or a pomodoro phase ends."

            Toggle {
                checked: Prefs.soundTimer
                onToggled: Prefs.soundTimer = !Prefs.soundTimer
            }
        }

        SettingRow {
            icon: "\u{F0079}"
            title: "Battery warnings"

            Toggle {
                checked: Prefs.soundBattery
                onToggled: Prefs.soundBattery = !Prefs.soundBattery
            }
        }
    }

    Section {
        title: "Time"

        SettingRow {
            icon: "\u{F0954}"
            title: "Looks like"
            text: "The bar's clock; the desktop's clocks and the other styles' follow the same. Seconds: Settings → Appearance (the bar's clock) and Services → Timeworld (the clock card)."

            Label {
                text: Qt.formatDateTime(Timeworld.shown(clock.date), (Prefs.clockDate ? "ddd d MMM  " : "")
                    + (Prefs.clock24h ? "HH:mm" : "h:mm") + (Prefs.clockSeconds ? ":ss" : "") + (Prefs.clock24h ? "" : " " + Prefs.ampm))
                font.pixelSize: 16
                font.weight: Font.Bold
                color: Theme.primary
            }
        }

        SettingRow {
            title: "Format"

            below: Chips {
                options: [
                    { label: "24h", value: "24" },
                    { label: "12h am/pm", value: "ap" },
                    { label: "12h AM/PM", value: "AP" }
                ]
                value: Prefs.clock24h ? "24" : Prefs.ampm
                onPicked: v => {
                    Prefs.clock24h = v === "24";
                    if (v !== "24")
                        Prefs.clockLowerAmPm = v === "ap";
                }
            }
        }

        SettingRow {
            title: "The date before the time"
            text: "The full date is always in the calendar card (click the clock)."

            Toggle {
                checked: Prefs.clockDate
                onToggled: Prefs.clockDate = !Prefs.clockDate
            }
        }

        SettingRow {
            icon: "\u{F01E7}"
            title: "Whose time"
            text: "Another city's time on the clocks, the bar's and the desktop's. Add cities in the clock card's Timeworld tab."

            below: Chips {
                // a city as its zone and name ("Europe/Paris\nCannes")
                options: [{ label: "Here", value: "" }].concat(Timeworld.cities.map(c => ({ label: c.name, value: c.zone + "\n" + c.name })))
                value: Prefs.clockZone ? Prefs.clockZone + "\n" + (Prefs.clockPlace || Timeworld.cityOf(Prefs.clockZone)) : ""
                onPicked: v => {
                    const [zone, name] = v.split("\n");
                    if (v === "")
                        Timeworld.showOnClock(null);
                    else if (!Timeworld.onClock({ zone: zone, name: name }))
                        Timeworld.showOnClock({ zone: zone, name: name });
                }
            }
        }
    }

    // ── Calendar (services/CalendarDays.qml) ──────────────────────────────
    Section {
        title: "Calendar"
        note: "Marked in every month view (the clock's card, the Spyms calendar, the calendar widget) with a dot; hover a day for what it is, and the next one shows under the month. Holidays come from Google's public calendars and links from where they are, each read once a day at most; nothing in offline mode."
            + (CalendarDays.errors.length ? "  Last read: " + CalendarDays.errors[0] : "")

        SettingRow {
            icon: "\u{F0E17}"
            title: "Holidays"
            text: (Prefs.holidayCountry ?? "auto") === "auto" ? "From the time zone: " + CalendarDays.countryLabel + "." : CalendarDays.countryLabel

            below: Flow {
                width: parent.width
                spacing: 6

                Choice {
                    text: "From the time zone"
                    selected: (Prefs.holidayCountry ?? "auto") === "auto"
                    onClicked: Prefs.holidayCountry = "auto"
                }

                Repeater {
                    model: CalendarDays.countries

                    Choice {
                        required property var modelData
                        text: modelData[1]
                        selected: (Prefs.holidayCountry ?? "auto") === modelData[0]
                        onClicked: Prefs.holidayCountry = modelData[0]
                    }
                }
            }
        }

        SettingRow {
            title: "Observances too"
            text: "The days a country marks but doesn't take off."

            Toggle {
                checked: Prefs.holidayObservances
                onToggled: Prefs.holidayObservances = !Prefs.holidayObservances
            }
        }

        SettingRow {
            title: "Faiths' days"
            text: "Added to the country's."

            below: Flow {
                width: parent.width
                spacing: 6

                Repeater {
                    model: CalendarDays.faiths

                    Choice {
                        required property var modelData
                        readonly property bool on: (Prefs.holidayFaiths ?? []).includes(modelData[0])
                        text: modelData[1]
                        selected: on
                        onClicked: Prefs.holidayFaiths = on ? Prefs.holidayFaiths.filter(f => f !== modelData[0]) : (Prefs.holidayFaiths ?? []).concat([modelData[0]])
                    }
                }
            }
        }

        SettingRow {
            icon: "\u{F00F0}"
            title: "Your calendars"
            text: "An .ics link (a calendar's secret address, a birthday list) or a file. Each one's days get the accent dot."

            below: Column {
                width: parent.width
                spacing: 8

                Repeater {
                    model: Prefs.calendarFeeds ?? []

                    Row {
                        id: feedRow

                        required property string modelData
                        required property int index

                        width: parent.width
                        spacing: 8

                        TextField {
                            width: parent.width - removeFeed.width - 8
                            text: feedRow.modelData
                            mono: true
                            placeholder: "https://… .ics, or ~/calendar.ics"
                            onEdited: t => {
                                const list = (Prefs.calendarFeeds ?? []).slice();
                                list[feedRow.index] = t;
                                Prefs.calendarFeeds = list;
                            }
                        }

                        ActionButton {
                            id: removeFeed
                            icon: "\u{F01B4}"
                            text: "Remove"
                            onClicked: Prefs.calendarFeeds = (Prefs.calendarFeeds ?? []).filter((_, i) => i !== feedRow.index)
                        }
                    }
                }

                TextField {
                    placeholder: "Add one: an .ics link or file, then Enter"
                    mono: true
                    onEdited: t => {
                        if (t !== "")
                            Prefs.calendarFeeds = (Prefs.calendarFeeds ?? []).concat([t]);
                        clear();
                    }
                }
            }
        }
    }

    // ── To do and notes (cards/TodoList.qml) ─────────────────────────────
    Section {
        title: "To do and notes"
        note: "The clock card's To Do tab: To do, Doing (▶ starts one, ⏸ puts it back) and Done, and your notes (~/Documents/sticky-notes)."

        SettingRow {
            icon: "\u{F039E}"
            title: "Notes on paper"
            text: "Each note a pastel sheet of paper, its colour kept by the note. Off: plain rows."

            Toggle {
                checked: Prefs.notesPaper
                onToggled: Prefs.notesPaper = !Prefs.notesPaper
            }
        }
    }

    Section {
        title: "Work safety"

        SettingRow {
            icon: "\u{F0209}"
            title: "No NSFW"
            text: "On: everything is safe-rated, and the NSFW switches (the Anime tab's, and Display's for random wallpapers) are hidden. Off: they show, each off until you turn it on."

            Toggle {
                checked: Prefs.noNsfw
                onToggled: Prefs.noNsfw = !Prefs.noNsfw
            }
        }

        SettingRow {
            icon: "\u{F049F}"
            title: "No NSFW random wallpapers"
            text: Prefs.noNsfw ? "On while No NSFW, above, is."
                : "On: Display's random wallpaper is always safe-rated, with no NSFW switch. Off: it has one, off until you turn it on."

            Toggle {
                enabled: !Prefs.noNsfw
                checked: Prefs.noNsfwWallpapers || Prefs.noNsfw
                onToggled: Prefs.noNsfwWallpapers = !Prefs.noNsfwWallpapers
            }
        }

        SettingRow {
            icon: "\u{F02F9}"
            title: "Don't load the Anime tab by itself"
            text: "On: it stays empty until you search. Off: opening it loads the newest pictures."

            Toggle {
                checked: Prefs.animeNoAutoload
                onToggled: Prefs.animeNoAutoload = !Prefs.animeNoAutoload
            }
        }

        SettingRow {
            icon: "\u{F014C}"
            title: "No pictures in the clipboard history"
            text: "Super+V shows only the texts copied."

            Toggle {
                checked: Prefs.clipHideImages
                onToggled: Prefs.clipHideImages = !Prefs.clipHideImages
            }
        }

        SettingRow {
            icon: "\u{F02F9}"
            title: "Keep the Anime tab's copies out of the history"
            text: "A link or picture copied in Super+A's Anime tab pastes as usual but never shows up in Super+V."

            Toggle {
                checked: Prefs.clipSkipAnime
                onToggled: Prefs.clipSkipAnime = !Prefs.clipSkipAnime
            }
        }

        SettingRow {
            icon: "\u{F05A9}"
            title: "Hide anime wallpapers on public Wi-Fi"
            text: "After end-4's: while the Wi-Fi's name sounds public (airport, cafe, college, company, eduroam, free, guest, public, school, university), a wallpaper whose file or folder name says anime, booru, ecchi, hentai, yande.re, konachan, nsfw, spoiler, girl and the like is swapped for a plain colour. It comes back off that network."

            Toggle {
                checked: Prefs.wallSafety
                onToggled: Prefs.wallSafety = !Prefs.wallSafety
            }
        }

        SettingRow {
            icon: "\u{F0E09}"
            title: "Leave the Anime tab's wallpapers out"
            text: "The wallpaper picker skips " + Wallpapers.dir.replace(Paths.home, "~") + "/anime, where the Anime tab and random wallpapers put them."

            Toggle {
                checked: Prefs.wallHideBooru
                onToggled: Prefs.wallHideBooru = !Prefs.wallHideBooru
            }
        }
    }
}
