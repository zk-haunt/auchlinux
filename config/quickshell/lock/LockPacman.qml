import QtQuick
import Quickshell.Services.UPower
import qs.common
import qs.widgets

// Pacman lock look (draws only; wallpaper in greys): dot-matrix clock and
// date, "PRESS ANY KEY". A key or click shows a black password pill and the
// power words. Fonts: Doto, Space Grotesk (install-fonts.sh pacman).
Item {
    id: look

    required property Item surface
    readonly property var ctx: surface.context
    readonly property bool signin: surface.signin
    readonly property color red: "#D71921"

    // ── Wi-Fi and the battery, in dots ────────────────────────────────────
    Row {
        anchors.right: parent.right
        anchors.rightMargin: 26
        y: 18
        spacing: 14

        Text {
            text: look.surface.wifi ? "WI-FI" : "NO WI-FI"
            font.family: "Doto"
            font.pixelSize: 16
            font.variableAxes: ({ "ROND": 100, "wght": 800 })
            renderType: Text.NativeRendering
            color: "white"
        }

        Text {
            visible: look.surface.battery?.isPresent ?? false
            text: Math.round((look.surface.battery?.percentage ?? 0) * 100) + (UPower.onBattery ? "%" : "+")
            font.family: "Doto"
            font.pixelSize: 16
            font.variableAxes: ({ "ROND": 100, "wght": 800 })
            renderType: Text.NativeRendering
            color: "white"
        }
    }

    // ── The clock ─────────────────────────────────────────────────────────
    Item {
        anchors.horizontalCenter: parent.horizontalCenter
        y: look.signin ? look.height * 0.14 : look.height * 0.28
        width: clock.implicitWidth
        height: clock.implicitHeight + date.implicitHeight
        Behavior on y {
            NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
        }

        Text {
            id: clock

            text: Qt.formatTime(look.surface.now, Prefs.clock24h ? "HH:mm" : "h:mm")
            font.family: "Doto"
            font.pixelSize: look.height * 0.17
            font.variableAxes: ({ "ROND": 100, "wght": 800 })
            renderType: Text.NativeRendering
            color: "white"
        }

        Rectangle {
            anchors.left: clock.right
            anchors.leftMargin: 8
            y: clock.height * 0.18
            width: look.height * 0.014
            height: width
            radius: width / 2
            color: look.red
        }

        Text {
            id: date

            anchors.top: clock.bottom
            anchors.horizontalCenter: clock.horizontalCenter
            text: Qt.formatDate(look.surface.now, "dddd d MMMM").toUpperCase()
            font.family: "Doto"
            font.pixelSize: 24
            font.variableAxes: ({ "ROND": 100, "wght": 800 })
            renderType: Text.NativeRendering
            color: "white"
        }
    }

    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 44
        opacity: look.signin ? 0 : 1
        visible: opacity > 0
        text: "PRESS ANY KEY"
        font.family: "Doto"
        font.pixelSize: 20
        font.variableAxes: ({ "ROND": 100, "wght": 800 })
        renderType: Text.NativeRendering
        color: "white"
        Behavior on opacity {
            NumberAnimation { duration: Theme.normal }
        }
    }

    // ── Signing in ────────────────────────────────────────────────────────
    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        y: look.height * 0.56
        spacing: 18
        opacity: look.signin ? 1 : 0
        visible: opacity > 0
        Behavior on opacity {
            NumberAnimation { duration: Theme.normal }
        }

        // password pill
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 380
            height: 58
            radius: 29
            color: Qt.rgba(0, 0, 0, 0.82)
            border.width: 1
            border.color: look.ctx.action !== "unlock" ? look.red : look.surface.typing ? "white" : "#3A3A3A"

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
                anchors.leftMargin: 26
                anchors.right: go.left
                anchors.verticalCenter: parent.verticalCenter
                text: look.ctx.text === "" ? (look.ctx.busy ? "CHECKING"
                        : look.ctx.action === "poweroff" ? "PASSWORD TO SHUT DOWN"
                        : look.ctx.action === "reboot" ? "PASSWORD TO RESTART" : "PASSWORD")
                    : "•".repeat(Math.min(look.ctx.text.length, 20))
                elide: Text.ElideRight
                font.family: look.ctx.text === "" ? "Doto" : "Space Grotesk"
                font.pixelSize: look.ctx.text === "" ? 18 : 22
                font.variableAxes: look.ctx.text === "" ? ({ "ROND": 100, "wght": 800 }) : ({})
                font.letterSpacing: look.ctx.text === "" ? 0 : 3
                renderType: Text.NativeRendering
                color: look.ctx.text === "" ? "#8C8C8C" : "white"
            }

            // go: white disc, black arrow (red for a power action)
            Rectangle {
                id: go

                anchors.right: parent.right
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                width: 42
                height: 42
                radius: 21
                color: look.ctx.action !== "unlock" ? look.red : "white"

                Text {
                    anchors.centerIn: parent
                    text: "→"
                    font.family: "Space Grotesk"
                    font.pixelSize: 20
                    font.weight: Font.Bold
                    color: look.ctx.action !== "unlock" ? "white" : "black"
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: look.ctx.tryUnlock()
                }
            }
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 380
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            visible: text !== ""
            text: look.surface.note.toUpperCase()
            font.family: "Space Grotesk"
            font.pixelSize: 12
            font.letterSpacing: 1.5
            color: look.surface.noteIsError ? look.red : "white"
        }

        // power words
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 10

            Repeater {
                model: [["sleep", "SLEEP"], ["reboot", "RESTART"], ["poweroff", "OFF"]]

                Rectangle {
                    id: btn

                    required property var modelData
                    readonly property bool chosen: look.ctx.action === modelData[0] || (modelData[0] === "sleep" && look.ctx.sleepArmed)

                    width: word.implicitWidth + 28
                    height: 36
                    radius: 18
                    color: btn.chosen ? look.red : Qt.rgba(0, 0, 0, btnMouse.containsMouse ? 0.9 : 0.7)
                    border.width: btn.chosen ? 0 : 1
                    border.color: "#3A3A3A"

                    Text {
                        id: word

                        anchors.centerIn: parent
                        text: btn.modelData[1]
                        font.family: "Doto"
                        font.pixelSize: 15
                        font.variableAxes: ({ "ROND": 100, "wght": 800 })
                        renderType: Text.NativeRendering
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
            }
        }
    }

    LockMedia {
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        anchors.leftMargin: 26
        anchors.bottomMargin: 22
        onUsed: look.surface.focusInput()
    }
}
