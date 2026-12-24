import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs.common
import qs.services
import qs.widgets

// OSD for volume, brightness, mic, night light and Caps Lock: a pill under
// the bar or above a taskbar (Theme.osdPlace). The scripts send synchronous
// notifications that Notifs turns into calls here; Caps Lock is read from its
// LED. Takes no clicks; fades after Prefs.osdMs.
// Styles with their own (osdPlace "own": pacman) keep this hidden. Over
// fullscreen: a smaller pill at the top.
// Looks (Settings > Display > OSD): "pill" (the island takes it when shown),
// "omarchy" (SwayOSD-like box, low centre), "end4" (card with an M3 bar).
// In onmeds and eclipse (Style.morphs) it grows from a dot like the island.
PanelWindow {
    id: root

    required property ShellScreen modelData

    property string kind: ""
    property string icon: ""
    property string label: ""
    property string text: ""
    property int value: -1
    property bool shown: false
    readonly property bool slim: Notifs.slim
    // "slim", or the chosen look
    readonly property string look: slim ? "slim" : Prefs.osdLook === "omarchy" || Prefs.osdLook === "end4" ? Prefs.osdLook : "pill"
    readonly property bool muted: text === "Muted"
    readonly property real level: Math.min(1, Math.max(0, value / 100))
    // value text (night light: temperature)
    // morph progress, 0 to 1
    readonly property bool morphs: Style.morphs && (look === "pill" || look === "slim")
    property real grown: shown ? 1 : 0
    Behavior on grown {
        NumberAnimation { duration: root.shown ? Theme.fast : Theme.normal; easing.type: Easing.OutCubic }
    }
    readonly property real faceIn: Math.max(0, Math.min(1, (grown - 0.15) / 0.85))
    readonly property string valueText: kind === "nightlight" ? text.split(" · ")[0]
        : value >= 0 && !muted ? value + "%" : value >= 0 ? text : (label + "  " + text).trim()

    screen: modelData
    // (the island shows it while the bar is up)
    visible: (Theme.osdPlace !== "own" || slim) && (slim || !Notifs.islandOsd) && (shown || card.opacity > 0)
    // by the bar (layer shell avoids its strip); omarchy's low in the middle
    anchors.top: slim || look !== "omarchy" && Theme.osdPlace === "top"
    anchors.bottom: !slim && (look === "omarchy" || Theme.osdPlace === "bottom")
    margins.top: slim ? 10 + (Notifs.popups.length > 0 ? 46 : 0) : Theme.gap + 4
    margins.bottom: look === "omarchy" ? Math.round(modelData.height * 0.1) : Theme.gap + 4
    // window keeps full size while the card widens (no per-frame resize)
    implicitWidth: card.fullWidth
    implicitHeight: card.height
    exclusiveZone: 0
    color: "transparent"
    mask: Region {}
    WlrLayershell.namespace: "auch-osd"
    WlrLayershell.layer: WlrLayer.Overlay

    function show(kind, icon, label, text, value) {
        if (Quickshell.screens.length > 1 && Hyprland.focusedMonitor?.name !== root.modelData.name)
            return;
        root.kind = kind;
        root.icon = icon;
        root.label = label;
        root.text = text;
        root.value = value;
        root.shown = true;
        hide.restart();
    }

    Connections {
        target: Notifs
        function onOsd(kind, icon, label, text, value) {
            root.show(kind, icon, label, text, value);
        }
    }

    // ── Caps Lock ──
    // the capslock LED (looked up: its number changes per boot), polled 4x a
    // second; shows only on a change
    property string capsPath: ""
    property int capsState: -1

    Process {
        running: true
        command: ["sh", "-c", "ls -d /sys/class/leds/*::capslock 2>/dev/null | head -n1"]
        stdout: StdioCollector {
            onStreamFinished: root.capsPath = text.trim() ? text.trim() + "/brightness" : ""
        }
    }

    FileView {
        id: caps
        path: root.capsPath
        printErrors: false
        onLoaded: {
            const on = parseInt(caps.text().trim()) > 0 ? 1 : 0;
            if (root.capsState !== -1 && on !== root.capsState && Prefs.capsLockOsd)
                Notifs.osd("caps", "\u{F0632}", "Caps Lock", on ? "On" : "Off", -1);
            root.capsState = on;
        }
    }

    Timer {
        interval: 250
        running: root.capsPath !== ""
        repeat: true
        onTriggered: caps.reload()
    }

    Timer {
        id: hide
        interval: Prefs.osdMs
        onTriggered: root.shown = false
    }

    Rectangle {
        id: card

        readonly property Item face: root.look === "omarchy" ? omarchyFace : root.look === "end4" ? end4Face : row

        readonly property real fullWidth: face.implicitWidth + (root.look === "end4" ? 32 : root.look === "omarchy" ? 40 : root.slim ? 26 : 36)

        anchors.horizontalCenter: parent.horizontalCenter
        width: root.morphs ? height + (fullWidth - height) * root.grown : fullWidth
        height: root.look === "end4" ? 68 : root.look === "omarchy" ? 52 : root.slim ? 32 : 48
        radius: root.look === "omarchy" ? 0 : root.look === "end4" ? Theme.box(22) : Theme.box(height / 2)
        color: root.look === "omarchy" ? Theme.withAlpha(Theme.popupFill, 0.97) : Theme.popupFill
        border.color: root.look === "omarchy" ? Theme.primary : Theme.islandBorder
        border.width: root.look === "omarchy" ? 2 : 1
        clip: root.morphs
        opacity: root.morphs ? Math.min(1, root.grown / 0.3) : root.shown ? 1 : 0
        scale: root.morphs || root.look === "omarchy" ? 1 : root.shown ? 1 : 0.92

        Behavior on opacity {
            enabled: !root.morphs
            NumberAnimation { duration: Theme.normal; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.emphasized }
        }
        Behavior on scale {
            enabled: !root.morphs
            NumberAnimation { duration: Theme.normal; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.emphasized }
        }

        // ── The pill (and the slim one) ───────────────────────────────────
        Row {
            id: row

            visible: root.look === "pill" || root.look === "slim"
            anchors.centerIn: parent
            spacing: root.slim ? 10 : 14
            opacity: root.morphs ? root.faceIn : 1
            scale: root.morphs ? 0.94 + 0.06 * root.faceIn : 1

            Icon {
                anchors.verticalCenter: parent.verticalCenter
                text: root.icon
                font.pixelSize: root.slim ? 15 : 20
                color: root.muted ? Theme.error : root.kind === "caps" && root.text === "Off" ? Theme.textMuted : Theme.primary
            }

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                visible: root.value >= 0
                width: root.slim ? 110 : 180
                height: root.slim ? 6 : 8
                radius: Theme.box(4)
                color: Theme.surfaceContainerHighest

                Rectangle {
                    width: parent.width * root.level
                    height: parent.height
                    radius: parent.radius
                    color: root.value > 100 ? Theme.error : root.muted ? Theme.outline : Theme.primary
                    Behavior on width {
                        NumberAnimation { duration: Theme.fast; easing.type: Easing.OutCubic }
                    }
                }
            }

            Label {
                anchors.verticalCenter: parent.verticalCenter
                width: root.value >= 0 ? Math.max(implicitWidth, 40) : implicitWidth
                text: root.value >= 0 && root.muted ? (root.label + "  " + root.text).trim() : root.valueText
                font.pixelSize: root.slim ? 11 : 13
                font.weight: Font.DemiBold
            }
        }

        // ── Omarchy's (SwayOSD) ───────────────────────────────────────────
        Row {
            id: omarchyFace

            visible: root.look === "omarchy"
            anchors.centerIn: parent
            spacing: 14

            Icon {
                anchors.verticalCenter: parent.verticalCenter
                text: root.icon
                font.pixelSize: 22
                color: root.muted ? Theme.textMuted : Theme.text
            }

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                visible: root.value >= 0
                width: 200
                height: 6
                color: Theme.withAlpha(Theme.text, 0.15)

                Rectangle {
                    width: parent.width * root.level
                    height: parent.height
                    color: root.value > 100 ? Theme.error : root.muted ? Theme.textMuted : Theme.primary
                    Behavior on width {
                        NumberAnimation { duration: Theme.fast; easing.type: Easing.OutCubic }
                    }
                }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                width: root.value >= 0 ? Math.max(implicitWidth, 44) : implicitWidth
                horizontalAlignment: root.value >= 0 ? Text.AlignRight : Text.AlignLeft
                text: root.value >= 0 && root.muted ? "muted" : root.valueText
                font.family: Theme.monoFont
                font.pixelSize: 14
                color: Theme.text
            }
        }

        // ── end-4's ───────────────────────────────────────────────────────
        Row {
            id: end4Face

            visible: root.look === "end4"
            anchors.centerIn: parent
            spacing: 14

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 42
                height: 42
                radius: Theme.box(21)
                color: root.muted ? Theme.withAlpha(Theme.error, 0.18) : Theme.primaryContainer

                Icon {
                    anchors.centerIn: parent
                    text: root.icon
                    font.pixelSize: 21
                    color: root.muted ? Theme.error : Theme.primaryContainerContent
                }
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter
                width: 210
                spacing: 8

                Item {
                    width: parent.width
                    height: name.implicitHeight

                    Label {
                        id: name
                        text: root.label || root.text
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                    }
                    Label {
                        anchors.right: parent.right
                        text: root.value >= 0 && root.muted ? root.text : root.value >= 0 || root.kind === "nightlight" ? root.valueText : (root.label ? root.text : "")
                        font.pixelSize: 13
                        color: root.muted ? Theme.error : Theme.textMuted
                    }
                }

                // M3 bar: level, gap, track, end dot
                Item {
                    id: m3

                    readonly property real gap: 4
                    property real fill: Math.max(0, Math.round(width * root.level))

                    visible: root.value >= 0
                    width: parent.width
                    height: 6

                    Behavior on fill {
                        NumberAnimation { duration: Theme.fast; easing.type: Easing.OutCubic }
                    }

                    Rectangle {
                        width: m3.fill
                        height: parent.height
                        radius: Theme.box(3)
                        color: root.value > 100 ? Theme.error : root.muted ? Theme.outline : Theme.primary
                    }
                    Rectangle {
                        x: m3.fill + (m3.fill > 0 ? m3.gap : 0)
                        width: Math.max(0, parent.width - x)
                        height: parent.height
                        radius: Theme.box(3)
                        color: Theme.surfaceContainerHighest
                    }
                    Rectangle {
                        visible: m3.fill < parent.width - 8
                        x: parent.width - width - 1
                        anchors.verticalCenter: parent.verticalCenter
                        width: 4
                        height: 4
                        radius: Theme.box(2)
                        color: root.muted ? Theme.outline : Theme.primary
                    }
                }
            }
        }
    }
}
