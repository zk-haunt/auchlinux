import QtQuick
import Quickshell
import qs.common
import qs.services
import qs.widgets

// The timer card: tabs Timer (scroll a segment to set), Stopwatch, Pomodoro
// (25/5, every 4th break 15) and Alarms. The clock is TimerState.
Column {
    id: root

    readonly property bool open: Bus.card === "timer"
    property string tab: TimerState.pomoRunning ? "pomodoro" : TimerState.watchRunning ? "stopwatch" : "timer"
    // opened on a tab (Bus.cardPage)
    readonly property string askedTab: open ? Bus.cardPage : ""
    onAskedTabChanged: {
        if (["timer", "stopwatch", "pomodoro", "alarms"].includes(askedTab))
            tab = askedTab;
    }
    Component.onCompleted: {
        if (["timer", "stopwatch", "pomodoro", "alarms"].includes(askedTab))
            tab = askedTab;
    }
    // the segment being scrolled: 0 h, 1 min, 2 s
    property int segment: 1
    readonly property bool editing: tab === "timer" && !TimerState.timerRunning && TimerState.timerLeft === TimerState.timerSet

    function parts(ms) {
        const t = Math.ceil(ms / 1000);
        return [Math.floor(t / 3600), Math.floor(t % 3600 / 60), t % 60];
    }

    function nudge(which, by) {
        const p = parts(TimerState.timerSet);
        p[which] = Math.max(0, Math.min(which === 0 ? 99 : 59, p[which] + by));
        TimerState.setTimer(((p[0] * 60 + p[1]) * 60 + p[2]) * 1000);
    }

    spacing: 16

    // ── Tabs ──────────────────────────────────────────────────────────────
    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 6

        Repeater {
            model: [["timer", "Timer"], ["stopwatch", "Stopwatch"], ["pomodoro", "Pomodoro"], ["alarms", "Alarms"]]

            Choice {
                required property var modelData
                text: modelData[1]
                selected: root.tab === modelData[0]
                onClicked: root.tab = modelData[0]
            }
        }
    }

    // ── Pomodoro: which phase, which round ────────────────────────────────
    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        visible: root.tab === "pomodoro"
        spacing: 8

        Label {
            anchors.horizontalCenter: parent.horizontalCenter
            text: TimerState.phase === "focus" ? "Focus · " + TimerState.round + " of " + TimerState.roundsPerLong : TimerState.phaseName(TimerState.phase)
            font.pixelSize: 13
            font.weight: Font.DemiBold
            color: TimerState.phase === "focus" ? Theme.primary : Theme.tertiary
        }

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 6

            Repeater {
                model: TimerState.roundsPerLong

                Rectangle {
                    required property int index
                    // done focuses lit, the current half-lit
                    readonly property bool done: index + 1 < TimerState.round || (index + 1 === TimerState.round && TimerState.phase !== "focus")
                    readonly property bool current: index + 1 === TimerState.round && TimerState.phase === "focus"
                    width: 8
                    height: 8
                    radius: Theme.cr(4)
                    color: done ? Theme.primary : current ? Theme.withAlpha(Theme.primary, 0.45) : Theme.tileFillHigh
                    border.width: Theme.tileEdge
                    border.color: Theme.tileEdgeColor
                }
            }
        }

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 6

            Choice {
                text: "Quiet"
                icon: "\u{F075F}"
                selected: !Prefs.focusNoise
                onClicked: Prefs.focusNoise = false
            }

            Repeater {
                model: TimerState.noiseKinds

                Choice {
                    required property var modelData
                    text: modelData.short ?? modelData.label
                    icon: modelData.icon
                    selected: Prefs.focusNoise && Prefs.focusNoiseKind === modelData.value
                    onClicked: {
                        Prefs.focusNoiseKind = modelData.value;
                        Prefs.focusNoise = true;
                    }
                }
            }
        }
    }

    // ── The time, large ───────────────────────────────────────────────────
    Rectangle {
        visible: root.tab !== "alarms"
        anchors.horizontalCenter: parent.horizontalCenter
        width: segments.implicitWidth + 24
        height: segments.implicitHeight + 24
        radius: Theme.cr(24)
        color: Theme.tileFill
        border.width: Theme.tileEdge
        border.color: Theme.tileEdgeColor

        Row {
            id: segments

            readonly property var values: root.tab === "timer" ? root.parts(TimerState.timerRemaining)
                : root.tab === "stopwatch" ? root.parts(Math.floor(TimerState.watchElapsed / 1000) * 1000)
                : root.parts(TimerState.pomoRemaining)
            readonly property int first: root.tab === "pomodoro" ? 1 : 0

            anchors.centerIn: parent
            spacing: 6

            Repeater {
                model: 3

                Row {
                    id: seg

                    required property int index
                    readonly property bool lit: root.editing && root.segment === index

                    visible: index >= segments.first
                    spacing: 6

                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: seg.index > segments.first
                        text: ":"
                        font.pixelSize: 26
                        font.weight: Font.Bold
                        color: Theme.textMuted
                    }

                    Rectangle {
                        width: 72
                        height: 64
                        radius: Theme.cr(16)
                        color: seg.lit ? Theme.primary : Theme.tileFillHigh
                        border.width: Theme.tileEdge
                        border.color: Theme.tileEdgeColor

                        Behavior on color {
                            ColorAnimation { duration: Theme.fast }
                        }

                        Label {
                            anchors.centerIn: parent
                            text: TimerState.pad(segments.values[seg.index] ?? 0)
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 30
                            font.weight: Font.Bold
                            color: seg.lit ? Theme.primaryContent : Theme.text
                        }

                        MouseArea {
                            anchors.fill: parent
                            enabled: root.editing
                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: root.segment = seg.index
                            onWheel: w => {
                                root.segment = seg.index;
                                root.nudge(seg.index, w.angleDelta.y > 0 ? 1 : -1);
                            }
                        }
                    }
                }
            }
        }
    }

    Item {
        visible: root.tab !== "alarms"
        width: parent.width
        height: 14

        Rectangle {
            anchors.centerIn: parent
            visible: (root.tab === "timer" && !root.editing) || root.tab === "pomodoro"
            width: parent.width * 0.7
            height: 4
            radius: Theme.cr(2)
            color: Theme.tileFillHigh
            border.width: Theme.tileEdge
            border.color: Theme.tileEdgeColor

            Rectangle {
                height: parent.height
                radius: Theme.cr(2)
                color: root.tab === "pomodoro" && TimerState.phase !== "focus" ? Theme.tertiary : Theme.primary
                width: {
                    const total = root.tab === "timer" ? TimerState.timerSet : TimerState.phaseLength;
                    const left = root.tab === "timer" ? TimerState.timerRemaining : TimerState.pomoRemaining;
                    return total > 0 ? parent.width * (1 - left / total) : 0;
                }
            }
        }

        Label {
            anchors.centerIn: parent
            visible: root.editing
            text: "click a part, scroll to set it"
            font.pixelSize: 11
            color: Theme.textMuted
        }
    }

    // ── Buttons ───────────────────────────────────────────────────────────
    Row {
        visible: root.tab !== "alarms"
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 10

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: 46
            height: 46
            radius: Theme.cr(15)
            color: resetArea.containsMouse ? Theme.tileFillHigh : Theme.tileFill
            border.width: Theme.tileEdge
            border.color: Theme.tileEdgeColor

            Icon {
                anchors.centerIn: parent
                text: "\u{F099B}"
                font.pixelSize: 18
                color: Theme.text
            }

            MouseArea {
                id: resetArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.tab === "timer" ? TimerState.resetTimer() : root.tab === "stopwatch" ? TimerState.resetWatch() : TimerState.resetPomo()
            }
        }

        Rectangle {
            readonly property bool running: root.tab === "timer" ? TimerState.timerRunning : root.tab === "stopwatch" ? TimerState.watchRunning : TimerState.pomoRunning

            anchors.verticalCenter: parent.verticalCenter
            width: 64
            height: 64
            radius: Theme.cr(20)
            color: Theme.primary
            scale: playArea.pressed ? 0.95 : 1

            Behavior on scale {
                NumberAnimation { duration: Theme.fast }
            }

            Icon {
                anchors.centerIn: parent
                text: parent.running ? "\u{F03E4}" : "\u{F040A}"
                font.pixelSize: 26
                color: Theme.primaryContent
            }

            MouseArea {
                id: playArea
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.tab === "timer" ? TimerState.toggleTimer() : root.tab === "stopwatch" ? TimerState.toggleWatch() : TimerState.togglePomo()
            }
        }

        // lap (stopwatch) or skip (pomodoro)
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.tab !== "timer"
            width: 46
            height: 46
            radius: Theme.cr(15)
            opacity: root.tab === "stopwatch" && !TimerState.watchRunning ? 0.4 : 1
            color: extraArea.containsMouse ? Theme.tileFillHigh : Theme.tileFill
            border.width: Theme.tileEdge
            border.color: Theme.tileEdgeColor

            Icon {
                anchors.centerIn: parent
                text: root.tab === "stopwatch" ? "\u{F023B}" : "\u{F04AD}"
                font.pixelSize: 18
                color: Theme.text
            }

            MouseArea {
                id: extraArea
                anchors.fill: parent
                hoverEnabled: true
                enabled: root.tab === "pomodoro" || TimerState.watchRunning
                cursorShape: Qt.PointingHandCursor
                onClicked: root.tab === "stopwatch" ? TimerState.lap() : TimerState.nextPhase(TimerState.pomoRunning)
            }
        }
    }

    // ── Alarms ────────────────────────────────────────────────────────────
    AlarmsPane {
        visible: root.tab === "alarms"
    }

    // ── Lengths ───────────────────────────────────────────────────────────
    Flow {
        width: parent.width
        visible: root.tab === "timer" || root.tab === "pomodoro"
        spacing: 6

        Repeater {
            model: root.tab === "timer"
                ? [["1 min", 1], ["5 min", 5], ["10 min", 10], ["15 min", 15], ["25 min", 25], ["1 h", 60]]
                : [["25 / 5", 25, 5, 15], ["50 / 10", 50, 10, 20], ["15 / 3", 15, 3, 10]]

            Choice {
                required property var modelData
                text: modelData[0]
                selected: root.tab === "timer" ? TimerState.timerSet === modelData[1] * 60000
                    : TimerState.focusMin === modelData[1] && TimerState.breakMin === modelData[2]
                onClicked: {
                    if (root.tab === "timer")
                        TimerState.setTimer(modelData[1] * 60000);
                    else
                        TimerState.setPomoLengths(modelData[1], modelData[2], modelData[3]);
                }
            }
        }
    }

    // ── Focus mode ────────────────────────────────────────────────────────
    Row {
        visible: root.tab === "pomodoro"
        spacing: 10

        Choice {
            anchors.verticalCenter: parent.verticalCenter
            text: "Silent while focusing"
            selected: Prefs.focusSilent
            onClicked: Prefs.focusSilent = !Prefs.focusSilent
        }

        Label {
            anchors.verticalCenter: parent.verticalCenter
            visible: TimerState.silencedByFocus
            text: "Notifications are silent until the break"
            font.pixelSize: 11
            font.weight: Font.Normal
            color: Theme.textMuted
        }
    }

    // ── Laps ──────────────────────────────────────────────────────────────
    Column {
        width: parent.width
        visible: root.tab === "stopwatch" && TimerState.laps.length > 0
        spacing: 4

        Repeater {
            model: TimerState.laps.slice(0, 5)

            Item {
                required property var modelData
                required property int index
                readonly property int number: TimerState.laps.length - index
                readonly property int split: modelData - (TimerState.laps[index + 1] ?? 0)

                width: parent.width
                height: 20

                Label {
                    anchors.left: parent.left
                    anchors.leftMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Lap " + parent.number
                    font.pixelSize: 12
                    color: Theme.textMuted
                }

                Label {
                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    text: TimerState.elapsed(parent.modelData) + "   +" + TimerState.elapsed(parent.split)
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 12
                    color: Theme.text
                }
            }
        }
    }

    // The Alarms tab: alarms by next ring, each with a switch; a click edits
    // (time, weekdays, label, skip next).
    component AlarmsPane: Column {
        id: root

        // being edited: an id, "new", or ""
        property string editing: ""
        property int h: 7
        property int m: 0
        property var days: []
        property string label: ""

        function edit(a) {
            if (!a) {
                const d = new Date(Date.now() + 3600000);
                h = d.getHours();
                m = 0;
                days = [];
                label = "";
                editing = "new";
                return;
            }
            h = a.h;
            m = a.m;
            days = (a.days ?? []).slice();
            label = a.label ?? "";
            editing = a.id;
        }

        function done() {
            if (editing === "new")
                Alarms.add(h, m, days, label);
            else
                Alarms.change(editing, { h: h, m: m, days: days, label: label, on: true });
            editing = "";
        }

        function two(n) {
            return String(n).padStart(2, "0");
        }

        width: parent.width
        spacing: 10

        // ── The list ──────────────────────────────────────────────────────────
        Column {
            width: parent.width
            spacing: 6
            visible: root.editing === ""

            Repeater {
                model: Alarms.sorted

                Rectangle {
                    id: row

                    required property var modelData

                    width: parent.width
                    height: 64
                    radius: Theme.cr(18)
                    color: rowArea.containsMouse ? Theme.tileFillHigh : Theme.tileFill
                    border.width: Theme.tileEdge
                    border.color: Theme.tileEdgeColor
                    opacity: modelData.on ? 1 : 0.55

                    MouseArea {
                        id: rowArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.edit(row.modelData)
                    }

                    Column {
                        anchors.left: parent.left
                        anchors.leftMargin: 16
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 1

                        Label {
                            text: root.two(row.modelData.h) + ":" + root.two(row.modelData.m)
                            font.pixelSize: 24
                            font.weight: Font.DemiBold
                            font.features: { "tnum": 1 }
                        }

                        Label {
                            text: [row.modelData.label, Alarms.daysText(row.modelData.days), Alarms.nextText(row.modelData)].filter(x => x).join("  ·  ")
                                + (row.modelData.skip ? "  ·  skips the next one" : "")
                            textFormat: Text.PlainText
                            font.pixelSize: 11
                            color: Theme.textMuted
                            elide: Text.ElideRight
                            width: row.width - 110
                        }
                    }

                    Rectangle {
                        anchors.right: parent.right
                        anchors.rightMargin: 16
                        anchors.verticalCenter: parent.verticalCenter
                        width: 44
                        height: 24
                        radius: Theme.cr(12)
                        color: row.modelData.on ? Theme.primary : Theme.tileFillHigh
                        border.width: Theme.tileEdge
                        border.color: Theme.tileEdgeColor

                        Rectangle {
                            x: row.modelData.on ? parent.width - width - 3 : 3
                            anchors.verticalCenter: parent.verticalCenter
                            width: 18
                            height: 18
                            radius: Theme.cr(9)
                            color: row.modelData.on ? Theme.primaryContent : Theme.textMuted

                            Behavior on x {
                                NumberAnimation { duration: Theme.fast }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            anchors.margins: -6
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Alarms.change(row.modelData.id, { on: !row.modelData.on, skip: "" })
                        }
                    }
                }
            }

            Label {
                visible: Alarms.list.length === 0
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                topPadding: 12
                bottomPadding: 6
                text: "No alarms yet"
                color: Theme.textMuted
            }

            Choice {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "+ Add an alarm"
                onClicked: root.edit(null)
            }

            Label {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: "They ring while the laptop is awake (one due while it slept rings when it wakes, within the hour)."
                font.pixelSize: 10
                color: Theme.textMuted
            }
        }

        // ── The editor ────────────────────────────────────────────────────────
        Column {
            width: parent.width
            spacing: 12
            visible: root.editing !== ""

            // scroll a part, or click and type
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 6

                Repeater {
                    model: 2

                    Rectangle {
                        id: part

                        required property int index
                        readonly property int value: index === 0 ? root.h : root.m

                        width: 92
                        height: 76
                        radius: Theme.cr(20)
                        color: partInput.activeFocus ? Theme.withAlpha(Theme.primary, 0.18) : Theme.tileFill
                        border.width: Theme.tileEdge
                        border.color: Theme.tileEdgeColor

                        TextInput {
                            id: partInput
                            anchors.fill: parent
                            horizontalAlignment: TextInput.AlignHCenter
                            verticalAlignment: TextInput.AlignVCenter
                            text: root.two(part.value)
                            font.family: Theme.font
                            font.pixelSize: 40
                            font.weight: Font.DemiBold
                            font.features: { "tnum": 1 }
                            color: Theme.text
                            maximumLength: 2
                            validator: IntValidator { bottom: 0; top: part.index === 0 ? 23 : 59 }
                            selectByMouse: true
                            onEditingFinished: {
                                const v = parseInt(text);
                                if (!isNaN(v)) {
                                    if (part.index === 0)
                                        root.h = Math.min(23, v);
                                    else
                                        root.m = Math.min(59, v);
                                }
                                text = Qt.binding(() => root.two(part.value));
                            }
                        }

                        WheelHandler {
                            onWheel: e => {
                                const by = e.angleDelta.y > 0 ? 1 : -1;
                                if (part.index === 0)
                                    root.h = (root.h + by + 24) % 24;
                                else
                                    root.m = (root.m + by * 5 + 60) % 60;
                            }
                        }
                    }
                }
            }

            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "Scroll, or click and type  ·  minutes go by 5"
                font.pixelSize: 10
                color: Theme.textMuted
            }

            // weekdays (none: once)
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 5

                Repeater {
                    model: [[1, "M"], [2, "T"], [3, "W"], [4, "T"], [5, "F"], [6, "S"], [0, "S"]]

                    Rectangle {
                        id: dayDot

                        required property var modelData
                        readonly property bool on: root.days.includes(modelData[0])

                        width: 34
                        height: 34
                        radius: Theme.cr(17)
                        color: on ? Theme.primary : dayArea.containsMouse ? Theme.tileFillHigh : Theme.tileFill
                        border.width: Theme.tileEdge
                        border.color: Theme.tileEdgeColor

                        Label {
                            anchors.centerIn: parent
                            text: dayDot.modelData[1]
                            font.weight: Font.DemiBold
                            color: dayDot.on ? Theme.primaryContent : Theme.text
                        }

                        MouseArea {
                            id: dayArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.days = dayDot.on ? root.days.filter(d => d !== dayDot.modelData[0]) : root.days.concat([dayDot.modelData[0]])
                        }
                    }
                }
            }

            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Alarms.daysText(root.days)
                font.pixelSize: 11
                color: Theme.textMuted
            }

            Rectangle {
                width: parent.width
                height: 38
                radius: Theme.cr(19)
                color: Theme.tileFill
                border.width: Theme.tileEdge
                border.color: Theme.tileEdgeColor

                TextInput {
                    id: labelInput
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16
                    verticalAlignment: TextInput.AlignVCenter
                    text: root.label
                    onTextChanged: root.label = text
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: 13
                    maximumLength: 60

                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: !labelInput.text
                        text: "Label (Wake up, Meds, Call home…)"
                        color: Theme.textMuted
                    }
                }
            }

            Flow {
                width: parent.width
                spacing: 6

                Choice {
                    text: "Save"
                    selected: true
                    onClicked: root.done()
                }

                Choice {
                    text: "Cancel"
                    onClicked: root.editing = ""
                }

                Choice {
                    visible: root.editing !== "new" && root.days.length > 0
                    readonly property var alarm: Alarms.list.find(a => a.id === root.editing)
                    text: alarm?.skip ? "Don't skip" : "Skip the next one"
                    onClicked: {
                        const a = alarm;
                        if (!a)
                            return;
                        if (a.skip) {
                            Alarms.change(a.id, { skip: "" });
                        } else {
                            const n = Alarms.next(Object.assign({}, a, { skip: "" }));
                            if (n)
                                Alarms.change(a.id, { skip: Alarms.day(n) });
                        }
                    }
                }

                Choice {
                    visible: root.editing !== "new"
                    text: "Delete"
                    onClicked: {
                        Alarms.remove(root.editing);
                        root.editing = "";
                    }
                }
            }
        }
    }
}
