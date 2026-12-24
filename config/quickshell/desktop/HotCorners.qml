import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.common
import qs.services

// Hot corners (Prefs.hotCorners): hold the pointer in a corner
// (Prefs.hotCornerDelay) to open overview, launcher, quick settings,
// notifications, switcher or power menu, or lock / toggle night light / DND.
// Volume and brightness corners work by scrolling. A 3x3 px layer per used
// corner; never over fullscreen. Leave before it fires again.
Scope {
    id: root

    required property ShellScreen modelData

    readonly property var actions: ["none", "overview", "launcher", "controls", "notifications", "windows", "power", "lock", "nightlight", "dnd", "volume", "brightness"]

    function actionOf(corner) {
        const a = (Prefs.hotCorners ?? {})[corner] ?? "none";
        return actions.includes(a) ? a : "none";
    }

    function act(a) {
        if (Hyprland.focusedWorkspace?.hasFullscreen ?? false)
            return;
        switch (a) {
        case "lock":
            // as the power menu does: a scope of its own (lock.sh may restart the shell)
            Quickshell.execDetached(["systemd-run", "--user", "--scope", "--quiet", "--collect", Paths.script("system/lock.sh")]);
            break;
        case "nightlight":
            Toggles.flip("nightlight");
            break;
        case "dnd":
            Notifs.dnd = !Notifs.dnd;
            break;
        case "none":
        case "volume":
        case "brightness":
            // scrolled, not held (the wheel below)
            break;
        default:
            Bus.cardScreen = root.modelData.name;
            Bus.toggleCard(a);
        }
    }

    Instantiator {
        model: ["topLeft", "topRight", "bottomLeft", "bottomRight"].filter(c => root.actionOf(c) !== "none")

        PanelWindow {
            id: corner

            required property string modelData
            readonly property bool top: modelData.startsWith("top")
            readonly property bool left: modelData.endsWith("Left")
            // fired, and not yet left
            property bool spent: false

            screen: root.modelData
            anchors {
                top: corner.top
                bottom: !corner.top
                left: corner.left
                right: !corner.left
            }
            implicitWidth: 3
            implicitHeight: 3
            // at the very corner, over the bars' reserved room
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            WlrLayershell.namespace: "auch-hotcorner"
            WlrLayershell.layer: WlrLayer.Overlay

            HoverHandler {
                id: hover
                onHoveredChanged: {
                    if (hovered) {
                        hold.restart();
                    } else {
                        hold.stop();
                        corner.spent = false;
                    }
                }
            }

            // a wheel notch or 60 px of touchpad = one key press
            property real wheelSum: 0

            WheelHandler {
                target: null
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                onWheel: event => {
                    const a = root.actionOf(corner.modelData);
                    if ((a !== "volume" && a !== "brightness") || (Hyprland.focusedWorkspace?.hasFullscreen ?? false)) {
                        event.accepted = false;
                        return;
                    }
                    corner.wheelSum += event.pixelDelta.y !== 0 ? event.pixelDelta.y : event.angleDelta.y / 2;
                    while (Math.abs(corner.wheelSum) >= 60) {
                        const up = corner.wheelSum > 0;
                        corner.wheelSum += up ? -60 : 60;
                        Quickshell.execDetached([Paths.script(a === "volume" ? "audio/volume.sh" : "system/brightness.sh"), up ? "up" : "down"]);
                    }
                }
            }

            Timer {
                id: hold
                interval: Math.max(0, Prefs.hotCornerDelay)
                onTriggered: {
                    if (!corner.spent && hover.hovered) {
                        corner.spent = true;
                        root.act(root.actionOf(corner.modelData));
                    }
                }
            }
        }
    }
}
