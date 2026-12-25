import QtQuick
import Quickshell
import qs.common
import qs.services
import qs.widgets

// Settings → Appearance: the bar (where, how, corners, which can square
// windows and pop-ups too), pets, edge drawers, docks and taskbars, tools,
// tray, bell, workspaces, clock seconds (format: General → Time).
SettingsPage {
    id: page

    title: "Appearance"
    subtitle: "The bar, where it sits, how it looks and what it shows, and the corners of the windows and pop-ups with it. Changes show as you make them."

    Section {
        title: "Bar"

        SettingRow {
            icon: "\u{F1513}"
            title: "Show the bar"
            text: "Ctrl+Escape hides and shows it too."

            Toggle {
                checked: Bus.barVisible
                onToggled: Bus.barVisible = !Bus.barVisible
            }
        }

        SettingRow {
            visible: Style.onmeds || Style.current === "spyms"
            icon: "\u{F0BF6}"
            title: "A line where it was"
            text: "While it's hidden: a thin line at its edge with a short stretch of moving colour where your workspace sits among the others (all of it on an empty one). Hover thickens it, a click opens the launcher, the wheel changes workspace."

            Toggle {
                checked: Prefs.edgeLine
                onToggled: Prefs.edgeLine = !Prefs.edgeLine
            }
        }

        SettingRow {
            visible: Style.onmeds
            icon: "\u{F0BA8}"
            title: "Dynamic island"
            text: "One pill in the middle of the bar that changes shape: the weather, then what's playing with the cover and a visualiser, the volume or brightness as you change it, and new notifications with their buttons. It takes the place of the music pill and the volume pop-up while the bar shows."

            Toggle {
                checked: Prefs.dynamicIsland
                onToggled: Prefs.dynamicIsland = !Prefs.dynamicIsland
            }
        }

        SettingRow {
            visible: Style.onmeds && Prefs.dynamicIsland
            icon: "\u{F009A}"
            title: "Notifications in the island"
            text: "New notifications show in the island for a few seconds instead of in the corner (urgent ones still pop up in the corner, and full-screen apps get the slim line). Off: the corner, as before."

            Toggle {
                checked: Prefs.islandNotifs
                onToggled: Prefs.islandNotifs = !Prefs.islandNotifs
            }
        }

        SettingRow {
            icon: "\u{F03E9}"
            title: "A pet on the bar"
            text: "A little pet next to the workspaces (which ones: Pets, below): it watches the pointer, blinks, naps when you tell it to, and hops when you look after it. A click opens its hub (ask it things, its tricks, feeding and playing, reminders); a right-click pats it."

            Toggle {
                checked: Prefs.barPet
                onToggled: Prefs.barPet = !Prefs.barPet
            }
        }

        SettingRow {
            visible: Style.current !== "aluminium"
            icon: "\u{F011C}"
            title: "Phone in the tray"
            text: "While a phone is plugged in with USB debugging (or paired over Wi-Fi), a phone shows by the tray: a click opens the Phone page, a right-click mirrors its screen. It looks in /sys, so watching never starts adb."

            Toggle {
                checked: Prefs.phoneTray
                onToggled: Prefs.phoneTray = !Prefs.phoneTray
            }
        }

        SettingRow {
            icon: "\u{F011C}"
            title: "The Phone page opens"
            text: "On the right: a panel of its own down the side, with room to scroll and long app lists. In the centre: as a page of the tools card. As an app: a window of its own, tiled like any app, that minimises to the tray. The bar's phone, the Phone tool and aluminium's Phone Hub all follow this."

            below: Chips {
                options: [{ label: "On the right", value: "right" }, { label: "In the centre", value: "center" }, { label: "As an app", value: "window" }]
                value: Prefs.phonePlace
                onPicked: v => Prefs.phonePlace = v
            }
        }

        // onmeds' bar only; the other styles' bars stay where their style has them
        SettingRow {
            visible: Style.onmeds
            icon: "\u{F0E2F}"
            title: "Position"
            text: "The edge it sits at. Left or right: a column of icons, the cards open beside it."

            below: Chips {
                options: [
                    { label: "Top", value: "top", icon: "\u{F005D}" },
                    { label: "Left", value: "left", icon: "\u{F004D}" },
                    { label: "Bottom", value: "bottom", icon: "\u{F0045}" },
                    { label: "Right", value: "right", icon: "\u{F0054}" }
                ]
                value: Prefs.barEdge
                onPicked: v => Prefs.barEdge = v
            }
        }

        SettingRow {
            visible: Style.onmeds
            title: "Hide by itself"
            text: "It slides away, and comes back while the pointer touches its edge or one of its cards is open. Windows get its room."

            Toggle {
                checked: Prefs.barAutoHide
                onToggled: Prefs.barAutoHide = !Prefs.barAutoHide
            }

            below: Chips {
                visible: Prefs.barAutoHide
                options: [{ label: "Quick", value: 0 }, { label: "1 s", value: 1000 }, { label: "3 s", value: 3000 }, { label: "5 s", value: 5000 }]
                value: Prefs.autoHideAfter
                onPicked: v => Prefs.autoHideAfter = v
            }
        }

        SettingRow {
            visible: Style.onmeds
            title: "Corners"
            text: "Float: islands off the edge. Boxer: one rectangle round them, square corners, floating off the edge too, and the windows square with a thinner border. Frame: the strip carries on as a thin border round the whole screen, windows inside it, and the cards grow out of it with curved joins. Tabs: that frame after Eclipse's bar: a thin band with a tab under each group; the middle one is the dynamic island, so the volume and notifications open out of it."

            // each look drawn small (CornerPicker, below)
            below: CornerPicker {
                value: Theme.barCorner
                onPicked: v => Prefs.barCorner = v
            }
        }

        SettingRow {
            visible: Theme.barFrame
            title: "Cards open as you point"
            text: "In Frame and Tabs: resting on the clock or a button opens its card, going to another swaps it in place, and leaving them both closes it. Clicking the button keeps it open."

            Toggle {
                checked: Prefs.frameHoverCards
                onToggled: Prefs.frameHoverCards = !Prefs.frameHoverCards
            }
        }

        SettingRow {
            visible: Style.onmeds
            title: "Groups"
            text: "Pills: each group an island. Lines: one surface, thin lines between the groups."

            below: Chips {
                options: [
                    { label: "Pills", value: "pills", icon: "\u{F0A1A}" },
                    { label: "Lines", value: "lines", icon: "\u{F0571}" }
                ]
                value: Prefs.barGroups
                onPicked: v => Prefs.barGroups = v
            }
        }
    }

    // the pets (services/Pet.qml): the family, names, the hub's Care row
    Section {
        title: "Pets"
        note: "Who's in the family and what they're called; one always stays. The one out on the bar is picked in its hub (a click on the pet), which lists the family only when there are two or more."

        Repeater {
            model: Pet.species

            SettingRow {
                id: petRow

                required property var modelData
                readonly property bool inFamily: Pet.has(modelData.id)
                readonly property bool last: inFamily && Pet.members.length < 2

                icon: "\u{F03E9}"
                title: modelData.label + (Pet.kind === modelData.id ? "  ·  out on the bar" : "")
                text: last ? "The last one in the family: one always stays." : ""

                below: TextField {
                    text: Pet.nameOf(petRow.modelData.id)
                    placeholder: petRow.modelData.label
                    onEdited: t => Pet.setName(petRow.modelData.id, t)
                }

                Toggle {
                    checked: petRow.inFamily
                    enabled: !petRow.last
                    opacity: enabled ? 1 : 0.45
                    onToggled: {
                        if (petRow.inFamily)
                            Pet.leave(petRow.modelData.id);
                        else
                            Pet.visit(petRow.modelData.id);
                    }
                }
            }
        }

        SettingRow {
            icon: "\u{F10F1}"
            title: "Care in the hub"
            text: "Pat, Feed, Play, Nap and Remind me in the pet's hub. Off: that row goes (a right-click on the pet still pats it)."

            Toggle {
                checked: Prefs.petCare
                onToggled: Prefs.petCare = !Prefs.petCare
            }
        }
    }

    // the edge drawers (drawers/): what each side edge pulls out
    Section {
        title: "Edge drawers"
        note: Style.onmeds ? "Rest the pointer against the edge, or click it. A drawer the pointer pulled out goes back when the pointer leaves it; one a click pulled out stays until you click elsewhere or press Esc. Only where no window reaches the edge (a maximised or fullscreen window keeps the pointer, its scrollbar too), and not on an edge the bar sits on." : "In this style an edge opens the style's own panel for the same thing."

        SettingRow {
            icon: "\u{F06FD}"
            title: "Left edge"
            text: "Controls: brightness, the quick tiles, the volume and the music. Inbox: your notifications and the month."

            below: Chips {
                options: [{ label: "Controls", value: "controls" }, { label: "Inbox", value: "inbox" }, { label: "Off", value: "off" }]
                value: Prefs.edgeLeft
                onPicked: v => Prefs.edgeLeft = v
            }
        }

        SettingRow {
            icon: "\u{F06FE}"
            title: "Right edge"
            text: "The same choice for the right."

            below: Chips {
                options: [{ label: "Controls", value: "controls" }, { label: "Inbox", value: "inbox" }, { label: "Off", value: "off" }]
                value: Prefs.edgeRight
                onPicked: v => Prefs.edgeRight = v
            }
        }

        SettingRow {
            visible: Prefs.edgeLeft !== "off" || Prefs.edgeRight !== "off"
            icon: "\u{F051F}"
            title: "Wait at the edge"
            text: "How long the pointer rests against the edge before the drawer comes. Longer if it opens when you only pass by."

            Stepper {
                value: Prefs.edgeDelay
                from: 100
                to: 1500
                step: 100
                suffix: " ms"
                onStepped: v => Prefs.edgeDelay = v
            }
        }
    }

    // the taskbar (spyms, aluminium); its right-click has the switch too
    Section {
        visible: Style.current === "spyms" || Style.current === "aluminium"
        title: "Taskbar"

        SettingRow {
            icon: "\u{F0EAD}"
            title: Style.current === "aluminium" ? "Always show Taskbar" : "Automatically hide the taskbar"
            text: Style.current === "aluminium"
                ? "Off: it waits below the screen, even on an empty desk, and comes up when the pointer touches the bottom edge (also a right-click on the taskbar). Windows get its room."
                : "It waits below the screen, a thin line at the edge, and comes up when the pointer touches the bottom edge; Start and its flyouts keep it up. Windows get its room."

            Toggle {
                // aluminium asks it the other way round
                checked: Style.current === "aluminium" ? !Prefs.taskbarAutoHide : Prefs.taskbarAutoHide
                onToggled: Prefs.taskbarAutoHide = !Prefs.taskbarAutoHide
            }

            below: Chips {
                visible: Prefs.taskbarAutoHide
                options: [{ label: "Quick", value: 0 }, { label: "1 s", value: 1000 }, { label: "3 s", value: 3000 }, { label: "5 s", value: 5000 }]
                value: Prefs.autoHideAfter
                onPicked: v => Prefs.autoHideAfter = v
            }
        }

        SettingRow {
            visible: Style.current === "aluminium"
            icon: "\u{F1513}"
            title: "Lively status bar"
            text: "The desks after the date (the one in front a pill of moving colours), a pill in the middle with what plays or each new notification for a moment, and a chevron that slides out snip, random wallpaper and colour picker. They move with a little bounce."

            Toggle {
                checked: Prefs.gbLively
                onToggled: Prefs.gbLively = !Prefs.gbLively
            }
        }

        SettingRow {
            visible: Style.current === "aluminium" && Prefs.gbLively
            title: "Moving colours"
            text: "Off: the pills keep their colours still, and the bar isn't redrawn while nothing changes."

            Toggle {
                checked: Prefs.gbFlow
                onToggled: Prefs.gbFlow = !Prefs.gbFlow
            }
        }
    }

    // the dock (tahoe, pacman; same switches on its right-click); magnify is
    // tahoe's only, and tahoe words it as macOS's Desktop & Dock
    Section {
        visible: Style.current === "tahoe" || Style.current === "pacman"
        title: Style.current === "tahoe" ? "Desktop & Dock" : "Dock"

        SettingRow {
            visible: Style.current === "tahoe"
            icon: "\u{F0D2E}"
            title: "Size"

            below: Chips {
                options: [{ label: "Small", value: 0.8 }, { label: "Medium", value: 1 }, { label: "Large", value: 1.2 }]
                value: Prefs.dockSize ?? 1
                onPicked: v => Prefs.dockSize = v
            }
        }

        SettingRow {
            visible: Style.current === "tahoe"
            icon: "\u{F0349}"
            title: "Magnification"
            text: "Icons grow under the pointer, the nearest most."

            below: Chips {
                options: [{ label: "Off", value: 0 }, { label: "Small", value: 1.4 }, { label: "Medium", value: 1.8 }, { label: "Large", value: 2.2 }]
                value: Prefs.dockMagnify ? (Prefs.dockMagnifyAmount ?? 1.8) : 0
                onPicked: v => {
                    Prefs.dockMagnify = v > 0;
                    if (v > 0)
                        Prefs.dockMagnifyAmount = v;
                }
            }
        }

        SettingRow {
            visible: Style.current === "tahoe"
            icon: "\u{F0E57}"
            title: "Minimize windows using"
            text: (Prefs.dockMinimize ?? "genie") === "scale" ? "Scale: the window shrinks straight into the dock." : "Genie: the window pours into the dock like a funnel."

            below: Chips {
                options: [{ label: "Genie effect", value: "genie" }, { label: "Scale effect", value: "scale" }]
                value: Prefs.dockMinimize ?? "genie"
                onPicked: v => Prefs.dockMinimize = v
            }
        }

        SettingRow {
            icon: "\u{F0EAD}"
            title: Style.current === "tahoe" ? "Automatically hide and show the Dock" : "Hide the dock"
            text: "It waits below the screen and comes up when the pointer touches the bottom edge. Windows get its room."

            Toggle {
                checked: Prefs.dockAutoHide
                onToggled: Prefs.dockAutoHide = !Prefs.dockAutoHide
            }

            below: Chips {
                visible: Prefs.dockAutoHide
                options: [{ label: "Quick", value: 0 }, { label: "1 s", value: 1000 }, { label: "3 s", value: 3000 }, { label: "5 s", value: 5000 }]
                value: Prefs.autoHideAfter
                onPicked: v => Prefs.autoHideAfter = v
            }
        }

        SettingRow {
            visible: Style.current === "tahoe"
            icon: "\u{F0AB0}"
            title: "Glass"
            text: (Prefs.macGlass ?? "liquid") === "liquid" ? "Liquid: the dock is a slab of curved glass that bends the wallpaper under it, its rim catching the light (macOS Tahoe's). While the dock hides, it's frosted instead (it comes up over windows)."
                : Prefs.macGlass === "clear" ? "Clear: the dock and the panels let more of what's behind show." : "Frosted: the dock and the panels are frosted, as before Tahoe."

            below: Chips {
                options: [{ label: "Liquid", value: "liquid" }, { label: "Frosted", value: "frosted" }, { label: "Clear", value: "clear" }]
                value: Prefs.macGlass ?? "liquid"
                onPicked: v => Prefs.macGlass = v
            }
        }

        SettingRow {
            visible: Style.current === "tahoe"
            icon: "\u{F0E0E}"
            title: "Animate opening applications"
            text: "An app bounces in the dock while it starts."

            Toggle {
                checked: Prefs.dockBounce ?? true
                onToggled: Prefs.dockBounce = !(Prefs.dockBounce ?? true)
            }
        }

        SettingRow {
            visible: Style.current === "tahoe"
            icon: "\u{F0765}"
            title: "Show indicators for open applications"
            text: "A dot under each app with a window open."

            Toggle {
                checked: Prefs.dockIndicators ?? true
                onToggled: Prefs.dockIndicators = !(Prefs.dockIndicators ?? true)
            }
        }

        SettingRow {
            visible: Style.current === "pacman"
            icon: "\u{F0335}"
            title: "Glyph lights"
            text: "A strip under the dock flashes each app's own pattern when a notification arrives; red when it's urgent. Do not disturb keeps it dark."

            Toggle {
                checked: Prefs.glyphLights
                onToggled: Prefs.glyphLights = !Prefs.glyphLights
            }
        }
    }

    // macOS's Menu Bar settings, for the tahoe style's (styles/tahoe/MenuBar.qml)
    Section {
        visible: Style.current === "tahoe"
        title: "Menu Bar"

        SettingRow {
            icon: "\u{F0E0D}"
            title: "Automatically hide and show the menu bar"
            text: (Prefs.menuBarHide ?? "never") === "always" ? "Always: it keeps no room and comes down when the pointer touches the top edge." : "Never: it always shows, and windows keep below it."

            below: Chips {
                options: [{ label: "Never", value: "never" }, { label: "Always", value: "always" }]
                value: Prefs.menuBarHide ?? "never"
                onPicked: v => Prefs.menuBarHide = v
            }
        }
    }

    Section {
        title: "Clock"
        note: "Its format (24 or 12 hours, the date before it): Settings → General → Time."

        SettingRow {
            icon: "\u{F0954}"
            title: "Seconds"
            text: "The bar's clock shows the seconds too, on every look's bar. The clock card's own: Settings → Services → Timeworld."

            Toggle {
                checked: Prefs.clockSeconds
                onToggled: Prefs.clockSeconds = !Prefs.clockSeconds
            }
        }

        // after serpantinum's LED-badge clock
        SettingRow {
            icon: "\u{F01D8}"
            title: "Dot-matrix"
            text: "The bar's clock in dots, like an LED badge (Doto), on the onmeds bar."

            Toggle {
                checked: Prefs.clockDots
                onToggled: Prefs.clockDots = !Prefs.clockDots
            }
        }
    }

    // each tool as a tools-card tile, a bar button, both or neither (after end-4)
    Section {
        title: "Tools"
        note: "Tools, the first: the button that opens the tools list. Card: at the top of the controls card (the gear on the bar). Bar: the shield on the bar, yellow or red for security alerts (off on a fresh install). The others: Card, a tile in the tools list; Bar, a round button on the bar."

        SettingRow {
            icon: "\u{F0756}"
            title: "Hide the to-do list on the bar"
            text: "On: no to-do button on the bar; the list is still in the clock's card (To Do), and Super+Ctrl+N adds one. Off: the button sits before the settings with how many are left; a click opens the list, a right-click adds one."

            Toggle {
                checked: !Prefs.barTodo
                onToggled: Prefs.barTodo = !Prefs.barTodo
            }
        }

        SettingRow {
            icon: "\u{F009A}"
            title: "Hide the bell when there are none"
            text: "On: the notifications button goes while there are none and comes back with the first one. Off: always there."

            Toggle {
                checked: Prefs.bellAutoHide
                onToggled: Prefs.bellAutoHide = !Prefs.bellAutoHide
            }
        }

        // two across, as end-4's utility buttons
        Grid {
            id: toolGrid

            width: parent.width
            columns: 2

            Repeater {
                // first the tools list's own button (the controls card, the bar's shield)
                model: [{ name: "Tools", glyph: "\u{F0BC5}", self: true }].concat(Tools.available)

                delegate: SettingRow {
                    id: toolRow

                    required property var modelData
                    readonly property bool inCard: modelData.self ? Prefs.toolsInControls : !(Prefs.toolsHidden ?? []).includes(modelData.name)
                    readonly property bool onBar: modelData.self ? Prefs.toolsButton : (Prefs.toolsOnBar ?? []).includes(modelData.name)

                    width: toolGrid.width / 2
                    icon: modelData.glyph
                    title: modelData.name

                    Row {
                        spacing: 16

                        Row {
                            spacing: 8

                            Label {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Card"
                                font.pixelSize: Theme.smallSize
                                color: Theme.textMuted
                            }

                            Toggle {
                                checked: toolRow.inCard
                                onToggled: {
                                    if (toolRow.modelData.self)
                                        Prefs.toolsInControls = !toolRow.inCard;
                                    else
                                        Tools.setInCard(toolRow.modelData.name, !toolRow.inCard);
                                }
                            }
                        }

                        Row {
                            spacing: 8

                            Label {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Bar"
                                font.pixelSize: Theme.smallSize
                                color: Theme.textMuted
                            }

                            Toggle {
                                checked: toolRow.onBar
                                onToggled: {
                                    if (toolRow.modelData.self)
                                        Prefs.toolsButton = !toolRow.onBar;
                                    else
                                        Tools.setOnBar(toolRow.modelData.name, !toolRow.onBar);
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    Section {
        title: "Tray"

        SettingRow {
            title: "Tint tray icons"
            text: "In the theme's colour instead of each app's own."

            Toggle {
                checked: Prefs.trayTint
                onToggled: Prefs.trayTint = !Prefs.trayTint
            }
        }

        SettingRow {
            title: "New tray icons on the bar"
            text: "Off: Wi-Fi and Bluetooth stay on the bar, the rest go in the tray's overflow (the arrow). Ctrl+click any tray icon to move it on or off the bar."

            Toggle {
                checked: Prefs.trayPinNew
                onToggled: Prefs.trayPinNew = !Prefs.trayPinNew
            }
        }
    }

    // ── Your own items (services/BarItems.qml) ─────────────────────────────
    Section {
        id: own

        // one item changed: the whole list written back
        function change(index, key, value) {
            const list = (Prefs.barItems ?? []).map(i => Object.assign({}, i));
            if (!list[index])
                return;
            list[index][key] = value;
            Prefs.barItems = list;
        }

        function add(command, every) {
            Prefs.barItems = (Prefs.barItems ?? []).concat([{ id: "i" + Date.now(), command: command, every: every, click: "", on: true }]);
        }

        title: "Your own items"
        note: "A command's output on the bar, in every style: plain text, or JSON with text, icon, colour, tooltip, level (0-100, a thin bar), alert (the warning colour) and hide. A bare name runs from ~/.config/auch/bar first. Right-click an item to run it again now."

        Repeater {
            model: Prefs.barItems ?? []

            Column {
                id: item

                required property var modelData
                required property int index
                readonly property var out: BarItems.outputs[modelData.id] ?? null

                width: parent.width
                spacing: 0

                SettingRow {
                    icon: "\u{F018D}"
                    title: (item.modelData.command ?? "").trim() || "New item"
                    text: !item.modelData.on ? "Off"
                        : item.out ? "Shows: " + ((item.out.icon ? item.out.icon + " " : "") + item.out.text || "(nothing)") + (item.out.alert ? "  · alert" : "")
                        : "Not run yet"

                    Row {
                        spacing: 6

                        Toggle {
                            anchors.verticalCenter: parent.verticalCenter
                            checked: item.modelData.on !== false
                            onToggled: own.change(item.index, "on", !(item.modelData.on !== false))
                        }

                        ActionButton {
                            icon: "\u{F01B4}"
                            text: "Remove"
                            onClicked: Prefs.barItems = (Prefs.barItems ?? []).filter((_, i) => i !== item.index)
                        }
                    }

                    below: Column {
                        width: parent.width
                        spacing: 8

                        TextField {
                            text: item.modelData.command ?? ""
                            placeholder: "The command: a script's name, or any shell line"
                            mono: true
                            onEdited: t => own.change(item.index, "command", t)
                        }

                        Row {
                            spacing: 10

                            Stepper {
                                anchors.verticalCenter: parent.verticalCenter
                                value: Number(item.modelData.every) || 0
                                from: 0
                                to: 3600
                                step: Number(item.modelData.every) >= 60 ? 30 : 5
                                text: value > 0 ? "every " + value + " s" : "keeps running"
                                onStepped: v => own.change(item.index, "every", v)
                            }

                            Label {
                                anchors.verticalCenter: parent.verticalCenter
                                text: (Number(item.modelData.every) || 0) > 0 ? "Run again this often." : "It keeps running; each line it prints replaces the last."
                                font.pixelSize: 11
                                font.weight: Font.Normal
                                color: Look.muted
                            }
                        }

                        TextField {
                            text: item.modelData.click ?? ""
                            placeholder: "On a click (optional): a command, e.g. kitty -e btop"
                            mono: true
                            onEdited: t => own.change(item.index, "click", t)
                        }
                    }
                }
            }
        }

        SettingRow {
            icon: "\u{F0415}"
            title: "Add one"
            text: "Three come with it: igpu.sh (how busy the graphics are), watts.sh (the battery's draw) and claude-usage.py (Claude Code's tokens in its 5-hour block, today and this week, from its own logs). Claude Code plan adds --limits: the plan's own session and week percentages and when they reset, asked with Claude Code's login at most every 5 minutes (a reading, no message)."

            below: Flow {
                width: parent.width
                spacing: 6

                ActionButton {
                    icon: "\u{F0415}"
                    text: "Empty"
                    onClicked: own.add("", 10)
                }

                ActionButton {
                    icon: "\u{F08AE}"
                    text: "Graphics busy"
                    onClicked: own.add("igpu.sh", 3)
                }

                ActionButton {
                    icon: "\u{F140B}"
                    text: "Battery draw"
                    onClicked: own.add("watts.sh", 5)
                }

                ActionButton {
                    icon: "\u{F1719}"
                    text: "Claude Code usage"
                    onClicked: own.add("claude-usage.py", 60)
                }

                ActionButton {
                    icon: "\u{F1719}"
                    text: "Claude Code plan"
                    onClicked: own.add("claude-usage.py --limits", 60)
                }
            }
        }
    }

    Section {
        title: "Notifications"

        SettingRow {
            icon: "\u{F009A}"
            title: "Unread count on the bell"
            text: "Off: just a dot while any are unread."

            Toggle {
                checked: Prefs.notifCount
                onToggled: Prefs.notifCount = !Prefs.notifCount
            }
        }
    }

    Section {
        title: "Workspaces"

        SettingRow {
            icon: "\u{F0570}"
            title: "Style"
            text: "Numbers: numbered discs. Dots: no numbers at all. Stars: each a star, its windows past the first as moons circling it. Bubbles: the dots, with Bubbles hopping over to the one you're on."

            below: Chips {
                options: [
                    { label: "Numbers", value: "pills", icon: "\u{F03A0}" },
                    { label: "Dots", value: "dots", icon: "\u{F01D8}" },
                    { label: "Stars", value: "stars", icon: "\u{F04CE}" },
                    { label: "Bubbles", value: "bubbles", icon: "\u{F0644}" }
                ]
                value: ["dots", "stars", "bubbles"].includes(Prefs.workspaceStyle) ? Prefs.workspaceStyle : "pills"
                onPicked: v => Prefs.workspaceStyle = v
            }
        }

        SettingRow {
            title: "App icons"
            text: "A workspace with windows shows its app's icon instead of its number (Numbers style)."

            Toggle {
                checked: Prefs.workspaceIcons
                onToggled: Prefs.workspaceIcons = !Prefs.workspaceIcons
            }
        }

        SettingRow {
            visible: Prefs.workspaceIcons
            title: "Tint app icons"
            text: "In the workspace's colours instead of the app's own."

            Toggle {
                checked: Prefs.workspaceIconTint
                onToggled: Prefs.workspaceIconTint = !Prefs.workspaceIconTint
            }
        }

        SettingRow {
            title: "Always shown"
            text: "Workspaces 1 to this many show even when empty; others show while they have windows."

            below: Chips {
                options: [1, 2, 3, 4, 5, 6, 8, 10]
                value: Prefs.workspaces
                onPicked: n => Prefs.workspaces = n
            }
        }
    }

    // Corners: each look drawn as a tiny screen (Float pills, Boxer square bar,
    // Frame strip + border, Tabs band + border); the picked one in the accent.
    component CornerPicker: Flow {
        id: root

        property string value
        signal picked(string value)

        width: parent ? parent.width : implicitWidth
        spacing: 8

        Repeater {
            model: [
                { value: "float", label: "Float" },
                { value: "rect", label: "Boxer" },
                { value: "frame", label: "Frame" },
                { value: "tabs", label: "Tabs" }
            ]

            Rectangle {
                id: tile

                required property var modelData
                readonly property bool on: root.value === modelData.value

                width: 132
                height: 104
                radius: Theme.r(16)
                color: on ? Theme.withAlpha(Look.accent, 0.16) : tileMouse.containsMouse ? Theme.tileFillHigh : Theme.tileFill
                border.width: on ? 2 : 1
                border.color: on ? Look.accent : Theme.withAlpha(Theme.text, 0.08)

                Canvas {
                    id: pic

                    readonly property color ink: tile.on ? Look.accent : Theme.withAlpha(Theme.text, 0.6)
                    readonly property color screenFill: Theme.withAlpha(Theme.text, 0.07)
                    readonly property color windowLine: Theme.withAlpha(Theme.text, 0.4)
                    readonly property string kind: tile.modelData.value

                    x: 10
                    y: 10
                    width: tile.width - 20
                    height: 62

                    onInkChanged: requestPaint()
                    onScreenFillChanged: requestPaint()
                    onPaint: {
                        const g = getContext("2d");
                        const w = width, h = height;
                        g.reset();
                        // the screen
                        g.fillStyle = screenFill;
                        g.beginPath();
                        g.roundedRect(0, 0, w, h, 5, 5);
                        g.fill();
                        // nothing past the screen's rounded corners
                        g.clip();
                        g.fillStyle = ink;
                        g.strokeStyle = windowLine;
                        g.lineWidth = 1.2;
                        const win = (x, y, ww, hh, r) => {
                            g.beginPath();
                            if (r > 0)
                                g.roundedRect(x + 0.5, y + 0.5, ww - 1, hh - 1, r, r);
                            else
                                g.rect(x + 0.5, y + 0.5, ww - 1, hh - 1);
                            g.stroke();
                        };
                        // Frame, Tabs: a border below the bar, inner corners rounded
                        const ring = top => {
                            g.beginPath();
                            g.rect(0, top, w, h - top);
                            g.roundedRect(3, top, w - 6, h - top - 3, 4, 4);
                            g.fillRule = Qt.OddEvenFill;
                            g.fill();
                            g.fillRule = Qt.WindingFill;
                        };
                        if (kind === "float") {
                            for (const [a, b] of [[4, 30], [w / 2 - 18, w / 2 + 18], [w - 24, w - 4]]) {
                                g.beginPath();
                                g.roundedRect(a, 4, b - a, 8, 4, 4);
                                g.fill();
                            }
                            win(6, 18, w - 12, h - 24, 4);
                        } else if (kind === "rect") {
                            g.fillRect(4, 4, w - 8, 9);
                            win(6, 19, w - 12, h - 25, 0);
                        } else if (kind === "frame") {
                            g.fillRect(0, 0, w, 10);
                            ring(10);
                            win(8, 14, w - 16, h - 21, 3);
                        } else {
                            // the band, and three tabs with rounded feet
                            g.fillRect(0, 0, w, 3);
                            for (const [a, b] of [[0, 28], [w / 2 - 20, w / 2 + 20], [w - 24, w]]) {
                                g.beginPath();
                                g.moveTo(a, 0);
                                g.lineTo(b, 0);
                                g.lineTo(b, 7);
                                g.quadraticCurveTo(b, 11, b - 4, 11);
                                g.lineTo(a + 4, 11);
                                g.quadraticCurveTo(a, 11, a, 7);
                                g.closePath();
                                g.fill();
                            }
                            g.fillRect(0, 0, 3, 14);
                            g.fillRect(w - 3, 0, 3, 14);
                            ring(11);
                            win(8, 15, w - 16, h - 22, 3);
                        }
                    }
                }

                Label {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: pic.y + pic.height + 6
                    text: tile.modelData.label
                    font.pixelSize: 13
                    font.weight: tile.on ? Font.DemiBold : Font.Medium
                    color: tile.on ? Look.accent : Theme.text
                }

                MouseArea {
                    id: tileMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.picked(tile.modelData.value)
                }
            }
        }
    }
}
