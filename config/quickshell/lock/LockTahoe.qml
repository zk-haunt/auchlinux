import QtQuick
import QtQuick.Effects
import Quickshell.Services.UPower
import qs.common
import qs.services
import qs.desktop
import qs.widgets

// Tahoe lock look (draws only): glass date and clock at the top, status top
// right, and always at the bottom: avatar, name, capsule field, power buttons.
Item {
    id: look

    required property Item surface
    readonly property var ctx: surface.context

    Row {
        anchors.right: parent.right
        anchors.rightMargin: 24
        y: 14
        spacing: 12

        Symbol {
            name: look.surface.wifi ? "wifi" : "wifi_off"
            size: 18
            color: "white"
        }

        Row {
            visible: look.surface.battery?.isPresent ?? false
            spacing: 4

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: Math.round((look.surface.battery?.percentage ?? 0) * 100) + "%"
                font.family: "Inter"
                font.pixelSize: 13
                color: "white"
            }

            Symbol {
                name: UPower.onBattery ? "battery_horiz_075" : "battery_charging_full"
                size: 20
                color: "white"
            }
        }
    }

    // ── The date and the clock, as glass ──────────────────────────────────
    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        y: look.height * 0.07
        spacing: -look.height * 0.012
        layer.enabled: true
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowBlur: 0.6
            shadowColor: Qt.rgba(0, 0, 0, 0.35)
            shadowVerticalOffset: 2
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatDate(look.surface.now, "dddd d MMMM")
            font.family: "Inter Display"
            font.pixelSize: look.height * 0.026
            font.weight: Font.DemiBold
            color: Qt.rgba(1, 1, 1, 0.88)
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatTime(look.surface.now, Prefs.clock24h ? "HH:mm" : "h:mm")
            font.family: "Inter Display"
            font.pixelSize: look.height * 0.15
            font.weight: Font.Bold
            color: Qt.rgba(1, 1, 1, 0.82)
        }
    }

    // ── The sign-in, at the bottom ────────────────────────────────────────
    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: look.height * 0.08
        spacing: 12

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 64
            height: 64
            radius: 32
            color: Qt.rgba(1, 1, 1, 0.22)
            clip: true

            Text {
                anchors.centerIn: parent
                visible: face.status !== Image.Ready
                text: look.surface.user.charAt(0).toUpperCase()
                font.family: "Inter Display"
                font.pixelSize: 28
                font.weight: Font.DemiBold
                color: "white"
            }

            Image {
                id: face
                anchors.fill: parent
                source: User.face
                sourceSize.width: 128
                fillMode: Image.PreserveAspectCrop
                visible: status === Image.Ready
            }
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: look.surface.user
            font.family: "Inter"
            font.pixelSize: 15
            font.weight: Font.DemiBold
            color: "white"
        }

        // capsule field
        Rectangle {
            id: field

            anchors.horizontalCenter: parent.horizontalCenter
            width: 230
            height: 32
            radius: 16
            color: Qt.rgba(1, 1, 1, look.surface.typing ? 0.26 : 0.18)
            border.width: 1
            border.color: look.ctx.action !== "unlock" ? Theme.error : Qt.rgba(1, 1, 1, 0.3)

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

            Text {
                anchors.left: parent.left
                anchors.leftMargin: 14
                anchors.right: arrow.left
                anchors.verticalCenter: parent.verticalCenter
                horizontalAlignment: look.ctx.text === "" ? Text.AlignHCenter : Text.AlignLeft
                text: look.ctx.text === "" ? (look.ctx.busy ? "Checking…"
                        : look.ctx.action === "poweroff" ? "Password to shut down"
                        : look.ctx.action === "reboot" ? "Password to restart" : "Enter Password")
                    : "•".repeat(Math.min(look.ctx.text.length, 22))
                elide: Text.ElideRight
                font.family: "Inter"
                font.pixelSize: 13
                color: look.ctx.text === "" ? Qt.rgba(1, 1, 1, 0.6) : "white"
            }

            Rectangle {
                id: arrow

                visible: look.ctx.text !== ""
                anchors.right: parent.right
                anchors.rightMargin: 4
                anchors.verticalCenter: parent.verticalCenter
                width: 24
                height: 24
                radius: 12
                color: Qt.rgba(1, 1, 1, arrowMouse.containsMouse ? 0.5 : 0.35)

                Symbol {
                    anchors.centerIn: parent
                    name: "arrow_forward"
                    size: 15
                    color: "white"
                }

                MouseArea {
                    id: arrowMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: look.ctx.tryUnlock()
                }
            }
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 320
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            visible: text !== ""
            text: look.surface.note
            font.family: "Inter"
            font.pixelSize: 12
            color: look.surface.noteIsError ? "#ffb4ab" : Qt.rgba(1, 1, 1, 0.85)
        }

        // as the macOS login window
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            topPadding: 8
            spacing: 34

            Repeater {
                model: [["sleep", "bedtime", "Sleep"], ["reboot", "restart_alt", "Restart"], ["poweroff", "power_settings_new", "Shut Down"]]

                Column {
                    id: btn

                    required property var modelData
                    readonly property bool chosen: look.ctx.action === modelData[0] || (modelData[0] === "sleep" && look.ctx.sleepArmed)

                    spacing: 5

                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 36
                        height: 36
                        radius: 18
                        color: btn.chosen ? Theme.error : Qt.rgba(1, 1, 1, btnMouse.containsMouse ? 0.32 : 0.18)

                        Symbol {
                            anchors.centerIn: parent
                            name: btn.modelData[1]
                            size: 18
                            color: "white"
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

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: btn.modelData[2]
                        font.family: "Inter"
                        font.pixelSize: 11
                        color: Qt.rgba(1, 1, 1, 0.85)
                    }
                }
            }
        }
    }

    LockMedia {
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        anchors.leftMargin: 24
        anchors.bottomMargin: 22
        onUsed: look.surface.focusInput()
    }
}
