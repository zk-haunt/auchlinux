import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.common
import qs.services
import qs.widgets

// Bluetooth pairing, asked in the shell (services/BtAgent.qml): a card in the
// popups' corner with the device (its kind's icon, its name and address) and
// the one question BlueZ has:
//   confirm    the code shown here and on the device: the same? Pair / Not now
//   authorize  pair with it (no code)?
//   service    a device that isn't paired wants a service (audio, files…)
//   pin        type its PIN (old devices: 0000 or 1234, a tap away)
//   passkey    type the 6-digit key it shows
//   show       type this code on it (a keyboard), then Enter there; the
//              digits it has had light up as they're typed
// Enter answers yes (or sends what's typed), Esc no. The keyboard is the
// card's while a question waits, except a service one nobody started.
PanelWindow {
    id: root

    required property ShellScreen modelData

    readonly property var req: BtAgent.request
    readonly property string kind: req?.kind ?? ""
    readonly property bool open: req !== null && (Quickshell.screens.length === 1 || Hyprland.focusedMonitor?.name === modelData.name)
    readonly property bool typing: kind === "pin" || kind === "passkey"
    readonly property string name: req?.device?.name ?? "A device"
    readonly property bool fromLeft: Theme.toastCorner.endsWith("Left")

    screen: modelData
    visible: open || card.opacity > 0.01
    anchors {
        top: Theme.toastCorner.startsWith("top")
        bottom: Theme.toastCorner.startsWith("bottom")
        right: !fromLeft
        left: fromLeft
    }
    margins {
        top: Theme.gap
        bottom: Theme.gap
        right: Theme.edgeMargin
        left: Theme.edgeMargin
    }
    implicitWidth: 380
    implicitHeight: card.height
    exclusiveZone: 0
    color: "transparent"
    WlrLayershell.namespace: "auch-bluetooth-pair"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: !open ? WlrKeyboardFocus.None : kind === "service" ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive

    function yes() {
        if (typing) {
            const t = field.text.trim();
            if (kind === "passkey" ? !/^\d{1,6}$/.test(t) : t === "")
                return;
            BtAgent.answer(true, t);
        } else {
            BtAgent.answer(true, "");
        }
    }

    function no() {
        BtAgent.answer(false, "");
    }

    // the device's kind, from BlueZ's icon name
    function glyph(icon) {
        if (/headphone|headset|audio-card|speaker/.test(icon))
            return "\u{F02CB}";
        if (/phone/.test(icon))
            return "\u{F011C}";
        if (/keyboard/.test(icon))
            return "\u{F030C}";
        if (/mouse|tablet/.test(icon))
            return "\u{F037D}";
        if (/computer/.test(icon))
            return "\u{F0379}";
        if (/gaming|joystick/.test(icon))
            return "\u{F0EB5}";
        return "\u{F00AF}";
    }

    onReqChanged: {
        field.text = "";
        if (open)
            focusTarget.forceActiveFocus();
    }

    Rectangle {
        id: card

        width: parent.width
        height: column.implicitHeight + 36
        radius: Theme.cr(26)
        color: Theme.cardFill
        border.width: 1
        border.color: Theme.islandBorder
        opacity: root.open ? 1 : 0
        transform: Translate {
            x: root.open ? 0 : root.fromLeft ? -30 : 30
            Behavior on x {
                NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
            }
        }
        Behavior on opacity {
            NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
        }

        Item {
            id: focusTarget
            focus: true
            Keys.onPressed: event => {
                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    root.kind === "show" ? root.no() : root.yes();
                    event.accepted = true;
                } else if (event.key === Qt.Key_Escape) {
                    root.no();
                    event.accepted = true;
                }
            }
        }

        Column {
            id: column

            x: 18
            y: 18
            width: parent.width - 36
            spacing: 14

            // ── The device ────────────────────────────────────────────────
            Row {
                spacing: 12

                Rectangle {
                    width: 44
                    height: 44
                    radius: Theme.cr(22)
                    color: Theme.primaryContainer

                    Icon {
                        anchors.centerIn: parent
                        text: root.glyph(root.req?.device?.icon ?? "")
                        font.pixelSize: 21
                        color: Theme.primaryContainerContent
                    }
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2

                    // the name comes from the device: plain text (Label)
                    Label {
                        width: column.width - 56
                        text: root.kind === "service" ? root.name + " wants to connect"
                            : root.kind === "show" ? "Type this on " + root.name
                            : root.typing ? (root.kind === "pin" ? "The PIN for " : "The key for ") + root.name
                            : "Pair with " + root.name + "?"
                        elide: Text.ElideRight
                        font.pixelSize: 15
                        font.weight: Font.Bold
                    }

                    Label {
                        text: "Bluetooth · " + (root.req?.device?.address ?? "")
                        font.pixelSize: 11
                        font.weight: Font.Normal
                        color: Theme.textMuted
                    }
                }
            }

            Label {
                width: parent.width
                wrapMode: Text.WordWrap
                text: root.kind === "confirm" ? "The same number should show on it. Pair only if they match."
                    : root.kind === "authorize" ? "It asks to pair without a code."
                    : root.kind === "service" ? "For: " + (root.req?.service ?? "a service") + ". It isn't paired with this laptop; allow it only if you're expecting it."
                    : root.kind === "pin" ? "The PIN it shows, or the one its manual gives (old headsets: often 0000)."
                    : root.kind === "passkey" ? "The 6-digit number it shows."
                    : root.kind === "show" ? "Then Enter on it. The digits light up as it gets them."
                    : ""
                font.pixelSize: 12
                font.weight: Font.Normal
                color: Theme.textMuted
            }

            // ── The code ──────────────────────────────────────────────────
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: root.kind === "confirm" || root.kind === "show"
                spacing: 4

                Repeater {
                    model: (root.req?.code ?? "").split("")

                    // a gap in the middle of six: "123 456"
                    Item {
                        required property string modelData
                        required property int index
                        readonly property bool typed: root.kind === "show" && index < (root.req?.entered ?? -1)

                        width: 38 + (index === 2 && (root.req?.code ?? "").length === 6 ? 10 : 0)
                        height: 48

                        Rectangle {
                            width: 38
                            height: 48
                            radius: Theme.cr(10)
                            color: parent.typed ? Theme.primary : Theme.tileFill

                            Label {
                                anchors.centerIn: parent
                                text: modelData
                                font.family: Theme.monoFont
                                font.pixelSize: 24
                                font.weight: Font.Bold
                                color: parent.parent.typed ? Theme.primaryContent : Theme.text
                            }
                        }
                    }
                }
            }

            // ── Typing a PIN or key ───────────────────────────────────────
            Rectangle {
                width: parent.width
                height: 46
                radius: Theme.cr(14)
                visible: root.typing
                color: Theme.surfaceContainer
                border.width: 1
                border.color: field.activeFocus ? Theme.primary : Theme.islandBorder

                TextInput {
                    id: field

                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16
                    verticalAlignment: TextInput.AlignVCenter
                    font.family: Theme.monoFont
                    font.pixelSize: 20
                    font.letterSpacing: 4
                    color: Theme.text
                    maximumLength: root.kind === "passkey" ? 6 : 16
                    inputMethodHints: root.kind === "passkey" ? Qt.ImhDigitsOnly : Qt.ImhNone
                    validator: RegularExpressionValidator {
                        regularExpression: root.kind === "passkey" ? /\d{0,6}/ : /[\x21-\x7e]{0,16}/
                    }
                    focus: root.typing
                    Keys.onReturnPressed: root.yes()
                    Keys.onEnterPressed: root.yes()
                    Keys.onEscapePressed: root.no()
                }
            }

            Flow {
                width: parent.width
                visible: root.kind === "pin"
                spacing: 6

                Repeater {
                    model: ["0000", "1234", "1111"]

                    Choice {
                        required property string modelData
                        text: modelData
                        onClicked: {
                            field.text = modelData;
                            field.forceActiveFocus();
                        }
                    }
                }
            }

            // ── The answer ────────────────────────────────────────────────
            Row {
                anchors.right: parent.right
                spacing: 8

                Repeater {
                    model: root.kind === "show" ? [["Done", false, true]]
                        : root.kind === "service" ? [["Deny", false, false], ["Allow", true, true]]
                        : [[root.typing ? "Cancel" : "Not now", false, false], ["Pair", true, true]]

                    Rectangle {
                        id: button

                        required property var modelData

                        width: buttonLabel.implicitWidth + 32
                        height: 38
                        radius: Theme.cr(19)
                        color: modelData[2] ? (buttonArea.containsMouse ? Qt.lighter(Theme.primary, 1.08) : Theme.primary)
                            : buttonArea.containsMouse ? Theme.tileFillHigh : Theme.tileFill

                        Label {
                            id: buttonLabel
                            anchors.centerIn: parent
                            text: button.modelData[0]
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                            color: button.modelData[2] ? Theme.primaryContent : Theme.text
                        }

                        MouseArea {
                            id: buttonArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: button.modelData[1] ? root.yes() : root.no()
                        }
                    }
                }
            }
        }
    }
}
