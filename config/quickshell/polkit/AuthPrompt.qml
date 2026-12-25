import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.common
import qs.widgets

// Admin password prompt (Auth.qml): dimmed screen, a card with what asks
// and why. Enter sends, Esc cancels, a wrong one shakes; cleared once sent.
PanelWindow {
    id: root

    required property ShellScreen modelData

    readonly property var flow: Auth.flow
    readonly property bool open: Auth.active && (Quickshell.screens.length === 1 || Hyprland.focusedMonitor?.name === modelData.name)
    property bool checking: false
    property string error: ""

    screen: modelData
    visible: open || card.opacity > 0.01
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.namespace: "auch-polkit"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    function submit() {
        if (!flow || checking || !flow.isResponseRequired)
            return;
        checking = true;
        error = "";
        flow.submit(password.text);
        password.text = "";
    }

    function cancel() {
        if (flow)
            flow.cancelAuthenticationRequest();
    }

    // each prompt starts empty, password hidden
    onOpenChanged: {
        password.text = "";
        reveal.on = false;
        checking = false;
        error = "";
        if (open)
            password.forceActiveFocus();
    }

    Connections {
        target: root.flow
        function onAuthenticationFailed() {
            root.checking = false;
            root.error = "That wasn't the password. Try again.";
            shake.restart();
            password.forceActiveFocus();
        }
        function onIsResponseRequiredChanged() {
            if (root.flow.isResponseRequired) {
                root.checking = false;
                password.forceActiveFocus();
            }
        }
    }

    // ── The dimmed screen ─────────────────────────────────────────────────
    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.45)
        opacity: root.open ? 1 : 0
        Behavior on opacity {
            NumberAnimation { duration: Theme.normal }
        }

        // Clicks outside the card do nothing (it waits for an answer).
        MouseArea {
            anchors.fill: parent
        }
    }

    // ── The card ──────────────────────────────────────────────────────────
    Rectangle {
        id: card

        anchors.centerIn: parent
        width: 440
        height: column.implicitHeight + 48
        radius: 28
        color: Theme.cardFill
        border.width: 1
        border.color: Theme.islandBorder
        opacity: root.open ? 1 : 0
        scale: root.open ? 1 : 0.95
        Behavior on opacity {
            NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
        }
        Behavior on scale {
            NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
        }

        Column {
            id: column

            x: 24
            y: 24
            width: parent.width - 48
            spacing: 14

            Row {
                spacing: 14

                Rectangle {
                    width: 46
                    height: 46
                    radius: 23
                    color: Theme.primaryContainer

                    Icon {
                        anchors.centerIn: parent
                        text: "\u{F099D}"
                        font.pixelSize: 22
                        color: Theme.primaryContainerContent
                    }
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2

                    Label {
                        text: "Authentication required"
                        font.pixelSize: 16
                        font.weight: Font.Bold
                    }

                    Label {
                        text: "An app wants admin rights"
                        font.pixelSize: Theme.smallSize
                        font.weight: Font.Normal
                        color: Theme.textMuted
                    }
                }
            }

            // What and why, in polkit's words.
            Label {
                width: parent.width
                text: root.flow?.message ?? ""
                wrapMode: Text.WordWrap
                font.pixelSize: 13
                font.weight: Font.Normal
            }

            Label {
                width: parent.width
                visible: (root.flow?.actionId ?? "") !== ""
                text: root.flow?.actionId ?? ""
                elide: Text.ElideMiddle
                font.family: Theme.monoFont
                font.pixelSize: 10
                color: Theme.textMuted
            }

            // The password.
            Rectangle {
                id: field

                width: parent.width
                height: 44
                radius: 14
                color: Theme.surfaceContainer
                border.width: 1
                border.color: root.error ? Theme.error : password.activeFocus ? Theme.primary : Theme.islandBorder

                transform: Translate { id: nudge }
                SequentialAnimation {
                    id: shake
                    NumberAnimation { target: nudge; property: "x"; to: -10; duration: 50 }
                    NumberAnimation { target: nudge; property: "x"; to: 10; duration: 70 }
                    NumberAnimation { target: nudge; property: "x"; to: 0; duration: 60 }
                }

                TextInput {
                    id: password

                    anchors.left: parent.left
                    anchors.leftMargin: 14
                    anchors.right: reveal.left
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    enabled: !root.checking
                    echoMode: (root.flow?.responseVisible ?? false) || reveal.on ? TextInput.Normal : TextInput.Password
                    font.family: Theme.font
                    font.pixelSize: 14
                    color: Theme.text
                    clip: true
                    focus: root.open
                    Keys.onReturnPressed: root.submit()
                    Keys.onEnterPressed: root.submit()
                    Keys.onEscapePressed: root.cancel()

                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: !password.text
                        text: root.checking ? "Checking…" : (root.flow?.inputPrompt ?? "Password").replace(/:\s*$/, "")
                        font.weight: Font.Normal
                        color: Theme.textMuted
                    }
                }

                BarButton {
                    id: reveal

                    property bool on: false

                    anchors.right: parent.right
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    implicitHeight: 30
                    visible: !(root.flow?.responseVisible ?? false)
                    icon: on ? "\u{F0209}" : "\u{F0208}"
                    onClicked: on = !on
                }
            }

            // Wrong password, or what polkit adds (e.g. "account locked").
            Label {
                width: parent.width
                visible: text !== ""
                text: root.error || (root.flow?.supplementaryMessage ?? "")
                wrapMode: Text.WordWrap
                font.pixelSize: 12
                font.weight: Font.DemiBold
                color: root.error || (root.flow?.supplementaryIsError ?? false) ? Theme.error : Theme.textMuted
            }

            Item {
                width: parent.width
                height: 38

                Row {
                    anchors.right: parent.right
                    spacing: 8

                    BarButton {
                        implicitHeight: 38
                        text: "Cancel"
                        onClicked: root.cancel()
                    }

                    BarButton {
                        implicitHeight: 38
                        icon: "\u{F0306}"
                        text: root.checking ? "Checking…" : "Authenticate"
                        active: true
                        activeFill: Theme.primary
                        activeContent: Theme.primaryContent
                        onClicked: root.submit()
                    }
                }
            }
        }
    }
}
