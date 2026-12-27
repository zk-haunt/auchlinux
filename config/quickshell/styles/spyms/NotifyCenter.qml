import QtQuick
import Quickshell
import qs.common
import qs.services
import qs.widgets
import "fluent.js" as F
import Quickshell.Widgets

// Notification centre and calendar over the taskbar's right end, as Windows 11
// (the clock or Super+Z; Bus.card "notifycal"):
//   notifications   newest first (NotifItem, below): click runs, × dismisses;
//                   the bell-z is do not disturb, Clear all clears
//   calendar        today's date and the month (MonthCalendar, below), foldable
// The list scrolls past 520 px; all text is plain.
Flyout {
    id: root

    readonly property int headerHeight: 48
    // The tallest the list gets before it scrolls: 520 px or 55 % of the
    // screen, and never more than the room left above the taskbar once the
    // calendar is in (with 12 px kept at the top), so the flyout always fits.
    readonly property real listCap: Math.max(120, Math.min(520, root.modelData.height * 0.55,
        root.modelData.height - F.taskbarHeight - 2 * root.pad - 12
        - (calendarCard.height + column.spacing) - (root.headerHeight + 12)))
    // The time the notifications' ages count from ("5 min"): set as the
    // flyout opens, then every 30 s while it stays open.
    property real now: Date.now()

    // the apps whose groups are open: key -> true
    property var opened: ({})
    function toggle(key) {
        const next = Object.assign({}, opened);
        if (next[key])
            delete next[key];
        else
            next[key] = true;
        opened = next;
    }

    name: "notifycal"
    align: "right"
    bare: true
    panelWidth: 360
    panelHeight: column.implicitHeight

    Timer {
        interval: 30000
        repeat: true
        running: root.open
        triggeredOnStart: true
        onTriggered: root.now = Date.now()
    }

    Column {
        id: column

        width: root.panelWidth
        spacing: 12

        // ── The notifications ──────────────────────────────────────────────
        FCard {
            width: parent.width
            height: root.headerHeight + (Notifs.count === 0 ? 120 : list.height + 12)

            // For the scroll bar: it shows while the pointer is on the card.
            HoverHandler {
                id: cardHover
            }

            Label {
                x: 16
                width: headerButtons.x - x - 8
                height: root.headerHeight
                text: "Notifications"
                elide: Text.ElideRight
                font.pixelSize: 14
                font.weight: Font.DemiBold
            }

            Row {
                id: headerButtons

                anchors.right: parent.right
                // The plates reach into the padding; at rest the bell and
                // the words line up 16 px in.
                anchors.rightMargin: 8
                y: (root.headerHeight - 32) / 2
                spacing: 4

                // Do not disturb: the plate stays up, and the bell takes the
                // accent, while it is on.
                FButton {
                    checked: Notifs.dnd
                    onClicked: m => {
                        if (m.button === Qt.LeftButton)
                            Notifs.dnd = !Notifs.dnd;
                    }

                    FIcon {
                        anchors.centerIn: parent
                        name: "alert_snooze"
                        size: 16
                        color: Notifs.dnd ? Theme.primary : Theme.text
                    }
                }

                FButton {
                    visible: Notifs.count > 0
                    implicitWidth: clearText.implicitWidth + 16
                    onClicked: m => {
                        if (m.button === Qt.LeftButton)
                            Notifs.clearAll();
                    }

                    Label {
                        id: clearText

                        anchors.centerIn: parent
                        text: "Clear all"
                        font.pixelSize: 12
                    }
                }
            }

            Label {
                visible: Notifs.count === 0
                y: root.headerHeight
                width: parent.width
                height: 120
                horizontalAlignment: Text.AlignHCenter
                text: "No new notifications"
                font.pixelSize: 13
                color: Theme.withAlpha(Theme.text, F.fill.secondary)
            }

            ListView {
                id: list

                x: 12
                y: root.headerHeight
                width: parent.width - 24
                height: Math.min(contentHeight, root.listCap)
                visible: Notifs.count > 0
                clip: true
                spacing: 8
                boundsBehavior: Flickable.StopAtBounds
                // Only a list taller than its room drags or takes the wheel.
                interactive: contentHeight > height
                // one group per app (name, newest first, "N more" folded, × clears it);
                // ScriptModel keeps groups and scroll across Notifs.groups changes
                model: ScriptModel {
                    values: Notifs.groups
                    objectProp: "key"
                }

                delegate: Column {
                    id: group

                    required property var modelData
                    readonly property var items: modelData.items
                    readonly property bool many: items.length > 1
                    readonly property bool open: !!root.opened[modelData.key]

                    width: ListView.view.width
                    spacing: 4

                    Item {
                        visible: group.many
                        width: parent.width
                        height: visible ? 28 : 0

                        Label {
                            anchors.left: parent.left
                            anchors.leftMargin: 4
                            anchors.right: groupTools.left
                            anchors.verticalCenter: parent.verticalCenter
                            text: group.modelData.app
                            elide: Text.ElideRight
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                            color: Theme.withAlpha(Theme.text, F.fill.secondary)
                        }

                        Row {
                            id: groupTools

                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 2

                            FButton {
                                implicitWidth: moreText.implicitWidth + 16
                                onClicked: m => {
                                    if (m.button === Qt.LeftButton)
                                        root.toggle(group.modelData.key);
                                }

                                Label {
                                    id: moreText
                                    anchors.centerIn: parent
                                    text: group.open ? "Show less" : (group.items.length - 1) + " more"
                                    font.pixelSize: 12
                                }
                            }

                            FButton {
                                implicitWidth: 28
                                onClicked: m => {
                                    if (m.button === Qt.LeftButton)
                                        Notifs.dismissAll(group.items);
                                }

                                Label {
                                    anchors.centerIn: parent
                                    text: "✕"
                                    font.pixelSize: 12
                                }
                            }
                        }
                    }

                    Repeater {
                        model: group.many && !group.open ? [group.items[0]] : group.items

                        NotifItem {
                            required property var modelData

                            width: group.width
                            notification: modelData
                            now: root.now
                        }
                    }
                }
            }

            // A thin bar where the list is scrolled to, while it is long
            // enough to scroll and the pointer is on the card.
            Rectangle {
                x: parent.width - 8
                y: list.y + list.visibleArea.yPosition * list.height
                width: 3
                height: list.visibleArea.heightRatio * list.height
                radius: 1.5
                visible: list.visible && list.contentHeight > list.height + 1
                opacity: cardHover.hovered || list.moving ? 1 : 0
                color: Theme.withAlpha(Theme.text, 0.4)
                Behavior on opacity {
                    NumberAnimation { duration: 150 }
                }
            }
        }

        // ── The calendar ───────────────────────────────────────────────────
        FCard {
            id: calendarCard

            width: parent.width
            height: calendar.implicitHeight

            MonthCalendar {
                id: calendar

                width: parent.width
                open: root.open
            }
        }
    }

    // The calendar under the notifications, as Windows 11: the date (its chevron
    // folds the month, and it stays folded), the month with back/forward arrows
    // (or the wheel), Monday first, today in the accent; this month on each open.
    component MonthCalendar: Item {
        id: root

        // The flyout is open (NotifyCenter): this month again, each time.
        property bool open: false
        // Only the date shows.
        property bool collapsed: false
        // The month on show, in months from this one.
        property int offset: 0
        // What the wheel has turned short of a whole notch.
        property real wheelRest: 0

        // Today as numbers: they change at midnight, so the days aren't worked
        // out again every minute.
        readonly property int todayYear: clock.date.getFullYear()
        readonly property int todayMonth: clock.date.getMonth()
        readonly property int todayDay: clock.date.getDate()
        // The first of the month on show, and how many days of the month before
        // it fill its first week (Monday first).
        readonly property date first: new Date(todayYear, todayMonth + offset, 1)
        readonly property int lead: (first.getDay() + 6) % 7
        readonly property color secondary: Theme.withAlpha(Theme.text, F.fill.secondary)

        implicitWidth: 360
        implicitHeight: header.height + (collapsed ? 0 : separator.height + month.height)

        onOpenChanged: if (open) offset = 0

        // A month per notch of the wheel, up for the one before; a touchpad's
        // small steps add up to notches.
        function turn(event) {
            wheelRest += event.angleDelta.y;
            const notches = Math.trunc(wheelRest / 120);
            if (notches !== 0) {
                offset -= notches;
                wheelRest -= notches * 120;
            }
        }

        SystemClock {
            id: clock
            precision: SystemClock.Minutes
        }

        // ── Today, and the chevron that folds the month ────────────────────────
        Item {
            id: header

            width: parent.width
            height: 48

            Label {
                x: 16
                width: fold.x - x - 8
                height: parent.height
                text: Qt.formatDate(clock.date, "dddd, d MMMM")
                elide: Text.ElideRight
                font.pixelSize: 14
                font.weight: Font.DemiBold
            }

            FButton {
                id: fold

                anchors.right: parent.right
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                onClicked: root.collapsed = !root.collapsed

                // Down while the month shows (fold it away), up while folded.
                FIcon {
                    anchors.centerIn: parent
                    name: "chevron_down"
                    size: 14
                    rotation: root.collapsed ? 180 : 0
                    Behavior on rotation {
                        NumberAnimation { duration: 167; easing.type: Easing.OutCubic }
                    }
                }
            }
        }

        Rectangle {
            id: separator

            y: header.height
            width: parent.width
            height: 1
            visible: !root.collapsed
            color: Theme.withAlpha(Theme.text, F.fill.stroke)
        }

        // ── The month ──────────────────────────────────────────────────────────
        // Unfolding fades it in; the flyout takes its new height at once.
        Item {
            id: month

            y: separator.y + separator.height
            width: parent.width
            height: title.height + weekdays.height + grid.height + 12
            visible: !root.collapsed
            opacity: root.collapsed ? 0 : 1
            Behavior on opacity {
                NumberAnimation { duration: 167; easing.type: Easing.OutCubic }
            }

            WheelHandler {
                onWheel: event => root.turn(event)
            }

            Item {
                id: title

                width: parent.width
                height: 44

                Label {
                    x: 16
                    width: arrows.x - x - 8
                    height: parent.height
                    text: Qt.formatDate(root.first, "MMMM yyyy")
                    elide: Text.ElideRight
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                }

                Row {
                    id: arrows

                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4

                    FButton {
                        onClicked: root.offset--
                        onWheel: e => root.turn(e)

                        FIcon {
                            anchors.centerIn: parent
                            name: "chevron_up"
                            size: 14
                        }
                    }

                    FButton {
                        onClicked: root.offset++
                        onWheel: e => root.turn(e)

                        FIcon {
                            anchors.centerIn: parent
                            name: "chevron_down"
                            size: 14
                        }
                    }
                }
            }

            Row {
                id: weekdays

                x: grid.x
                y: title.height
                spacing: grid.columnSpacing

                Repeater {
                    model: ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]

                    Label {
                        required property string modelData

                        width: 41
                        height: 28
                        horizontalAlignment: Text.AlignHCenter
                        text: modelData
                        font.pixelSize: 12
                        color: root.secondary
                    }
                }
            }

            // Six weeks from the Monday on or before the first, so every month
            // takes the same room.
            Grid {
                id: grid

                x: Math.round((parent.width - width) / 2)
                y: weekdays.y + weekdays.height
                columns: 7
                columnSpacing: 6
                rowSpacing: 2

                Repeater {
                    model: 42

                    Item {
                        id: cell

                        required property int index
                        readonly property date day: new Date(root.first.getFullYear(), root.first.getMonth(), 1 - root.lead + index)
                        readonly property bool inMonth: day.getMonth() === root.first.getMonth()
                        readonly property bool today: day.getFullYear() === root.todayYear && day.getMonth() === root.todayMonth && day.getDate() === root.todayDay
                        // a holiday, your event or an observance (services/CalendarDays.qml)
                        readonly property string mark: inMonth ? CalendarDays.kindOf(day) : ""

                        width: 41
                        height: 41

                        HoverHandler {
                            id: cellHover
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: width / 2
                            color: cell.today ? (cellHover.hovered ? Qt.lighter(Theme.primary, 1.08) : Theme.primary)
                                : cellHover.hovered ? Theme.withAlpha(Theme.text, F.fill.hover)
                                : "transparent"
                        }

                        Label {
                            anchors.centerIn: parent
                            text: String(cell.day.getDate())
                            font.pixelSize: 13
                            // The days of the months either side, dimmed.
                            color: cell.today ? Theme.primaryContent
                                : cell.inMonth ? Theme.text
                                : Theme.withAlpha(Theme.text, 0.35)
                        }

                        // Windows' event dot, under the number
                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 5
                            width: 4
                            height: 4
                            radius: 2
                            visible: cell.mark !== ""
                            color: cell.today ? Theme.primaryContent : cell.mark === "observance" ? root.secondary : Theme.primary
                        }

                        Tooltip {
                            target: cell
                            // titles come from calendars: escaped, never markup
                            text: Markup.esc(CalendarDays.says(cell.day))
                            hovered: cellHover.hovered && cell.mark !== ""
                        }
                    }
                }
            }
        }
    }

    // One notification as a Windows 11 card: icon, app, age (× on hover), summary,
    // body (four lines), picture, action buttons. A click runs the default
    // action; it then goes unless resident. All plain text (body tags dropped,
    // entities decoded); pictures only from local files, image:// or the icon
    // theme, never the web.
    component NotifItem: Rectangle {
        id: root

        required property var notification
        // The time its age counts from; the list keeps it current (every 30 s
        // while the flyout is open).
        property real now: Date.now()

        readonly property bool hovered: hover.hovered
        readonly property color secondary: Theme.withAlpha(Theme.text, F.fill.secondary)

        // Our own scripts put a Nerd Font icon at the start of the summary
        // ("<icon>  Notes"): it is drawn as an icon before the text, as the
        // onmeds card does (notifications/NotificationCard.qml).
        readonly property string glyph: Markup.iconOf(notification?.summary ?? "")
        readonly property string summary: glyph ? Markup.valueOf(notification?.summary ?? "") : (notification?.summary ?? "")
        readonly property string bodyText: plainText(notification?.body ?? "")
        readonly property bool hasText: summary !== "" || glyph !== "" || bodyText !== ""

        // The app's icon: its own (a theme name or a local file), else its
        // desktop entry's.
        readonly property string iconSource: {
            AppInfo.generation;   // again once the app list has loaded
            return iconUrl(notification?.appIcon) || iconUrl(AppInfo.entry(notification?.desktopEntry ?? "")?.icon);
        }
        // The picture it came with: Quickshell hands over the pixels an app
        // sends as an image:// URL; a path or a file:// URL is a local file.
        // Anything else is left out.
        readonly property string imageSource: {
            const s = notification?.image ?? "";
            if (s.startsWith("image://") || s.startsWith("file://"))
                return s;
            return s.startsWith("/") ? fileUrl(s) : "";
        }
        // Room is kept for it while it loads; none if it can't be read.
        readonly property bool hasPicture: imageSource !== "" && pictureImage.status !== Image.Error

        readonly property var defaultAction: notification?.actions.find(a => a.identifier === "default") ?? null
        // The other actions, as buttons; one without a label would be a blank
        // button, so it is left out.
        readonly property var buttons: notification?.actions.filter(a => a.identifier !== "default" && a.text !== "") ?? []

        // "now", "5 min", "2 h". After a shell reload every arrival is "now"
        // (Notifs.arrival).
        readonly property string age: {
            const s = Math.floor((now - Notifs.arrival(notification)) / 1000);
            return s < 60 ? "now" : s < 3600 ? Math.floor(s / 60) + " min" : Math.floor(s / 3600) + " h";
        }

        implicitHeight: content.implicitHeight + 24
        radius: F.controlRadius
        // A control's fill: lighter under the pointer when a click does
        // something, dimmer while pressed.
        color: tap.pressed ? Theme.withAlpha(Theme.text, F.fill.pressed)
            : root.hovered && root.defaultAction ? Theme.withAlpha(Theme.text, F.fill.hover)
            : Theme.withAlpha(Theme.text, F.fill.rest)
        border.width: 1
        border.color: Theme.withAlpha(Theme.text, F.fill.stroke)
        Behavior on color {
            ColorAnimation { duration: 80 }
        }

        // Run `action`, then dismiss the notification unless the app keeps it.
        function invoke(action) {
            const n = notification;
            if (!n || !action)
                return;
            // Read first: the server may close it as the action runs.
            const keep = n.resident;
            action.invoke();
            if (!keep)
                n.dismiss();
        }

        // A local path as a file:// URL, each part escaped, so a '#' or '?' in a
        // file name stays part of the name.
        function fileUrl(path) {
            return "file://" + path.split("/").map(encodeURIComponent).join("/");
        }

        // An app icon: a theme icon by name ("" when the theme hasn't it), or a
        // local file. A URL of any other kind is nothing.
        function iconUrl(name) {
            const s = String(name ?? "");
            if (s.startsWith("/"))
                return fileUrl(s);
            if (s.startsWith("file://"))
                return s;
            if (s === "" || s.includes(":"))
                return "";
            return Quickshell.iconPath(s, true);
        }

        // a body without markup: breaks become new lines, tags go, entities decode once;
        // still drawn as plain text
        function plainText(s) {
            const named = { amp: "&", lt: "<", gt: ">", quot: "\"", apos: "'", nbsp: " " };
            return String(s)
                .replace(/<br\s*\/?>/gi, "\n")
                .replace(/<\/?[a-zA-Z][^<>]*>/g, "")
                .replace(/&(#[0-9]{1,7}|#[xX][0-9a-fA-F]{1,6}|[a-zA-Z]+);/g, (m, e) => {
                    if (e[0] !== "#")
                        return Object.prototype.hasOwnProperty.call(named, e) ? named[e] : m;
                    const cp = e[1] === "x" || e[1] === "X" ? parseInt(e.slice(2), 16) : parseInt(e.slice(1), 10);
                    return cp > 0 && cp <= 0x10ffff ? String.fromCodePoint(cp) : m;
                })
                .trim();
        }

        // On the card itself, so it stays hovered while the pointer is on one of
        // its buttons.
        HoverHandler {
            id: hover
        }

        // The default action. A press on one of the buttons stays with the
        // button, and a drag scrolls the list instead.
        TapHandler {
            id: tap

            enabled: root.defaultAction !== null
            onTapped: root.invoke(root.defaultAction)
        }

        // The summary's line height, to centre the glyph on its first line.
        FontMetrics {
            id: summaryMetrics

            font: summaryText.font
        }

        Column {
            id: content

            x: 12
            y: 12
            width: parent.width - 24
            spacing: 8

            // ── The app, the age, the × ────────────────────────────────────────
            Item {
                width: parent.width
                height: 20

                IconImage {
                    id: appIcon

                    anchors.verticalCenter: parent.verticalCenter
                    implicitSize: 16
                    visible: status === Image.Ready
                    source: root.iconSource
                    asynchronous: true
                }

                Label {
                    anchors.left: appIcon.status === Image.Ready ? appIcon.right : parent.left
                    anchors.leftMargin: appIcon.status === Image.Ready ? 8 : 0
                    anchors.right: ageText.left
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.notification?.appName || "Notification"
                    elide: Text.ElideRight
                    font.pixelSize: 12
                    color: root.secondary
                }

                // Hidden on hover, when the × takes its place; the app's name
                // keeps its room all the same.
                Label {
                    id: ageText

                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !root.hovered
                    text: root.age
                    font.pixelSize: 12
                    color: root.secondary
                }

                FButton {
                    anchors.right: parent.right
                    // The plate reaches into the card's padding, so the × lines
                    // up with the age.
                    anchors.rightMargin: -4
                    anchors.verticalCenter: parent.verticalCenter
                    implicitWidth: 24
                    implicitHeight: 24
                    visible: root.hovered
                    onClicked: m => {
                        if (m.button === Qt.LeftButton)
                            root.notification?.dismiss();
                    }
                    // The wheel still scrolls the list over it.
                    onWheel: e => {
                        e.accepted = false;
                    }

                    FIcon {
                        anchors.centerIn: parent
                        name: "dismiss"
                        size: 16
                    }
                }
            }

            // ── What it says, and its picture ──────────────────────────────────
            Item {
                width: parent.width
                height: Math.max(texts.implicitHeight, root.hasPicture ? picture.height : 0)
                visible: root.hasText || root.hasPicture

                Column {
                    id: texts

                    width: parent.width - (root.hasPicture ? picture.width + 12 : 0)
                    visible: root.hasText
                    spacing: 2

                    Row {
                        width: parent.width
                        visible: root.summary !== "" || root.glyph !== ""
                        spacing: 6

                        Icon {
                            id: glyphIcon

                            visible: root.glyph !== ""
                            height: summaryMetrics.height
                            text: root.glyph
                            font.pixelSize: 14
                        }

                        Label {
                            id: summaryText

                            width: parent.width - (root.glyph !== "" ? glyphIcon.width + parent.spacing : 0)
                            text: root.summary
                            wrapMode: Text.Wrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                        }
                    }

                    Label {
                        width: parent.width
                        visible: root.bodyText !== ""
                        text: root.bodyText
                        // Plain text only, though the server takes markup: see
                        // plainText().
                        textFormat: Text.PlainText
                        wrapMode: Text.Wrap
                        maximumLineCount: 4
                        elide: Text.ElideRight
                        font.pixelSize: 13
                        color: root.secondary
                    }
                }

                ClippingRectangle {
                    id: picture

                    anchors.right: parent.right
                    width: 48
                    height: 48
                    radius: F.controlRadius
                    visible: root.hasPicture
                    color: Theme.withAlpha(Theme.text, F.fill.card)

                    Image {
                        id: pictureImage

                        anchors.fill: parent
                        source: root.imageSource
                        sourceSize: Qt.size(96, 96)
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                    }
                }
            }

            // ── Its actions, side by side ──────────────────────────────────────
            Row {
                id: actions

                width: parent.width
                visible: root.buttons.length > 0
                topPadding: 4
                spacing: 8

                Repeater {
                    model: root.buttons

                    delegate: FButton {
                        id: actionButton

                        required property var modelData

                        width: Math.floor((actions.width - actions.spacing * (root.buttons.length - 1)) / Math.max(1, root.buttons.length))
                        implicitHeight: 28
                        // The plate always up: a button to press, not a hover
                        // target.
                        checked: true
                        onClicked: m => {
                            if (m.button === Qt.LeftButton)
                                root.invoke(actionButton.modelData);
                        }
                        onWheel: e => {
                            e.accepted = false;
                        }

                        Label {
                            anchors.centerIn: parent
                            width: parent.width - 16
                            horizontalAlignment: Text.AlignHCenter
                            text: actionButton.modelData?.text ?? ""
                            elide: Text.ElideRight
                            font.pixelSize: 12
                        }
                    }
                }
            }
        }
    }
}
