import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Networking
import Quickshell.Services.UPower
import qs.common
import qs.desktop as Desk
import qs.services
import qs.widgets
import qs.widgets.cookie

// One lock screen in one of nine looks. This file holds the keys, password
// and actions (with LockContext) and draws onmeds and spyms (after end-4's
// "ii" and "waffle"); the others only draw, in their own files:
// aluminium, tahoe, pacman, eclipse, cypher, terminal, tvroom.
// Never a picture of the unlocked screen. Typing shows on every monitor.
// Restart and power off need the password; sleep doesn't. Media controls
// work locked; the glance card (LockExtras) sits top right.
Item {
    id: root

    required property LockContext context
    // test lock: seconds until it lets go
    property int testLeft: 0
    // shown for arranging (LockArrange): drag clock and bar, no password input
    property bool arranging: false
    property string style: "onmeds"
    // snapshot path (Prefs.lockSnapshot), or ""
    property string snapshot: ""
    property var snapScreen: null
    readonly property bool overSnapshot: snapshot !== ""

    readonly property bool onmeds: style === "onmeds"
    // looks with the sign-in always shown; others wake on a key or click
    readonly property bool alwaysIn: style === "onmeds" || style === "tahoe" || style === "eclipse" || style === "cypher" || style === "terminal" || style === "tvroom"
    property bool signin: alwaysIn
    // for looks in their own files: hidden field has the keyboard
    readonly property bool typing: input.activeFocus
    readonly property string user: Quickshell.env("USER") || "you"
    property date now: new Date()
    property string layout: ""
    readonly property bool wifi: Networking.devices.values.some(d => d.type === DeviceType.Wifi && d.connected)
    readonly property var battery: UPower.displayDevice

    function wake() {
        signin = true;
        input.forceActiveFocus();
        back.restart();
    }

    function focusInput() {
        input.forceActiveFocus();
    }

    onStyleChanged: signin = alwaysIn

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: root.now = new Date()
    }

    // back to the clock after a while untouched
    Timer {
        id: back
        interval: 30000
        running: !root.alwaysIn && root.signin && root.context.text === "" && !root.context.busy
        onTriggered: root.signin = false
    }

    // keyboard layout ("US")
    Process {
        id: kb
        command: ["hyprctl", "-j", "devices"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const k = JSON.parse(text).keyboards.find(k => k.main) ?? JSON.parse(text).keyboards[0];
                    const m = /\(([^)]+)\)/.exec(k?.active_keymap ?? "");
                    root.layout = (m ? m[1] : (k?.active_keymap ?? "").slice(0, 2)).toUpperCase();
                } catch (e) {}
            }
        }
    }

    Component.onCompleted: {
        kb.running = true;
        if (!arranging)
            input.forceActiveFocus();
    }

    // ── Background ──
    Rectangle {
        anchors.fill: parent
        color: Theme.surfaceContainerLowest
    }

    Image {
        id: wallpaper

        // this screen's part of the snapshot (quarter size, layout positions)
        readonly property var scr: root.snapScreen

        anchors.fill: parent
        source: root.overSnapshot ? "file://" + root.snapshot : Wallpapers.thumb(Wallpapers.current)
        sourceSize.width: 1920
        sourceClipRect: root.overSnapshot && scr ? Qt.rect(scr.x * 0.25, scr.y * 0.25, scr.width * 0.25, scr.height * 0.25) : Qt.rect(0, 0, 0, 0)
        cache: !root.overSnapshot
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        visible: false
    }

    MultiEffect {
        anchors.fill: parent
        source: wallpaper
        blurEnabled: true
        blurMax: 64
        // blur per look; a snapshot is always fully blurred (unreadable)
        blur: root.overSnapshot ? 1
            : root.style === "aluminium" ? (root.signin ? 0.5 : 0)
            : root.style === "tahoe" || root.style === "pacman" ? 0
            : root.style === "cypher" ? 0.3
            : root.signin ? 1 : 0
        brightness: root.overSnapshot ? (root.style === "pacman" ? -0.45 : -0.18)
            : root.style === "pacman" ? -0.45
            : root.style === "tahoe" ? -0.08
            : root.style === "cypher" ? -0.3
            : root.style === "eclipse" ? 0
            : root.signin ? -0.2 : -0.06
        saturation: root.style === "pacman" ? -1 : root.style === "cypher" ? -0.4 : root.onmeds ? -0.05 : 0
        scale: root.signin && (root.onmeds || root.style === "spyms") ? 1.1 : 1
        opacity: wallpaper.status === Image.Ready ? 1 : 0

        Behavior on blur {
            NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic }
        }
        Behavior on scale {
            NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic }
        }
        Behavior on brightness {
            NumberAnimation { duration: Theme.slow }
        }
        Behavior on opacity {
            NumberAnimation { duration: Theme.slow }
        }
    }

    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, root.style === "eclipse" || root.style === "cypher" ? 0 : root.onmeds ? 0.22 : root.style === "tahoe" ? 0.1 : root.signin ? 0.3 : 0.18)
        Behavior on color {
            ColorAnimation { duration: Theme.slow }
        }
    }

    // desktop widgets set to show here (not clickable; using-only kinds skipped)
    Item {
        id: lockWidgets

        readonly property var list: root.snapScreen ? Desk.WidgetStore.list(root.snapScreen.name).filter(w => (w.show ?? "desktop") !== "desktop" && !["terminal", "shortcut", "folder", "controls"].includes(w.type)) : []

        anchors.fill: parent
        enabled: false

        Repeater {
            model: lockWidgets.list

            Desk.WidgetFace {
                required property var modelData

                x: Math.round(Math.max(0, Math.min(lockWidgets.width - width, modelData.x * lockWidgets.width)))
                y: Math.round(Math.max(0, Math.min(lockWidgets.height - height, modelData.y * lockWidgets.height)))
                width: modelData.w
                height: modelData.h
                config: modelData
            }
        }
    }

    // pointer wakes spyms and refocuses the password
    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        onPressed: root.wake()
        onPositionChanged: input.forceActiveFocus()
    }

    // keys land here; off the surface so a middle click can't paste a password
    TextInput {
        id: input

        x: -10
        y: -10
        width: 1
        height: 1
        opacity: 0
        echoMode: TextInput.Password
        focus: !root.arranging
        enabled: !root.context.busy && !root.arranging
        onTextChanged: if (text !== root.context.text) root.context.text = text

        Connections {
            target: root.context
            function onTextChanged() {
                if (input.text !== root.context.text)
                    input.text = root.context.text;
            }
        }

        Keys.onPressed: event => {
            // no pasting into the password
            if (event.matches(StandardKey.Paste) || (event.key === Qt.Key_Insert && (event.modifiers & (Qt.ShiftModifier | Qt.ControlModifier)))) {
                event.accepted = true;
                return;
            }
            if (!root.signin) {
                // first key shows the sign-in and counts as typed
                root.wake();
            }
            back.restart();
            // Caps Lock guessed from letter case vs Shift
            if (/^[a-zA-Z]$/.test(event.text)) {
                const shift = event.modifiers & Qt.ShiftModifier;
                root.context.capsLock = (event.text === event.text.toUpperCase()) !== !!shift;
            }
            if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                root.context.tryUnlock();
                event.accepted = true;
            } else if (event.key === Qt.Key_Escape) {
                if (root.context.text !== "")
                    root.context.text = "";
                else if (root.context.action !== "unlock")
                    root.context.choose(root.context.action);
                else if (!root.alwaysIn)
                    root.signin = false;
                event.accepted = true;
            }
        }
    }

    // status line: what happened, or Caps Lock
    readonly property string note: context.message || (context.capsLock ? "Caps Lock is on" : "")
    readonly property bool noteIsError: context.messageIsError || (!context.message && context.capsLock)

    // ══ onmeds (end-4 "ii") ══
    Item {
        anchors.fill: parent
        visible: root.onmeds

        // top, centred (Settings), or where arranged (Prefs.lockLayout.clock)
        Column {
            id: clockCol

            readonly property var at: Prefs.lockLayout?.clock ?? null

            x: at ? Math.round(at[0] * parent.width - width / 2) : Math.round((parent.width - width) / 2)
            y: at ? Math.round(at[1] * parent.height - height / 2) : Prefs.lockClockMiddle ? Math.round((parent.height - height) / 2) - 30 : parent.height * 0.27
            spacing: 4

            // big time or cookie clock
            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: Prefs.lockClock !== "cookie"
                text: Qt.formatTime(root.now, "hh:mm")
                font.pixelSize: 160
                font.weight: Font.Bold
                color: Theme.withAlpha(Theme.text, 0.95)
            }

            E4CookieClock {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: Prefs.lockClock === "cookie"
                width: 260
                height: 260
                date: root.now
            }

            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Qt.formatDate(root.now, "dddd, d MMMM")
                font.pixelSize: 22
                font.weight: Font.Medium
                color: Theme.withAlpha(Theme.text, 0.85)
            }

            // quote (Settings > Display > Widgets)
            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: Prefs.clockQuoteOn && Prefs.clockQuote !== ""
                text: Prefs.clockQuote
                font.pixelSize: 16
                font.weight: Font.Normal
                font.italic: true
                color: Theme.withAlpha(Theme.text, 0.7)
            }

            // "Locked", your own words, or nothing
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: Prefs.lockLine
                topPadding: 14
                spacing: 8

                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "\u{F033E}"
                    font.pixelSize: 15
                    color: Theme.withAlpha(Theme.text, 0.75)
                }

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Prefs.lockLineText || "Locked"
                    font.pixelSize: 15
                    font.weight: Font.Medium
                    color: Theme.withAlpha(Theme.text, 0.75)
                }
            }
        }

        LockMedia {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: bar.top
            anchors.bottomMargin: 52
            onUsed: input.forceActiveFocus()
        }

        Label {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: bar.top
            anchors.bottomMargin: 14
            text: root.note
            visible: text !== ""
            font.pixelSize: 13
            font.weight: Font.DemiBold
            color: root.noteIsError ? Theme.error : Theme.text
        }

        // bottom bar: three islands, or where arranged (Prefs.lockLayout.bar)
        Row {
            id: bar

            readonly property var at: Prefs.lockLayout?.bar ?? null

            x: at ? Math.round(at[0] * parent.width - width / 2) : Math.round((parent.width - width) / 2)
            y: at ? Math.round(at[1] * parent.height - height / 2) : parent.height - height - 28
            spacing: 10

            // who, and the layout
            Rectangle {
                height: 56
                width: who.implicitWidth + 32
                radius: height / 2
                color: Theme.withAlpha(Theme.surfaceContainer, 0.88)
                border.width: 1
                border.color: Theme.islandBorder

                Row {
                    id: who
                    anchors.centerIn: parent
                    spacing: 10

                    Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "\u{F0004}"
                        font.pixelSize: 18
                        color: Theme.textMuted
                    }

                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.user
                        font.pixelSize: 14
                        font.weight: Font.DemiBold
                        color: Theme.text
                    }

                    Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: root.layout !== ""
                        leftPadding: 6
                        text: "\u{F030C}"
                        font.pixelSize: 18
                        color: Theme.textMuted
                    }

                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: root.layout !== ""
                        text: root.layout
                        font.pixelSize: 13
                        color: Theme.textMuted
                    }
                }
            }

            // password: one shape per character
            Rectangle {
                id: field

                // a list model changed one item per key, so existing shapes don't re-pop
                function syncTyped() {
                    const n = Math.min(root.context.text.length, 24);
                    while (typed.count < n)
                        typed.append({ c: 0 });
                    while (typed.count > n)
                        typed.remove(typed.count - 1);
                }

                height: 56
                width: 360

                Component.onCompleted: syncTyped()

                ListModel {
                    id: typed
                }

                Connections {
                    target: root.context
                    function onTextChanged() {
                        field.syncTyped();
                    }
                }
                radius: height / 2
                color: Theme.withAlpha(Theme.surfaceContainer, 0.88)
                border.width: 1.5
                border.color: root.noteIsError && root.context.message ? Theme.error : input.activeFocus ? Theme.withAlpha(Theme.primary, 0.6) : Theme.islandBorder

                transform: Translate { id: shake }
                SequentialAnimation {
                    id: shakeAnim
                    NumberAnimation { target: shake; property: "x"; to: -12; duration: 50 }
                    NumberAnimation { target: shake; property: "x"; to: 12; duration: 70 }
                    NumberAnimation { target: shake; property: "x"; to: -8; duration: 60 }
                    NumberAnimation { target: shake; property: "x"; to: 0; duration: 50 }
                }
                Connections {
                    target: root.context
                    function onFailed() {
                        shakeAnim.restart();
                    }
                }

                Row {
                    anchors.left: parent.left
                    anchors.leftMargin: 24
                    anchors.right: go.left
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4
                    clip: true

                    Repeater {
                        model: typed

                        PasswordShape {
                            id: shape

                            required property int index

                            anchors.verticalCenter: parent.verticalCenter
                            kind: index
                            scale: 0

                            Component.onCompleted: scale = 1
                            Behavior on scale {
                                NumberAnimation { duration: 160; easing.type: Easing.OutBack }
                            }
                        }
                    }
                }

                Label {
                    anchors.left: parent.left
                    anchors.leftMargin: 24
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.context.text === ""
                    text: root.context.busy ? "Checking…" : "Enter password"
                    font.pixelSize: 14
                    font.weight: Font.Normal
                    color: Theme.withAlpha(Theme.textMuted, 0.8)
                }

                // unlock, or the chosen restart/power off
                Rectangle {
                    id: go
                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    width: 42
                    height: 42
                    radius: 21
                    color: root.context.action !== "unlock" ? Theme.error : Theme.primary
                    opacity: root.context.busy ? 0.5 : 1

                    Icon {
                        anchors.centerIn: parent
                        text: root.context.action === "poweroff" ? "\u{F0425}" : root.context.action === "reboot" ? "\u{F0709}" : "\u{F0054}"
                        font.pixelSize: 20
                        color: root.context.action !== "unlock" ? Theme.errorContent : Theme.primaryContent
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.context.tryUnlock()
                    }
                }
            }

            // battery, sleep, restart, power off
            Rectangle {
                height: 56
                width: power.implicitWidth + 24
                radius: height / 2
                color: Theme.withAlpha(Theme.surfaceContainer, 0.88)
                border.width: 1
                border.color: Theme.islandBorder

                Row {
                    id: power
                    anchors.centerIn: parent
                    spacing: 4

                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: root.battery?.isPresent ?? false
                        rightPadding: 8
                        leftPadding: 6
                        spacing: 6

                        Icon {
                            anchors.verticalCenter: parent.verticalCenter
                            text: UPower.onBattery ? "\u{F0079}" : "\u{F0084}"
                            font.pixelSize: 18
                            color: UPower.onBattery && (root.battery?.percentage ?? 1) < 0.15 ? Theme.error : Theme.textMuted
                        }

                        Label {
                            anchors.verticalCenter: parent.verticalCenter
                            text: Math.round((root.battery?.percentage ?? 0) * 100) + "%"
                            font.pixelSize: 13
                            color: Theme.textMuted
                        }
                    }

                    Repeater {
                        model: [["sleep", "\u{F0904}", "Sleep (press twice)"], ["reboot", "\u{F0709}", "Restart (asks for the password)"], ["poweroff", "\u{F0425}", "Power off (asks for the password)"]]

                        Rectangle {
                            id: pbtn

                            required property var modelData
                            readonly property bool chosen: root.context.action === modelData[0] || (modelData[0] === "sleep" && root.context.sleepArmed)

                            anchors.verticalCenter: parent.verticalCenter
                            width: 40
                            height: 40
                            radius: 20
                            color: chosen ? Theme.error : pArea.containsMouse ? Theme.tileFillHigh : "transparent"

                            Icon {
                                anchors.centerIn: parent
                                text: pbtn.modelData[1]
                                font.pixelSize: 18
                                color: pbtn.chosen ? Theme.errorContent : Theme.text
                            }

                            MouseArea {
                                id: pArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (pbtn.modelData[0] === "sleep")
                                        root.context.suspend();
                                    else
                                        root.context.choose(pbtn.modelData[0]);
                                    input.forceActiveFocus();
                                }
                            }
                        }
                    }
                }
            }
        }

        // arranging: frames round clock and bar, dropped where let go
        Repeater {
            model: root.arranging ? [{ key: "clock", item: clockCol, label: "The clock" }, { key: "bar", item: bar, label: "The password bar" }] : []

            Rectangle {
                id: handle

                required property var modelData
                property real dx: 0
                property real dy: 0

                x: modelData.item.x - 14 + dx
                y: modelData.item.y - 14 + dy
                width: modelData.item.width + 28
                height: modelData.item.height + 28
                radius: 20
                color: Theme.withAlpha(Theme.primary, grab.pressed ? 0.2 : 0.08)
                border.width: 2
                border.color: Theme.primary

                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.top
                    anchors.bottomMargin: 6
                    width: tagLabel.implicitWidth + 20
                    height: 26
                    radius: 13
                    color: Theme.primary

                    Label {
                        id: tagLabel
                        anchors.centerIn: parent
                        text: handle.modelData.label + ": drag it"
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        color: Theme.primaryContent
                    }
                }

                MouseArea {
                    id: grab

                    property point from

                    anchors.fill: parent
                    cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                    onPressed: m => from = mapToItem(null, m.x, m.y)
                    onPositionChanged: m => {
                        if (!pressed)
                            return;
                        const p = mapToItem(null, m.x, m.y);
                        handle.dx = p.x - from.x;
                        handle.dy = p.y - from.y;
                    }
                    onReleased: {
                        const it = handle.modelData.item;
                        const cx = Math.max(0.05, Math.min(0.95, (it.x + it.width / 2 + handle.dx) / root.width));
                        const cy = Math.max(0.05, Math.min(0.95, (it.y + it.height / 2 + handle.dy) / root.height));
                        const next = Object.assign({}, Prefs.lockLayout ?? {});
                        next[handle.modelData.key] = [Math.round(cx * 1000) / 1000, Math.round(cy * 1000) / 1000];
                        Prefs.lockLayout = next;
                        handle.dx = 0;
                        handle.dy = 0;
                    }
                }
            }
        }
    }

    // ══ spyms (end-4 "waffle") ══
    Item {
        anchors.fill: parent
        visible: root.style === "spyms"

        // at rest: time and date high up; Wi-Fi and battery in the corner
        Item {
            id: rest

            width: parent.width
            height: parent.height
            y: root.signin ? -height * 0.12 : 0
            opacity: root.signin ? 0 : 1
            visible: opacity > 0

            Behavior on y {
                NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
            }
            Behavior on opacity {
                NumberAnimation { duration: Theme.normal }
            }

            Column {
                anchors.horizontalCenter: parent.horizontalCenter
                y: Prefs.lockClockMiddle ? Math.round((parent.height - height) / 2) : parent.height * 0.1
                spacing: -4

                Label {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Qt.formatTime(root.now, "h:mm")
                    font.pixelSize: 128
                    font.weight: Font.DemiBold
                    color: "white"
                }

                Label {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Qt.formatDate(root.now, "dddd, MMMM d")
                    font.pixelSize: 24
                    font.weight: Font.Medium
                    color: "white"
                }
            }
        }

        // signing in: avatar, name, password
        Column {
            anchors.centerIn: parent
            spacing: 16
            opacity: root.signin ? 1 : 0
            visible: opacity > 0
            scale: root.signin ? 1 : 0.96

            Behavior on opacity {
                NumberAnimation { duration: Theme.normal }
            }
            Behavior on scale {
                NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
            }

            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 150
                height: 150
                radius: 75
                color: Qt.rgba(1, 1, 1, 0.18)
                clip: true

                Label {
                    anchors.centerIn: parent
                    visible: face.status !== Image.Ready
                    text: root.user.charAt(0).toUpperCase()
                    font.pixelSize: 64
                    font.weight: Font.Medium
                    color: "white"
                }

                Image {
                    id: face
                    anchors.fill: parent
                    source: "file://" + Paths.home + "/.face"
                    sourceSize.width: 300
                    fillMode: Image.PreserveAspectCrop
                    visible: status === Image.Ready
                }
            }

            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.user
                font.pixelSize: 28
                font.weight: Font.DemiBold
                color: "white"
            }

            // square-ish box with an underline
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 300
                height: 38
                radius: 5
                color: Qt.rgba(1, 1, 1, input.activeFocus ? 0.16 : 0.1)
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, 0.22)
                clip: true

                transform: Translate { id: shake2 }
                SequentialAnimation {
                    id: shakeAnim2
                    NumberAnimation { target: shake2; property: "x"; to: -10; duration: 50 }
                    NumberAnimation { target: shake2; property: "x"; to: 10; duration: 70 }
                    NumberAnimation { target: shake2; property: "x"; to: 0; duration: 60 }
                }
                Connections {
                    target: root.context
                    function onFailed() {
                        shakeAnim2.restart();
                    }
                }

                Rectangle {
                    anchors.bottom: parent.bottom
                    width: parent.width
                    height: 2
                    color: root.context.action !== "unlock" ? Theme.error : Theme.primary
                    visible: input.activeFocus
                }

                Label {
                    anchors.left: parent.left
                    anchors.leftMargin: 12
                    anchors.right: arrow.left
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.context.text === "" ? (root.context.busy ? "Checking…" : root.context.action === "poweroff" ? "Password to shut down" : root.context.action === "reboot" ? "Password to restart" : "Password") : "•".repeat(Math.min(root.context.text.length, 28))
                    elide: Text.ElideRight
                    font.pixelSize: 14
                    color: root.context.text === "" ? Qt.rgba(1, 1, 1, 0.6) : "white"
                }

                Rectangle {
                    id: arrow
                    anchors.right: parent.right
                    anchors.rightMargin: 4
                    anchors.verticalCenter: parent.verticalCenter
                    width: 30
                    height: 30
                    radius: 4
                    color: arrowArea.containsMouse ? Qt.rgba(1, 1, 1, 0.18) : "transparent"

                    Icon {
                        anchors.centerIn: parent
                        text: root.context.action === "poweroff" ? "\u{F0425}" : root.context.action === "reboot" ? "\u{F0709}" : "\u{F0054}"
                        font.pixelSize: 16
                        color: "white"
                    }

                    MouseArea {
                        id: arrowArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.context.tryUnlock()
                    }
                }
            }

            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 360
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: root.note
                visible: text !== ""
                font.pixelSize: 13
                color: root.noteIsError ? "#ffb4ab" : "white"
            }
        }

        // bottom left: what's playing
        LockMedia {
            anchors.left: parent.left
            anchors.bottom: parent.bottom
            anchors.leftMargin: 30
            anchors.bottomMargin: 22
            onUsed: input.forceActiveFocus()
        }

        // bottom right: Wi-Fi and battery, or sleep/restart/power off when signing in
        Row {
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.rightMargin: 30
            anchors.bottomMargin: 22
            spacing: 6

            Icon {
                anchors.verticalCenter: parent.verticalCenter
                visible: !root.signin
                text: root.wifi ? "\u{F05A9}" : "\u{F05AA}"
                font.pixelSize: 20
                color: "white"
            }

            Row {
                anchors.verticalCenter: parent.verticalCenter
                visible: root.battery?.isPresent ?? false
                spacing: 4
                leftPadding: 8
                rightPadding: 4

                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    text: UPower.onBattery ? "\u{F0079}" : "\u{F0084}"
                    font.pixelSize: 20
                    color: "white"
                }

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.signin
                    text: Math.round((root.battery?.percentage ?? 0) * 100) + "%"
                    font.pixelSize: 13
                    color: "white"
                }
            }

            Repeater {
                model: root.signin ? [["sleep", "\u{F0904}"], ["reboot", "\u{F0709}"], ["poweroff", "\u{F0425}"]] : []

                Rectangle {
                    id: wbtn

                    required property var modelData
                    readonly property bool chosen: root.context.action === modelData[0] || (modelData[0] === "sleep" && root.context.sleepArmed)

                    anchors.verticalCenter: parent.verticalCenter
                    width: 40
                    height: 40
                    radius: 6
                    color: chosen ? Theme.error : wArea.containsMouse ? Qt.rgba(1, 1, 1, 0.16) : "transparent"

                    Icon {
                        anchors.centerIn: parent
                        text: wbtn.modelData[1]
                        font.pixelSize: 20
                        color: wbtn.chosen ? Theme.errorContent : "white"
                    }

                    MouseArea {
                        id: wArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (wbtn.modelData[0] === "sleep")
                                root.context.suspend();
                            else
                                root.context.choose(wbtn.modelData[0]);
                            root.wake();
                        }
                    }
                }
            }
        }
    }

    // ══ Looks in their own files ══
    LockAluminium {
        anchors.fill: parent
        visible: root.style === "aluminium"
        surface: root
    }

    LockTahoe {
        anchors.fill: parent
        visible: root.style === "tahoe"
        surface: root
    }

    LockPacman {
        anchors.fill: parent
        visible: root.style === "pacman"
        surface: root
    }

    LockEclipse {
        anchors.fill: parent
        visible: root.style === "eclipse"
        surface: root
    }

    LockCyber {
        anchors.fill: parent
        visible: root.style === "cypher"
        surface: root
    }

    LockTerminal {
        anchors.fill: parent
        visible: root.style === "terminal"
        surface: root
    }

    LockTvRoom {
        anchors.fill: parent
        visible: root.style === "tvroom"
        surface: root
    }

    // glance card, top right (Prefs.lockGlance)
    LockExtras {
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.rightMargin: 30
        // under pacman's status words
        anchors.topMargin: root.style === "pacman" ? 64 : 30
        // not on cypher (it has its own)
        visible: Prefs.lockGlance && root.style !== "cypher" && root.style !== "terminal" && (Weather.ready || Battery.present || showNotifs)
    }

    // OSD in the look's style
    LockOsd {
        anchors.fill: parent
        // eclipse, terminal and tvroom use onmeds' pill
        style: ["eclipse", "terminal", "tvroom"].includes(root.style) ? "onmeds" : root.style
    }

    // ── Test lock banner ──
    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: 24
        visible: root.testLeft > 0
        width: testLabel.implicitWidth + 28
        height: 34
        radius: 17
        color: Theme.secondaryContainer

        Label {
            id: testLabel
            anchors.centerIn: parent
            text: "Test lock, unlocks by itself in " + root.testLeft + " s"
            font.pixelSize: 13
            font.weight: Font.DemiBold
            color: Theme.secondaryContainerContent
        }
    }

    // one typed character as a shape (after end-4's field): clover, triangle,
    // circle, burst, diamond, pill, pentagon by `kind`
    component PasswordShape: Canvas {
        id: shape

        property int kind: 0
        // solid, faded as a whole (no overlap showing)
        property color color: Theme.text

        width: 18
        height: 18
        opacity: 0.82

        onColorChanged: requestPaint()
        onKindChanged: requestPaint()

        onPaint: {
            const ctx = getContext("2d");
            const r = Math.min(width, height) / 2;
            ctx.reset();
            ctx.translate(width / 2, height / 2);
            ctx.fillStyle = shape.color;
            ctx.strokeStyle = shape.color;
            ctx.lineJoin = "round";

            // n-gon rounded by a thick round-joined edge
            const polygon = (n, turn, size) => {
                ctx.beginPath();
                for (let i = 0; i < n; i++) {
                    const a = turn + i * 2 * Math.PI / n;
                    const x = Math.sin(a) * size, y = -Math.cos(a) * size;
                    if (i === 0)
                        ctx.moveTo(x, y);
                    else
                        ctx.lineTo(x, y);
                }
                ctx.closePath();
                ctx.lineWidth = r * 0.35;
                ctx.stroke();
                ctx.fill();
            };

            switch (shape.kind % 7) {
            case 0:
                for (const [x, y] of [[0, -0.42], [0.42, 0], [0, 0.42], [-0.42, 0]]) {
                    ctx.beginPath();
                    ctx.arc(x * r, y * r, r * 0.56, 0, 2 * Math.PI);
                    ctx.fill();
                }
                break;
            case 1:
                ctx.translate(0, r * 0.12);
                polygon(3, 0, r * 0.82);
                break;
            case 2:
                ctx.beginPath();
                ctx.arc(0, 0, r * 0.95, 0, 2 * Math.PI);
                ctx.fill();
                break;
            case 3:
                // ten-point sun
                ctx.beginPath();
                for (let i = 0; i <= 120; i++) {
                    const a = i * 2 * Math.PI / 120;
                    const rr = r * (0.84 + 0.14 * Math.cos(10 * a));
                    const x = Math.sin(a) * rr, y = -Math.cos(a) * rr;
                    if (i === 0)
                        ctx.moveTo(x, y);
                    else
                        ctx.lineTo(x, y);
                }
                ctx.closePath();
                ctx.fill();
                break;
            case 4:
                polygon(4, 0, r * 0.8);
                break;
            case 5:
                ctx.beginPath();
                ctx.moveTo(-r * 0.55, -r * 0.5);
                ctx.lineTo(r * 0.55, -r * 0.5);
                ctx.arc(r * 0.55, 0, r * 0.5, -Math.PI / 2, Math.PI / 2);
                ctx.lineTo(-r * 0.55, r * 0.5);
                ctx.arc(-r * 0.55, 0, r * 0.5, Math.PI / 2, 3 * Math.PI / 2);
                ctx.closePath();
                ctx.fill();
                break;
            default:
                polygon(5, 0, r * 0.8);
            }
        }
    }
}
