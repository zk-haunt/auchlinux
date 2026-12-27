import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import qs.common
import qs.services
import qs.widgets
import "nd.js" as N
import Quickshell.Hyprland

// The pacman dock: a black pill above the bottom edge: app drawer, pinned apps,
// a line, other open apps. Greyscale icons; a white dot under open apps, red
// under the front one.
//   click    open / bring forward (next window on the front app)
//   middle   new window
//   right    app: new window, pin, close (NMenu, below); the pill: hiding, settings
// Hiding (Prefs.dockAutoHide, shared with tahoe; Appearance → Dock or its
// right-click): no room kept; the bottom edge brings it up.
PanelWindow {
    id: root

    required property ShellScreen modelData

    readonly property var c: N.palette(Theme.dark)
    readonly property var pinned: Tasks.apps.filter(a => a.pinned)
    readonly property var others: Tasks.apps.filter(a => !a.pinned)
    readonly property real pillHeight: N.dockIcon + 2 * N.dockPad
    readonly property bool autoHide: Prefs.dockAutoHide
    // Menus open from the dock: it stays up while any is.
    property int menusOpen: 0
    readonly property bool shown: !autoHide || hover.hovered || linger.running || menusOpen > 0

    function toggle(name) {
        if (Bus.card !== "" && Bus.card === Style.route(name).card && Bus.cardScreen === modelData.name) {
            Bus.card = "";
            return;
        }
        Bus.show(name);
        Bus.cardScreen = modelData.name;
    }

    screen: modelData
    anchors {
        bottom: true
        left: true
        right: true
    }
    implicitHeight: pillHeight + N.dockLift + 6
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
    exclusiveZone: pillHeight + N.dockLift
    color: "transparent"
    mask: Region {
        item: hitZone
    }
    WlrLayershell.namespace: "auch-dock"
    WlrLayershell.layer: WlrLayer.Top

    // What takes the pointer: the pill, or while it's hidden a strip along
    // the bottom edge under where it would be.
    Item {
        id: hitZone

        x: pill.x
        width: pill.width
        y: root.shown ? root.height - N.dockLift - root.pillHeight : root.height - 3
        height: root.height - y
    }

    HoverHandler {
        id: hover
    }

    // A moment's grace after the pointer leaves, before hiding.
    Timer {
        id: linger
        interval: Prefs.autoHideAfter || 450
    }

    Connections {
        target: hover
        function onHoveredChanged() {
            if (!hover.hovered)
                linger.restart();
        }
    }

    Rectangle {
        id: pill

        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height - N.dockLift - height + (root.shown ? 0 : root.pillHeight + N.dockLift + 8)
        Behavior on y {
            NumberAnimation {
                duration: root.shown ? 200 : 260
                easing.type: root.shown ? Easing.OutCubic : Easing.InCubic
            }
        }
        width: row.width + 2 * N.dockPad
        height: root.pillHeight
        radius: height / 2
        color: Theme.withAlpha(root.c.bg, 0.94)
        border.width: 1
        border.color: root.c.line

        // The pill's own right-click: the dock's options.
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.RightButton
            onClicked: dockMenu.open = !dockMenu.open
        }

        Row {
            id: row

            x: N.dockPad
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6

            // The app drawer.
            Slot {
                drawer: true
            }

            Repeater {
                model: root.pinned

                Slot {
                    required property var modelData
                    app: modelData
                }
            }

            Item {
                visible: root.others.length > 0
                width: 9
                height: N.dockIcon

                Rectangle {
                    anchors.centerIn: parent
                    width: 1
                    height: N.dockIcon * 0.55
                    color: root.c.line
                }
            }

            Repeater {
                model: root.others

                Slot {
                    required property var modelData
                    app: modelData
                }
            }
        }
    }

    // One icon on the dock.
    component Slot: Item {
        id: slot

        property var app: null
        property bool drawer: false
        readonly property int windows: app?.windows.length ?? 0

        // Gone with its menu open (its app quit): the count follows.
        Component.onDestruction: if (menu.open) root.menusOpen = Math.max(0, root.menusOpen - 1)

        width: N.dockIcon
        height: N.dockIcon

        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: slot.drawer ? (root.toggleShown ? root.c.on : root.c.raised) : Theme.withAlpha(root.c.text, mouse.containsMouse ? 0.1 : 0)
            Behavior on color {
                ColorAnimation { duration: 120 }
            }
        }

        PhosphorIcon {
            visible: slot.drawer
            anchors.centerIn: parent
            name: "dots_nine"
            size: 22
            fill: true
            color: root.toggleShown ? root.c.onInk : root.c.text
        }

        // The app's icon, in greyscale.
        IconImage {
            id: icon

            visible: !slot.drawer
            anchors.centerIn: parent
            implicitSize: N.dockIcon - 10
            source: slot.app?.icon ?? ""
            asynchronous: true
            mipmap: true
            layer.enabled: true
            layer.effect: MultiEffect {
                saturation: -1
                contrast: 0.1
            }
        }

        Rectangle {
            visible: slot.windows > 0
            anchors.horizontalCenter: parent.horizontalCenter
            y: parent.height + 2
            width: 4
            height: 4
            radius: 2
            color: slot.app?.active ? N.red : root.c.text
        }

        MouseArea {
            id: mouse

            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
            onClicked: m => {
                if (slot.drawer) {
                    root.toggle("launcher");
                } else if (m.button === Qt.RightButton) {
                    menu.open = !menu.open;
                } else if (m.button === Qt.MiddleButton) {
                    Tasks.launch(slot.app);
                } else {
                    menu.open = false;
                    Bus.card = "";
                    Tasks.activate(slot.app);
                }
            }
        }

        // The app's name, or its one window's title, escaped: tooltips are
        // styled text, and apps (and web pages) set their own titles.
        Tooltip {
            target: slot
            up: true
            hovered: mouse.containsMouse && !menu.open
            text: slot.drawer ? "Apps" : Markup.esc(slot.windows === 1 && slot.app.windows[0].title ? slot.app.windows[0].title : (slot.app?.name ?? ""))
        }

        NMenu {
            id: menu

            anchorItem: slot
            onOpenChanged: root.menusOpen += open ? 1 : -1
            items: !slot.app ? [] : [
                { text: "New window", enabled: !!slot.app.entry, run: () => Tasks.launch(slot.app) },
                { text: Tasks.isPinned(slot.app) ? "Unpin" : "Pin", enabled: !!slot.app.entry,
                    run: () => Tasks.isPinned(slot.app) ? Tasks.unpin(slot.app) : Tasks.pin(slot.app) },
                { separator: true },
                { text: slot.windows > 1 ? "Close all" : "Close", enabled: slot.windows > 0, run: () => Tasks.closeAll(slot.app) }
            ]
        }
    }

    readonly property bool toggleShown: Bus.card === Style.route("launcher").card && Bus.cardScreen === modelData.name

    NMenu {
        id: dockMenu

        anchorItem: pill
        onOpenChanged: root.menusOpen += open ? 1 : -1
        items: [
            { text: Prefs.dockAutoHide ? "Always show the dock" : "Hide the dock", run: () => Prefs.dockAutoHide = !Prefs.dockAutoHide },
            // the magic pen (Super+Ctrl+S): circle something to search it
            { text: "Magic pen", run: () => Quickshell.execDetached([Paths.script("shell/auch-shell.sh"), "region", "search"]) },
            { separator: true },
            { text: "Dock settings", run: () => { Bus.settingsPage = "bar"; Bus.settingsOpen = true; } }
        ]
    }

    // A pacman menu above a dock icon: a black card, hairline border, Space
    // Grotesk rows, the hovered row white. `items`: { text, run, enabled? } or
    // { separator: true }. Closes on a pick, a click elsewhere or a panel opening.
    component NMenu: PopupWindow {
        id: root

        required property Item anchorItem
        property var items: []
        property bool open: false

        readonly property var c: N.palette(Theme.dark)

        anchor.item: anchorItem
        anchor.rect.y: -8
        anchor.rect.width: anchorItem.width
        anchor.edges: Edges.Top
        anchor.gravity: Edges.Top
        implicitWidth: 210
        implicitHeight: column.implicitHeight + 12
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
            radius: 16
            color: root.c.surface
            border.width: 1
            border.color: root.c.line
        }

        Column {
            id: column

            x: 6
            y: 6
            width: parent.width - 12

            Repeater {
                model: root.items

                delegate: Item {
                    id: row

                    required property var modelData
                    readonly property bool line: modelData.separator === true
                    readonly property bool enabled: !line && modelData.enabled !== false

                    width: column.width
                    height: line ? 9 : 34

                    Rectangle {
                        visible: row.line
                        anchors.verticalCenter: parent.verticalCenter
                        x: 8
                        width: parent.width - 16
                        height: 1
                        color: root.c.line
                    }

                    Rectangle {
                        visible: !row.line
                        anchors.fill: parent
                        radius: 10
                        color: mouse.containsMouse && row.enabled ? root.c.on : "transparent"
                    }

                    Text {
                        visible: !row.line
                        x: 12
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 24
                        text: row.modelData.text ?? ""
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        font.family: "Space Grotesk"
                        font.pixelSize: 13
                        color: !row.enabled ? root.c.muted : mouse.containsMouse ? root.c.onInk : root.c.text
                    }

                    MouseArea {
                        id: mouse

                        anchors.fill: parent
                        enabled: !row.line
                        hoverEnabled: true
                        onClicked: {
                            if (!row.enabled)
                                return;
                            root.open = false;
                            row.modelData.run?.();
                        }
                    }
                }
            }
        }
    }
}
