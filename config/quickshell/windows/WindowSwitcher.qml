import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.common
import Qt5Compat.GraphicalEffects
import Quickshell.Io
import Quickshell.Widgets
import qs.widgets

// Alt+Tab (Alt+Shift+Tab back): the screen dims and blurs, every window a big
// live card (WindowsView below, after end-4's Task View). Alt+Tab again moves
// on (Bus.cycleWindows); releasing Alt switches. Esc or a click on the dim
// cancels. Layer "auch-windows" (blurred by hyprland.lua).
PanelWindow {
    id: root

    required property ShellScreen modelData

    readonly property bool open: Bus.card === "windows" && (Quickshell.screens.length === 1 || Bus.cardScreen === modelData.name)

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
    WlrLayershell.namespace: "auch-windows"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    Connections {
        target: Bus
        function onCycleWindows(by) {
            if (root.open)
                view.cycle(by);
        }
    }

    Rectangle {
        id: shade

        anchors.fill: parent
        color: Theme.withAlpha(Theme.surfaceContainerLowest, 0.55)
        opacity: root.open ? 1 : 0

        Behavior on opacity {
            NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
        }

        MouseArea {
            anchors.fill: parent
            onClicked: Bus.card = ""
        }

        WindowsView {
            id: view

            anchors.fill: parent
            open: root.open
            scale: root.open ? 1 : 0.96
            onCloseRequested: Bus.card = ""

            Behavior on scale {
                NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
            }
        }
    }

    // Window cards in rows, most recent first, the previous one preselected
    // (after end-4's waffle Task View; rewritten). Each shows icon, title,
    // workspace and its app's memory (window-memory.py, read on open).
    //   Alt+Tab / Shift+Tab  next / previous    release Alt  go there
    //   arrows               move               Enter, click go there
    //   Shift+Delete, x      close it           Esc          cancel
    component WindowsView: Item {
        id: view

        property bool open: false
        property int current: 0
        // moved by hand: keep the selection on refresh
        property bool moved: false
        // releasing Alt/Super goes to the selection
        property bool cycling: false
        // only real pointer movement picks (not a resting pointer on open)
        property point hoverFrom: Qt.point(NaN, NaN)
        property bool hoverArmed: false
        // the pick, kept while the list changes
        property string selAddr: ""

        readonly property real maxThumbW: 330
        readonly property real maxThumbH: 205
        readonly property real gap: 18

        // most-recently-used addresses, kept from focus changes (Hyprland's
        // focusHistoryID lags a switch)
        property var mru: []

        Connections {
            target: Hyprland
            function onActiveToplevelChanged() {
                const a = Hyprland.activeToplevel?.address ?? "";
                if (a)
                    view.mru = [a].concat(view.mru.filter(x => x !== a)).slice(0, 100);
            }
        }

        // { toplevel, address, pid, cls, name, icon, title, ws, active, w, h }, MRU first
        readonly property var shown: {
            AppInfo.generation;   // look the names up again once the app list has loaded
            const list = Hyprland.toplevels.values.filter(t => t.address).map(t => {
                const o = t.lastIpcObject ?? {};
                const cls = t.wayland?.appId || o.class || o.initialClass || "";
                const name = AppInfo.name(cls);
                const wsName = t.workspace?.name ?? o.workspace?.name ?? "";
                const size = o.size ?? [16, 9];
                const s = Math.min(maxThumbW / size[0], maxThumbH / size[1]);
                return {
                    toplevel: t,
                    address: t.address,
                    pid: o.pid ?? 0,
                    cls: cls,
                    name: name,
                    icon: AppInfo.icon(cls),
                    title: AppInfo.title(t.title || o.title, name),
                    ws: wsName.startsWith("special:") ? "S" : wsName,
                    // where focus returns on close (none on an empty workspace)
                    active: t.address === (Hyprland.activeToplevel?.address ?? ""),
                    // our order first, then Hyprland's
                    hist: mru.indexOf(t.address) >= 0 ? mru.indexOf(t.address) : 1000 + (o.focusHistoryID ?? 999),
                    w: Math.round(size[0] * s),
                    h: Math.round(size[1] * s)
                };
            });
            return list.sort((a, b) => a.hist - b.hist);
        }

        // rows of indices into `shown`
        readonly property var rows: {
            const maxRow = width - 160;
            const out = [];
            let row = [], rowW = 0;
            shown.forEach((w, i) => {
                const cw = Math.max(w.w, 180) + 16;
                if (row.length && rowW + gap + cw > maxRow) {
                    out.push(row);
                    row = [];
                    rowW = 0;
                }
                rowW += (row.length ? gap : 0) + cw;
                row.push(i);
            });
            if (row.length)
                out.push(row);
            return out;
        }

        signal closeRequested

        // app memory in MB by pid ({} until read)
        property var memory: ({})

        function readMemory() {
            const pids = [...new Set(shown.map(w => w.pid).filter(p => p > 1))].map(String);
            if (!pids.length)
                return;
            memRead.command = ["python3", "-I", Paths.script("shell/window-memory.py")].concat(pids);
            memRead.running = true;
        }

        function memoryText(pid) {
            const mb = memory[String(pid)];
            if (mb === undefined || mb < 1)
                return "";
            return mb < 1000 ? mb + " MB" : (mb / 1024).toFixed(1) + " GB";
        }

        Process {
            id: memRead
            stdout: StdioCollector {
                onStreamFinished: {
                    try {
                        view.memory = JSON.parse(text);
                    } catch (e) {
                        view.memory = {};
                    }
                }
            }
        }

        function defaultIndex() {
            return shown.length > 1 && shown[0].active ? 1 : 0;
        }

        function move(by) {
            moved = true;
            if (shown.length > 0)
                current = (current + by + shown.length) % shown.length;
            selAddr = shown[current]?.address ?? "";
        }

        // only real pointer movement picks
        function hover(i, p) {
            const first = isNaN(hoverFrom.x);
            const still = !first && Math.abs(p.x - hoverFrom.x) < 2 && Math.abs(p.y - hoverFrom.y) < 2;
            hoverFrom = p;
            if (first || still)
                return;
            hoverArmed = true;
            moved = true;
            current = i;
            selAddr = shown[current]?.address ?? "";
        }

        function cycle(by) {
            cycling = true;
            move(by);
        }

        function go(w) {
            if (!w || !open)
                return;
            focusAfterClose(w.address);
        }

        // focus is refused while this holds the keyboard: close, focus, then retry once
        property string focusAddr: ""

        function focusAfterClose(address) {
            focusAddr = address.startsWith("0x") ? address : "0x" + address;
            closeRequested();
            focusSoon.restart();
        }

        function focusNow() {
            Hyprland.dispatch(Hyprland.usingLua ? `hl.dsp.focus({ window = "address:${focusAddr}" })` : `focuswindow address:${focusAddr}`);
        }

        Timer {
            id: focusSoon
            interval: 120
            onTriggered: {
                view.focusNow();
                focusAgain.restart();
            }
        }

        Timer {
            id: focusAgain
            interval: 250
            onTriggered: {
                const a = Hyprland.activeToplevel?.address ?? "";
                if ((a.startsWith("0x") ? a : "0x" + a) !== view.focusAddr)
                    view.focusNow();
            }
        }


        // via the window's own handle: closes only that one
        function closeWindow(w) {
            if (w?.toplevel?.wayland)
                w.toplevel.wayland.close();
        }

        onOpenChanged: {
            if (open) {
                moved = false;
                hoverArmed = false;
                hoverFrom = Qt.point(NaN, NaN);
                cycling = Bus.switcherMode === "alt";
                heldProbe.sawHeld = false;
                Hyprland.refreshToplevels();
                current = defaultIndex();
                keys.forceActiveFocus();
                readMemory();
            }
        }
        onShownChanged: {
            if (!moved) {
                current = defaultIndex();
                return;
            }
            const i = shown.findIndex(w => w.address === selAddr);
            current = i >= 0 ? i : Math.max(0, Math.min(current, shown.length - 1));
        }

        Column {
            id: column

            anchors.centerIn: parent
            spacing: view.gap

            Repeater {
                model: view.rows

                Row {
                    id: rowItem

                    required property var modelData
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: view.gap

                    Repeater {
                        model: rowItem.modelData

                        Rectangle {
                            id: card

                            required property int modelData
                            readonly property var w: view.shown[modelData] ?? null
                            readonly property bool selected: modelData === view.current

                            width: Math.max(w?.w ?? 0, 180) + 16
                            height: (w?.h ?? 0) + 16 + 34
                            radius: 20
                            color: selected ? Theme.withAlpha(Theme.surfaceContainerHigh, 0.97) : Theme.withAlpha(Theme.surfaceContainer, 0.9)
                            border.width: selected ? 3 : 1
                            border.color: selected ? Theme.primary : Theme.islandBorder
                            scale: selected ? 1 : 0.97
                            opacity: selected ? 1 : 0.88

                            Behavior on scale {
                                NumberAnimation { duration: Theme.fast; easing.type: Easing.OutCubic }
                            }

                            // title bar: icon, name, workspace, x
                            Item {
                                x: 10
                                y: 6
                                width: parent.width - 20
                                height: 28

                                IconImage {
                                    id: cardIcon
                                    anchors.verticalCenter: parent.verticalCenter
                                    implicitSize: 18
                                    source: card.w?.icon ?? ""
                                    asynchronous: true
                                }

                                Label {
                                    anchors.left: cardIcon.right
                                    anchors.leftMargin: 8
                                    anchors.right: memText.left
                                    anchors.rightMargin: 8
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: card.w ? (card.w.title || card.w.name) : ""
                                    elide: Text.ElideRight
                                    font.pixelSize: 12
                                    font.weight: card.selected ? Font.DemiBold : Font.Medium
                                    color: Theme.text
                                }

                                // app memory (same on all its windows)
                                Label {
                                    id: memText
                                    anchors.right: wsBadge.visible ? wsBadge.left : closeBtn.left
                                    anchors.rightMargin: text !== "" ? 6 : 0
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: view.memoryText(card.w?.pid ?? 0)
                                    font.pixelSize: 10
                                    font.weight: Font.DemiBold
                                    color: card.selected ? Theme.primary : Theme.textMuted
                                }

                                Rectangle {
                                    id: wsBadge
                                    anchors.right: closeBtn.left
                                    anchors.rightMargin: 6
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: (card.w?.ws ?? "") !== ""
                                    width: Math.max(20, wsText.implicitWidth + 10)
                                    height: 20
                                    radius: 10
                                    color: card.selected ? Theme.primary : Theme.tileFillHigh

                                    Label {
                                        id: wsText
                                        anchors.centerIn: parent
                                        text: card.w?.ws ?? ""
                                        font.pixelSize: 10
                                        font.weight: Font.Bold
                                        color: card.selected ? Theme.primaryContent : Theme.textMuted
                                    }
                                }

                                Rectangle {
                                    id: closeBtn
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 22
                                    height: 22
                                    radius: 11
                                    visible: (card.selected || cardArea.containsMouse) && (card.w?.toplevel?.wayland ?? null) !== null
                                    color: closeArea.containsMouse ? Theme.errorContainer : "transparent"

                                    Icon {
                                        anchors.centerIn: parent
                                        text: "\u{F0156}"
                                        font.pixelSize: 12
                                        color: closeArea.containsMouse ? Theme.errorContainerContent : Theme.textMuted
                                    }
                                }
                            }

                            // live picture, rounded
                            Item {
                                x: 8
                                y: 40
                                width: card.width - 16
                                height: card.w?.h ?? 0
                                layer.enabled: true
                                layer.effect: OpacityMask {
                                    maskSource: Rectangle {
                                        width: card.width - 16
                                        height: card.w?.h ?? 0
                                        radius: 12
                                    }
                                }

                                Rectangle {
                                    anchors.fill: parent
                                    color: Theme.surfaceContainerHighest
                                }

                                IconImage {
                                    anchors.centerIn: parent
                                    implicitSize: Math.min(56, parent.height * 0.4)
                                    source: card.w?.icon ?? ""
                                    asynchronous: true
                                    visible: !shot.hasContent
                                }

                                ScreencopyView {
                                    id: shot
                                    anchors.centerIn: parent
                                    width: card.w?.w ?? 0
                                    height: card.w?.h ?? 0
                                    captureSource: view.open ? (card.w?.toplevel?.wayland ?? null) : null
                                    live: true
                                }
                            }

                            MouseArea {
                                id: cardArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onEntered: view.hover(card.modelData, mapToItem(null, mouseX, mouseY))
                                onPositionChanged: mouse => view.hover(card.modelData, mapToItem(null, mouse.x, mouse.y))
                                onClicked: view.go(card.w)
                            }

                            MouseArea {
                                id: closeArea
                                x: closeBtn.parent.x + closeBtn.x
                                y: closeBtn.parent.y + closeBtn.y
                                width: closeBtn.width
                                height: closeBtn.height
                                enabled: closeBtn.visible
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: view.closeWindow(card.w)
                            }
                        }
                    }
                }
            }

            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: view.shown.length === 0
                text: "No windows open"
                font.pixelSize: 16
                color: Theme.text
            }

            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                topPadding: 4
                text: "hold Alt: Tab next · Shift+Tab back · let go to switch   ·   ⇧Del close   ·   Esc cancel"
                font.pixelSize: 12
                font.weight: Font.Normal
                color: Theme.withAlpha(Theme.text, 0.7)
            }
        }

        // Alt release, polled from Hyprland every 40 ms while flipping (the key
        // release itself doesn't reliably arrive)
        Timer {
            interval: 40
            repeat: true
            running: view.open && view.cycling
            onTriggered: if (!heldProbe.connected) heldProbe.connected = true
        }

        // one query per connection: "eval ..." answers error true while held
        Socket {
            id: heldProbe
            path: Hyprland.requestSocketPath
            onConnectionStateChanged: {
                if (!connected)
                    return;
                const keys = Bus.switcherMode === "alt" ? ["Alt_L", "Alt_R"] : ["Super_L", "Super_R"];
                write(`eval error(tostring(${keys.map(k => `hl.is_key_down("${k}")`).join(" or ")}) .. "\\n", 0)`);
                flush();
            }
            // trusted only after seeing it held (is_key_down can lie)
            property bool sawHeld: false
            parser: SplitParser {
                onRead: line => {
                    if (line.includes("true")) {
                        if (!heldProbe.sawHeld)
                        heldProbe.sawHeld = true;
                    } else if (line.includes("false") && heldProbe.sawHeld && view.open && view.cycling) {
                        view.go(view.shown[view.current]);
                    }
                }
            }
        }

        Item {
            id: keys

            focus: view.open

            Keys.onPressed: event => {
                const shift = event.modifiers & Qt.ShiftModifier;
                if (event.key === Qt.Key_Escape) {
                    view.closeRequested();
                } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    view.go(view.shown[view.current]);
                } else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Right || event.key === Qt.Key_Down) {
                    view.move(1);
                } else if (event.key === Qt.Key_Backtab || event.key === Qt.Key_Left || event.key === Qt.Key_Up) {
                    view.move(-1);
                } else if (shift && event.key === Qt.Key_Delete) {
                    // one window per press
                    if (!event.isAutoRepeat)
                        view.closeWindow(view.shown[view.current]);
                } else {
                    return;
                }
                event.accepted = true;
            }

            // modifier released
            Keys.onReleased: event => {
                if (view.cycling && [Qt.Key_Alt, Qt.Key_AltGr, Qt.Key_Super_L, Qt.Key_Super_R, Qt.Key_Meta].includes(event.key)) {
                    event.accepted = true;
                    view.go(view.shown[view.current]);
                }
            }
        }
    }
}
