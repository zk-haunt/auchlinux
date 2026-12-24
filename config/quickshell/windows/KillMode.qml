import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs.common
import qs.styles.cypher
import "../styles/cypher/cy.js" as C

// Kill mode (Super+Shift+K; after CyberArch, our own code): a red scan with
// the screen's windows outlined. Point to target, click to arm, click again
// to close it (as Super+Shift+Q); still there after 4 s, its process gets
// SIGKILL (with a notification). Esc, right-click or the key again leave.
// The close is one `hyprctl eval` that only closes if that window is the
// focused one, so a vanished target never closes another window.
PanelWindow {
    id: root

    required property ShellScreen modelData

    readonly property bool open: Bus.card === "kill"
    // windows on this screen, topmost first: { address, cls, title, pid, x, y, w, h }
    property var wins: []
    property var target: null
    // armed address
    property string armed: ""
    readonly property point pointer: Qt.point(area.mouseX, area.mouseY)

    function leave() {
        if (Bus.card === "kill")
            Bus.card = "";
    }

    function at(x, y) {
        for (const w of wins)
            if (x >= w.x && x < w.x + w.w && y >= w.y && y < w.y + w.h)
                return w;
        return null;
    }

    function hit(w) {
        if (!w)
            return;
        if (armed !== w.address) {
            armed = w.address;
            return;
        }
        const a = w.address;
        if (!/^0x[0-9a-fA-F]+$/.test(a))
            return;
        const sel = `"address:${a}"`;
        Quickshell.execDetached(["hyprctl", "eval",
            `local w = hl.get_window(${sel}); if w then hl.dispatch(hl.dsp.focus({ window = ${sel} })); local f = hl.get_active_window(); if f and f.address == w.address then hl.dispatch(hl.dsp.window.close()) end end`]);
        // still there after 4 s: kill its process
        Quickshell.execDetached(["sh", "-c", 'sleep 4; pid=$(hyprctl -j clients | jq -r --arg a "$1" \'.[] | select(.address == $a) | .pid\' | head -n1); case $pid in ""|*[!0-9]*) exit 0 ;; esac; [ "$pid" -gt 1 ] || exit 0; kill -KILL "$pid" && notify-send -a "Kill mode" "Killed $2" "It didn\'t close by itself in 4 seconds, so its process ($pid) was ended."', "sh", a, w.cls || "the window"]);
        leave();
    }

    // clients and monitors, read on open
    Process {
        id: probe

        running: true
        command: ["sh", "-c", 'jq -cn --argjson c "$(hyprctl -j clients)" --argjson m "$(hyprctl -j monitors)" \'{c: $c, m: $m}\'']
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(text);
                    const mon = d.m.find(m => m.name === root.modelData.name);
                    if (!mon)
                        return;
                    const shown = [mon.activeWorkspace?.id, mon.specialWorkspace?.id].filter(id => id !== undefined && id !== 0);
                    const list = d.c.filter(c => c.mapped && !c.hidden && shown.includes(c.workspace?.id) && c.size[0] > 0);
                    // stacking: special workspace, pinned, floating (latest first), tiled
                    const rank = c => (c.workspace.id < 0 ? 0 : 3) + (c.pinned ? 0 : 1) + (c.floating ? 0 : 1);
                    list.sort((a, b) => rank(a) - rank(b) || a.focusHistoryID - b.focusHistoryID);
                    root.wins = list.map(c => ({
                        address: c.address,
                        cls: c.class || c.initialClass || "",
                        title: c.title || "",
                        pid: c.pid,
                        x: c.at[0] - mon.x,
                        y: c.at[1] - mon.y,
                        w: c.size[0],
                        h: c.size[1]
                    }));
                } catch (e) {
                    console.warn("kill mode:", e);
                }
            }
        }
    }

    screen: modelData
    visible: open
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.namespace: "auch-kill"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    onOpenChanged: if (open) {
        armed = "";
        probe.running = true;
        keys.forceActiveFocus();
    }

    // red wash and scan lines (drawn once)
    Rectangle {
        anchors.fill: parent
        color: C.a(C.red, 0.1)
    }

    Canvas {
        anchors.fill: parent
        onPaint: {
            const g = getContext("2d");
            g.clearRect(0, 0, width, height);
            g.fillStyle = "rgba(0, 0, 0, 0.18)";
            for (let y = 0; y < height; y += 3)
                g.fillRect(0, y, width, 1);
        }
    }

    // a bright band running down
    Rectangle {
        id: beam

        width: parent.width
        height: 90
        gradient: Gradient {
            GradientStop { position: 0; color: "transparent" }
            GradientStop { position: 0.85; color: C.a(C.red, 0.16) }
            GradientStop { position: 1; color: C.a(C.red, 0.55) }
        }

        NumberAnimation on y {
            running: root.open
            loops: Animation.Infinite
            from: -beam.height
            to: root.height
            duration: 2600
        }
    }

    // all windows outlined; the target framed and named
    Repeater {
        model: root.wins

        Rectangle {
            id: box

            required property var modelData
            readonly property bool aimed: root.target?.address === modelData.address
            readonly property bool hot: root.armed === modelData.address

            x: modelData.x
            y: modelData.y
            width: modelData.w
            height: modelData.h
            color: hot ? C.a(C.red, 0.28) : aimed ? C.a(C.red, 0.14) : "transparent"
            border.width: aimed ? 2 : 1
            border.color: aimed ? C.red : C.a(C.red, 0.45)

            // corner brackets on the target
            Repeater {
                model: box.aimed ? 4 : 0

                Item {
                    required property int index
                    readonly property bool r: index % 2 === 1
                    readonly property bool b: index >= 2

                    x: r ? box.width - 34 + 6 : -6
                    y: b ? box.height - 34 + 6 : -6
                    width: 34
                    height: 34

                    Rectangle { x: parent.r ? parent.width - 34 : 0; y: parent.b ? parent.height - 4 : 0; width: 34; height: 4; color: C.red }
                    Rectangle { x: parent.r ? parent.width - 4 : 0; y: parent.b ? parent.height - 34 : 0; width: 4; height: 34; color: C.red }
                }
            }
        }
    }

    // target's tag by the pointer
    Item {
        id: tag

        visible: root.target !== null
        x: Math.min(root.width - width - 12, root.pointer.x + 22)
        y: Math.min(root.height - height - 12, root.pointer.y + 22)
        width: Math.max(tagCol.implicitWidth, 200) + 28
        height: tagCol.implicitHeight + 20

        CypherShape {
            anchors.fill: parent
            cut: 8
            fill: C.a(C.bg, 0.92)
            stroke: C.red
            strokeWidth: 1.5
        }

        Column {
            id: tagCol

            x: 14
            y: 10
            spacing: 2

            Text {
                text: (root.target?.cls ?? "").toUpperCase()
                font.family: C.font
                font.pixelSize: 20
                font.weight: Font.Bold
                color: C.red
            }
            Text {
                width: Math.min(implicitWidth, 420)
                elide: Text.ElideRight
                text: root.target?.title ?? ""
                font.family: C.mono
                font.pixelSize: 12
                color: C.text
            }
            Text {
                text: "PID " + (root.target?.pid ?? "")
                font.family: C.mono
                font.pixelSize: 11
                color: C.dim
            }
            CipherText {
                topPadding: 4
                plain: root.armed !== "" && root.armed === root.target?.address ? "CLICK AGAIN TO KILL" : "CLICK TO TARGET"
                font.pixelSize: 12
                font.letterSpacing: 2
                color: root.armed !== "" && root.armed === root.target?.address ? C.red : C.yellow
            }
        }
    }

    // the heading
    Item {
        anchors.horizontalCenter: parent.horizontalCenter
        y: 70
        width: head.implicitWidth + 44
        height: 44

        CypherShape {
            anchors.fill: parent
            cut: 10
            fill: C.a(C.bg, 0.9)
            stroke: C.red
            strokeWidth: 1.5
        }
        CipherText {
            id: head
            anchors.centerIn: parent
            plain: "// KILL MODE  ·  " + (root.wins.length > 0 ? "CLICK A WINDOW, THEN AGAIN TO END IT" : "NO WINDOWS HERE") + "  ·  ESC LEAVES"
            font.pixelSize: 14
            font.letterSpacing: 2
            color: C.red
        }
    }

    MouseArea {
        id: area

        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: root.target ? Qt.CrossCursor : Qt.ArrowCursor
        onPositionChanged: root.target = root.at(mouseX, mouseY)
        onClicked: mouse => {
            if (mouse.button === Qt.RightButton)
                root.leave();
            else
                root.hit(root.at(mouse.x, mouse.y));
        }
    }

    Item {
        id: keys

        focus: true
        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) {
                root.leave();
                event.accepted = true;
            }
        }
    }
}
