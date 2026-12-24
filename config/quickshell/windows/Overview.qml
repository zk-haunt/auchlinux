import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.common
import Quickshell.Widgets
import qs.widgets

// Workspace overview (Super+Tab): the screen dims and blurs, each workspace
// a small copy of its screen (OverviewView below). Esc or a click outside the
// workspaces closes. Layer "auch-overview" (blurred by hyprland.lua).
PanelWindow {
    id: root

    required property ShellScreen modelData

    readonly property bool open: Bus.card === "overview" && (Quickshell.screens.length === 1 || Hyprland.focusedMonitor?.name === modelData.name)

    screen: modelData
    visible: open || shade.opacity > 0.01
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.namespace: "auch-overview"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    Rectangle {
        id: shade

        anchors.fill: parent
        color: Theme.withAlpha(Theme.surfaceContainerLowest, 0.5)
        opacity: root.open ? 1 : 0

        Behavior on opacity {
            NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
        }

        MouseArea {
            anchors.fill: parent
            onClicked: Bus.card = ""
        }

        OverviewView {
            anchors.centerIn: parent
            open: root.open
            scale: root.open ? 1 : 0.96
            onCloseRequested: Bus.card = ""

            Behavior on scale {
                NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
            }

            MouseArea {
                anchors.fill: parent
                z: -1
            }
        }
    }

    // Each workspace as a mini screen: windows in place, live, with app icons,
    // the number faint behind; 1-10 always, plus any other that exists.
    //   arrows, Tab    move            Enter, click      go there
    //   1-9, 0         go to 1-10      click a window    go to it
    //   drag a window  move it to another workspace (you stay)
    //   middle click   close it        Shift+Enter       take your window there
    //   Esc            close
    component OverviewView: Item {
        id: view

        property bool open: false
        property int current: 0
        property int minWorkspaces: 10
        // Settings > Display > Overview (after end-4): columns and size
        readonly property int columns: Math.min(Math.max(2, Prefs.overviewColumns), Math.max(1, ids.length))
        readonly property real tileW: Math.max(180, Math.min(420, Prefs.overviewTile))

        readonly property var ids: {
            const s = new Set();
            for (let i = 1; i <= minWorkspaces; i++)
                s.add(i);
            for (const ws of Hyprland.workspaces.values)
                if (ws.id > 0)
                    s.add(ws.id);
            return Array.from(s).sort((a, b) => a - b);
        }
        readonly property int activeId: Hyprland.focusedWorkspace?.id ?? -1

        // dragged window { toplevel, icon, fromWs, w, h } or null; pointer pos and
        // the workspace under it
        property var dragging: null
        // only real pointer movement picks (see hover())
        property point hoverFrom: Qt.point(NaN, NaN)
        property point dragAt: Qt.point(0, 0)
        property int dropId: -1

        signal closeRequested

        // workspace under `p`, or -1
        function wsAt(p) {
            for (let i = 0; i < cells.count; i++) {
                const c = cells.itemAt(i);
                const q = c.box.mapFromItem(view, p.x, p.y);
                if (q.x >= 0 && q.y >= 0 && q.x <= c.box.width && q.y <= c.box.height)
                    return c.modelData;
            }
            return -1;
        }

        // move a window by address without following it
        function moveWindow(t, id) {
            const addr = t.address.startsWith("0x") ? t.address : "0x" + t.address;
            dispatch(`hl.dsp.window.move({ workspace = ${id}, follow = false, window = "address:${addr}" })`);
            refreshLater.restart();
        }

        function workspace(id) {
            return Hyprland.workspaces.values.find(w => w.id === id) ?? null;
        }

        // windows on workspace `id`, in monitor coordinates (0..1)
        function windowsOn(id) {
            const ws = workspace(id);
            const mon = ws?.monitor ?? Hyprland.focusedMonitor;
            if (!ws || !mon)
                return [];
            const mw = mon.width / (mon.scale || 1), mh = mon.height / (mon.scale || 1);
            return Hyprland.toplevels.values.filter(t => t.workspace?.id === id).map(t => {
                const o = t.lastIpcObject ?? {};
                const at = o.at ?? [0, 0], size = o.size ?? [mw, mh];
                const cls = t.wayland?.appId || o.class || "";
                return {
                    toplevel: t,
                    address: t.address,
                    icon: AppInfo.icon(cls),
                    name: AppInfo.name(cls),
                    floating: !!o.floating,
                    x: (at[0] - mon.x) / mw,
                    y: (at[1] - mon.y) / mh,
                    w: size[0] / mw,
                    h: size[1] / mh
                };
            }).sort((a, b) => a.floating - b.floating);   // floating ones on top
        }

        function dispatch(cmd) {
            Hyprland.dispatch(cmd);
        }

        function goTo(id) {
            // already there: just close (workspace_back_and_forth would jump back)
            if (id === activeId) {
                closeRequested();
                return;
            }
            afterClose(Hyprland.usingLua ? `hl.dsp.focus({ workspace = ${id} })` : `workspace ${id}`,
                       () => Hyprland.focusedWorkspace?.id === id);
        }

        function focusWindow(address) {
            const addr = address.startsWith("0x") ? address : "0x" + address;
            afterClose(Hyprland.usingLua ? `hl.dsp.focus({ window = "address:${addr}" })` : `focuswindow address:${addr}`, () => {
                const a = Hyprland.activeToplevel?.address ?? "";
                return (a.startsWith("0x") ? a : "0x" + a) === addr;
            });
        }

        // take your window along, and go
        function moveHere(id) {
            afterClose(Hyprland.usingLua ? `hl.dsp.window.move({ workspace = ${id} })` : `movetoworkspace ${id}`,
                       () => Hyprland.focusedWorkspace?.id === id);
        }

        // focus returns to your window when the view releases the keyboard, which
        // undid an early switch: close first, send once the keyboard is back, and
        // retry once if `done()` says it didn't stick
        property string afterCmd: ""
        property var afterDone: null
        property int afterTries: 0

        function afterClose(cmd, done) {
            afterCmd = cmd;
            afterDone = done;
            afterTries = 0;
            closeRequested();
            afterTimer.interval = 120;
            afterTimer.restart();
        }

        Timer {
            id: afterTimer
            onTriggered: {
                if (view.afterTries > 0 && view.afterDone())
                    return;
                view.dispatch(view.afterCmd);
                if (++view.afterTries < 3) {
                    interval = Theme.normal;
                    restart();
                }
            }
        }

        function hover(i, p) {
            const first = isNaN(hoverFrom.x);
            const still = !first && Math.abs(p.x - hoverFrom.x) < 2 && Math.abs(p.y - hoverFrom.y) < 2;
            hoverFrom = p;
            if (!first && !still && !dragging)
                current = i;
        }

        function move(dx, dy) {
            const n = ids.length;
            let i = current + dx + dy * columns;
            if (dy !== 0 && (i < 0 || i >= n))
                return;
            current = (i + n) % n;
        }

        Timer {
            id: refreshLater
            interval: 150
            onTriggered: Hyprland.refreshToplevels()
        }

        onOpenChanged: {
            dragging = null;
            dropId = -1;
            hoverFrom = Qt.point(NaN, NaN);
            if (open) {
                afterTimer.stop();   // opened again before the last one stuck
                Hyprland.refreshToplevels();
                current = Math.max(0, ids.indexOf(activeId));
                keys.forceActiveFocus();
            }
        }

        implicitWidth: grid.implicitWidth
        implicitHeight: column.implicitHeight

        Column {
            id: column

            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 22

            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "Workspaces"
                font.pixelSize: 26
                font.weight: Font.DemiBold
                color: Theme.text
            }

            Grid {
                id: grid

                anchors.horizontalCenter: parent.horizontalCenter
                columns: view.columns
                spacing: 18

                Repeater {
                    id: cells
                    model: view.ids

                    Item {
                        id: cell

                        required property int modelData
                        required property int index
                        readonly property Item box: screenBox
                        readonly property bool dropHere: view.dragging !== null && view.dropId === modelData && modelData !== view.dragging.fromWs
                        readonly property var ws: view.workspace(modelData)
                        readonly property var mon: ws?.monitor ?? Hyprland.focusedMonitor
                        readonly property var wins: {
                            AppInfo.generation;
                            Hyprland.toplevels.values.length;
                            return view.windowsOn(modelData);
                        }
                        readonly property bool active: modelData === view.activeId
                        readonly property bool selected: index === view.current

                        width: view.tileW
                        height: screenBox.height + 30

                        // the screen in miniature
                        Rectangle {
                            id: screenBox

                            width: parent.width
                            height: Math.round(width * ((cell.mon?.height ?? 1080) / (cell.mon?.width ?? 1920)))
                            radius: 16
                            color: cell.dropHere ? Theme.withAlpha(Theme.primary, 0.2) : Theme.withAlpha(Theme.surfaceContainerLowest, 0.72)
                            // marks where you are and where a dragged window would land
                            border.width: cell.dropHere ? 3 : 1
                            border.color: cell.dropHere ? Theme.primary : cell.active ? Theme.withAlpha(Theme.primary, 0.5) : Theme.islandBorder
                            clip: true

                            Behavior on border.color {
                                ColorAnimation { duration: Theme.fast }
                            }

                            MouseArea {
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onEntered: view.hover(cell.index, mapToItem(null, mouseX, mouseY))
                                onPositionChanged: mouse => view.hover(cell.index, mapToItem(null, mouse.x, mouse.y))
                                onClicked: view.goTo(cell.modelData)
                            }

                            Repeater {
                                model: view.open ? cell.wins : []

                                Rectangle {
                                    id: win

                                    required property var modelData

                                    z: 1   // over the number
                                    x: 6 + modelData.x * (screenBox.width - 12)
                                    y: 6 + modelData.y * (screenBox.height - 12)
                                    width: Math.max(18, modelData.w * (screenBox.width - 12))
                                    height: Math.max(14, modelData.h * (screenBox.height - 12))
                                    radius: 8
                                    opacity: view.dragging?.toplevel === win.modelData.toplevel ? 0.3 : 1
                                    color: winArea.containsMouse ? Theme.withAlpha(Theme.primary, 0.28) : Theme.withAlpha(Theme.surfaceContainerHigh, 0.95)
                                    border.width: 1
                                    border.color: Theme.withAlpha(Theme.text, 0.14)

                                    // live view while open
                                    ScreencopyView {
                                        id: shot
                                        anchors.fill: parent
                                        anchors.margins: 1
                                        captureSource: view.open ? (win.modelData.toplevel?.wayland ?? null) : null
                                        live: true
                                        visible: hasContent
                                    }

                                    // app icon: big until there's a picture, then a badge
                                    Column {
                                        anchors.centerIn: parent
                                        visible: !shot.hasContent
                                        spacing: 4

                                        IconImage {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            implicitSize: Math.min(36, win.height * 0.5, win.width * 0.5)
                                            source: win.modelData.icon
                                            asynchronous: true
                                        }

                                        Label {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            visible: win.height > 70 && win.width > 90
                                            width: Math.min(implicitWidth, win.width - 12)
                                            text: win.modelData.name
                                            elide: Text.ElideRight
                                            font.pixelSize: 11
                                            color: Theme.text
                                        }
                                    }

                                    Rectangle {
                                        anchors.right: parent.right
                                        anchors.bottom: parent.bottom
                                        anchors.margins: 6
                                        visible: shot.hasContent
                                        width: 26
                                        height: 26
                                        radius: 8
                                        color: Theme.withAlpha(Theme.surfaceContainerLowest, 0.85)

                                        IconImage {
                                            anchors.centerIn: parent
                                            implicitSize: 18
                                            source: win.modelData.icon
                                            asynchronous: true
                                        }
                                    }

                                    MouseArea {
                                        id: winArea

                                        property point pressAt
                                        property bool dragged: false

                                        anchors.fill: parent
                                        hoverEnabled: true
                                        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                                        cursorShape: view.dragging ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                                        onEntered: view.hover(cell.index, mapToItem(null, mouseX, mouseY))
                                        onPressed: m => {
                                            pressAt = mapToItem(view, m.x, m.y);
                                            dragged = false;
                                        }
                                        // left button moved a few px: a drag
                                        onPositionChanged: m => {
                                            if (!(pressedButtons & Qt.LeftButton))
                                                return;
                                            const p = mapToItem(view, m.x, m.y);
                                            if (!view.dragging) {
                                                if (Math.abs(p.x - pressAt.x) < 6 && Math.abs(p.y - pressAt.y) < 6)
                                                    return;
                                                dragged = true;
                                                view.dragging = { toplevel: win.modelData.toplevel, icon: win.modelData.icon, fromWs: cell.modelData, w: win.width, h: win.height };
                                            }
                                            view.dragAt = p;
                                            view.dropId = view.wsAt(p);
                                        }
                                        onReleased: {
                                            if (!view.dragging)
                                                return;
                                            const target = view.dropId, d = view.dragging;
                                            view.dragging = null;
                                            view.dropId = -1;
                                            if (target > 0 && target !== d.fromWs)
                                                view.moveWindow(d.toplevel, target);
                                        }
                                        onClicked: m => {
                                            if (dragged)
                                                return;
                                            if (m.button === Qt.MiddleButton)
                                                win.modelData.toplevel?.wayland?.close();
                                            else
                                                view.focusWindow(win.modelData.address);
                                        }
                                    }
                                }
                            }

                            // the number, large and faint
                            Label {
                                anchors.centerIn: parent
                                text: cell.modelData
                                font.pixelSize: Math.round(screenBox.height * 0.42)
                                font.weight: Font.DemiBold
                                color: Theme.withAlpha(Theme.text, 0.12)
                            }
                        }

                        // number and contents
                        Row {
                            anchors.top: screenBox.bottom
                            anchors.topMargin: 8
                            anchors.left: parent.left
                            anchors.leftMargin: 4
                            spacing: 8

                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.max(22, num.implicitWidth + 12)
                                height: 22
                                radius: 11
                                color: cell.active ? Theme.primary : Theme.tileFillHigh

                                Label {
                                    id: num
                                    anchors.centerIn: parent
                                    text: cell.modelData
                                    font.pixelSize: 11
                                    font.weight: Font.Bold
                                    color: cell.active ? Theme.primaryContent : Theme.text
                                }
                            }

                            Label {
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.min(implicitWidth, view.tileW - 40)
                                text: cell.wins.length ? [...new Set(cell.wins.map(w => w.name))].join(", ") : ""
                                elide: Text.ElideRight
                                font.pixelSize: 12
                                font.weight: Font.Normal
                                color: Theme.textMuted
                            }
                        }
                    }
                }
            }

            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "↵ go  ·  1\u20139 jump  ·  drag a window to move it  ·  middle-click closes  ·  ⇧↵ move the window you were in here  ·  esc close"
                font.pixelSize: 12
                font.weight: Font.Normal
                color: Theme.withAlpha(Theme.textMuted, 0.8)
            }
        }

        // selection border, sliding between workspaces
        Rectangle {
            readonly property Item sel: cells.count > view.current ? cells.itemAt(view.current) : null

            visible: sel !== null && view.open
            x: column.x + grid.x + (sel?.x ?? 0) - 2
            y: column.y + grid.y + (sel?.y ?? 0) - 2
            width: view.tileW + 4
            height: (sel?.box.height ?? 0) + 4
            radius: 18
            color: "transparent"
            border.width: 3
            border.color: Theme.primary

            Behavior on x {
                NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
            }
            Behavior on y {
                NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
            }
        }

        // the dragged window under the pointer
        Rectangle {
            visible: view.dragging !== null
            z: 1000
            x: view.dragAt.x - width / 2
            y: view.dragAt.y - height / 2
            width: view.dragging?.w ?? 0
            height: view.dragging?.h ?? 0
            radius: 8
            color: Theme.withAlpha(Theme.surfaceContainerHigh, 0.92)
            border.width: 2
            border.color: Theme.primary

            IconImage {
                anchors.centerIn: parent
                implicitSize: Math.min(32, parent.height * 0.6, parent.width * 0.6)
                source: view.dragging?.icon ?? ""
            }
        }

        Item {
            id: keys

            focus: view.open

            Keys.onPressed: event => {
                const shift = event.modifiers & Qt.ShiftModifier;
                const id = view.ids[view.current];
                if (event.key === Qt.Key_Escape) {
                    view.closeRequested();
                } else if (event.key === Qt.Key_Right || event.key === Qt.Key_Tab) {
                    view.move(1, 0);
                } else if (event.key === Qt.Key_Left || event.key === Qt.Key_Backtab) {
                    view.move(-1, 0);
                } else if (event.key === Qt.Key_Down) {
                    view.move(0, 1);
                } else if (event.key === Qt.Key_Up) {
                    view.move(0, -1);
                } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    if (shift)
                        view.moveHere(id);
                    else
                        view.goTo(id);
                } else if (event.key >= Qt.Key_0 && event.key <= Qt.Key_9 && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier))) {
                    view.goTo(event.key === Qt.Key_0 ? 10 : event.key - Qt.Key_0);
                } else {
                    return;
                }
                event.accepted = true;
            }
        }
    }
}
