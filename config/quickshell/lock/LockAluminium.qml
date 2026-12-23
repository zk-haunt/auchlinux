import QtQuick
import Quickshell.Services.UPower
import qs.common
import qs.services
import qs.desktop
import qs.widgets

// Aluminium lock look (draws only; LockSurface holds keys and password).
// At rest: stacked clock, date, corner status, "Press any key to unlock".
// A key or click shows a dark card: avatar, field, sleep/restart/power off.
Item {
    id: look

    required property Item surface
    readonly property var ctx: surface.context
    readonly property bool signin: surface.signin

    // ── The top corners ───────────────────────────────────────────────────
    Row {
        x: 28
        y: 20
        spacing: 10

        Text {
            text: Qt.formatTime(look.surface.now, Prefs.clock24h ? "HH:mm" : "h:mm")
            font.family: "Google Sans Flex"
            font.pixelSize: 15
            font.weight: Font.DemiBold
            color: "white"
        }

        Text {
            text: Qt.formatDate(look.surface.now, "ddd, MMM d")
            font.family: "Google Sans Flex"
            font.pixelSize: 15
            color: "white"
        }
    }

    Row {
        anchors.right: parent.right
        anchors.rightMargin: 28
        y: 18
        spacing: 10

        Symbol {
            name: look.surface.wifi ? "wifi" : "wifi_off"
            size: 20
            color: "white"
        }

        Row {
            visible: look.surface.battery?.isPresent ?? false
            spacing: 4

            Symbol {
                name: UPower.onBattery ? "battery_5_bar" : "battery_charging_full"
                size: 20
                color: "white"
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: Math.round((look.surface.battery?.percentage ?? 0) * 100) + "%"
                font.family: "Google Sans Flex"
                font.pixelSize: 14
                color: "white"
            }
        }
    }

    // ── At rest: the stacked clock, the hint ──────────────────────────────
    Column {
        anchors.centerIn: parent
        anchors.verticalCenterOffset: -parent.height * 0.04
        spacing: -look.height * 0.03
        opacity: look.signin ? 0 : 1
        visible: opacity > 0
        Behavior on opacity {
            NumberAnimation { duration: Theme.normal }
        }

        Repeater {
            model: [Prefs.clock24h ? "HH" : "hh", "mm"]

            Text {
                required property string modelData
                anchors.horizontalCenter: parent.horizontalCenter
                text: Qt.formatTime(look.surface.now, modelData)
                font.family: "Google Sans Flex"
                font.pixelSize: look.height * 0.15
                font.variableAxes: ({ "ROND": 100, "wght": 400 })
                color: "white"
            }
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            topPadding: look.height * 0.04
            text: Qt.formatDate(look.surface.now, "dddd, MMMM d")
            font.family: "Google Sans Flex"
            font.pixelSize: 20
            font.weight: Font.DemiBold
            color: "white"
        }
    }

    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 46
        spacing: 8
        opacity: look.signin ? 0 : 1
        visible: opacity > 0
        Behavior on opacity {
            NumberAnimation { duration: Theme.normal }
        }

        Symbol {
            name: "lock"
            size: 20
            color: "white"
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: "Press any key to unlock"
            font.family: "Google Sans Flex"
            font.pixelSize: 15
            color: "white"
        }
    }

    // ── Signing in: the card ──────────────────────────────────────────────
    Rectangle {
        id: card

        anchors.centerIn: parent
        width: 400
        height: cardColumn.implicitHeight + 56
        radius: 32
        color: Qt.rgba(0.08, 0.08, 0.1, 0.78)
        opacity: look.signin ? 1 : 0
        visible: opacity > 0
        scale: look.signin ? 1 : 0.96
        Behavior on opacity {
            NumberAnimation { duration: Theme.normal }
        }
        Behavior on scale {
            NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
        }

        transform: Translate { id: shake }
        SequentialAnimation {
            id: shakeAnim
            NumberAnimation { target: shake; property: "x"; to: -10; duration: 50 }
            NumberAnimation { target: shake; property: "x"; to: 10; duration: 70 }
            NumberAnimation { target: shake; property: "x"; to: 0; duration: 60 }
        }
        Connections {
            target: look.ctx
            function onFailed() {
                shakeAnim.restart();
            }
        }

        Column {
            id: cardColumn

            anchors.centerIn: parent
            width: parent.width - 56
            spacing: 16

            // avatar (~/.face) or initial
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 76
                height: 76
                radius: 38
                color: Theme.primaryContainer
                clip: true

                Text {
                    anchors.centerIn: parent
                    visible: face.status !== Image.Ready
                    text: look.surface.user.charAt(0).toUpperCase()
                    font.family: "Google Sans Flex"
                    font.pixelSize: 34
                    color: Theme.primaryContainerContent
                }

                Image {
                    id: face
                    anchors.fill: parent
                    source: User.face
                    sourceSize.width: 152
                    fillMode: Image.PreserveAspectCrop
                    visible: status === Image.Ready
                }
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: look.ctx.action === "poweroff" ? "Enter password to shut down"
                    : look.ctx.action === "reboot" ? "Enter password to restart" : "Enter password"
                font.family: "Google Sans Flex"
                font.pixelSize: 22
                color: "white"
            }

            // outlined field, typed as dots
            Rectangle {
                width: parent.width
                height: 54
                radius: 27
                color: "transparent"
                border.width: 2
                border.color: look.ctx.action !== "unlock" ? Theme.error : look.surface.typing ? "white" : Qt.rgba(1, 1, 1, 0.5)

                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 22
                    anchors.right: go.left
                    anchors.verticalCenter: parent.verticalCenter
                    text: look.ctx.text === "" ? (look.ctx.busy ? "Checking…" : "") : "•".repeat(Math.min(look.ctx.text.length, 24))
                    elide: Text.ElideRight
                    font.family: "Google Sans Flex"
                    font.pixelSize: 18
                    font.letterSpacing: 2
                    color: "white"
                }

                Rectangle {
                    id: go

                    anchors.right: parent.right
                    anchors.rightMargin: 7
                    anchors.verticalCenter: parent.verticalCenter
                    width: 40
                    height: 40
                    radius: 20
                    color: look.ctx.action !== "unlock" ? Theme.error : Theme.primary

                    Symbol {
                        anchors.centerIn: parent
                        name: look.ctx.action === "poweroff" ? "power_settings_new" : look.ctx.action === "reboot" ? "restart_alt" : "arrow_forward"
                        size: 20
                        color: look.ctx.action !== "unlock" ? Theme.errorContent : Theme.primaryContent
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: look.ctx.tryUnlock()
                    }
                }
            }

            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                visible: text !== ""
                text: look.surface.note
                font.family: "Google Sans Flex"
                font.pixelSize: 13
                color: look.surface.noteIsError ? "#ffb4ab" : "white"
            }

            // tonal circles; the chosen one red
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 14

                Repeater {
                    model: [["sleep", "bedtime"], ["reboot", "restart_alt"], ["poweroff", "power_settings_new"]]

                    Rectangle {
                        id: btn

                        required property var modelData
                        readonly property bool chosen: look.ctx.action === modelData[0] || (modelData[0] === "sleep" && look.ctx.sleepArmed)

                        width: 44
                        height: 44
                        radius: 22
                        color: chosen ? Theme.error : Qt.rgba(1, 1, 1, btnMouse.containsMouse ? 0.2 : 0.1)

                        Symbol {
                            anchors.centerIn: parent
                            name: btn.modelData[1]
                            size: 20
                            color: btn.chosen ? Theme.errorContent : "white"
                        }

                        MouseArea {
                            id: btnMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (btn.modelData[0] === "sleep")
                                    look.ctx.suspend();
                                else
                                    look.ctx.choose(btn.modelData[0]);
                                look.surface.wake();
                            }
                        }
                    }
                }
            }
        }
    }

    // ── What's playing, usable without unlocking ──────────────────────────
    LockMedia {
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        anchors.leftMargin: 28
        anchors.bottomMargin: 24
        onUsed: look.surface.focusInput()
    }
}
