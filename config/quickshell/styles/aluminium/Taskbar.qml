import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.common
import qs.services
import qs.widgets
import "m3.js" as M3
import Quickshell.Widgets
import QtQuick.Effects

// The aluminium taskbar: 50 dp along the bottom, opaque, one group in the
// middle: launcher pill, pinned apps, a divider, other open apps.
// Hiding (Prefs.taskbarAutoHide; Settings → Appearance or its right-click): no
// room kept, waits below the screen; the pointer at the bottom edge brings it
// up. Stays up while the launcher or a menu is open.
PanelWindow {
    id: root

    required property ShellScreen modelData

    readonly property bool autoHide: Prefs.taskbarAutoHide
    // menus open from the shelf (an app's, its own): it stays up with any
    property int menusOpen: 0
    // the launcher or a panel open on this screen: it stays up with them
    readonly property bool cardHere: Bus.card !== "" && Bus.cardScreen === modelData.name
    readonly property bool shown: !autoHide || hover.hovered || linger.running || cardHere || menusOpen > 0

    readonly property var pinned: Tasks.apps.filter(a => a.pinned)
    readonly property var others: Tasks.apps.filter(a => !a.pinned)
    // Where the launcher pill starts on the screen, for the launcher, which
    // lines its left edge up with it.
    readonly property real launcherX: group.x + launcher.x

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
    implicitHeight: M3.taskbarHeight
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
    exclusiveZone: M3.taskbarHeight
    color: "transparent"
    mask: Region {
        item: hitZone
    }
    WlrLayershell.namespace: "auch-taskbar"
    WlrLayershell.layer: WlrLayer.Top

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

    // The shelf itself: below the screen while it's hidden.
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

        Rectangle {
            anchors.fill: parent
            color: Theme.surfaceContainerLowest
        }

        // the shelf's own right-click, on its empty part: autohide, and its
        // settings (an app's right-click is the app's own menu)
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.RightButton
            onClicked: m => {
                shelfMenu.at = m.x;
                shelfMenu.open = !shelfMenu.open;
            }
        }

        ShelfMenu {
            id: shelfMenu

            anchorItem: slide
            onOpenChanged: root.menusOpen += open ? 1 : -1
        }

        Row {
            id: group

            anchors.centerIn: parent
            height: parent.height
            spacing: 0

            // The launcher: a tonal pill with the G, filled with the accent while
            // open.
            Item {
                width: M3.launcherWidth + 16
                height: parent.height

                GButton {
                    id: launcher

                    anchors.centerIn: parent
                    width: M3.launcherWidth
                    height: M3.launcherHeight
                    fill: Theme.secondaryContainer
                    checked: Bus.card === Style.route("launcher").card && Bus.cardScreen === root.modelData.name
                    onClicked: root.toggle("launcher")

                    // The "G" (Material Design Icons' Google glyph, in the
                    // icon font), in the pill's colours: one colour, as the
                    // pill is tonal.
                    Icon {
                        anchors.centerIn: parent
                        text: "\u{F02AD}"
                        font.pixelSize: 20
                        color: launcher.checked ? launcher.ink : Theme.secondaryContainerContent
                    }
                }

                Tooltip {
                    target: launcher
                    up: true
                    hovered: launcher.hovered && !launcher.checked
                    text: "Apps"
                }
            }

            Repeater {
                model: root.pinned

                AppButton {
                    required property var modelData
                    app: modelData
                    taskbar: root
                }
            }

            // Between the pinned apps and the rest.
            Item {
                visible: root.pinned.length > 0 && root.others.length > 0
                width: 16
                height: parent.height

                Rectangle {
                    anchors.centerIn: parent
                    width: 2
                    height: 18
                    radius: 1
                    color: Theme.withAlpha(Theme.text, 0.25)
                }
            }

            Repeater {
                model: root.others

                AppButton {
                    required property var modelData
                    app: modelData
                    taskbar: root
                }
            }
        }
    }

    // One taskbar app (Tasks.qml): its round icon, a line under it while it has
    // windows (long and bright when focused).
    //   click    open / bring forward / next window     middle   a new window
    //   right    new window, pin, close (AppMenu)
    //   hover    a card of live window pictures (up to four), as ChromeOS's
    component AppButton: Item {
        id: root

        required property var app
        // the taskbar, which stays up while this button's menu is open (when it
        // hides by itself)
        property var taskbar: null

        readonly property bool running: app.windows.length > 0

        // the windows' pictures (hover): wanted a moment after the pointer
        // arrives, gone a moment after it has left both the button and the card
        property bool previewing: false
        property bool overPreview: false
        onPreviewingChanged: if (root.taskbar)
            root.taskbar.menusOpen += previewing ? 1 : -1

        Timer {
            id: previewDelay
            interval: 600
            onTriggered: root.previewing = plate.hovered && root.running && !menu.open
        }

        Timer {
            id: previewLeave
            interval: 320
            onTriggered: if (!plate.hovered && !root.overPreview) root.previewing = false
        }

        Connections {
            target: plate
            function onHoveredChanged() {
                if (plate.hovered)
                    previewDelay.restart();
                else
                    previewLeave.restart();
            }
        }

        LazyLoader {
            active: root.previewing && root.running

            PopupWindow {
                anchor.item: plate
                anchor.rect.y: -12
                anchor.rect.width: plate.width
                anchor.edges: Edges.Top
                anchor.gravity: Edges.Top
                implicitWidth: shots.implicitWidth + 24
                implicitHeight: shots.implicitHeight + 24
                color: "transparent"
                visible: true

                Rectangle {
                    anchors.fill: parent
                    radius: 16
                    color: Theme.surfaceContainer
                    border.width: 1
                    border.color: Theme.withAlpha(Theme.text, 0.08)

                    HoverHandler {
                        onHoveredChanged: {
                            root.overPreview = hovered;
                            if (!hovered)
                                previewLeave.restart();
                        }
                    }

                    Row {
                        id: shots
                        x: 12
                        y: 12
                        spacing: 10

                        Repeater {
                            model: root.app.windows.slice(0, 4)

                            Column {
                                id: shot

                                required property var modelData

                                width: 200
                                spacing: 6

                                Item {
                                    width: parent.width
                                    height: 20

                                    IconImage {
                                        id: shotIcon
                                        anchors.verticalCenter: parent.verticalCenter
                                        implicitSize: 16
                                        source: root.app.icon
                                    }

                                    // a window's title, set by its app: plain text (Label)
                                    Label {
                                        anchors.left: shotIcon.right
                                        anchors.leftMargin: 6
                                        anchors.right: closeWin.left
                                        anchors.rightMargin: 4
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: AppInfo.title(shot.modelData.title, root.app.name)
                                        elide: Text.ElideRight
                                        font.pixelSize: 12
                                    }

                                    GButton {
                                        id: closeWin
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 20
                                        height: 20
                                        onClicked: shot.modelData.close()

                                        MIcon {
                                            anchors.centerIn: parent
                                            name: "close"
                                            size: 14
                                            color: Theme.textMuted
                                        }
                                    }
                                }

                                Rectangle {
                                    width: parent.width
                                    height: 112
                                    radius: 10
                                    color: Theme.withAlpha(Theme.text, 0.06)
                                    border.width: shotMouse.containsMouse ? 2 : 0
                                    border.color: Theme.primary
                                    clip: true

                                    ScreencopyView {
                                        anchors.fill: parent
                                        anchors.margins: 2
                                        captureSource: shot.modelData
                                        live: true
                                    }

                                    MouseArea {
                                        id: shotMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            shot.modelData.activate();
                                            root.previewing = false;
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        implicitWidth: M3.appPitch
        implicitHeight: M3.taskbarHeight

        GButton {
            id: plate

            anchors.centerIn: parent
            anchors.verticalCenterOffset: -2
            width: M3.appSize + 8
            height: width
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
                implicitSize: M3.appSize - 4
                source: root.app.icon
                asynchronous: true
            }
        }

        // The running line.
        Rectangle {
            visible: root.running
            anchors.horizontalCenter: parent.horizontalCenter
            y: parent.height - height - 3
            width: root.app.active ? 16 : 6
            height: 2
            radius: 1
            color: root.app.active ? Theme.text : Theme.withAlpha(Theme.text, 0.45)
            Behavior on width {
                NumberAnimation { duration: 250; easing.type: Easing.OutCubic }
            }
        }

        // The app's name, or its one window's title, escaped: tooltips are
        // styled text, and apps (and web pages) set their own titles.
        Tooltip {
            target: plate
            up: true
            hovered: plate.hovered && !menu.open && !root.previewing
            text: Markup.esc(root.app.windows.length === 1 && root.app.windows[0].title ? root.app.windows[0].title : root.app.name)
        }

        AppMenu {
            id: menu

            app: root.app
            anchorItem: root
            onOpenChanged: if (root.taskbar)
                root.taskbar.menusOpen += open ? 1 : -1
        }

        // an app gone while its menu or its pictures were open
        Component.onDestruction: if (root.taskbar)
            root.taskbar.menusOpen -= (menu.open ? 1 : 0) + (root.previewing ? 1 : 0)
    }

    // A taskbar app's right-click menu (Material): name, new window, pin or unpin,
    // close. A click elsewhere or any panel opening closes it.
    component AppMenu: PopupWindow {
        id: root

        required property var app
        required property Item anchorItem
        property bool open: false

        readonly property var rows: {
            const r = [];
            if (app.entry)
                r.push({ icon: "open_in_new", text: "New window", run: () => Tasks.launch(app) });
            if (app.entry)
                r.push(Tasks.isPinned(app)
                    ? { icon: "keep_off", text: "Unpin", run: () => Tasks.unpin(app) }
                    : { icon: "keep", text: "Pin", run: () => Tasks.pin(app) });
            if (app.windows.length > 0)
                r.push({ icon: "close", text: app.windows.length > 1 ? "Close all" : "Close", run: () => Tasks.closeAll(app) });
            return r;
        }

        anchor.item: anchorItem
        anchor.rect.y: -6
        anchor.rect.width: anchorItem.width
        anchor.edges: Edges.Top
        anchor.gravity: Edges.Top
        implicitWidth: 220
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
            radius: 16
            color: Theme.surfaceContainerHigh

            Column {
                id: column

                x: 0
                y: 8
                width: parent.width

                // The app's name: plain text, as an app may name itself anything.
                Label {
                    x: 16
                    width: parent.width - 32
                    height: 32
                    verticalAlignment: Text.AlignVCenter
                    text: root.app.name
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    font.pixelSize: 12
                    color: Theme.textMuted
                }

                Repeater {
                    model: root.rows

                    delegate: GButton {
                        required property var modelData

                        width: column.width
                        height: 44
                        radius: 0
                        onClicked: {
                            root.open = false;
                            modelData.run();
                        }

                        Row {
                            x: 16
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 12

                            MIcon {
                                anchors.verticalCenter: parent.verticalCenter
                                name: modelData.icon
                                size: 20
                            }

                            Label {
                                anchors.verticalCenter: parent.verticalCenter
                                text: modelData.text
                                font.pixelSize: 14
                            }
                        }
                    }
                }
            }
        }
    }

    // The taskbar's own right-click menu: "Always show Taskbar" (ticked while on)
    // and the Appearance settings. A click elsewhere or any panel opening closes it.
    component ShelfMenu: PopupWindow {
        id: root

        required property Item anchorItem
        property bool open: false
        // where the right-click was, along the shelf
        property real at: 0

        readonly property var rows: [
            { icon: !Prefs.taskbarAutoHide ? "check_box" : "check_box_outline_blank", text: "Always show Taskbar", on: !Prefs.taskbarAutoHide, run: () => Prefs.taskbarAutoHide = !Prefs.taskbarAutoHide },
            { icon: "settings", text: "Taskbar settings", on: false, run: () => {
                    Bus.settingsPage = "bar";
                    Bus.settingsOpen = true;
                } }
        ]

        anchor.item: anchorItem
        anchor.rect.x: Math.max(0, Math.min(anchorItem.width - implicitWidth, at - implicitWidth / 2))
        anchor.rect.y: -6
        anchor.rect.width: implicitWidth
        anchor.edges: Edges.Top
        anchor.gravity: Edges.Top
        implicitWidth: 232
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
            radius: 16
            color: Theme.surfaceContainerHigh

            Column {
                id: column

                y: 8
                width: parent.width

                Repeater {
                    model: root.rows

                    delegate: GButton {
                        required property var modelData

                        width: column.width
                        height: 44
                        radius: 0
                        onClicked: {
                            root.open = false;
                            modelData.run();
                        }

                        Row {
                            x: 16
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 12

                            MIcon {
                                anchors.verticalCenter: parent.verticalCenter
                                name: modelData.icon
                                size: 20
                                color: modelData.on ? Theme.primary : Theme.text
                            }

                            Label {
                                anchors.verticalCenter: parent.verticalCenter
                                text: modelData.text
                                font.pixelSize: 14
                            }
                        }
                    }
                }
            }
        }
    }
}
