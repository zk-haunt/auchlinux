import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Services.SystemTray
import Quickshell.Wayland
import Quickshell.Widgets
import qs.bar
import qs.desktop
import qs.common
import qs.services
import qs.widgets
import "m3.js" as M3
import Quickshell.Hyprland
import Quickshell.Services.Notifications

// The aluminium status bar: 32 dp on top, over the wallpaper (solid while a
// window here is maximised or fullscreen).
//   left    time and date (a click: the calendar)
//   lively  (Prefs.gbLively) the desks (GDesks), a middle pill with what plays or
//           new notifications (GLivePill), a chevron of quick actions (GDrawer)
//   right   tray, what's playing, the bell (dot unread, slashed for DND), the
//           status pill (Wi-Fi, battery) that opens quick settings
PanelWindow {
    id: root

    required property ShellScreen modelData

    readonly property var active: ToplevelManager.activeToplevel
    readonly property bool solid: !!active && (active.maximized || active.fullscreen)
        && (active.screens ?? []).some(s => s?.name === modelData.name)

    function toggle(name) {
        if (Bus.card !== "" && Bus.card === Style.route(name).card && Bus.cardScreen === modelData.name) {
            Bus.card = "";
            return;
        }
        Bus.show(name);
        Bus.cardScreen = modelData.name;
    }

    function showing(name) {
        return Bus.card === Style.route(name).card && Bus.cardScreen === modelData.name;
    }

    screen: modelData
    anchors {
        top: true
        left: true
        right: true
    }
    implicitHeight: M3.statusHeight
    exclusiveZone: M3.statusHeight
    color: "transparent"
    WlrLayershell.namespace: "auch-statusbar"
    WlrLayershell.layer: WlrLayer.Top

    Rectangle {
        anchors.fill: parent
        color: "black"
        opacity: root.solid ? 1 : 0
        Behavior on opacity {
            NumberAnimation { duration: Theme.normal }
        }
    }

    // Text ink per side, from how light the wallpaper is behind it (after
    // DoodlebookOS's top bar), with a soft shadow; white on black.
    readonly property color ink: inkRight
    readonly property color inkLeft: root.solid ? "white" : leftProbe.known ? (leftProbe.dark ? "white" : "#1c1b1f") : Theme.text
    readonly property color inkRight: root.solid ? "white" : rightProbe.known ? (rightProbe.dark ? "white" : "#1c1b1f") : Theme.text
    readonly property bool darkInk: !root.solid && leftProbe.known && rightProbe.known && !leftProbe.dark && !rightProbe.dark

    WallpaperProbe {
        id: leftProbe
        path: Wallpapers.picture
        screen: Qt.size(root.modelData.width, root.modelData.height)
        patch: Qt.rect(0, 0, 560, M3.statusHeight)
    }

    WallpaperProbe {
        id: rightProbe
        path: Wallpapers.picture
        screen: Qt.size(root.modelData.width, root.modelData.height)
        patch: Qt.rect(root.modelData.width - 720, 0, 720, M3.statusHeight)
    }

    Item {
        id: content

        anchors.fill: parent
        layer.enabled: !root.solid
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowBlur: 0.4
            shadowColor: root.darkInk ? Qt.rgba(1, 1, 1, 0.35) : Qt.rgba(0, 0, 0, Theme.dark ? 0.6 : 0.25)
            shadowVerticalOffset: 1
        }

        // ── The time and date ─────────────────────────────────────────────
        GButton {
            id: clock

            x: 6
            anchors.verticalCenter: parent.verticalCenter
            width: clockRow.implicitWidth + 20
            height: 28
            checked: root.showing("calendar")
            onClicked: root.toggle("calendar")

            Row {
                id: clockRow

                anchors.centerIn: parent
                spacing: 10

                Label {
                    text: Qt.formatTime(Timeworld.shown(time.date), (Prefs.clock24h ? "HH:mm" : "h:mm") + (Prefs.clockSeconds ? ":ss" : ""))
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                    color: clock.checked ? clock.ink : root.inkLeft
                }

                Label {
                    text: Qt.formatDate(Timeworld.shown(time.date), "ddd, MMM d")
                    font.pixelSize: 14
                    color: clock.checked ? clock.ink : root.inkLeft
                }
            }
        }

        SystemClock {
            id: time
            precision: Prefs.clockSeconds ? SystemClock.Seconds : SystemClock.Minutes
        }

        // ── Lively: the desks, the live pill ─────────────────────────────
        GDesks {
            visible: Prefs.gbLively
            x: clock.x + clock.width + 12
            anchors.verticalCenter: parent.verticalCenter
            screenName: root.modelData.name
            ink: root.inkLeft
            flow: Prefs.gbFlow
        }

        GLivePill {
            visible: Prefs.gbLively && opacity > 0.01
            anchors.centerIn: parent
            ink: root.inkLeft
            flow: Prefs.gbFlow
            onOpen: what => root.toggle(what)
        }

        Row {
            anchors.right: parent.right
            anchors.rightMargin: 6
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            // Lively: quick actions behind a chevron.
            GDrawer {
                visible: Prefs.gbLively
                anchors.verticalCenter: parent.verticalCenter
                ink: root.ink
            }

            // Your own items (Settings → Appearance).
            OwnItems {
                anchors.verticalCenter: parent.verticalCenter
                size: 13
                pillHeight: 24
            }

            // An app on the microphone, the camera or the screen.
            PrivacyIndicator {
                anchors.verticalCenter: parent.verticalCenter
                size: 14
                implicitHeight: 24
            }

            // a phone plugged in or paired (Settings → Appearance → Phone in the tray)
            PhoneTray {
                anchors.verticalCenter: parent.verticalCenter
                size: 24
                ink: root.ink
                hoverFill: Theme.withAlpha(root.ink, 0.1)
            }

            // ── The tray ──────────────────────────────────────────────────
            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2
                visible: SystemTray.items.values.length > 0

                Repeater {
                    model: SystemTray.items.values

                    TrayIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        // Settings → Appearance → Tray → Tint tray icons
                        tint: Prefs.trayTint ? root.ink : "transparent"
                    }
                }
            }

            // ── What's playing ────────────────────────────────────────────
            GButton {
                id: media

                // lively: the pill in the middle shows it instead
                visible: Media.present && !Prefs.gbLively
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(220, mediaRow.implicitWidth + 16)
                height: 28
                fill: Theme.withAlpha(Theme.surfaceContainerHighest, root.solid ? 1 : 0.7)
                checked: root.showing("media")
                onClicked: m => {
                    if (m.button === Qt.MiddleButton)
                        Media.player?.togglePlaying();
                    else
                        root.toggle("media");
                }

                Row {
                    id: mediaRow

                    x: 4
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    // The player's own icon in a circle; play/pause on hover.
                    Rectangle {
                        width: 20
                        height: 20
                        radius: 10
                        anchors.verticalCenter: parent.verticalCenter
                        color: Theme.primary

                        MIcon {
                            anchors.centerIn: parent
                            name: media.hovered ? (Media.playing ? "pause" : "play_arrow") : "music_note"
                            size: 14
                            fill: 1
                            color: Theme.primaryContent
                        }

                        MouseArea {
                            anchors.fill: parent
                            enabled: media.hovered
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Media.player?.togglePlaying()
                        }
                    }

                    // The title: from the player, so plain text.
                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(implicitWidth, 172)
                        text: Media.player?.trackTitle || Media.player?.identity || ""
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        font.pixelSize: 12
                        color: media.ink
                    }
                }
            }

            // ── The phone (Phone Hub) ─────────────────────────────────────
            // While a phone is plugged in with USB debugging, or connected
            // over Wi-Fi: phone-menu.sh --status reads /sys, never adb.
            GButton {
                id: phoneButton

                property bool connected: false

                visible: connected
                anchors.verticalCenter: parent.verticalCenter
                width: 28
                height: 28
                checked: root.showing("phonehub")
                onClicked: root.toggle("phonehub")

                MIcon {
                    anchors.centerIn: parent
                    name: "smartphone"
                    size: 18
                    color: phoneButton.checked ? phoneButton.ink : root.inkRight
                }

                Process {
                    id: phoneProbe
                    command: [Paths.script("phone/phone-menu.sh"), "--status"]
                    stdout: StdioCollector {
                        onStreamFinished: {
                            try {
                                const c = JSON.parse(text).class;
                                phoneButton.connected = c === "connected" || c === "active";
                            } catch (e) {}
                        }
                    }
                }

                Timer {
                    interval: 15000
                    running: true
                    repeat: true
                    triggeredOnStart: true
                    onTriggered: if (!phoneProbe.running) phoneProbe.running = true
                }
            }

            // ── The magic pen (Super+Ctrl+S): circle something to search it,
            // as ChromeOS's Circle to Search sits in its shelf
            GButton {
                id: penButton

                anchors.verticalCenter: parent.verticalCenter
                width: 28
                height: 28
                onClicked: Quickshell.execDetached([Paths.script("shell/auch-shell.sh"), "region", "search"])

                MIcon {
                    anchors.centerIn: parent
                    name: "draw"
                    size: 18
                    color: root.ink
                }
            }

            // ── The bell ──────────────────────────────────────────────────
            GButton {
                id: bell

                anchors.verticalCenter: parent.verticalCenter
                width: 28
                height: 28
                checked: root.showing("notifications")
                onClicked: root.toggle("notifications")

                MIcon {
                    anchors.centerIn: parent
                    name: Notifs.dnd ? "notifications_off" : "notifications"
                    size: 18
                    fill: bell.checked ? 1 : 0
                    color: bell.checked ? bell.ink : root.ink
                }

                Rectangle {
                    visible: Notifs.count > 0 && !bell.checked
                    x: parent.width - width - 5
                    y: 5
                    width: 7
                    height: 7
                    radius: 3.5
                    color: Theme.primary
                }
            }

            // ── The status pill ───────────────────────────────────────────
            GButton {
                id: status

                anchors.verticalCenter: parent.verticalCenter
                width: statusRow.implicitWidth + 20
                height: 28
                fill: root.showing("controls") ? Theme.secondaryContainer : "transparent"
                onClicked: root.toggle("controls")

                readonly property color statusInk: root.showing("controls") ? Theme.secondaryContainerContent : root.ink

                Row {
                    id: statusRow

                    anchors.centerIn: parent
                    spacing: 6

                    MIcon {
                        visible: Notifs.dnd
                        name: "do_not_disturb_on"
                        size: 16
                        color: status.statusInk
                    }

                    MIcon {
                        name: Toggles.airplane ? "airplanemode_active" : Toggles.wifi ? "wifi" : "wifi_off"
                        size: 16
                        fill: 1
                        color: status.statusInk
                    }

                    // The battery with its percentage inside, as Android draws it.
                    Item {
                        visible: Battery.present
                        width: 26
                        height: 14
                        anchors.verticalCenter: parent.verticalCenter

                        Rectangle {
                            id: shell

                            width: 23
                            height: 13
                            radius: 4
                            color: "transparent"
                            border.width: 1.5
                            border.color: status.statusInk

                            Rectangle {
                                x: 2
                                y: 2
                                height: parent.height - 4
                                width: Math.max(2, (parent.width - 4) * Battery.percent / 100)
                                radius: 2
                                color: Battery.percent <= 15 && !Battery.charging ? Theme.error : Theme.withAlpha(status.statusInk, 0.35)
                            }

                            Text {
                                anchors.centerIn: parent
                                text: Battery.charging ? "⚡" : Battery.percent
                                font.family: Theme.font
                                font.pixelSize: 8
                                font.weight: Font.Bold
                                color: status.statusInk
                            }
                        }

                        Rectangle {
                            x: shell.width + 1
                            anchors.verticalCenter: shell.verticalCenter
                            width: 2
                            height: 5
                            radius: 1
                            color: status.statusInk
                        }
                    }
                }
            }
        }
    }

    // The desks: a dot each (hollow while empty), the front one a pill of drifting
    // accent colours; a click goes there, the wheel steps through.
    component GDesks: Row {
        id: root

        required property string screenName
        property color ink: Theme.text
        property bool flow: true

        readonly property var ids: {
            const s = new Set();
            for (let i = 1; i <= Prefs.workspaces; i++)
                s.add(i);
            for (const ws of Hyprland.workspaces.values)
                if (ws.id > 0 && (!ws.monitor || ws.monitor.name === root.screenName))
                    s.add(ws.id);
            return Array.from(s).sort((x, y) => x - y);
        }
        readonly property int activeId: Hyprland.workspaces.values.find(w => w.active && w.monitor?.name === root.screenName)?.id ?? -1

        function go(id) {
            if (id !== activeId)
                Hyprland.dispatch(Hyprland.usingLua ? `hl.dsp.focus({ workspace = ${id} })` : `workspace ${id}`);
        }

        spacing: 6

        Repeater {
            model: root.ids

            Item {
                id: desk

                required property int modelData
                readonly property bool active: modelData === root.activeId
                readonly property bool used: Hyprland.workspaces.values.some(w => w.id === modelData && (w.toplevels?.values?.length ?? 0) > 0)

                anchors.verticalCenter: parent.verticalCenter
                width: active ? 30 : 10
                height: 10

                Behavior on width {
                    NumberAnimation { duration: 420; easing.type: Easing.OutBack; easing.overshoot: 2.4 }
                }

                Rectangle {
                    anchors.fill: parent
                    visible: !desk.active
                    radius: height / 2
                    color: desk.used ? Theme.withAlpha(root.ink, 0.75) : "transparent"
                    border.width: desk.used ? 0 : 1.5
                    border.color: Theme.withAlpha(root.ink, 0.55)
                }

                FlowFill {
                    anchors.fill: parent
                    visible: desk.active
                    radius: height / 2
                    running: root.flow
                    a: Theme.primary
                    b: Theme.tertiary
                    c: Theme.secondary
                }

                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -4
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.go(desk.modelData)
                }
            }
        }

        WheelHandler {
            onWheel: event => {
                const i = root.ids.indexOf(root.activeId) + (event.angleDelta.y > 0 ? -1 : 1);
                if (i >= 0 && i < root.ids.length)
                    root.go(root.ids[i]);
            }
        }
    }

    // The drawer: a chevron sliding out quick actions (snip, random wallpaper,
    // colour picker); closes after one is used or 8 s alone.
    component GDrawer: Row {
        id: root

        property color ink: Theme.text
        property bool open: false

        readonly property var actions: [
            { icon: "screenshot_region", tip: "Snip an area", run: () => {
                    Bus.card = "";
                    Toggles.run(["screenshot"]);
                } },
            { icon: "wallpaper", tip: "A random wallpaper", run: () => Quickshell.execDetached([Paths.script("wallpaper/wall-menu.sh"), "random"]) },
            { icon: "colorize", tip: "Pick a colour off the screen", run: () => QuickTiles.act("picker") }
        ]

        spacing: 2
        layoutDirection: Qt.RightToLeft

        onOpenChanged: if (open) idle.restart()

        Timer {
            id: idle
            interval: 8000
            onTriggered: root.open = false
        }

        GButton {
            id: chevron
            anchors.verticalCenter: parent.verticalCenter
            width: 28
            height: 28
            onClicked: root.open = !root.open

            MIcon {
                anchors.centerIn: parent
                name: "chevron_left"
                size: 18
                color: root.ink
                rotation: root.open ? 180 : 0
                Behavior on rotation {
                    NumberAnimation { duration: 380; easing.type: Easing.OutBack; easing.overshoot: 2 }
                }
            }
        }

        Item {
            anchors.verticalCenter: parent.verticalCenter
            width: root.open ? tray.implicitWidth : 0
            height: 28
            clip: true

            Behavior on width {
                NumberAnimation { duration: 440; easing.type: Easing.OutBack; easing.overshoot: 1.6 }
            }

            Row {
                id: tray
                anchors.right: parent.right
                spacing: 2

                Repeater {
                    model: root.actions

                    GButton {
                        id: act
                        required property var modelData
                        width: 28
                        height: 28

                        MIcon {
                            anchors.centerIn: parent
                            name: act.modelData.icon
                            size: 18
                            color: root.ink
                        }

                        onClicked: {
                            root.open = false;
                            act.modelData.run();
                        }
                    }
                }
            }
        }
    }

    // The middle pill: what plays (drifting colours; plain while paused), or for a
    // few seconds a new notification (red-tinted if urgent); gone when there's
    // nothing. A click opens the player or notifications; the wheel skips songs.
    component GLivePill: Item {
        id: root

        property bool flow: true
        property color ink: Theme.text
        signal open(string what)

        // the notification showing, for 3.5 s
        property var note: null
        readonly property bool critical: (note?.urgency ?? 0) === NotificationUrgency.Critical
        readonly property bool music: Media.present && (Media.player?.trackTitle ?? "") !== ""
        readonly property string mode: note ? "note" : music ? "music" : ""
        readonly property string words: mode === "note" ? (note.appName || "Notification") + "  ·  " + (Markup.plain(note.summary ?? "") || Markup.plain(note.body ?? ""))
            : mode === "music" ? (Media.player.trackTitle + (Media.player.trackArtist ? "  ·  " + Media.player.trackArtist : ""))
            : ""

        implicitHeight: 26
        implicitWidth: mode === "" ? 0 : Math.min(420, label.implicitWidth + 44)
        width: implicitWidth
        height: implicitHeight
        opacity: mode === "" ? 0 : 1
        visible: opacity > 0.01

        Behavior on implicitWidth {
            NumberAnimation { duration: 460; easing.type: Easing.OutBack; easing.overshoot: 1.8 }
        }
        Behavior on opacity {
            NumberAnimation { duration: Theme.normal }
        }

        Connections {
            target: Notifs
            function onArrived(n) {
                if (!Notifs.dnd || n.urgency === NotificationUrgency.Critical) {
                    root.note = n;
                    noteFor.restart();
                }
            }
        }

        Timer {
            id: noteFor
            interval: 3500
            onTriggered: root.note = null
        }

        Rectangle {
            id: body

            anchors.fill: parent
            radius: height / 2
            clip: true
            color: root.mode === "music" && !Media.playing ? Theme.withAlpha(root.ink, 0.14) : "transparent"

            FlowFill {
                anchors.fill: parent
                radius: parent.radius
                visible: root.mode === "note" || Media.playing
                running: root.flow && visible
                a: root.mode === "note" ? (root.critical ? Theme.error : Theme.secondary) : Theme.tertiary
                b: root.mode === "note" ? (root.critical ? Theme.tertiary : Theme.primary) : Theme.primary
                c: root.mode === "note" ? (root.critical ? Theme.error : Theme.tertiary) : Theme.secondary
            }

            Row {
                anchors.centerIn: parent
                spacing: 8

                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.mode === "note" ? "\u{F009A}" : Media.playing ? "\u{F075A}" : "\u{F03E4}"
                    font.pixelSize: 14
                    color: label.color
                }

                // from a player or an app: plain text (Label), never markup
                Label {
                    id: label
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(implicitWidth, 360)
                    text: root.words
                    elide: Text.ElideRight
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    color: root.mode === "music" && !Media.playing ? root.ink : root.critical ? Theme.errorContent : Theme.primaryContent
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.open(root.mode === "note" ? "notifications" : "media")
            onWheel: w => {
                if (root.mode !== "music")
                    return;
                if (w.angleDelta.y > 0)
                    Media.player?.previous();
                else
                    Media.player?.next();
            }
        }
    }
}
