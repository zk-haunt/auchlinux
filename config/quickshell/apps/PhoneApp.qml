import QtQuick
import Quickshell
import Quickshell.Io
import qs.common
import qs.services
import qs.tools
import qs.widgets

// The Phone as an app window (Settings > Appearance: As an app): the whole
// Phone page (tools/PhonePage.qml) tiled like any app. Minimise sends it to
// the tray (app-tray.py); close. Bus.phoneApp / phoneAppMin;
// `qs ipc call bar phoneApp toggle|restore|close`. Ctrl+D or the header
// button moves it between here and its panel. The Data tab reads over the
// cable and saves nothing.
FloatingWindow {
    id: root

    title: "Phone"
    visible: Bus.phoneApp && !Bus.phoneAppMin
    implicitWidth: 980
    implicitHeight: 760
    minimumSize: Qt.size(560, 460)
    color: Theme.surfaceContainerLowest

    // closed by Super+Shift+Q or anything else
    onClosed: {
        Bus.phoneApp = false;
        Bus.phoneAppMin = false;
    }

    // ── top strip: title, minimise, close ──
    Rectangle {
        id: strip

        width: parent.width
        height: 52
        color: Theme.surfaceContainer

        Row {
            x: 18
            anchors.verticalCenter: parent.verticalCenter
            spacing: 10

            Icon {
                anchors.verticalCenter: parent.verticalCenter
                text: "\u{F011C}"
                font.pixelSize: 20
                color: Theme.primary
            }

            Label {
                anchors.verticalCenter: parent.verticalCenter
                text: "Phone"
                font.pixelSize: 16
                font.weight: Font.Bold
            }

            Label {
                anchors.verticalCenter: parent.verticalCenter
                visible: page.device && page.phoneName !== ""
                text: "·  " + page.phoneName
                font.pixelSize: 13
                color: Theme.textMuted
            }
        }

        Row {
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4

            BarButton {
                icon: "\u{F05B0}"
                tooltip: "Minimise to the tray"
                onClicked: Bus.phoneAppMin = true
            }

            BarButton {
                icon: "\u{F0156}"
                tooltip: "Close"
                onClicked: Bus.phoneApp = false
            }
        }

        Rectangle {
            anchors.bottom: parent.bottom
            width: parent.width
            height: 1
            color: Theme.islandBorder
        }
    }

    Flickable {
        id: flick

        anchors.top: strip.bottom
        anchors.bottom: parent.bottom
        width: parent.width
        contentWidth: width
        contentHeight: page.implicitHeight + 48
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        PhonePage {
            id: page

            x: Math.max(24, (flick.width - width) / 2)
            y: 24
            width: Math.min(flick.width - 48, 1100)
            live: root.visible
            inWindow: true
            listRoom: Math.max(320, root.height - 360)
            perData: Math.max(8, Math.floor((root.height - 380) / 30))
            onBack: Bus.phoneApp = false
        }

        SmoothWheel {
            flickable: flick
        }
    }

    // minimised: a tray icon; click restores
    Process {
        running: Bus.phoneApp && Bus.phoneAppMin
        command: ["python3", "-I", Paths.script("shell/app-tray.py"), "auch-phone", "Phone", "phone",
            "qs", "ipc", "call", "bar", "phoneApp", "restore"]
    }
}
