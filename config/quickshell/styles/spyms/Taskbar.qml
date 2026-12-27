import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.SystemTray
import Quickshell.Wayland
import qs.bar as BarParts
import qs.capture
import qs.common
import qs.services
import qs.widgets
import "fluent.js" as F
import Quickshell.Widgets
import QtQuick.Effects

// The spyms taskbar, one per monitor, 48 px:
//   [weather]   Start · search · task view · apps…   ⌨ ● ^ [Wi-Fi 🔊 🔋] [time]
// Weather opens the tools hub, Start the Start menu, task view the overview
// (Super+Tab); the tray chevron, the status button (Action Centre) and the
// clock (notifications) open theirs. A chip shows passthrough or recording.
// Hiding (Prefs.taskbarAutoHide; Appearance or right-click): no room kept, a
// thin line at the edge; the pointer at the bottom brings it up.
PanelWindow {
    id: root

    required property ShellScreen modelData

    readonly property bool autoHide: Prefs.taskbarAutoHide
    // menus open from the taskbar (an app's, its own): it stays up with any
    property int menusOpen: 0
    // Start, search, a flyout open on this screen: it stays up with them
    readonly property bool cardHere: Bus.card !== "" && Bus.cardScreen === modelData.name
    readonly property bool shown: !autoHide || hover.hovered || linger.running || cardHere || menusOpen > 0

    screen: modelData
    visible: Bus.barVisible
    anchors {
        left: true
        right: true
        bottom: true
    }
    implicitHeight: F.taskbarHeight
    // Hidden: no room kept. The mode switches (not the zone), and only once the
    // surface is up (a mode set at creation didn't take after a style switch), so
    // it starts Normal and turns Ignore a moment later.
    property bool surfaced: false
    Timer {
        interval: 150
        running: true
        onTriggered: root.surfaced = true
    }
    exclusionMode: autoHide && surfaced ? ExclusionMode.Ignore : ExclusionMode.Normal
    exclusiveZone: F.taskbarHeight
    color: "transparent"
    mask: Region {
        item: hitZone
    }
    WlrLayershell.namespace: "auch-taskbar"
    WlrLayershell.layer: WlrLayer.Top

    // A button closes its flyout when it's open on this screen, whatever page
    // it turned to (Wi-Fi's page, say, from the Wi-Fi tile), as Windows does;
    // otherwise it opens it here, on the page the button is for.
    function toggle(name) {
        if (Bus.card !== "" && Bus.card === Style.route(name).card && Bus.cardScreen === root.modelData.name) {
            Bus.card = "";
            return;
        }
        Bus.show(name);
        // Opening records the focused monitor; the taskbar clicked wins.
        Bus.cardScreen = root.modelData.name;
    }

    // ── Hiding ─────────────────────────────────────────────────────────────
    // What takes the pointer: all of it, or while it's hidden a strip along
    // the bottom edge.
    Item {
        id: hitZone

        width: parent.width
        y: root.shown ? 0 : root.height - 3
        height: root.height - y
    }

    HoverHandler {
        id: hover
    }

    // A moment's grace after the pointer leaves, before it goes.
    Timer {
        id: linger
        interval: Prefs.autoHideAfter || 600
    }

    Connections {
        target: hover
        function onHoveredChanged() {
            if (!hover.hovered)
                linger.restart();
        }
    }

    // the thin line Windows leaves at the edge while it's hidden
    Rectangle {
        anchors.bottom: parent.bottom
        width: parent.width
        height: 2
        opacity: root.autoHide && !root.shown ? 1 : 0
        color: Theme.withAlpha(Theme.text, 0.3)

        Behavior on opacity {
            NumberAnimation { duration: 150 }
        }
    }

    // The taskbar itself: below the screen while it's hidden.
    Item {
        id: slide

        width: parent.width
        height: parent.height
        y: root.shown ? 0 : root.height

        Behavior on y {
            NumberAnimation {
                duration: root.shown ? 200 : 250
                easing.type: root.shown ? Easing.OutCubic : Easing.InCubic
            }
        }

        // the taskbar's own right-click, on its empty part: hiding, and its
        // settings (an app's right-click is the app's own menu)
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.RightButton
            onClicked: m => {
                taskbarMenu.at = m.x;
                taskbarMenu.open = !taskbarMenu.open;
            }
        }

        TaskbarMenu {
            id: taskbarMenu

            anchorItem: slide
            onOpenChanged: root.menusOpen += open ? 1 : -1
        }

        Rectangle {
            anchors.fill: parent
            color: Theme.withAlpha(Theme.surfaceContainerLowest, 0.97)

            Rectangle {
                width: parent.width
                height: 1
                color: Theme.withAlpha(Theme.text, F.fill.stroke)
            }
        }

        // ── Left: the weather ─────────────────────────────────────────────────
        FButton {
            id: weather

            anchors.left: parent.left
            anchors.leftMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            visible: Weather.ready && !Bus.minimal
            implicitWidth: weatherRow.implicitWidth + 20
            implicitHeight: F.plate
            checked: Bus.card === "hub" && Bus.cardScreen === root.modelData.name
            onClicked: root.toggle("hub")

            Row {
                id: weatherRow

                anchors.centerIn: parent
                spacing: 8

                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Weather.icon
                    font.pixelSize: 20
                    color: Theme.warning
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter

                    Label {
                        text: Weather.temp + Weather.unit
                        font.pixelSize: 12
                    }

                    Label {
                        text: Weather.condition
                        font.pixelSize: 11
                        color: Theme.withAlpha(Theme.text, F.fill.secondary)
                    }
                }
            }
        }

        // ── Middle: Start, search, task view, the apps ─────────────────────────
        Row {
            id: middle

            anchors.centerIn: parent
            height: parent.height

            FButton {
                implicitWidth: F.buttonWidth
                height: parent.height
                inset: 4
                checked: Bus.card === "start" && Bus.cardScreen === root.modelData.name
                onClicked: root.toggle("launcher")

                // The four-pane logo, as end-4's waffle shows it (Material Design
                // Icons' "microsoft-windows", already in the icon font), in the
                // wallpaper's accent.
                Icon {
                    anchors.centerIn: parent
                    text: "\u{F05B3}"
                    font.pixelSize: 22
                    color: Theme.primary
                }
            }

            FButton {
                implicitWidth: F.buttonWidth
                height: parent.height
                inset: 4
                onClicked: root.toggle("launcher")

                FIcon {
                    anchors.centerIn: parent
                    name: "search"
                    size: 20
                }
            }

            FButton {
                implicitWidth: F.buttonWidth
                height: parent.height
                inset: 4
                checked: Bus.card === "overview"
                onClicked: Bus.toggleCard("overview")

                FIcon {
                    anchors.centerIn: parent
                    name: "window_multiple"
                    size: 20
                }
            }

            Repeater {
                model: Tasks.apps

                delegate: TaskButton {
                    required property var modelData

                    app: modelData
                    height: middle.height
                    taskbar: root
                }
            }
        }

        // ── Right: indicators, tray, status, clock ─────────────────────────────
        Row {
            anchors.right: parent.right
            anchors.rightMargin: 4
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2

            // Passthrough (Super+Escape): a click turns the shortcuts back on.
            FButton {
                visible: Bus.submap === "passthrough"
                anchors.verticalCenter: parent.verticalCenter
                implicitWidth: passRow.implicitWidth + 16
                implicitHeight: F.plate
                onClicked: Hyprland.dispatch('hl.dsp.submap("reset")')

                Row {
                    id: passRow
                    anchors.centerIn: parent
                    spacing: 6

                    Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "\u{F030C}"
                        font.pixelSize: 16
                        color: Theme.tertiary
                    }

                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Keys to the app"
                        font.pixelSize: 12
                        color: Theme.tertiary
                    }
                }
            }

            // Your own items (Settings → Appearance).
            OwnItems {
                anchors.verticalCenter: parent.verticalCenter
                size: 12
                pillHeight: 28
                pillRadius: 6
            }

            // An app on the microphone, the camera or the screen.
            PrivacyIndicator {
                anchors.verticalCenter: parent.verticalCenter
                size: 14
                implicitHeight: 28
                radius: 6
            }

            // Recording: the time; a click stops it.
            FButton {
                visible: Recorder.recording
                anchors.verticalCenter: parent.verticalCenter
                implicitWidth: recRow.implicitWidth + 16
                implicitHeight: F.plate
                onClicked: Recorder.stop()

                Row {
                    id: recRow
                    anchors.centerIn: parent
                    spacing: 6

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 8
                        height: 8
                        radius: 4
                        color: Theme.error
                    }

                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Recorder.clock(Recorder.seconds)
                        font.pixelSize: 12
                    }
                }
            }

            // a phone plugged in or paired (Settings → Appearance → Phone in the tray),
            // beside the tray's chevron, as Phone Link's icon sits in Windows
            BarParts.PhoneTray {
                anchors.verticalCenter: parent.verticalCenter
                size: 32
                ink: Theme.text
            }

            // The tray's icons live behind the chevron, as in Windows 11.
            FButton {
                visible: SystemTray.items.values.length > 0
                anchors.verticalCenter: parent.verticalCenter
                implicitWidth: 32
                implicitHeight: F.plate
                checked: Bus.card === "tray" && Bus.cardScreen === root.modelData.name
                onClicked: root.toggle("tray")

                FIcon {
                    anchors.centerIn: parent
                    name: "chevron_up"
                    size: 16
                }
            }

            // Wi-Fi, sound and battery: the Action Centre. The wheel changes the
            // volume, as in Windows.
            FButton {
                anchors.verticalCenter: parent.verticalCenter
                implicitWidth: statusRow.implicitWidth + 20
                implicitHeight: F.plate
                checked: Bus.card === "quick" && Bus.cardScreen === root.modelData.name
                onClicked: root.toggle("controls")
                onWheel: e => Audio.setVolume(Audio.volume + (e.angleDelta.y > 0 ? 0.05 : -0.05))

                Row {
                    id: statusRow
                    anchors.centerIn: parent
                    spacing: 10

                    FIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        name: Toggles.airplane ? "airplane" : !Toggles.wifi ? "wifi_off" : "wifi_1"
                        size: 16
                    }

                    FIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        name: Audio.muted || Audio.volume === 0 ? "speaker_mute" : Audio.volume < 0.34 ? "speaker_0" : Audio.volume < 0.67 ? "speaker_1" : "speaker_2"
                        size: 16
                    }

                    FIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: Battery.present
                        name: Battery.charging ? "battery_charge" : "battery_" + Math.max(0, Math.min(10, Math.round(Battery.percent / 10)))
                        size: 16
                    }
                }
            }

            // The time and the date: the notifications and the calendar. The
            // count of notifications sits beside it, as Windows' bell does.
            FButton {
                anchors.verticalCenter: parent.verticalCenter
                implicitWidth: clockColumn.implicitWidth + (badge.visible ? badge.width + 8 : 0) + 24
                implicitHeight: F.plate
                checked: Bus.card === "notifycal" && Bus.cardScreen === root.modelData.name
                onClicked: root.toggle("notifications")

                SystemClock {
                    id: clock
                    precision: Prefs.clockSeconds ? SystemClock.Seconds : SystemClock.Minutes
                }

                Column {
                    id: clockColumn

                    anchors.verticalCenter: parent.verticalCenter
                    x: 12

                    Label {
                        anchors.right: parent.right
                        text: Qt.formatDateTime(Timeworld.shown(clock.date), (Prefs.clock24h ? "HH:mm" : "h:mm") + (Prefs.clockSeconds ? ":ss" : "") + (Prefs.clock24h ? "" : " " + Prefs.ampm))
                        font.pixelSize: 12
                    }

                    Label {
                        anchors.right: parent.right
                        text: Qt.formatDateTime(Timeworld.shown(clock.date), "dd/MM/yyyy")
                        font.pixelSize: 12
                    }
                }

                Rectangle {
                    id: badge

                    visible: Notifs.count > 0 || Notifs.dnd
                    anchors.verticalCenter: parent.verticalCenter
                    x: clockColumn.x + clockColumn.width + 8
                    width: Math.max(20, count.implicitWidth + 10)
                    height: 20
                    radius: 10
                    color: Notifs.dnd ? "transparent" : Theme.primary

                    Label {
                        id: count
                        anchors.centerIn: parent
                        visible: !Notifs.dnd
                        text: Notifs.count > 99 ? "99+" : String(Notifs.count)
                        font.pixelSize: 11
                        color: Theme.primaryContent
                    }

                    FIcon {
                        anchors.centerIn: parent
                        visible: Notifs.dnd
                        name: "alert_snooze"
                        size: 16
                    }
                }
            }
        }
    }

    // One taskbar app (Tasks.qml): icon on a 40 x 40 hover plate, a pill under it
    // while it has windows (long and accent when focused), a second plate behind
    // for several windows.
    //   click   open / bring forward / next window    middle   new window
    //   right   pin, new window, close (TaskMenu)
    component TaskButton: Item {
        id: root

        required property var app
        // The taskbar window, for the menu's focus grab.
        property var taskbar: null

        readonly property bool running: app.windows.length > 0

        implicitWidth: F.buttonWidth

        // Several windows: a second plate behind, offset up and right.
        Rectangle {
            visible: root.app.windows.length > 1 && (plate.hovered || root.app.active)
            x: (root.width - F.plate) / 2 + 3
            y: (root.height - F.plate) / 2 - 3
            width: F.plate
            height: F.plate
            radius: F.controlRadius
            color: Theme.withAlpha(Theme.text, F.fill.card)
            border.width: 1
            border.color: Theme.withAlpha(Theme.text, F.fill.stroke)
        }

        FButton {
            id: plate

            anchors.fill: parent
            inset: (parent.height - F.plate) / 2
            checked: root.app.active
            onClicked: m => {
                if (m.button === Qt.MiddleButton)
                    Tasks.launch(root.app);
                else if (m.button === Qt.RightButton)
                    menu.open = !menu.open;
                else {
                    menu.open = false;
                    Bus.card = "";
                    Tasks.activate(root.app);
                }
            }

            IconImage {
                anchors.centerIn: parent
                implicitSize: 24
                source: root.app.icon
                asynchronous: true
            }
        }

        // The running pill.
        Rectangle {
            visible: root.running
            anchors.horizontalCenter: parent.horizontalCenter
            y: parent.height - (parent.height - F.plate) / 2 - height - 1
            width: root.app.active ? 16 : 6
            height: 3
            radius: 1.5
            color: root.app.active ? Theme.primary : Theme.withAlpha(Theme.text, 0.55)
            Behavior on width {
                NumberAnimation { duration: 250; easing.type: Easing.OutCubic }
            }
        }

        // The app's name, or its one window's title. Tooltip text is styled
        // text and apps set their own titles (a web page sets the browser's), so
        // it is escaped: a title can't bring in markup or images.
        Tooltip {
            target: plate
            hovered: plate.hovered && !menu.open
            text: Markup.esc(root.app.windows.length === 1 && root.app.windows[0].title ? root.app.windows[0].title : root.app.name)
        }

        TaskMenu {
            id: menu

            app: root.app
            anchorItem: root
            taskbar: root.taskbar
            // the taskbar stays up while it's open (when it hides by itself)
            onOpenChanged: if (root.taskbar)
                root.taskbar.menusOpen += open ? 1 : -1
        }

        // an app gone while its menu was open
        Component.onDestruction: if (menu.open && root.taskbar)
            root.taskbar.menusOpen -= 1
    }

    // A taskbar app's right-click menu, above its button: the app's name, then
    // a new window, pin or unpin, and close. A click anywhere else closes it,
    // and so does any panel opening.
    component TaskMenu: PopupWindow {
        id: root

        required property var app
        required property Item anchorItem
        property var taskbar: null
        property bool open: false

        readonly property var rows: {
            const r = [];
            if (app.entry)
                r.push({ icon: "add", text: "New window", run: () => Tasks.launch(app) });
            if (app.entry)
                r.push(Tasks.isPinned(app)
                    ? { icon: "pin_off", text: "Unpin from taskbar", run: () => Tasks.unpin(app) }
                    : { icon: "pin", text: "Pin to taskbar", run: () => Tasks.pin(app) });
            if (app.windows.length > 0)
                r.push({ icon: "dismiss", text: app.windows.length > 1 ? "Close all windows" : "Close window", run: () => Tasks.closeAll(app) });
            return r;
        }

        anchor.item: anchorItem
        anchor.rect.y: -8
        anchor.rect.width: anchorItem.width
        anchor.edges: Edges.Top
        anchor.gravity: Edges.Top
        implicitWidth: 248
        implicitHeight: column.implicitHeight + 16
        color: "transparent"
        visible: open

        Connections {
            target: Bus
            function onCardChanged() {
                root.open = false;
            }
        }

        HyprlandFocusGrab {
            active: root.open
            windows: [root]
            onCleared: root.open = false
        }

        Rectangle {
            anchors.fill: parent
            radius: F.radius
            color: Theme.surfaceContainer
            border.width: 1
            border.color: Theme.withAlpha(Theme.text, F.fill.stroke)

            Column {
                id: column

                x: 4
                y: 8
                width: parent.width - 8
                spacing: 2

                // The app's name: plain text, as an app may name itself anything.
                Label {
                    x: 12
                    width: parent.width - 24
                    height: 30
                    text: root.app.name
                    elide: Text.ElideRight
                    font.pixelSize: 12
                    color: Theme.withAlpha(Theme.text, F.fill.secondary)
                }

                Repeater {
                    model: root.rows

                    delegate: FButton {
                        required property var modelData

                        width: column.width
                        implicitHeight: 34
                        onClicked: {
                            root.open = false;
                            modelData.run();
                        }

                        Row {
                            x: 12
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 12

                            FIcon {
                                anchors.verticalCenter: parent.verticalCenter
                                name: modelData.icon
                                size: 16
                            }

                            Label {
                                anchors.verticalCenter: parent.verticalCenter
                                text: modelData.text
                                font.pixelSize: 13
                            }
                        }
                    }
                }
            }
        }
    }

    // The taskbar's own right-click menu: hide by itself, and Taskbar settings
    // (Appearance). A click elsewhere or any panel opening closes it.
    component TaskbarMenu: PopupWindow {
        id: root

        required property Item anchorItem
        property bool open: false
        // where the right-click was, along the taskbar
        property real at: 0

        readonly property var rows: [
            { icon: Prefs.taskbarAutoHide ? "checkmark" : "eye_off", text: "Automatically hide the taskbar", on: Prefs.taskbarAutoHide, run: () => Prefs.taskbarAutoHide = !Prefs.taskbarAutoHide },
            { icon: "settings", text: "Taskbar settings", on: false, run: () => {
                    Bus.settingsPage = "bar";
                    Bus.settingsOpen = true;
                } }
        ]

        anchor.item: anchorItem
        anchor.rect.x: Math.max(0, Math.min(anchorItem.width - implicitWidth, at - implicitWidth / 2))
        anchor.rect.y: -8
        anchor.rect.width: implicitWidth
        anchor.edges: Edges.Top
        anchor.gravity: Edges.Top
        implicitWidth: 264
        implicitHeight: column.implicitHeight + 16
        color: "transparent"
        visible: open

        Connections {
            target: Bus
            function onCardChanged() {
                root.open = false;
            }
        }

        HyprlandFocusGrab {
            active: root.open
            windows: [root]
            onCleared: root.open = false
        }

        Rectangle {
            anchors.fill: parent
            radius: F.radius
            color: Theme.surfaceContainer
            border.width: 1
            border.color: Theme.withAlpha(Theme.text, F.fill.stroke)

            Column {
                id: column

                x: 4
                y: 8
                width: parent.width - 8
                spacing: 2

                Repeater {
                    model: root.rows

                    delegate: FButton {
                        required property var modelData

                        width: column.width
                        implicitHeight: 34
                        onClicked: {
                            root.open = false;
                            modelData.run();
                        }

                        Row {
                            x: 12
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 12

                            FIcon {
                                anchors.verticalCenter: parent.verticalCenter
                                name: modelData.icon
                                size: 16
                                color: modelData.on ? Theme.primary : Theme.text
                            }

                            Label {
                                anchors.verticalCenter: parent.verticalCenter
                                text: modelData.text
                                font.pixelSize: 13
                            }
                        }
                    }
                }
            }
        }
    }
}
