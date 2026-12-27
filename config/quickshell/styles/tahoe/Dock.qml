import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import qs.common
import qs.services
import qs.widgets
import "mac.js" as M

// The tahoe dock: a glass platter above the bottom edge: Apps (Spotlight),
// pinned apps, a divider, other open apps, a divider, Downloads and the Trash.
// Icons magnify under the pointer (Prefs.dockMagnify, dockMagnifyAmount), a
// dot under open apps (dockIndicators), a name on hover, a bounce on start
// (dockBounce), size dockSize: Settings → Appearance → Desktop & Dock.
//   click    open / bring forward (next window on the front app)
//   hover    live pictures of its windows (up to four)
//   middle   new window
//   right    app: new window, keep/remove, quit; Trash: open, empty; platter:
//            hiding, magnification
// Hiding (Prefs.dockAutoHide): no room kept; the bottom edge brings it up.
// Icons from MacTahoe/WhiteSur (install-icons.sh tahoe), else the icon theme.
// The window is taller than its room (for grown icons); only the platter
// takes clicks until the pointer is on it.
PanelWindow {
    id: root

    required property ShellScreen modelData

    // the minimised windows (Minimizer.qml puts them on the hidden workspace
    // "minimized"), each beside the trash as on a Mac; and who pours them in
    property var minimizer: null
    readonly property var minimized: Hyprland.toplevels.values.filter(t => (t.workspace?.name ?? t.lastIpcObject?.workspace?.name ?? "") === "special:minimized")

    readonly property var pinned: Tasks.apps.filter(a => a.pinned)
    readonly property var others: Tasks.apps.filter(a => !a.pinned)
    // Everything on the dock, in order: { kind: "apps" | "app" | "divider"
    // | "downloads" | "trash", app? }.
    readonly property var entries: {
        const e = [{ kind: "apps" }];
        for (const a of pinned)
            e.push({ kind: "app", app: a });
        if (others.length > 0) {
            e.push({ kind: "divider" });
            for (const a of others)
                e.push({ kind: "app", app: a });
        }
        e.push({ kind: "divider" });
        for (const t of minimized) {
            const addr = t.address.startsWith("0x") ? t.address : "0x" + t.address;
            const app = Tasks.apps.find(a => (a.windows ?? []).some(w => w === t || w?.address === t.address || w?.toplevel === t)) ?? null;
            e.push({ kind: "minimized", toplevel: t, address: addr, app: app, appId: t.wayland?.appId || t.lastIpcObject?.class || "" });
        }
        e.push({ kind: "downloads" }, { kind: "trash" });
        return e;
    }

    // Settings → Desktop & Dock: the icons' size (a share of macOS's 54 px)
    // and how big the one under the pointer grows (1: not at all)
    readonly property real iconSize: Math.round(M.dockIcon * Math.max(0.6, Math.min(1.4, Prefs.dockSize ?? 1)))
    readonly property real magnify: Prefs.dockMagnify ? Math.max(1, Math.min(2.4, Prefs.dockMagnifyAmount ?? M.magnify)) : 1
    readonly property real platterHeight: root.iconSize + 2 * M.dockPadding
    readonly property bool autoHide: Prefs.dockAutoHide
    // Menus open from the dock: it stays up while any is.
    property int menusOpen: 0
    readonly property bool shown: !autoHide || hover.hovered || linger.running || menusOpen > 0
    property bool trashFull: false

    // The width each kind of entry takes at rest.
    function baseWidth(kind) {
        return kind === "divider" ? 13 : root.iconSize + M.dockGap;
    }
    // At rest, the entries' centres along the window (the row is centred).
    readonly property var baseCentres: {
        const total = entries.reduce((t, e) => t + baseWidth(e.kind), 0);
        let x = (width - total) / 2;
        return entries.map(e => {
            const c = x + baseWidth(e.kind) / 2;
            x += baseWidth(e.kind);
            return c;
        });
    }
    // Where the pointer is along the dock, or -1.
    readonly property real pointer: hover.hovered ? hover.point.position.x : -1

    // how much of the growth goes left of the pointer: it grows around the pointer,
    // so the icon under it stays under it and is the biggest
    readonly property real growLeft: {
        if (pointer < 0)
            return 0;
        let x = (width - entries.reduce((t, e) => t + baseWidth(e.kind), 0)) / 2, extra = 0;
        for (let i = 0; i < entries.length; i++) {
            const w = baseWidth(entries[i].kind);
            const e = entries[i].kind === "divider" ? 0 : (grow(i) - 1) * root.iconSize;
            if (pointer >= x + w)
                extra += e;
            else if (pointer > x)
                extra += e * (pointer - x) / w;
            x += w;
        }
        return extra;
    }

    // How big entry `i` is drawn: 1 at rest, up to root.magnify under the
    // pointer. From the resting positions, so growing doesn't feed back.
    function grow(i) {
        if (!Prefs.dockMagnify || pointer < 0 || entries[i]?.kind === "divider")
            return 1;
        const d = Math.abs(pointer - baseCentres[i]) / (root.iconSize + M.dockGap);
        if (d >= M.falloff)
            return 1;
        const k = Math.cos(d / M.falloff * Math.PI / 2);
        return 1 + (root.magnify - 1) * k * k;
    }

    // the Mac icon file for an icon name (dark variants for places in dark mode):
    // MacTahoe when installed, else WhiteSur (both vinceliuice's)
    readonly property string iconRoot: Paths.home + "/.local/share/icons/"
    property string iconSet: "WhiteSur"
    readonly property string whiteSur: iconRoot + iconSet

    Process {
        running: true
        command: ["sh", "-c", "for t in MacTahoe WhiteSur; do [ -d \"$HOME/.local/share/icons/$t/apps/scalable\" ] && { echo $t; exit; }; done"]
        stdout: StdioCollector {
            onStreamFinished: if (text.trim()) root.iconSet = text.trim()
        }
    }
    // where a window being minimised lands: the slot before Downloads, in
    // the screen's own coordinates { x (centre), y (top), w, h }
    function minimizeTarget() {
        const i = entries.findIndex(e => e.kind === "downloads");
        const item = slots.itemAt(Math.max(0, i));
        if (!item)
            return { x: modelData.width / 2, y: modelData.height - 60, w: 40, h: 40 };
        const p = item.mapToItem(null, 0, 0);
        return { x: p.x + item.width / 2, y: modelData.height - height + p.y, w: root.iconSize * 0.8, h: root.iconSize * 0.8 };
    }

    function macIcon(entry) {
        if (entry.kind === "app" || entry.kind === "minimized") {
            const name = entry.app?.entry?.icon || entry.app?.appId || entry.appId || "";
            return name === "" || name.startsWith("/") ? "" : "file://" + whiteSur + "/apps/scalable/" + name + ".svg";
        }
        const places = whiteSur + (Theme.dark ? "-dark" : "") + "/places/scalable/";
        if (entry.kind === "apps")
            return "file://" + whiteSur + "/apps/scalable/view-app-grid.svg";
        if (entry.kind === "downloads")
            return "file://" + places + "folder-download.svg";
        if (entry.kind === "trash")
            return "file://" + places + (root.trashFull ? "user-trash-full.svg" : "user-trash.svg");
        return "";
    }

    function open(entry) {
        if (entry.kind === "minimized") {
            root.minimizer?.restore(entry);
            return;
        }
        Bus.card = "";
        if (entry.kind === "apps")
            Bus.show("launcher");
        else if (entry.kind === "downloads")
            Run.app(["xdg-open", Paths.home + "/Downloads"]);
        else if (entry.kind === "trash")
            Run.app(["xdg-open", "trash:///"]);
        else if (entry.app)
            Tasks.activate(entry.app);
    }

    screen: modelData
    anchors {
        bottom: true
        left: true
        right: true
    }
    implicitHeight: Math.ceil(root.iconSize * root.magnify) + 2 * M.dockPadding + M.dockLift + 28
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
    exclusiveZone: platterHeight + M.dockLift
    color: "transparent"
    mask: Region {
        item: hitZone
    }
    WlrLayershell.namespace: "auch-dock"
    WlrLayershell.layer: WlrLayer.Top

    // What takes the pointer: while hidden, a strip along the bottom edge
    // under where the platter would be; shown, the platter, and once the
    // pointer is on it the room above it the grown icons need.
    Item {
        id: hitZone

        x: platter.x
        width: platter.width
        y: !root.shown ? root.height - 3 : hover.hovered ? 0 : platter.y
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

    // Empty or full: the Trash's own folder, looked at every few seconds.
    Process {
        id: trashCheck

        command: ["find", Paths.home + "/.local/share/Trash/files", "-mindepth", "1", "-maxdepth", "1", "-print", "-quit"]
        stdout: StdioCollector {
            onStreamFinished: root.trashFull = text.trim() !== ""
        }
    }

    Timer {
        interval: 4000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: trashCheck.running = true
    }

    // The wallpaper as the screen shows it (awww crops to fill), for the
    // Liquid Glass to bend; never drawn itself.
    Image {
        id: wallBackdrop
        visible: false
        width: root.screen?.width ?? root.width
        height: root.screen?.height ?? 1080
        source: (Prefs.macGlass ?? "liquid") === "liquid" && !root.autoHide && Wallpapers.picture ? "file://" + Wallpapers.picture : ""
        fillMode: Image.PreserveAspectCrop
        mipmap: true
        asynchronous: true
        sourceSize.width: Math.min(1920, width)
        cache: false
    }

    // Everything that moves when the dock hides.
    Item {
        id: dock

        width: parent.width
        height: parent.height
        y: root.shown ? 0 : root.platterHeight + M.dockLift + 16
        Behavior on y {
            NumberAnimation {
                duration: root.shown ? 220 : 280
                easing.type: root.shown ? Easing.OutCubic : Easing.InCubic
            }
        }

        // light frosted glass tinted with the accent, or Tahoe's Liquid Glass
        // (Prefs.macGlass "liquid", LiquidGlass below) bending the wallpaper
        Glass {
            id: platter

            // only while the dock keeps its own room: a hidden dock comes up
            // over windows, and the glass would show the wallpaper through them
            readonly property bool liquid: (Prefs.macGlass ?? "liquid") === "liquid" && !root.autoHide && wallBackdrop.status === Image.Ready

            // centred at rest; while it magnifies, grown around the pointer
            // (root.growLeft)
            x: (parent.width - root.entries.reduce((t, e) => t + root.baseWidth(e.kind), 0) - 2 * M.dockPadding + M.dockGap) / 2 - root.growLeft
            Behavior on x {
                enabled: !hover.hovered
                NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
            }
            y: parent.height - M.dockLift - height
            width: row.width + 2 * M.dockPadding - M.dockGap
            height: root.platterHeight
            radius: height * 0.34
            color: liquid ? "transparent" : Qt.tint(Qt.rgba(1, 1, 1, Theme.dark ? 0.2 : (Prefs.macGlass === "clear" ? 0.24 : 0.42)), Theme.withAlpha(Theme.primary, 0.1))
            border.color: liquid ? "transparent" : Qt.rgba(1, 1, 1, Theme.dark ? 0.28 : 0.6)

            LiquidGlass {
                anchors.fill: parent
                visible: platter.liquid
                radius: platter.radius
                backdrop: wallBackdrop
                // the platter's place on the screen: the dock's window spans
                // the screen's width along its bottom edge
                at: Qt.point(platter.x + dock.x, (root.screen?.height ?? root.height) - root.height + dock.y + platter.y)
            }
            layer.enabled: true
            layer.effect: MultiEffect {
                shadowEnabled: true
                shadowBlur: 0.7
                shadowColor: Qt.rgba(0, 0, 0, 0.3)
                shadowVerticalOffset: 4
            }
            Behavior on width {
                enabled: !hover.hovered
                NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
            }

            // The platter's own right-click: the dock's options.
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.RightButton
                onClicked: dockMenu.open = !dockMenu.open
            }
        }

        Row {
            id: row

            anchors.horizontalCenter: platter.horizontalCenter
            // The icons stand on the platter's floor and grow upwards.
            y: platter.y + platter.height - M.dockPadding - height
            height: Math.ceil(root.iconSize * root.magnify)

            Repeater {
                id: slots

                model: root.entries

                delegate: Item {
                    id: slot

                    required property var modelData
                    required property int index
                    readonly property bool divider: modelData.kind === "divider"
                    readonly property real grown: root.grow(index)
                    readonly property real icon: root.iconSize * grown
                    // Set by a click on an app with no window yet; it bounces
                    // until one opens, at most 8 s.
                    property bool bouncing: false
                    readonly property int windows: modelData.kind === "app" ? (modelData.app?.windows.length ?? 0) : 0

                    onWindowsChanged: if (windows > 0) bouncing = false
                    // Gone with a menu open (its app quit): the count follows.
                    Component.onDestruction: root.menusOpen = Math.max(0, root.menusOpen - (menu.open ? 1 : 0) - (confirm.open ? 1 : 0) - (previewing ? 1 : 0))

                    // The windows' live pictures (hover): wanted a moment
                    // after the pointer arrives, gone a moment after it has
                    // left both the icon and the pictures.
                    property bool previewing: false
                    property bool overPreview: false
                    onPreviewingChanged: root.menusOpen += previewing ? 1 : -1

                    Timer {
                        id: previewDelay
                        interval: 650
                        onTriggered: slot.previewing = mouse.containsMouse && slot.windows > 0 && !menu.open && !confirm.open
                    }

                    Timer {
                        id: previewLeave
                        interval: 320
                        onTriggered: if (!mouse.containsMouse && !slot.overPreview) slot.previewing = false
                    }

                    Connections {
                        target: mouse
                        function onContainsMouseChanged() {
                            if (mouse.containsMouse)
                                previewDelay.restart();
                            else
                                previewLeave.restart();
                        }
                    }

                    LazyLoader {
                        active: slot.previewing && slot.windows > 0

                        PopupWindow {
                            anchor.item: face
                            anchor.rect.y: -14
                            anchor.rect.width: face.width
                            anchor.edges: Edges.Top
                            anchor.gravity: Edges.Top
                            implicitWidth: shots.implicitWidth + 24
                            implicitHeight: shots.implicitHeight + 24
                            color: "transparent"
                            visible: true

                            // a popup isn't blurred behind (Hyprland blurs layers only):
                            // nearly solid, so the pictures read over any window
                            Glass {
                                anchors.fill: parent
                                radius: 18
                                thickness: 0.94

                                HoverHandler {
                                    onHoveredChanged: {
                                        slot.overPreview = hovered;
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
                                        model: (slot.modelData.app?.windows ?? []).slice(0, 4)

                                        Column {
                                            id: shot

                                            required property var modelData

                                            width: 196
                                            spacing: 6

                                            Rectangle {
                                                width: parent.width
                                                height: 112
                                                radius: 10
                                                color: Theme.withAlpha(Theme.text, 0.08)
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
                                                        slot.previewing = false;
                                                    }
                                                }
                                            }

                                            // a window's title, set by its app: plain text (Label)
                                            Label {
                                                width: parent.width
                                                text: AppInfo.title(shot.modelData.title, slot.modelData.app?.name ?? "")
                                                elide: Text.ElideRight
                                                horizontalAlignment: Text.AlignHCenter
                                                font.pixelSize: 11
                                                color: Theme.text
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    width: divider ? 13 : icon + M.dockGap
                    height: row.height
                    Behavior on width {
                        enabled: !hover.hovered
                        NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
                    }

                    Timer {
                        running: slot.bouncing
                        interval: 8000
                        onTriggered: slot.bouncing = false
                    }

                    Rectangle {
                        visible: slot.divider
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 4
                        width: 1
                        height: root.iconSize - 8
                        color: Theme.withAlpha(Theme.text, 0.25)
                    }

                    Item {
                        id: face

                        visible: !slot.divider
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: -bounce
                        width: slot.icon
                        height: slot.icon

                        property real bounce: 0

                        SequentialAnimation on bounce {
                            running: slot.bouncing
                            loops: Animation.Infinite
                            NumberAnimation { to: -root.iconSize * 0.35; duration: 230; easing.type: Easing.OutQuad }
                            NumberAnimation { to: 0; duration: 230; easing.type: Easing.InQuad }
                            PauseAnimation { duration: 90 }
                            onStopped: face.bounce = 0
                        }

                        // WhiteSur's icon, or the theme's when it has none.
                        Image {
                            id: macImage

                            anchors.fill: parent
                            source: root.macIcon(slot.modelData)
                            sourceSize.width: 128
                            sourceSize.height: 128
                            asynchronous: true
                            mipmap: true
                            smooth: true
                            visible: status === Image.Ready
                        }

                        IconImage {
                            anchors.fill: parent
                            anchors.margins: parent.width * 0.04
                            visible: macImage.status === Image.Error || macImage.source == ""
                            source: !visible ? "" : slot.modelData.kind === "app" ? (slot.modelData.app?.icon ?? "")
                                : slot.modelData.kind === "minimized" ? (slot.modelData.app?.icon ?? AppInfo.icon(slot.modelData.appId))
                                : Quickshell.iconPath(({ apps: "view-app-grid", downloads: "folder-download",
                                    trash: root.trashFull ? "user-trash-full" : "user-trash" })[slot.modelData.kind] ?? "", "folder")
                            asynchronous: true
                            mipmap: true
                        }

                        MouseArea {
                            id: mouse

                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                            onClicked: m => {
                                if (m.button === Qt.RightButton) {
                                    if (slot.modelData.kind === "app" || slot.modelData.kind === "trash")
                                        menu.open = !menu.open;
                                } else if (m.button === Qt.MiddleButton && slot.modelData.app) {
                                    Tasks.launch(slot.modelData.app);
                                } else {
                                    // Settings → Desktop & Dock → Animate opening applications
                                    if (slot.modelData.kind === "app" && slot.windows === 0 && (Prefs.dockBounce ?? true))
                                        slot.bouncing = true;
                                    root.open(slot.modelData);
                                }
                            }
                        }
                    }

                    // A dot while it has windows (Settings → Desktop & Dock →
                    // Show indicators for open applications).
                    Rectangle {
                        visible: slot.windows > 0 && (Prefs.dockIndicators ?? true)
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: parent.height + 2
                        width: 4
                        height: 4
                        radius: 2
                        color: Theme.withAlpha(Theme.text, slot.modelData.app?.active ? 0.9 : 0.6)
                    }

                    // Its name above it. Apps name themselves and set their
                    // windows' titles: escaped (tooltips are styled text).
                    Tooltip {
                        target: face
                        up: true
                        hovered: mouse.containsMouse && !menu.open && !confirm.open && !slot.previewing
                        text: Markup.esc(({ apps: "Apps", downloads: "Downloads", trash: "Trash" })[slot.modelData.kind]
                            ?? (slot.modelData.kind === "minimized" ? (slot.modelData.toplevel?.title || slot.modelData.app?.name || "") : slot.modelData.app?.name ?? ""))
                    }

                    MacMenu {
                        id: menu

                        anchorItem: face
                        up: true
                        onOpenChanged: root.menusOpen += open ? 1 : -1
                        items: slot.modelData.kind === "trash" ? [
                            { text: "Open", run: () => root.open(slot.modelData) },
                            { separator: true },
                            { text: "Empty Trash…", enabled: root.trashFull, run: () => confirm.open = true }
                        ] : slot.modelData.kind !== "app" ? [] : [
                            { text: "New Window", enabled: !!slot.modelData.app.entry, run: () => Tasks.launch(slot.modelData.app) },
                            { text: Tasks.isPinned(slot.modelData.app) ? "Remove from Dock" : "Keep in Dock", enabled: !!slot.modelData.app.entry,
                                run: () => Tasks.isPinned(slot.modelData.app) ? Tasks.unpin(slot.modelData.app) : Tasks.pin(slot.modelData.app) },
                            { separator: true },
                            { text: "Quit", enabled: slot.windows > 0, run: () => Tasks.closeAll(slot.modelData.app) }
                        ]
                    }

                    // Emptying the Trash can't be undone: asked once more.
                    MacMenu {
                        id: confirm

                        anchorItem: face
                        up: true
                        onOpenChanged: root.menusOpen += open ? 1 : -1
                        items: [
                            { text: "Delete everything in the Trash for good?", enabled: false },
                            { separator: true },
                            { text: "Empty Trash", run: () => { Run.app(["gio", "trash", "--empty"]); root.trashFull = false; } },
                            { text: "Cancel", run: () => {} }
                        ]
                    }
                }
            }
        }
    }

    MacMenu {
        id: dockMenu

        anchorItem: platter
        up: true
        onOpenChanged: root.menusOpen += open ? 1 : -1
        items: [
            { text: Prefs.dockAutoHide ? "Turn Hiding Off" : "Turn Hiding On", run: () => Prefs.dockAutoHide = !Prefs.dockAutoHide },
            { text: Prefs.dockMagnify ? "Turn Magnification Off" : "Turn Magnification On", run: () => Prefs.dockMagnify = !Prefs.dockMagnify },
            { separator: true },
            { text: "Dock Settings…", run: () => { Bus.settingsPage = "bar"; Bus.settingsOpen = true; } }
        ]
    }

    // Liquid Glass (liquidglass.frag): the slab filling this item over `backdrop`
    // (a mipmapped Image of the wallpaper), this item's top left at `at`.
    component LiquidGlass: ShaderEffect {
        id: root

        required property Item backdrop
        property point at: Qt.point(0, 0)
        property real radius: 20

        readonly property size size: Qt.size(width, height)
        readonly property size srcSize: Qt.size(backdrop.width, backdrop.height)
        readonly property point srcOffset: at
        readonly property var src: backdrop
        property real bezel: Math.min(height * 0.42, 26)
        property real strength: 14
        property real dispersion: 0.35
        property real blurLod: 3.2
        property real saturation: 1.33
        property real tintMix: Theme.dark ? 0.32 : 0.22
        property color tint: Theme.dark ? Qt.rgba(0.12, 0.12, 0.14, 1) : Qt.rgba(1, 1, 1, 1)
        property real rim: Theme.dark ? 0.32 : 0.45
        property real topShade: Theme.dark ? 0.18 : 0.06

        fragmentShader: Qt.resolvedUrl("liquidglass.frag.qsb")
    }
}
