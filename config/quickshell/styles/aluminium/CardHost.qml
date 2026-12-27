import QtQuick
import Quickshell
import qs.cards
import qs.common
import qs.timer
import qs.services
import qs.widgets
import "m3.js" as M3
import Quickshell.Io

// The cards aluminium shares with onmeds, each in its own panel from the
// status bar (whatever asks for one by name opens it here): the calendar under
// the clock (GCalendar, below), the notifications and player at the right, the
// tools hub, system stats and timer in the middle. Keyboard only on a click.
Scope {
    id: root

    required property ShellScreen modelData
    property var bars: []
    // Between the panel's edge and the card, as onmeds' cards have it.
    readonly property int padding: 18

    GPanel {
        id: calendarPanel
        modelData: root.modelData
        bars: root.bars
        name: "calendar"
        align: "left"
        keyboardOnDemand: true
        panelWidth: calendar.implicitWidth + 2 * root.padding
        panelHeight: calendar.implicitHeight + 2 * root.padding

        // ChromeOS's: one column of months that scrolls, and what's coming
        // made while the panel is open, and two minutes after (calendarPanel.live)
        Loader {
            id: calendar
            x: root.padding
            y: root.padding
            active: calendarPanel.live

            sourceComponent: GCalendar {}
        }
    }

    GPanel {
        id: notificationsPanel
        modelData: root.modelData
        bars: root.bars
        name: "notifications"
        align: "right"
        keyboardOnDemand: true
        panelWidth: 400
        panelHeight: notifications.implicitHeight + 2 * root.padding

        // made while the panel is open, and two minutes after (notificationsPanel.live)
        Loader {
            id: notifications
            x: root.padding
            y: root.padding
            width: parent.width - 2 * root.padding
            active: notificationsPanel.live

            sourceComponent: NotificationList {}
        }
    }

    // the Phone Hub, under the status bar's phone
    GPanel {
        id: phoneHubPanel

        modelData: root.modelData
        bars: root.bars
        name: "phonehub"
        align: "right"
        keyboardOnDemand: true
        panelWidth: phoneHub.width + 2 * root.padding
        panelHeight: phoneHub.implicitHeight + 2 * root.padding

        // made while the panel is open, and two minutes after (phoneHubPanel.live)
        Loader {
            id: phoneHub
            x: root.padding
            y: root.padding
            active: phoneHubPanel.live

            sourceComponent: PhoneHub {
                open: Bus.card === "phonehub"
            }
        }
    }

    GPanel {
        id: playerPanel
        modelData: root.modelData
        bars: root.bars
        name: "media"
        align: "right"
        keyboardOnDemand: true
        panelWidth: 440
        panelHeight: player.implicitHeight + 2 * root.padding

        // made while the panel is open, and two minutes after (playerPanel.live)
        Loader {
            id: player
            x: root.padding
            y: root.padding
            width: parent.width - 2 * root.padding
            active: playerPanel.live

            sourceComponent: Music {}
        }
    }

    GPanel {
        id: hubCardPanel
        modelData: root.modelData
        bars: root.bars
        name: "hub"
        align: "center"
        keyboardOnDemand: true
        panelWidth: hubCard.width + 2 * root.padding
        panelHeight: hubCard.implicitHeight + 2 * root.padding

        // made while the panel is open, and two minutes after (hubCardPanel.live)
        Loader {
            id: hubCard
            x: root.padding
            y: root.padding
            width: 520
            active: hubCardPanel.live

            sourceComponent: ToolHub {}
        }
    }

    GPanel {
        id: statsCardPanel
        modelData: root.modelData
        bars: root.bars
        name: "system"
        align: "center"
        keyboardOnDemand: true
        panelWidth: statsCard.width + 2 * root.padding
        panelHeight: statsCard.implicitHeight + 2 * root.padding

        // made while the panel is open, and two minutes after (statsCardPanel.live)
        Loader {
            id: statsCard
            x: root.padding
            y: root.padding
            width: 520
            active: statsCardPanel.live

            sourceComponent: SystemStats {}
        }
    }

    GPanel {
        id: timerCardPanel
        modelData: root.modelData
        bars: root.bars
        name: "timer"
        align: "center"
        keyboardOnDemand: true
        panelWidth: timerCard.width + 2 * root.padding
        panelHeight: timerCard.implicitHeight + 2 * root.padding

        // made while the panel is open, and two minutes after (timerCardPanel.live)
        Loader {
            id: timerCard
            x: root.padding
            y: root.padding
            width: 420
            active: timerCardPanel.live

            sourceComponent: TimerCard {}
        }
    }

    // aluminium's calendar (the date; as ChromeOS's): months scrolling without end,
    // today circled, a dot on days with a holiday or event (CalendarDays.qml), the
    // picked day's events below; "Today" scrolls back.
    component GCalendar: Item {
        id: root

        property date picked: new Date()
        readonly property date today: clock.date
        // months either side of this one in the list
        readonly property int span: 24
        readonly property var pickedEvents: CalendarDays.on(picked)

        implicitWidth: 340
        implicitHeight: 520

        SystemClock {
            id: clock
            precision: SystemClock.Hours
        }

        function monthAt(i) {
            return new Date(today.getFullYear(), today.getMonth() + i - span, 1);
        }

        function goToday() {
            picked = new Date();
            months.positionViewAtIndex(span, ListView.Beginning);
        }

        Component.onCompleted: Qt.callLater(goToday)

        Column {
            anchors.fill: parent
            spacing: 10

            // ── The head: the picked month and Today ──────────────────────────
            Item {
                width: parent.width
                height: 36

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Qt.formatDate(root.monthAt(Math.max(0, months.indexAt(10, months.contentY + 30))), "MMMM yyyy")
                    font.pixelSize: 18
                    font.weight: Font.Medium
                }

                GButton {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    width: todayLabel.implicitWidth + 24
                    height: 32
                    onClicked: root.goToday()

                    Label {
                        id: todayLabel
                        anchors.centerIn: parent
                        text: "Today"
                        font.pixelSize: 13
                        color: Theme.primary
                    }
                }
            }

            Row {
                width: parent.width

                Repeater {
                    model: ["M", "T", "W", "T", "F", "S", "S"]

                    Label {
                        required property string modelData
                        width: parent.width / 7
                        horizontalAlignment: Text.AlignHCenter
                        text: modelData
                        font.pixelSize: 11
                        color: Theme.textMuted
                    }
                }
            }

            // ── The months ────────────────────────────────────────────────────
            ListView {
                id: months

                width: parent.width
                height: 300
                clip: true
                model: root.span * 2 + 1
                cacheBuffer: 600
                boundsBehavior: Flickable.StopAtBounds

                delegate: Column {
                    id: month

                    required property int index
                    readonly property date first: root.monthAt(index)
                    readonly property int lead: (first.getDay() + 6) % 7
                    readonly property int days: new Date(first.getFullYear(), first.getMonth() + 1, 0).getDate()

                    width: ListView.view.width
                    spacing: 2

                    Label {
                        leftPadding: 6
                        topPadding: 8
                        bottomPadding: 4
                        text: Qt.formatDate(month.first, month.first.getFullYear() === root.today.getFullYear() ? "MMMM" : "MMMM yyyy")
                        font.pixelSize: 13
                        font.weight: Font.Medium
                        color: Theme.primary
                    }

                    Grid {
                        columns: 7

                        Repeater {
                            model: month.lead + month.days

                            Item {
                                id: cell

                                required property int index
                                readonly property bool blank: index < month.lead
                                readonly property date day: new Date(month.first.getFullYear(), month.first.getMonth(), index - month.lead + 1)
                                readonly property bool isToday: !blank && day.toDateString() === root.today.toDateString()
                                readonly property bool isPicked: !blank && day.toDateString() === root.picked.toDateString()
                                readonly property string mark: blank ? "" : CalendarDays.kindOf(day)

                                width: month.width / 7
                                height: 40

                                Rectangle {
                                    anchors.centerIn: parent
                                    width: 34
                                    height: 34
                                    radius: 17
                                    visible: !cell.blank && (cell.isToday || cell.isPicked || dayMouse.containsMouse)
                                    color: cell.isToday ? Theme.primary : cell.isPicked ? Theme.secondaryContainer : Theme.hoverLayer
                                }

                                Label {
                                    anchors.centerIn: parent
                                    visible: !cell.blank
                                    text: cell.day.getDate()
                                    font.pixelSize: 13
                                    font.weight: cell.isToday ? Font.Bold : Font.Normal
                                    color: cell.isToday ? Theme.primaryContent : cell.isPicked ? Theme.secondaryContainerContent
                                        : cell.mark === "holiday" ? Theme.tertiary : Theme.text
                                }

                                Rectangle {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    anchors.bottom: parent.bottom
                                    anchors.bottomMargin: 1
                                    width: 4
                                    height: 4
                                    radius: 2
                                    visible: cell.mark !== ""
                                    color: cell.mark === "holiday" ? Theme.tertiary : cell.mark === "event" ? Theme.primary : Theme.textMuted
                                }

                                MouseArea {
                                    id: dayMouse
                                    anchors.fill: parent
                                    enabled: !cell.blank
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.picked = cell.day
                                }
                            }
                        }
                    }
                }

                SmoothWheel {
                    flickable: months
                }
            }

            // ── What the picked day has, or what's coming ─────────────────────
            Rectangle {
                width: parent.width
                height: 1
                color: Theme.withAlpha(Theme.text, 0.08)
            }

            Label {
                text: root.pickedEvents.length ? Qt.formatDate(root.picked, "dddd d MMMM") : "Coming up"
                font.pixelSize: 12
                font.weight: Font.Medium
                color: Theme.textMuted
            }

            Repeater {
                model: (root.pickedEvents.length ? root.pickedEvents.map(e => ({ date: root.picked, title: e.title, kind: e.kind, time: e.time }))
                    : CalendarDays.upcoming(3)).slice(0, 3)

                Row {
                    required property var modelData
                    spacing: 10

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 4
                        height: 22
                        radius: 2
                        color: modelData.kind === "holiday" ? Theme.tertiary : modelData.kind === "event" ? Theme.primary : Theme.textMuted
                    }

                    Column {
                        anchors.verticalCenter: parent.verticalCenter

                        // titles come from calendars: plain text (Label)
                        Label {
                            width: root.width - 30
                            text: modelData.title
                            elide: Text.ElideRight
                            font.pixelSize: 13
                        }

                        Label {
                            text: Qt.formatDate(modelData.date, "ddd d MMM") + (modelData.time ? " · " + modelData.time : "")
                            font.pixelSize: 11
                            color: Theme.textMuted
                        }
                    }
                }
            }

            Label {
                visible: root.pickedEvents.length === 0 && CalendarDays.upcoming(1).length === 0
                text: "Nothing marked. Settings → General → Calendar adds holidays and your calendars."
                width: parent.width
                wrapMode: Text.WordWrap
                font.pixelSize: 11
                color: Theme.textMuted
            }
        }
    }

    // aluminium's Phone Hub (the phone in the status bar; after ChromeOS's): name,
    // battery, Silence, Ring, Lock, Mirror, Camera, Latest photo, apps with
    // notifications, the Phone page. Through phone-menu.sh, so adb starts on open.
    component PhoneHub: Column {
        id: root

        property bool open: false
        // phone-menu.sh hub-json: { ok, state, name, battery, charge, silent, apps: [{ pkg, count }] }
        property var phone: ({})
        property string said: ""
        property bool busy: false

        readonly property var known: ({
                "com.whatsapp": "WhatsApp", "com.google.android.gm": "Gmail", "org.telegram.messenger": "Telegram",
                "com.instagram.android": "Instagram", "com.google.android.apps.messaging": "Messages", "com.discord": "Discord",
                "com.google.android.youtube": "YouTube", "com.spotify.music": "Spotify", "com.google.android.calendar": "Calendar",
                "com.google.android.dialer": "Phone", "com.twitter.android": "X", "com.slack": "Slack", "org.thoughtcrime.securesms": "Signal",
                "com.snapchat.android": "Snapchat", "com.google.android.apps.photos": "Photos", "in.org.npci.upiapp": "BHIM",
                "com.phonepe.app": "PhonePe", "net.one97.paytm": "Paytm", "com.google.android.apps.nbu.paisa.user": "Google Pay"
            })

        function label(pkg) {
            return known[pkg] ?? (pkg.split(".").pop() ?? pkg).replace(/^./, c => c.toUpperCase());
        }

        function act(args) {
            busy = true;
            doer.command = [Paths.script("phone/phone-menu.sh")].concat(args);
            doer.running = true;
        }

        onOpenChanged: if (open) {
            said = "";
            reader.running = true;
        }

        spacing: 14
        width: 360

        Process {
            id: reader
            command: [Paths.script("phone/phone-menu.sh"), "hub-json"]
            stdout: StdioCollector {
                onStreamFinished: {
                    try {
                        root.phone = JSON.parse(text);
                    } catch (e) {
                        root.phone = { ok: false };
                    }
                }
            }
        }

        Process {
            id: doer
            stdout: StdioCollector {
                onStreamFinished: {
                    try {
                        root.said = JSON.parse(text.trim().split("\n").pop()).msg ?? "";
                    } catch (e) {}
                    root.busy = false;
                    reader.running = true;
                }
            }
        }

        // ── The phone ─────────────────────────────────────────────────────────
        Row {
            spacing: 14

            Rectangle {
                width: 52
                height: 52
                radius: 26
                color: Theme.primaryContainer

                MIcon {
                    anchors.centerIn: parent
                    name: "smartphone"
                    size: 26
                    color: Theme.primaryContainerContent
                }
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2

                // the name the phone's owner gave it: plain text (Label)
                Label {
                    text: root.phone.ok ? (root.phone.name || "Your phone") : reader.running ? "Looking for your phone…" : "No phone"
                    font.pixelSize: 17
                    font.weight: Font.Medium
                }

                Label {
                    text: root.phone.ok ? (root.phone.battery >= 0 ? root.phone.battery + "%" + (root.phone.charge ? " · " + root.phone.charge : "") : "")
                        + (root.phone.silent ? "  ·  silenced" : "")
                        : "Plug it in with USB debugging on, or connect it from the Phone page"
                    font.pixelSize: 12
                    color: Theme.textMuted
                }
            }
        }

        // ── The buttons ───────────────────────────────────────────────────────
        Grid {
            visible: !!root.phone.ok
            columns: 3
            columnSpacing: 10
            rowSpacing: 10

            Repeater {
                model: [
                    { icon: root.phone.silent ? "notifications_off" : "notifications_active", text: root.phone.silent ? "Sound on" : "Silence", run: ["hub-do", root.phone.silent ? "sound" : "silence"], on: !!root.phone.silent },
                    { icon: "ring_volume", text: "Ring it", run: ["hub-do", "ring"] },
                    { icon: "lock", text: "Lock", run: ["hub-do", "lock"] },
                    { icon: "cast", text: "Mirror", run: ["do", "mirror"] },
                    { icon: "photo_camera", text: "Camera", run: ["do", "cam-back"] },
                    { icon: "image", text: "Latest photo", run: ["hub-do", "photo"] }
                ]

                Rectangle {
                    id: tile

                    required property var modelData

                    width: 108
                    height: 72
                    radius: 20
                    color: modelData.on ? Theme.primary : tileMouse.containsMouse ? Theme.withAlpha(Theme.text, 0.12) : Theme.withAlpha(Theme.text, 0.06)
                    opacity: root.busy ? 0.6 : 1

                    Column {
                        anchors.centerIn: parent
                        spacing: 4

                        MIcon {
                            anchors.horizontalCenter: parent.horizontalCenter
                            name: tile.modelData.icon
                            size: 22
                            fill: tile.modelData.on ? 1 : 0
                            color: tile.modelData.on ? Theme.primaryContent : Theme.text
                        }

                        Label {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: tile.modelData.text
                            font.pixelSize: 12
                            color: tile.modelData.on ? Theme.primaryContent : Theme.text
                        }
                    }

                    MouseArea {
                        id: tileMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: !root.busy
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.act(tile.modelData.run)
                    }
                }
            }
        }

        Label {
            visible: root.said !== ""
            width: parent.width
            wrapMode: Text.WordWrap
            text: root.said
            font.pixelSize: 12
            color: Theme.textMuted
        }

        // ── Notifications waiting on the phone ────────────────────────────────
        Column {
            visible: (root.phone.apps ?? []).length > 0
            width: parent.width
            spacing: 6

            Label {
                text: "Notifications on the phone"
                font.pixelSize: 12
                font.weight: Font.Medium
                color: Theme.textMuted
            }

            Flow {
                width: parent.width
                spacing: 6

                Repeater {
                    model: root.phone.apps ?? []

                    Rectangle {
                        required property var modelData
                        width: appLabel.implicitWidth + 24
                        height: 30
                        radius: 15
                        color: Theme.withAlpha(Theme.text, 0.06)

                        Label {
                            id: appLabel
                            anchors.centerIn: parent
                            text: root.label(modelData.pkg) + (modelData.count > 1 ? "  " + modelData.count : "")
                            font.pixelSize: 12
                        }
                    }
                }
            }
        }

        GButton {
            width: parent.width
            height: 40
            onClicked: Tools.openPhone()

            Label {
                anchors.centerIn: parent
                text: "The Phone page: files, apps, privacy and more"
                font.pixelSize: 13
                color: Theme.primary
            }
        }
    }
}
