import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.common
import qs.services
import "nd.js" as N
import qs.widgets

// The pacman OSD (Theme.osdPlace "own"): a black vertical bar at the left edge,
// as Nothing OS shows volume: fills white from the bottom, the level in
// dot-matrix digits, red when muted or past 100 %. Volume and brightness only;
// night light, mic and Caps Lock come as a short notification (Toast.qml).
// Driven by Notifs.osd; fades after Prefs.osdMs.
PanelWindow {
    id: root

    required property ShellScreen modelData

    readonly property var c: N.palette(Theme.dark)
    property string kind: ""
    property string text: ""
    property int value: -1
    property bool shown: false

    readonly property bool muted: text === "Muted"
    readonly property bool levelled: value >= 0
    readonly property string iconName: kind === "brightness" ? "sun"
        : kind === "nightlight" ? "moon_stars"
        : kind === "microphone" ? (muted || text === "Off" ? "microphone_slash" : "microphone")
        : kind === "volume" ? (muted || value === 0 ? "speaker_x" : value < 50 ? "speaker_low" : "speaker_high")
        : ""

    function show(kind, text, value) {
        if (Quickshell.screens.length > 1 && Hyprland.focusedMonitor?.name !== root.modelData.name)
            return;
        root.kind = kind;
        root.text = text;
        root.value = value;
        root.shown = true;
        hide.restart();
    }

    screen: modelData
    visible: shown || bar.opacity > 0
    anchors.left: true
    margins.left: 14
    implicitWidth: bar.width + 20
    implicitHeight: bar.height
    exclusiveZone: 0
    color: "transparent"
    mask: Region {}
    WlrLayershell.namespace: "auch-osd"
    WlrLayershell.layer: WlrLayer.Overlay

    Connections {
        target: Notifs
        function onOsd(kind, icon, label, text, value) {
            // a window fullscreen in front: the slim shared OSD shows it (osd/Osd.qml)
            if (Notifs.slim)
                return;
            if (kind === "volume" || kind === "brightness") {
                root.show(kind, text, value);
                return;
            }
            // Once, from the focused monitor's bar.
            if (Quickshell.screens.length > 1 && Hyprland.focusedMonitor?.name !== root.modelData.name)
                return;
            Quickshell.execDetached(["notify-send", "-a", label || "System", "-u", "low", "-e", "-t", "2500", label || "System", text]);
        }
    }

    Timer {
        id: hide
        interval: Prefs.osdMs
        onTriggered: root.shown = false
    }

    Rectangle {
        id: bar

        width: 54
        height: root.levelled ? 236 : 112
        radius: width / 2
        color: root.c.surface
        border.width: 1
        border.color: root.c.line
        clip: true
        opacity: root.shown ? 1 : 0
        transform: Translate {
            x: root.shown ? 0 : -16
            Behavior on x {
                NumberAnimation { duration: N.enterMs; easing.type: Easing.OutCubic }
            }
        }
        Behavior on opacity {
            NumberAnimation { duration: root.shown ? N.enterMs : N.exitMs }
        }
        Behavior on height {
            NumberAnimation { duration: 120 }
        }

        // The level, from the bottom: white, red past 100 % or muted.
        Rectangle {
            visible: root.levelled
            anchors.bottom: parent.bottom
            width: parent.width
            height: Math.max(parent.width, parent.height * Math.min(1, root.value / 100))
            radius: parent.radius
            color: root.muted || root.value > 100 ? N.red : root.c.on
            Behavior on height {
                NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
            }
        }

        // The level, or ON / OFF, in dots.
        DotText {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 16
            text: root.muted ? "MUTE"
                : root.kind === "nightlight" ? root.text.split(" · ")[0].replace(/[^0-9K]/g, "")
                : root.levelled ? String(root.value)
                : root.text.toUpperCase()
            size: text.length > 3 ? 12 : 17
            color: root.levelled && root.value >= 88 && !root.muted ? root.c.onInk : root.muted ? N.red : root.c.text
        }

        // The icon at the foot (on the fill, so the fill's ink); Caps Lock's
        // is an A in dots.
        PhosphorIcon {
            visible: root.iconName !== ""
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 16
            name: root.iconName
            size: 20
            fill: true
            color: !root.levelled ? (root.muted || root.text === "Off" ? N.red : root.c.text)
                : root.muted ? "white" : root.c.onInk
        }

        DotText {
            visible: root.kind === "caps"
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 14
            text: "A"
            size: 22
            color: root.text === "On" ? root.c.text : root.c.muted
        }
    }
}
