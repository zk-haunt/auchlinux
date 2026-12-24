import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.common
import qs.widgets
import Quickshell.Io

// Window info card (Super+Ctrl+I), under the bar on the focused screen.
// Esc or a click outside closes.
DropWindow {
    id: root

    open: Bus.card === "windowinfo" && onScreen
    cardView: view

    WlrLayershell.namespace: "auch-windowinfo"

    HyprlandFocusGrab {
        active: root.open
        windows: [root]
        onCleared: if (Bus.card === "windowinfo") Bus.card = ""
    }

    WindowInfoView {
        id: view
        open: root.open
    }

    // Window info (after Caelestia): the window focused when opened, live, with
    // what Hyprland knows (class, title, PID, workspace, monitor, geometry, X11 or
    // Wayland, flags, address; click copies), a ready window rule, and float,
    // pin, fullscreen, send to workspace, close (asked twice).
    // Each action is one `hyprctl eval`: focus by address, then a plain
    // dispatcher (no window argument, which would hit the focused window); skipped
    // if another window took focus since.
    //   Esc close   F float   P pin   U fullscreen   1-9 send to workspace
    component WindowInfoView: Rectangle {
        id: view

        property bool open: false
        // hanging from the strip: the frame draws the surface
        property bool bare: false
        // the window, picked on open
        property var target: null
        readonly property var ipc: target?.lastIpcObject ?? ({})
        property bool closeArmed: false
        // PID's process: "comm<tab>exe"
        property string process: ""

        readonly property string cls: ipc.class ?? ""
        readonly property string address: target?.address ? "0x" + String(target.address).replace(/^0x/, "") : ""

        function close() {
            Bus.card = "";
        }

        function copy(text) {
            if (text !== "")
                Quickshell.execDetached(["wl-copy", "--", String(text)]);
        }

        // focus, then LUA, in one eval so they run in order
        function act(lua) {
            const a = view.address.toLowerCase();
            if (!/^0x[0-9a-f]+$/.test(a))
                return;
            const now = String(Hyprland.activeToplevel?.address ?? "").replace(/^0x/, "").toLowerCase();
            if (now !== a.replace(/^0x/, "")) {
                Quickshell.execDetached(["notify-send", "-a", "Window info", "Another window has the focus now", "Open the card again on the one you want."]);
                return;
            }
            Quickshell.execDetached(["hyprctl", "eval", `hl.dispatch(hl.dsp.focus({ window = "address:${a}" })); ${lua}`]);
            refresh.restart();
        }

        function float() {
            act('hl.dispatch(hl.dsp.window.float({ action = "toggle" }))');
        }

        // pinning needs floating (as luafunctions.pin_window)
        function pin() {
            act((!ipc.floating && !ipc.pinned ? 'hl.dispatch(hl.dsp.window.float({ action = "toggle" })); ' : "") + "hl.dispatch(hl.dsp.window.pin())");
        }

        // as Super+F (luafunctions.fullscreen)
        function fullscreen() {
            act("luafunctions.fullscreen(0)()");
        }

        function moveTo(ws) {
            const w = String(ws);
            if (/^[1-9]$/.test(w))
                act(`hl.dispatch(hl.dsp.window.move({ workspace = ${w} }))`);
            else if (w === "special:magic")
                act('hl.dispatch(hl.dsp.window.move({ workspace = "special:magic" }))');
        }

        function kill() {
            if (!closeArmed) {
                closeArmed = true;
                disarm.restart();
                return;
            }
            closeArmed = false;
            act("hl.dispatch(hl.dsp.window.close())");
            close();
        }

        // window rule for this class, hyprland.lua style
        function rule() {
            const esc = s => s.replace(/[.^$*+?()[\]{}|\\]/g, "\\\\$&");
            const name = (cls || "window").toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-+|-+$/g, "") + "-rule";
            return `hl.window_rule({\n    name  = "${name}",\n    match = { class = "^(${esc(cls)})$" },\n    float = true,\n})\n`;
        }

        function yesNo(b) {
            return b ? "yes" : "no";
        }

        readonly property var details: [
            ["Class", cls],
            ["Initial class", ipc.initialClass ?? ""],
            ["Title", ipc.title ?? target?.title ?? ""],
            ["PID", ipc.pid > 0 ? String(ipc.pid) : ""],
            ["Process", process],
            ["Workspace", ipc.workspace ? (ipc.workspace.name ?? String(ipc.workspace.id)) : ""],
            ["Monitor", ipc.monitor !== undefined ? String(ipc.monitor) : ""],
            ["Position", ipc.at ? ipc.at[0] + ", " + ipc.at[1] : ""],
            ["Size", ipc.size ? ipc.size[0] + " × " + ipc.size[1] : ""],
            ["Runs on", ipc.xwayland === undefined ? "" : ipc.xwayland ? "XWayland (X11)" : "Wayland"],
            ["Float · pin · full", ipc.floating === undefined ? "" : yesNo(ipc.floating) + " · " + yesNo(ipc.pinned) + " · " + (ipc.fullscreen ? "yes" : "no")],
            ["Address", view.address]
        ].filter(d => d[1] !== "")

        onOpenChanged: {
            if (open) {
                closeArmed = false;
                process = "";
                target = Hyprland.activeToplevel;
                Hyprland.refreshToplevels();
                focusTrap.forceActiveFocus();
            }
        }
        onIpcChanged: {
            if (open && ipc.pid > 0 && !proc.running) {
                proc.command = ["sh", "-c", 'printf "%s\\t%s" "$(cat /proc/$1/comm 2>/dev/null)" "$(readlink /proc/$1/exe 2>/dev/null)"', "sh", String(ipc.pid)];
                proc.running = true;
            }
        }

        Process {
            id: proc
            stdout: StdioCollector {
                onStreamFinished: {
                    const [comm, exe] = text.split("\t");
                    view.process = [comm, exe].filter(s => s).join("  ·  ");
                }
            }
        }

        // Hyprland's state after an action
        Timer {
            id: refresh
            interval: 250
            onTriggered: Hyprland.refreshToplevels()
        }

        Timer {
            id: disarm
            interval: 4000
            onTriggered: view.closeArmed = false
        }

        width: 600
        height: column.implicitHeight + 28
        radius: 30
        color: bare ? "transparent" : Theme.cardFill
        border.color: Theme.islandBorder
        border.width: bare ? 0 : 1
        opacity: view.open || view.bare ? 1 : 0
        transform: Translate {
            y: view.open || view.bare ? 0 : -12
            Behavior on y {
                NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
            }
        }
        Behavior on opacity {
            NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
        }

        Item {
            id: focusTrap
            focus: view.open
            Keys.onPressed: event => {
                const k = event.key;
                if (k === Qt.Key_Escape)
                    view.close();
                else if (k === Qt.Key_F)
                    view.float();
                else if (k === Qt.Key_P)
                    view.pin();
                else if (k === Qt.Key_U)
                    view.fullscreen();
                else if (k >= Qt.Key_1 && k <= Qt.Key_9)
                    view.moveTo(k - Qt.Key_0);
                else
                    return;
                event.accepted = true;
            }
        }

        Column {
            id: column

            x: 14
            y: 14
            width: parent.width - 28
            spacing: 12

            // ── The window, live ──────────────────────────────────────────
            Rectangle {
                width: parent.width
                height: Math.round(width * 9 / 16)
                radius: 20
                color: Theme.tileFill
                clip: true

                ScreencopyView {
                    id: shot
                    anchors.fill: parent
                    anchors.margins: 6
                    captureSource: view.open ? (view.target?.wayland ?? null) : null
                    live: true
                    visible: hasContent
                }

                Column {
                    anchors.centerIn: parent
                    visible: !shot.hasContent
                    spacing: 8

                    Icon {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "\u{F0614}"
                        font.pixelSize: 40
                        color: Theme.withAlpha(Theme.textMuted, 0.5)
                    }

                    Label {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: view.target ? "No picture of it yet" : "No window has the focus"
                        color: Theme.textMuted
                    }
                }
            }

            // ── What Hyprland knows (a click copies it) ───────────────────
            Column {
                width: parent.width
                spacing: 2

                Repeater {
                    model: view.details

                    Rectangle {
                        id: line

                        required property var modelData

                        width: parent.width
                        height: 30
                        radius: 10
                        color: lineArea.containsMouse ? Theme.tileFillHigh : "transparent"

                        Label {
                            id: key
                            x: 10
                            width: 150
                            anchors.verticalCenter: parent.verticalCenter
                            text: line.modelData[0]
                            font.pixelSize: Theme.smallSize + 1
                            color: Theme.textMuted
                            elide: Text.ElideRight
                        }

                        Label {
                            anchors.left: key.right
                            anchors.right: copyIcon.left
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            text: line.modelData[1]
                            font.pixelSize: 13
                            font.family: line.modelData[0] === "Address" || line.modelData[0] === "PID" ? Theme.monoFont : Theme.font
                            elide: Text.ElideMiddle
                        }

                        Icon {
                            id: copyIcon
                            anchors.right: parent.right
                            anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            visible: lineArea.containsMouse
                            text: "\u{F018F}"
                            font.pixelSize: 14
                            color: Theme.textMuted
                        }

                        MouseArea {
                            id: lineArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: view.copy(line.modelData[1])
                        }
                    }
                }
            }

            // ── Do something with it ──────────────────────────────────────
            Flow {
                width: parent.width
                spacing: 6
                visible: view.address !== ""

                BarButton {
                    icon: "\u{F05B2}"
                    text: view.ipc.floating ? "Tile" : "Float"
                    active: !!view.ipc.floating
                    tooltip: "F"
                    onClicked: view.float()
                }

                BarButton {
                    icon: "\u{F0403}"
                    text: view.ipc.pinned ? "Unpin" : "Pin"
                    active: !!view.ipc.pinned
                    tooltip: "P: on every workspace (floats it first)"
                    onClicked: view.pin()
                }

                BarButton {
                    icon: "\u{F0293}"
                    text: "Fullscreen"
                    active: !!view.ipc.fullscreen
                    tooltip: "U"
                    onClicked: view.fullscreen()
                }

                BarButton {
                    icon: "\u{F018F}"
                    text: "Copy a window rule"
                    tooltip: "hl.window_rule for this class, to paste into hyprland.lua"
                    onClicked: view.copy(view.rule())
                }

                BarButton {
                    icon: "\u{F0156}"
                    text: view.closeArmed ? "Click again to close" : "Close"
                    active: view.closeArmed
                    activeFill: Theme.errorContainer
                    activeContent: Theme.errorContainerContent
                    onClicked: view.kill()
                }
            }

            // send it to a workspace
            Row {
                visible: view.address !== ""
                spacing: 4

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    rightPadding: 6
                    text: "Send to"
                    font.pixelSize: Theme.smallSize + 1
                    color: Theme.textMuted
                }

                Repeater {
                    model: ["1", "2", "3", "4", "5", "6", "7", "8", "9", "special:magic"]

                    BarButton {
                        required property string modelData
                        text: modelData === "special:magic" ? "Scratchpad" : modelData
                        active: String(view.ipc.workspace?.name ?? view.ipc.workspace?.id ?? "") === modelData
                        onClicked: view.moveTo(modelData)
                    }
                }
            }
        }
    }
}
