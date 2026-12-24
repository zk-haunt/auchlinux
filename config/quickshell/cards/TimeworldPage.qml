import QtQuick
import Quickshell
import qs.common
import qs.services
import qs.widgets

// Planner's Timeworld tab (after Samsung Clock): local time big, then each
// city with time, offset, day and sun/moon. + searches places and zones
// (Enter adds the first); bin removes, pin sets the clocks to it, handle
// drags. The slider plans a call across the day in quarter hours (< > change
// day); click the time to go back to now.
Item {
    id: root

    property bool adding: false
    // dragged city: index, target, offset px (-1 none)
    property int dragFrom: -1
    property int dragTo: -1
    property real dragDy: 0
    // a row and the gap after it
    readonly property real step: 64 + list.spacing
    readonly property string timeFormat: Prefs.clock24h ? "HH:mm" : "h:mm " + Prefs.ampm
    // seconds per Settings, not while planning (rows never show them)
    readonly property bool seconds: Prefs.clockSecondsWorld && !planning
    readonly property string clockFormat: (Prefs.clock24h ? "HH:mm" : "h:mm") + (seconds ? ":ss" : "") + (Prefs.clock24h ? "" : " " + Prefs.ampm)
    // search results (max 60), debounced
    property var matches: []

    function look() {
        matches = adding ? Timeworld.search(find.text) : [];
    }

    Timer {
        id: lookSoon
        interval: 120
        onTriggered: root.look()
    }

    // the places just read (the search's first opening): look again
    Connections {
        target: Timeworld
        function onPlacesChanged() {
            root.look();
        }
        function onCitiesChanged() {
            root.look();
        }
    }

    implicitHeight: planning ? 438 : 400

    Component.onCompleted: Timeworld.refresh()

    SystemClock {
        id: clock
        precision: Prefs.clockSecondsWorld ? SystemClock.Seconds : SystemClock.Minutes
    }

    // ── Planning a call: a time of the day here (-1: now, live) ───────────
    property int pick: -1
    // days from today (< >)
    property int dayShift: 0
    readonly property int nowMinutes: clock.date.getHours() * 60 + clock.date.getMinutes()
    readonly property real nowStamp: clock.date.getTime()
    readonly property int minutes: pick < 0 ? nowMinutes : pick
    readonly property date at: pick < 0 && dayShift === 0 ? clock.date
        : new Date(clock.date.getFullYear(), clock.date.getMonth(), clock.date.getDate() + dayShift, Math.floor(minutes / 60), minutes % 60)
    readonly property bool planning: pick >= 0 || dayShift !== 0
    // how far that is from now: "in 3 h 15 m", "2 h ago"
    function inText() {
        const m = Math.round((at.getTime() - clock.date.getTime()) / 60000);
        if (m === 0)
            return "now";
        const a = Math.abs(m), d = Math.floor(a / 1440), h = Math.floor(a % 1440 / 60), r = a % 60;
        const t = [d ? d + " d" : "", h ? h + " h" : "", !d && r ? r + " m" : ""].filter(x => x).join(" ");
        return m > 0 ? "in " + t : t + " ago";
    }

    // Today/Tomorrow/Yesterday; the day's name while planning
    function dayWord(wall) {
        if (!wall)
            return "";
        if (planning)
            return Qt.formatDate(wall, "dddd");
        const a = new Date(wall.getFullYear(), wall.getMonth(), wall.getDate());
        const b = new Date(clock.date.getFullYear(), clock.date.getMonth(), clock.date.getDate());
        return a > b ? "Tomorrow" : a < b ? "Yesterday" : "Today";
    }

    // minutes ahead of here -> "5 h 30 m ahead"
    function diffText(minutes) {
        if (minutes === 0)
            return "Same time as here";
        const a = Math.abs(minutes), h = Math.floor(a / 60), m = a % 60;
        return [h ? h + " h" : "", m ? m + " m" : ""].filter(s => s).join(" ") + (minutes > 0 ? " ahead" : " behind");
    }

    function startAdding() {
        Timeworld.loadAll();
        find.text = "";
        matches = [];
        adding = true;
        find.forceActiveFocus();
    }

    function addCity(c) {
        if (c)
            Timeworld.add(c);
        adding = false;
    }

    // ── The time here ─────────────────────────────────────────────────────
    Column {
        id: here

        width: parent.width
        spacing: 2

        Label {
            id: hereTime
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatDateTime(root.at, root.clockFormat)
            font.pixelSize: 46
            font.weight: Font.Normal
            color: root.planning ? Theme.primary : Theme.text

            // a click while planning: back to now
            MouseArea {
                anchors.fill: parent
                enabled: root.planning
                cursorShape: root.planning ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: {
                    root.pick = -1;
                    root.dayShift = 0;
                }
            }
        }

        Label {
            id: hereDate
            anchors.horizontalCenter: parent.horizontalCenter
            text: (Timeworld.localZone ? Timeworld.cityOf(Timeworld.localZone) + " · " : "") + Qt.formatDateTime(root.at, "dddd d MMMM")
                + (root.planning ? "  ·  " + root.inText() : "")
            font.pixelSize: 14
            color: root.planning ? Theme.primary : Theme.textMuted
        }

        // while planning: copy everyone's time, a reminder ten minutes before
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: root.planning
            height: visible ? 30 : 0
            spacing: 8

            Repeater {
                model: [
                    { id: "copy", glyph: "\u{F018F}", text: root.copied ? "Copied" : "Copy the times" },
                    { id: "remind", glyph: "\u{F009F}", text: Reminders.has(root.at.getTime()) ? "Reminder set" : root.at.getTime() <= root.nowStamp ? "Already gone" : "Remind me 10 min before" }
                ]

                Rectangle {
                    id: act

                    required property var modelData

                    anchors.verticalCenter: parent.verticalCenter
                    width: actRow.implicitWidth + 22
                    height: 28
                    radius: Theme.cr(14)
                    color: actArea.containsMouse ? Theme.tileFillHigh : Theme.tileFill
                    border.width: Theme.tileEdge
                    border.color: Theme.tileEdgeColor

                    Row {
                        id: actRow
                        anchors.centerIn: parent
                        spacing: 6
                        Icon {
                            anchors.verticalCenter: parent.verticalCenter
                            text: act.modelData.glyph
                            font.pixelSize: 14
                            color: Theme.primary
                        }
                        Label {
                            anchors.verticalCenter: parent.verticalCenter
                            text: act.modelData.text
                            font.pixelSize: 12
                        }
                    }
                    MouseArea {
                        id: actArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (act.modelData.id === "copy")
                                root.copyTimes();
                            else if (!Reminders.has(root.at.getTime()) && root.at.getTime() > root.nowStamp)
                                Reminders.add(root.at.getTime(), "Call", Timeworld.cities.slice(0, 4).map(c => {
                                    const w = Timeworld.wallTime(c.zone, root.at.getTime());
                                    return c.name + " " + (w ? Qt.formatDateTime(w, root.timeFormat) : "?");
                                }).join(" · "));
                        }
                    }
                }
            }
        }

        // < day before, the day in quarter hours, day after >
        Item {
            width: parent.width
            height: 44

            RoundButton {
                id: prevDay
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                glyph: "\u{F0141}"
                onClicked: root.dayShift = Math.max(-30, root.dayShift - 1)
            }

            Slider {
                anchors.left: prevDay.right
                anchors.leftMargin: 6
                anchors.right: nextDay.left
                anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                icon: "\u{F0954}"
                value: root.minutes / 1440
                wheelAdjusts: false
                valueText: Qt.formatDateTime(root.at, root.timeFormat)
                onMoved: v => root.pick = Math.max(0, Math.min(1425, Math.round(v * 96) * 15))
            }

            RoundButton {
                id: nextDay
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                glyph: "\u{F0142}"
                onClicked: root.dayShift = Math.min(30, root.dayShift + 1)
            }
        }
    }

    // every place's time then, a line each, for a chat
    function copyTimes() {
        const here = (Timeworld.localZone ? Timeworld.cityOf(Timeworld.localZone) : "Here") + "  " + Qt.formatDateTime(root.at, "ddd " + root.timeFormat);
        const lines = [here].concat(Timeworld.cities.map(c => {
            const w = Timeworld.wallTime(c.zone, root.at.getTime());
            return c.name + "  " + (w ? Qt.formatDateTime(w, "ddd " + root.timeFormat) : "?");
        }));
        Quickshell.execDetached(["wl-copy", "--", lines.join("\n")]);
        copied = true;
        copiedTimer.restart();
    }
    property bool copied: false
    Timer {
        id: copiedTimer
        interval: 2000
        onTriggered: root.copied = false
    }

    // ── The cities ────────────────────────────────────────────────────────
    ListView {
        id: list

        visible: !root.adding
        anchors.top: here.bottom
        anchors.topMargin: 14
        anchors.bottom: parent.bottom
        width: parent.width
        clip: true
        spacing: 6
        model: Timeworld.cities
        // the list holds still while a city is dragged
        interactive: root.dragFrom < 0

        delegate: Rectangle {
            id: city

            required property var modelData
            required property int index
            readonly property bool dragged: root.dragFrom === index
            // others shift a step between the old and new spot
            readonly property real shift: root.dragFrom < 0 || dragged ? 0
                : root.dragFrom < root.dragTo && index > root.dragFrom && index <= root.dragTo ? -root.step
                : root.dragFrom > root.dragTo && index < root.dragFrom && index >= root.dragTo ? root.step : 0
            readonly property var wall: Timeworld.wallTime(modelData.zone, root.at.getTime())
            readonly property int diff: (Timeworld.offsets[modelData.zone] ?? 0) - (Timeworld.offsets[""] ?? 0)
            readonly property bool day: wall ? wall.getHours() >= 6 && wall.getHours() < 18 : true
            // work hours (9 to 6), early or evening (7 to 9, 6 to 10), or night
            readonly property string part: !wall ? "" : wall.getHours() >= 9 && wall.getHours() < 18 ? "work"
                : (wall.getHours() >= 7 && wall.getHours() < 9) || (wall.getHours() >= 18 && wall.getHours() < 22) ? "edge" : "night"
            readonly property bool onClock: Prefs.clockZone === modelData.zone && Timeworld.onClock(modelData)

            width: list.width
            height: 64
            radius: Theme.r(14)
            color: cityHover.hovered || dragged ? Theme.tileFillHigh : Theme.tileFill
            z: dragged ? 2 : 1
            border.width: dragged ? 1 : 0
            border.color: Theme.primary
            transform: Translate {
                y: city.dragged ? root.dragDy : city.shift

                Behavior on y {
                    enabled: !city.dragged
                    NumberAnimation { duration: Theme.fast; easing.type: Easing.OutCubic }
                }
            }

            // over the row or one of its buttons
            HoverHandler {
                id: cityHover
            }

            // the handle: drag it up or down
            Item {
                id: handle

                width: 30
                height: parent.height

                Icon {
                    anchors.centerIn: parent
                    anchors.horizontalCenterOffset: 3
                    text: "\u{F01DD}"
                    font.pixelSize: 18
                    color: handleArea.containsMouse || city.dragged ? Theme.text : Theme.textMuted
                    opacity: cityHover.hovered || city.dragged ? 1 : 0.45
                }

                MouseArea {
                    id: handleArea

                    property real startY: 0

                    anchors.fill: parent
                    hoverEnabled: true
                    preventStealing: true
                    cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                    onPressed: mouse => {
                        startY = mapToItem(list.contentItem, mouse.x, mouse.y).y;
                        root.dragFrom = city.index;
                        root.dragTo = city.index;
                        root.dragDy = 0;
                    }
                    onPositionChanged: mouse => {
                        if (!pressed)
                            return;
                        const y = mapToItem(list.contentItem, mouse.x, mouse.y).y;
                        // kept within the list
                        const top = -city.index * root.step, bottom = (list.count - 1 - city.index) * root.step;
                        root.dragDy = Math.max(top, Math.min(bottom, y - startY));
                        root.dragTo = Math.max(0, Math.min(list.count - 1, city.index + Math.round(root.dragDy / root.step)));
                        root.edge = mapToItem(list, mouse.x, mouse.y).y;
                    }
                    onReleased: root.drop()
                    onCanceled: root.drop()
                }
            }

            Column {
                x: handle.width + 6
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - x - 16 - cityRight.width
                spacing: 2

                Label {
                    width: parent.width
                    text: city.modelData.name
                    font.pixelSize: 15
                    elide: Text.ElideRight
                }

                Row {
                    width: parent.width
                    spacing: 6

                    // green: work hours; amber: early or evening; grey: night
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 7
                        height: 7
                        radius: Theme.cr(3.5)
                        color: city.part === "work" ? Theme.success : city.part === "edge" ? "#E0A030" : Theme.withAlpha(Theme.text, 0.3)
                    }
                    Label {
                        width: parent.width - 13
                        text: [city.part === "work" ? "work hours" : city.part === "edge" ? (city.wall.getHours() < 12 ? "early" : "evening") : city.part === "night" ? "night" : "",
                            root.dayWord(city.wall), root.diffText(city.diff), city.onClock ? "on the clocks" : ""].filter(s => s).join(" · ")
                        font.pixelSize: Theme.smallSize
                        color: Theme.textMuted
                        elide: Text.ElideRight
                    }
                }
            }

            Row {
                id: cityRight

                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                spacing: 12

                RoundButton {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: cityHover.hovered || city.onClock
                    glyph: "\u{F0403}"
                    lit: city.onClock
                    onClicked: Timeworld.showOnClock(city.modelData)
                }

                RoundButton {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: cityHover.hovered
                    glyph: "\u{F0A7A}"
                    onClicked: Timeworld.remove(city.modelData)
                }

                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    text: city.day ? "\u{F0599}" : "\u{F0594}"
                    font.pixelSize: 16
                    color: city.day ? Theme.primary : Theme.textMuted
                }

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    text: city.wall ? Qt.formatDateTime(city.wall, root.timeFormat) : "--:--"
                    font.pixelSize: 26
                    font.weight: Font.Normal
                }
            }
        }

        Label {
            anchors.centerIn: parent
            visible: list.count === 0
            text: "No cities yet: + adds one"
            color: Theme.textMuted
        }

        SmoothWheel {
            flickable: list
        }
    }

    // A drag let go: the city goes where it was dropped.
    function drop() {
        const from = dragFrom, to = dragTo;
        dragFrom = -1;
        dragTo = -1;
        dragDy = 0;
        edge = -1;
        if (from >= 0 && to >= 0)
            Timeworld.move(from, to);
    }

    // dragging to an edge scrolls (`edge`: pointer pos, -1 none)
    property real edge: -1

    Timer {
        interval: 16
        repeat: true
        running: root.dragFrom >= 0 && root.edge >= 0 && (root.edge < 40 || root.edge > list.height - 40)
        onTriggered: {
            const by = root.edge < 40 ? -8 : 8;
            const next = Math.max(0, Math.min(list.contentHeight - list.height, list.contentY + by));
            const moved = next - list.contentY;
            if (moved === 0)
                return;
            list.contentY = next;
            // the city stays under the pointer
            const i = root.dragFrom;
            root.dragDy = Math.max(-i * root.step, Math.min((list.count - 1 - i) * root.step, root.dragDy + moved));
            root.dragTo = Math.max(0, Math.min(list.count - 1, i + Math.round(root.dragDy / root.step)));
        }
    }

    // ── Adding a city ─────────────────────────────────────────────────────
    Item {
        visible: root.adding
        anchors.top: here.bottom
        anchors.topMargin: 14
        anchors.bottom: parent.bottom
        width: parent.width

        Rectangle {
            id: findBox

            width: parent.width
            height: 44
            radius: Theme.cr(height / 2)
            color: Theme.tileFillHigh
            border.width: 1
            border.color: Theme.primary

            Icon {
                id: findGlyph
                x: 16
                anchors.verticalCenter: parent.verticalCenter
                text: "\u{F0349}"
                font.pixelSize: 16
                color: Theme.textMuted
            }

            TextInput {
                id: find

                anchors.left: findGlyph.right
                anchors.leftMargin: 10
                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                font.family: Theme.font
                font.pixelSize: 14
                color: Theme.text
                clip: true
                onTextChanged: lookSoon.restart()
                // Enter before the search caught up: it looks now
                Keys.onReturnPressed: {
                    root.look();
                    root.addCity(root.matches[0]);
                }
                Keys.onEnterPressed: {
                    root.look();
                    root.addCity(root.matches[0]);
                }
                Keys.onEscapePressed: root.adding = false
            }

            Label {
                anchors.left: find.left
                anchors.verticalCenter: parent.verticalCenter
                visible: find.text === ""
                text: "A city, a town or a region, then Enter"
                color: Theme.textMuted
            }
        }

        ListView {
            id: found

            anchors.top: findBox.bottom
            anchors.topMargin: 8
            anchors.bottom: parent.bottom
            width: parent.width
            clip: true
            model: root.matches

            delegate: Rectangle {
                id: zone

                required property var modelData
                required property int index

                width: found.width
                height: 40
                radius: Theme.r(12)
                color: zoneArea.containsMouse || zone.index === 0 && find.text !== "" ? Theme.tileFill : "transparent"

                Row {
                    x: 14
                    width: parent.width - 28
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 10

                    Label {
                        id: placeName
                        text: zone.modelData.name
                    }

                    Label {
                        width: parent.width - placeName.width - 10
                        text: zone.modelData.detail
                        elide: Text.ElideRight
                        color: Theme.textMuted
                    }
                }

                MouseArea {
                    id: zoneArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.addCity(zone.modelData)
                }
            }

            SmoothWheel {
                flickable: found
            }
        }
    }

    // + at the top right, by the time here; an x while adding, back
    Rectangle {
        id: addButton

        anchors.right: parent.right
        // centred on the time and the date under it (not the slider)
        y: here.y + (hereDate.y + hereDate.height - height) / 2
        width: 44
        height: 44
        radius: Theme.r(14)
        color: root.adding ? (addArea.containsMouse ? Theme.tileFillHigh : Theme.tileFill) : addArea.containsMouse ? Qt.lighter(Theme.primaryContainer, 1.12) : Theme.primaryContainer
        border.width: Theme.tileEdge
        border.color: Theme.tileEdgeColor

        Icon {
            anchors.centerIn: parent
            text: root.adding ? "\u{F0156}" : "\u{F0415}"
            font.pixelSize: 20
            color: root.adding ? Theme.text : Theme.primaryContainerContent
        }

        MouseArea {
            id: addArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                if (root.adding)
                    root.adding = false;
                else
                    root.startAdding();
            }
        }
    }

    // a small round button on a city: on the clocks (lit while it is), remove
    component RoundButton: Rectangle {
        id: btn

        property string glyph
        property bool lit: false
        signal clicked

        width: 28
        height: 28
        radius: Theme.cr(14)
        color: lit ? Theme.primaryContainer : btnArea.containsMouse ? Theme.tileFillHigh : "transparent"

        Icon {
            anchors.centerIn: parent
            text: btn.glyph
            font.pixelSize: 15
            color: btn.lit ? Theme.primaryContainerContent : Theme.text
        }

        MouseArea {
            id: btnArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: btn.clicked()
        }
    }
}
