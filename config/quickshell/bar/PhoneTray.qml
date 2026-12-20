import QtQuick
import Quickshell
import qs.common
import qs.services
import qs.widgets

// A phone in the bar's tray while one is plugged in with USB debugging, or
// paired over Wi-Fi (Settings → Appearance → Phone in the tray), in the accent
// colour while it's mirrored or used as a webcam. A click opens the Phone
// page where Settings → Appearance says (the panel on the right, or the tools
// card); a right-click mirrors its screen. hypr/scripts/phone/phone-menu.sh --status
// looks in /sys, so watching never starts adb.
Item {
    id: root

    // "connected", or "active" while it's mirrored or used as a webcam
    readonly property bool busy: status.classes.includes("active")
    readonly property bool present: status.hasOutput && !status.classes.includes("none")
    readonly property bool active: Bus.card === "phone" || (Bus.card === "hub" && Bus.cardPage === "phone")

    // the other styles' bars set their own size and ink (their icons are one
    // colour); onmeds' shows the state in colour
    property int size: Theme.itemHeight
    property color ink: active ? Theme.secondaryContainerContent : busy ? Theme.primary : Theme.success
    property color hoverFill: Theme.hoverLayer

    visible: Prefs.phoneTray && present
    width: size
    height: size

    ScriptStatus {
        id: status
        name: "phone"
        command: [Paths.script("phone/phone-menu.sh"), "--status"]
        // a phone plugged in: every 10 s; none: every 30 s (about 0.1 s of
        // CPU a time)
        interval: status.hasClass("none") ? 30 : 10
        active: Prefs.phoneTray && !Bus.minimal
    }

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: root.active ? Theme.secondaryContainer : area.containsMouse ? root.hoverFill : "transparent"
    }

    Icon {
        anchors.centerIn: parent
        text: "\u{F011C}"
        font.pixelSize: Math.round(root.size * 0.62)
        color: root.ink
    }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: m => {
            if (m.button === Qt.RightButton)
                Quickshell.execDetached([Paths.script("phone/phone-menu.sh"), "do", "mirror"]);
            else
                Tools.openPhone();
        }
    }

    Tooltip {
        target: root
        text: status.value ? "Phone · " + status.value + "  ·  click: the Phone page, right-click: mirror it" : "Phone"
        hovered: area.containsMouse
    }
}
