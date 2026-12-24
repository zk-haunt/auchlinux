import QtQuick
import qs.common
import qs.services
import qs.widgets

// Desktop controls (mono): volume and brightness bars, then Wi-Fi,
// Bluetooth, stay awake, screenshot. Holds the brightness reader while shown.
Item {
    id: root

    property var config

    readonly property real pad: Math.min(width, height) * 0.08
    readonly property real rowH: Math.max(22, (height - 2 * pad) * 0.2)
    readonly property real button: (width - 2 * pad - 3 * pad * 0.8) / 4

    Component.onCompleted: Brightness.hold()
    Component.onDestruction: Brightness.release()

    WidgetCard.MonoBox {}

    Column {
        x: root.pad
        y: root.pad
        width: root.width - 2 * root.pad
        spacing: root.pad * 0.7

        Bar {
            icon: Audio.muted || Audio.volume === 0 ? "\u{F075F}" : "\u{F057E}"
            value: Audio.volume
            enabled: Audio.hasOutput
            onIconClicked: Audio.toggleMute()
            onMoved: v => Audio.setVolume(v)
        }

        Bar {
            visible: Brightness.present
            icon: "\u{F00DF}"
            value: Brightness.value
            onMoved: v => Brightness.set(Math.max(0.01, v))
        }

        Row {
            spacing: root.pad * 0.8

            Square {
                icon: Toggles.wifi ? "\u{F05A9}" : "\u{F05AA}"
                on: Toggles.wifi
                onClicked: Toggles.flip("wifi")
            }

            Square {
                icon: Toggles.bluetooth ? "\u{F00AF}" : "\u{F00B2}"
                on: Toggles.bluetooth
                onClicked: Toggles.flip("bluetooth")
            }

            // Stay awake: no screen-off, no sleep.
            Square {
                icon: Toggles.caffeine ? "\u{F0208}" : "\u{F0209}"
                on: Toggles.caffeine
                onClicked: Toggles.flip("caffeine")
            }

            Square {
                icon: "\u{F0100}"
                on: false
                onClicked: Toggles.run(["screenshot"])
            }
        }
    }

    // An icon box, then the bar.
    component Bar: Row {
        id: bar

        property string icon
        property real value: 0
        property bool enabled: true

        signal moved(real v)
        signal iconClicked

        width: parent.width
        height: root.rowH
        spacing: root.pad * 0.6
        opacity: enabled ? 1 : 0.5

        Rectangle {
            width: root.rowH
            height: root.rowH
            radius: 8
            color: Theme.withAlpha(Theme.primary, iconMouse.containsMouse ? 0.22 : 0.12)

            Icon {
                anchors.centerIn: parent
                text: bar.icon
                font.pixelSize: root.rowH * 0.55
                color: Theme.text
            }

            MouseArea {
                id: iconMouse

                anchors.fill: parent
                hoverEnabled: true
                onClicked: bar.iconClicked()
            }
        }

        Rectangle {
            id: trough

            anchors.verticalCenter: parent.verticalCenter
            width: bar.width - root.rowH - bar.spacing
            height: Math.max(6, root.rowH * 0.3)
            radius: height / 2
            color: Theme.withAlpha(Theme.text, 0.14)

            Rectangle {
                width: Math.max(parent.height, parent.width * Math.max(0, Math.min(1, bar.value)))
                height: parent.height
                radius: parent.radius
                color: Theme.text
            }

            MouseArea {
                anchors.fill: parent
                anchors.margins: -8
                enabled: bar.enabled
                onPressed: m => bar.moved(Math.max(0, Math.min(1, (m.x - 8) / trough.width)))
                onPositionChanged: m => {
                    if (pressed)
                        bar.moved(Math.max(0, Math.min(1, (m.x - 8) / trough.width)));
                }
                onWheel: w => bar.moved(Math.max(0, Math.min(1, bar.value + (w.angleDelta.y > 0 ? 0.05 : -0.05))))
            }
        }
    }

    // A square button: lit in the accent while on.
    component Square: Rectangle {
        id: square

        property string icon
        property bool on

        signal clicked

        width: root.button
        height: Math.min(root.button, root.height - 2 * root.pad - 2 * root.rowH - 2 * root.pad * 0.7)
        radius: 8
        color: on ? Theme.withAlpha(Theme.primary, squareMouse.containsMouse ? 0.4 : 0.3)
            : Theme.withAlpha(Theme.primary, squareMouse.containsMouse ? 0.2 : 0.1)

        Icon {
            anchors.centerIn: parent
            text: square.icon
            font.pixelSize: Math.min(parent.width, parent.height) * 0.42
            color: square.on ? Theme.primary : Theme.text
        }

        MouseArea {
            id: squareMouse

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: square.clicked()
        }
    }
}
