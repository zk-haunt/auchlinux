import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.common
import qs.services
import qs.widgets

// On-screen keyboard (Super+Ctrl+K or >keyboard): types via wtype without
// taking focus. Modifiers latch (Shift twice: Caps); x closes.
PanelWindow {
    id: root

    required property ShellScreen modelData

    readonly property bool open: Bus.osk && (Quickshell.screens.length === 1 || Hyprland.focusedMonitor?.name === modelData.name)
    property bool shift: false
    property bool caps: false
    property bool ctrl: false
    property bool alt: false
    property bool superKey: false

    // [label, shifted, kind, width]: kind "" a character, else a key name
    readonly property var rows: [
        [["`", "~"], ["1", "!"], ["2", "@"], ["3", "#"], ["4", "$"], ["5", "%"], ["6", "^"], ["7", "&"], ["8", "*"], ["9", "("], ["0", ")"], ["-", "_"], ["=", "+"], ["⌫", "⌫", "BackSpace", 1.6]],
        [["Tab", "Tab", "Tab", 1.4], ["q"], ["w"], ["e"], ["r"], ["t"], ["y"], ["u"], ["i"], ["o"], ["p"], ["[", "{"], ["]", "}"], ["\\", "|", "", 1.2]],
        [["Caps", "Caps", "caps", 1.7], ["a"], ["s"], ["d"], ["f"], ["g"], ["h"], ["j"], ["k"], ["l"], [";", ":"], ["'", "\""], ["Enter", "Enter", "Return", 1.9]],
        [["Shift", "Shift", "shift", 2.2], ["z"], ["x"], ["c"], ["v"], ["b"], ["n"], ["m"], [",", "<"], [".", ">"], ["/", "?"], ["Shift", "Shift", "shift", 2.4]],
        [["Ctrl", "Ctrl", "ctrl", 1.4], ["Super", "Super", "super", 1.4], ["Alt", "Alt", "alt", 1.4], ["Space", "Space", "space", 6.6], ["←", "←", "Left"], ["↓", "↓", "Down"], ["↑", "↑", "Up"], ["→", "→", "Right"], ["Esc", "Esc", "Escape", 1.2], ["×", "×", "close", 1.1]]
    ]
    readonly property real unit: Math.min(64, (width - 40) / 15.2)

    function upper() {
        return shift !== caps;
    }

    function press(k) {
        const kind = k[2] ?? "";
        if (kind === "close") {
            Bus.osk = false;
            return;
        }
        if (kind === "shift") {
            if (shift) {
                shift = false;
                caps = !caps;
            } else {
                shift = true;
            }
            return;
        }
        if (kind === "caps") {
            caps = !caps;
            return;
        }
        if (kind === "ctrl" || kind === "alt" || kind === "super") {
            if (kind === "ctrl")
                ctrl = !ctrl;
            else if (kind === "alt")
                alt = !alt;
            else
                superKey = !superKey;
            return;
        }
        const mods = [ctrl ? "ctrl" : "", alt ? "alt" : "", superKey ? "logo" : ""].filter(m => m);
        const args = ["wtype"];
        for (const m of mods)
            args.push("-M", m);
        if (kind === "space")
            args.push("-k", "space");
        else if (kind !== "")
            args.push("-k", kind);
        else {
            const ch = k[0].length === 1 && /[a-z]/.test(k[0]) ? (upper() ? k[0].toUpperCase() : k[0]) : (shift ? (k[1] ?? k[0]) : k[0]);
            args.push("--", ch);
        }
        for (const m of mods.slice().reverse())
            args.push("-m", m);
        Quickshell.execDetached(args);
        shift = false;
        ctrl = false;
        alt = false;
        superKey = false;
    }

    screen: modelData
    visible: open || board.opacity > 0.01
    anchors {
        bottom: true
        left: true
        right: true
    }
    implicitHeight: board.height + 16
    exclusiveZone: open ? implicitHeight : 0
    color: "transparent"
    WlrLayershell.namespace: "auch-osk"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    Rectangle {
        id: board

        anchors.horizontalCenter: parent.horizontalCenter
        y: 8
        width: Math.min(parent.width - 16, root.unit * 15.2 + 24)
        height: root.unit * 5 + 4 * 6 + 24
        radius: Theme.r(22)
        color: Theme.withAlpha(Theme.surfaceContainer, 0.97)
        border.width: 1
        border.color: Theme.islandBorder
        opacity: root.open ? 1 : 0
        transform: Translate {
            y: root.open ? 0 : 40
            Behavior on y {
                NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
            }
        }
        Behavior on opacity {
            NumberAnimation { duration: Theme.normal }
        }

        Column {
            anchors.centerIn: parent
            spacing: 6

            Repeater {
                model: root.rows

                Row {
                    id: keyRow

                    required property var modelData

                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 6

                    Repeater {
                        model: keyRow.modelData

                        Rectangle {
                            id: key

                            required property var modelData
                            readonly property string kind: modelData[2] ?? ""
                            readonly property bool held: (kind === "shift" && root.shift) || (kind === "caps" && root.caps) || (kind === "ctrl" && root.ctrl)
                                || (kind === "alt" && root.alt) || (kind === "super" && root.superKey)

                            width: root.unit * (modelData[3] ?? 1) - 6
                            height: root.unit - 6
                            radius: Theme.r(10)
                            color: held ? Theme.primary : keyMouse.pressed ? Theme.pressLayer : kind !== "" ? Theme.withAlpha(Theme.text, 0.12) : Theme.withAlpha(Theme.text, 0.07)

                            Label {
                                anchors.centerIn: parent
                                text: {
                                    const k = key.modelData;
                                    if (key.kind !== "")
                                        return k[0];
                                    if (k[0].length === 1 && /[a-z]/.test(k[0]))
                                        return root.upper() ? k[0].toUpperCase() : k[0];
                                    return root.shift ? (k[1] ?? k[0]) : k[0];
                                }
                                font.pixelSize: key.kind !== "" ? 12 : 16
                                font.weight: Font.DemiBold
                                color: key.held ? Theme.primaryContent : Theme.text
                            }

                            MouseArea {
                                id: keyMouse
                                anchors.fill: parent
                                onClicked: root.press(key.modelData)
                            }
                        }
                    }
                }
            }
        }
    }
}
