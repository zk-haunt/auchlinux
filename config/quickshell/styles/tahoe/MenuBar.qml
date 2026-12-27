import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.SystemTray
import Quickshell.Wayland
import qs.bar
import qs.common
import qs.power
import qs.services
import qs.widgets
import "mac.js" as M

// The tahoe menu bar: 28 pt on top, see-through (frosted over a maximised
// window).
//   left    the logo menu (About, System Settings, sleep, lock, restart, shut
//           down, log out), the focused app's name and menu, then File, Edit,
//           View, Window, Help: Hyprland has no global menus, so these press the
//           usual keys in the app (wtype) or ask Hyprland
//   right   tray, battery, Wi-Fi, Spotlight, Control Centre, date and time
//           (the Notification Centre)
PanelWindow {
    id: root

    required property ShellScreen modelData

    // Which menu is open: "logo", "app", one of `menuTitles`, or "".
    property string openMenu: ""

    readonly property var active: ToplevelManager.activeToplevel
    readonly property var activeApp: Tasks.apps.find(a => a.active) ?? null
    readonly property string appName: activeApp?.name || (active ? AppInfo.name(active.appId) : "") || "Desktop"
    readonly property bool frosted: !!active && (active.maximized || active.fullscreen)
        && (active.screens ?? []).some(s => s?.name === modelData.name)

    // ── The app's menus ───────────────────────────────────────────────────
    readonly property string appClass: (active?.appId ?? "").toLowerCase()
    readonly property bool isTerminal: /kitty|foot|alacritty|wezterm|ghostty|konsole|console|terminal|xterm/.test(appClass)
    readonly property bool isFiles: /nautilus|thunar|dolphin|nemo|pcmanfm|caja|files/.test(appClass)
    readonly property bool isBrowser: /firefox|zen|brave|chrom|librewolf|vivaldi|edge|opera/.test(appClass)
    readonly property var menuTitles: !active ? [] : ["File", "Edit", "View"].concat(isFiles ? ["Go"] : []).concat(["Window", "Help"])

    // press `combo` ("ctrl+shift+z") in the window in front, once the menu
    // has gone and the window has its keyboard back
    function keys(combo) {
        const parts = combo.split("+");
        const key = parts.pop();
        const args = ["wtype"];
        for (const m of parts)
            args.push("-M", m);
        args.push("-k", key);
        for (const m of parts.slice().reverse())
            args.push("-m", m);
        Quickshell.execDetached(["sh", "-c", 'sleep 0.18; exec "$@"', "sh"].concat(args));
    }

    // a file manager's location bar: Ctrl+L, the path, Enter
    function goTo(path) {
        Quickshell.execDetached(["sh", "-c", 'sleep 0.18; wtype -M ctrl -k l -m ctrl; sleep 0.12; wtype -- "$1"; wtype -k Return', "sh", path]);
    }

    function hypr(lua) {
        Quickshell.execDetached(["hyprctl", "eval", lua]);
    }

    // ⌃ Control, ⇧ Shift, ⌥ Alt: what the menus show for their keys
    function sc(combo) {
        const sym = { ctrl: "⌃", shift: "⇧", alt: "⌥", logo: "◆" };
        const parts = combo.split("+");
        const key = parts.pop();
        const names = { equal: "+", minus: "−", Left: "←", Right: "→", Up: "↑", Return: "↩", Delete: "⌦", F5: "F5", F11: "F11" };
        return parts.map(m => sym[m] ?? m).join("") + (names[key] ?? key.toUpperCase());
    }

    function row(text, combo, enabled) {
        return { text: text, shortcut: sc(combo), enabled: enabled ?? true, run: () => root.keys(combo) };
    }

    function menuItems(title) {
        const t = isTerminal;
        if (title === "File")
            return [
                row("New Window", t ? "ctrl+shift+n" : "ctrl+n"),
                row(t ? "New Tab" : "New Tab", t ? "ctrl+shift+t" : "ctrl+t"),
                row("Open…", "ctrl+o", !t),
                { separator: true },
                row("Save", "ctrl+s", !t),
                row("Save As…", "ctrl+shift+s", !t),
                { separator: true },
                row("Print…", "ctrl+p", !t),
                { separator: true },
                row(isBrowser || t ? "Close Tab" : "Close", t ? "ctrl+shift+w" : "ctrl+w"),
                { text: "Close Window", run: () => root.active?.close() }
            ];
        if (title === "Edit")
            return [
                row("Undo", "ctrl+z", !t),
                row("Redo", "ctrl+shift+z", !t),
                { separator: true },
                row("Cut", "ctrl+x", !t),
                row("Copy", t ? "ctrl+shift+c" : "ctrl+c"),
                row("Paste", t ? "ctrl+shift+v" : "ctrl+v"),
                row("Select All", t ? "ctrl+shift+a" : "ctrl+a"),
                { separator: true },
                row("Find…", t ? "ctrl+shift+f" : "ctrl+f"),
                { separator: true },
                { text: "Clipboard History", shortcut: "◆V", run: () => Bus.show("clipboard") },
                { text: "Emoji & Symbols", run: () => Bus.show("emoji") }
            ];
        if (title === "View")
            return [
                row("Zoom In", t ? "ctrl+shift+equal" : "ctrl+equal"),
                row("Zoom Out", t ? "ctrl+shift+minus" : "ctrl+minus"),
                row("Actual Size", t ? "ctrl+shift+BackSpace" : "ctrl+0"),
                { separator: true },
                row(isBrowser ? "Reload This Page" : "Reload", "ctrl+r", !t),
                { separator: true },
                { text: "Enter Full Screen", shortcut: "◆F", run: () => root.hypr("luafunctions.fullscreen(0)()") }
            ];
        if (title === "Go")
            return [
                row("Back", "alt+Left"),
                row("Forward", "alt+Right"),
                row("Enclosing Folder", "alt+Up"),
                { separator: true },
                { text: "Home", run: () => root.goTo(Paths.home) },
                { text: "Documents", run: () => root.goTo(Paths.home + "/Documents") },
                { text: "Downloads", run: () => root.goTo(Paths.home + "/Downloads") },
                { text: "Pictures", run: () => root.goTo(Paths.home + "/Pictures") },
                { text: "Computer", run: () => root.goTo("/") },
                { separator: true },
                { text: "Go to Folder…", shortcut: sc("ctrl+l"), run: () => root.keys("ctrl+l") }
            ];
        if (title === "Window")
            return [
                { text: "Minimise", shortcut: "◆M", run: () => Quickshell.execDetached(["qs", "ipc", "call", "dock", "minimize"]) },
                { text: "Zoom", shortcut: "◆⌃F", run: () => root.hypr("luafunctions.fullscreen(1)()") },
                { text: "Float or Tile", shortcut: "◆W", run: () => Hyprland.dispatch('hl.dsp.window.float({ action = "toggle" })') },
                { text: "Keep on Every Desktop", shortcut: "◆⇧P", run: () => root.hypr("luafunctions.pin_window()") },
                { separator: true },
                { text: "Move to Desktop 1", run: () => Hyprland.dispatch("hl.dsp.window.move({ workspace = 1 })") },
                { text: "Move to Desktop 2", run: () => Hyprland.dispatch("hl.dsp.window.move({ workspace = 2 })") },
                { text: "Move to Desktop 3", run: () => Hyprland.dispatch("hl.dsp.window.move({ workspace = 3 })") },
                { separator: true },
                { text: "Show All Windows", shortcut: "◆Tab", run: () => Bus.show("overview") }
            ];
        return [
            { text: "Keyboard Shortcuts", shortcut: "◆/", run: () => Bus.show("keybinds") },
            { text: "Search…", run: () => { Bus.launcherText = Apps.keyFor("help"); Bus.show("launcher"); } },
            { separator: true },
            { text: "About " + root.appName, enabled: false }
        ];
    }

    function toggle(name) {
        root.openMenu = "";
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
    implicitHeight: M.menuBarHeight
    // Settings → Appearance → Desktop & Dock → Automatically hide and show the menu
    // bar: Always, it keeps no room, waits above the screen and comes down
    // when the pointer touches the top edge (or a menu is open), as on a Mac.
    readonly property bool autoHide: (Prefs.menuBarHide ?? "never") === "always"
    readonly property bool barShown: !autoHide || barHover.hovered || openMenu !== "" || barLinger.running
    property real slide: barShown ? 0 : -M.menuBarHeight
    Behavior on slide {
        NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
    }
    onBarShownChanged: if (!barShown) openMenu = ""

    exclusionMode: autoHide ? ExclusionMode.Ignore : ExclusionMode.Normal
    exclusiveZone: autoHide ? 0 : M.menuBarHeight
    // hidden, only a strip along the top edge takes the pointer
    mask: barShown ? null : edgeRegion
    color: "transparent"
    WlrLayershell.namespace: "auch-menubar"
    WlrLayershell.layer: WlrLayer.Top

    Item {
        id: edgeStrip
        width: parent.width
        height: 2
    }

    Region {
        id: edgeRegion
        item: edgeStrip
    }

    Item {
        anchors.fill: parent

        HoverHandler {
            id: barHover
            onHoveredChanged: if (!hovered) barLinger.restart()
        }
    }

    Timer {
        id: barLinger
        interval: 700
    }

    // Frosted while a maximised window is under it (or while it comes down
    // over windows, hiding); clear (and so not blurred: under the blur rule's
    // cut-off) over the wallpaper.
    Rectangle {
        anchors.fill: parent
        transform: Translate { y: root.slide }
        color: Theme.withAlpha(Theme.dark ? Theme.surfaceContainerLowest : Theme.surface, root.frosted || root.autoHide ? 0.7 : 0.08)
        Behavior on color {
            ColorAnimation { duration: Theme.normal }
        }
    }

    // The mode's text colour; over the wallpaper a soft shadow keeps it
    // readable on any picture.
    readonly property color ink: Theme.text

    Item {
        id: content

        anchors.fill: parent
        transform: Translate { y: root.slide }
        layer.enabled: !root.frosted
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowBlur: 0.35
            shadowColor: Qt.rgba(0, 0, 0, 0.45)
            shadowVerticalOffset: 1
        }

        Row {
            x: 10
            height: parent.height
            spacing: 2

            // ── The logo menu ─────────────────────────────────────────────
            BarItem {
                id: logo

                width: 34
                active: root.openMenu === "logo"
                onClicked: root.openMenu = root.openMenu === "logo" ? "" : "logo"
                onHoveredChanged: if (hovered && root.openMenu !== "" && root.openMenu !== "logo") root.openMenu = "logo"

                PhosphorIcon {
                    anchors.centerIn: parent
                    name: "apple_logo"
                    size: 16
                    fill: true
                    color: root.ink
                }
            }

            // ── The app's name and menu ───────────────────────────────────
            BarItem {
                id: appItem

                width: appLabel.implicitWidth + 20
                active: root.openMenu === "app"
                onClicked: root.openMenu = root.openMenu === "app" ? "" : "app"
                onHoveredChanged: if (hovered && root.openMenu !== "" && root.openMenu !== "app") root.openMenu = "app"

                // The app's name, from its desktop entry or its app id: plain
                // text.
                Label {
                    id: appLabel

                    anchors.centerIn: parent
                    text: root.appName
                    textFormat: Text.PlainText
                    font.pixelSize: 13
                    font.weight: Font.Bold
                    color: root.ink
                }
            }

            // File, Edit, View, (Go,) Window, Help
            Repeater {
                model: root.menuTitles

                BarItem {
                    id: menuTitle

                    required property string modelData

                    width: titleLabel.implicitWidth + 18
                    active: root.openMenu === modelData
                    onClicked: root.openMenu = root.openMenu === modelData ? "" : modelData
                    onHoveredChanged: if (hovered && root.openMenu !== "" && root.openMenu !== modelData) root.openMenu = modelData

                    Label {
                        id: titleLabel

                        anchors.centerIn: parent
                        text: menuTitle.modelData
                        font.pixelSize: 13
                        color: root.ink
                    }

                    MacMenu {
                        anchorItem: menuTitle
                        keep: [root]
                        open: root.openMenu === menuTitle.modelData
                        onDismissed: if (root.openMenu === menuTitle.modelData) root.openMenu = ""
                        items: open ? root.menuItems(menuTitle.modelData) : []
                    }
                }
            }
        }

        Row {
            anchors.right: parent.right
            anchors.rightMargin: 8
            height: parent.height
            spacing: 2

            // Your own items (Settings → Appearance): plain menu-bar text.
            OwnItems {
                anchors.verticalCenter: parent.verticalCenter
                size: 13
                pillHeight: 20
                fill: "transparent"
                spacing: 2
            }

            // Do Not Disturb on: Focus's moon, in its purple
            BarItem {
                visible: Notifs.dnd
                width: 30
                onClicked: root.toggle("controls")

                PhosphorIcon {
                    anchors.centerIn: parent
                    name: "moon"
                    size: 15
                    fill: true
                    color: "#bf5af2"
                }
            }

            // An app on the microphone, the camera or the screen: macOS's
            // orange, green and purple.
            PrivacyIndicator {
                anchors.verticalCenter: parent.verticalCenter
                size: 13
                implicitHeight: 20
                fill: "transparent"
            }

            // a phone plugged in or paired (Settings → Appearance → Phone in the tray)
            PhoneTray {
                anchors.verticalCenter: parent.verticalCenter
                size: 22
                ink: root.ink
                hoverFill: Theme.withAlpha(root.ink, 0.12)
            }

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

            BarItem {
                visible: Battery.present
                width: batteryRow.implicitWidth + 16
                onClicked: root.toggle("controls")

                Row {
                    id: batteryRow

                    anchors.centerIn: parent
                    spacing: 5

                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Battery.percent + "%"
                        font.pixelSize: 12
                        color: root.ink
                    }

                    PhosphorIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        name: Battery.charging ? "battery_charging"
                            : Battery.percent > 85 ? "battery_full" : Battery.percent > 60 ? "battery_high"
                            : Battery.percent > 35 ? "battery_medium" : Battery.percent > 12 ? "battery_low" : "battery_empty"
                        size: 20
                        color: Battery.percent <= 12 && !Battery.charging ? Theme.error : root.ink
                    }
                }
            }

            BarItem {
                width: 30
                onClicked: root.toggle("wifi")

                PhosphorIcon {
                    anchors.centerIn: parent
                    name: Toggles.airplane ? "airplane_tilt" : Toggles.wifi ? "wifi_high" : "wifi_slash"
                    size: 16
                    color: root.ink
                }
            }

            BarItem {
                width: 30
                active: root.showing("launcher")
                onClicked: root.toggle("launcher")

                PhosphorIcon {
                    anchors.centerIn: parent
                    name: "magnifying_glass"
                    size: 15
                    color: root.ink
                }
            }

            BarItem {
                width: 30
                active: root.showing("controls")
                onClicked: root.toggle("controls")

                PhosphorIcon {
                    anchors.centerIn: parent
                    name: "toggle_right"
                    size: 17
                    color: root.ink
                }
            }

            BarItem {
                width: dateLabel.implicitWidth + 18
                active: root.showing("notifications")
                onClicked: root.toggle("notifications")

                Label {
                    id: dateLabel

                    anchors.centerIn: parent
                    text: Qt.formatDateTime(Timeworld.shown(clock.date), "ddd d MMM") + "   " + Qt.formatDateTime(Timeworld.shown(clock.date), (Prefs.clock24h ? "HH:mm" : "h:mm") + (Prefs.clockSeconds ? ":ss" : "") + (Prefs.clock24h ? "" : " " + Prefs.ampm))
                    font.pixelSize: 13
                    color: root.ink
                }
            }
        }
    }

    SystemClock {
        id: clock
        precision: Prefs.clockSeconds ? SystemClock.Seconds : SystemClock.Minutes
    }

    MacMenu {
        anchorItem: logo
        keep: [root]
        open: root.openMenu === "logo"
        onDismissed: if (root.openMenu === "logo") root.openMenu = ""
        items: [
            { text: "About This Computer", run: () => { Bus.cardScreen = root.modelData?.name ?? ""; Bus.card = "macabout"; } },
            { separator: true },
            { text: "System Settings…", run: () => { Bus.settingsOpen = true; } },
            { separator: true },
            { text: "Sleep", run: () => Session.run("suspend") },
            { text: "Restart…", run: () => Bus.show("power") },
            { text: "Shut Down…", run: () => Bus.show("power") },
            { separator: true },
            { text: "Lock Screen", shortcut: "Super L", run: () => Session.run("lock") },
            { text: "Log Out…", run: () => Bus.show("power") }
        ]
    }

    MacMenu {
        anchorItem: appItem
        keep: [root]
        open: root.openMenu === "app"
        onDismissed: if (root.openMenu === "app") root.openMenu = ""
        items: !root.activeApp ? [
            { text: "Nothing is open", enabled: false }
        ] : [
            { text: "New Window", enabled: !!root.activeApp.entry, run: () => Tasks.launch(root.activeApp) },
            { text: Tasks.isPinned(root.activeApp) ? "Remove from Dock" : "Keep in Dock", enabled: !!root.activeApp.entry,
                run: () => Tasks.isPinned(root.activeApp) ? Tasks.unpin(root.activeApp) : Tasks.pin(root.activeApp) },
            { separator: true },
            { text: "Close Window", enabled: !!root.active, run: () => root.active?.close() },
            { text: "Quit " + root.appName, run: () => Tasks.closeAll(root.activeApp) }
        ]
    }

    // A menu-bar item: a rounded highlight on hover and while its menu or
    // panel is open.
    component BarItem: Item {
        id: item

        property bool active: false
        readonly property bool hovered: area.containsMouse
        default property alias content: holder.data

        signal clicked

        height: M.menuBarHeight

        Rectangle {
            anchors.fill: parent
            anchors.topMargin: 3
            anchors.bottomMargin: 3
            radius: 6
            color: Theme.withAlpha(Theme.text, item.active ? 0.2 : item.hovered ? 0.1 : 0)
        }

        Item {
            id: holder

            anchors.fill: parent
        }

        MouseArea {
            id: area

            anchors.fill: parent
            hoverEnabled: true
            onClicked: item.clicked()
        }
    }
}
