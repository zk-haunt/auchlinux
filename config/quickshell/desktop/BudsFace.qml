import QtQuick
import Quickshell
import Quickshell.Bluetooth
import qs.common
import qs.widgets

// Bluetooth battery (our own code): each connected device that reports it,
// in a ring; red under 20 %.
Item {
    id: root

    property var config
    property bool covered: false
    readonly property var devices: (Bluetooth.defaultAdapter?.devices.values ?? []).filter(d => d.connected && d.batteryAvailable).slice(0, 4)

    WidgetCard {}

    Label {
        anchors.centerIn: parent
        visible: root.devices.length === 0
        width: parent.width - 32
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        text: "No Bluetooth device with a battery connected"
        font.pixelSize: 12
        color: Theme.textMuted
    }

    Row {
        anchors.centerIn: parent
        spacing: 18

        Repeater {
            model: root.devices

            Column {
                id: dev

                required property var modelData
                readonly property real level: Math.max(0, Math.min(1, modelData.battery))
                spacing: 6

                Item {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Math.min(root.height * 0.52, 74)
                    height: width

                    Canvas {
                        id: ring
                        anchors.fill: parent
                        onPaint: {
                            const g = getContext("2d");
                            g.reset();
                            const c = width / 2, r = width / 2 - 4;
                            g.lineWidth = 6;
                            g.lineCap = "round";
                            g.strokeStyle = Theme.withAlpha(Theme.text, 0.12);
                            g.beginPath();
                            g.arc(c, c, r, 0, 2 * Math.PI);
                            g.stroke();
                            g.strokeStyle = dev.level < 0.2 ? Theme.error : Theme.primary;
                            g.beginPath();
                            g.arc(c, c, r, -Math.PI / 2, -Math.PI / 2 + 2 * Math.PI * dev.level);
                            g.stroke();
                        }
                        Connections {
                            target: dev
                            function onLevelChanged() {
                                ring.requestPaint();
                            }
                        }
                    }
                    Icon {
                        anchors.centerIn: parent
                        text: /head|audio|ear/i.test(dev.modelData.icon + dev.modelData.name) ? "\u{F02CB}" : /mouse/i.test(dev.modelData.icon) ? "\u{F037D}" : /game|joy/i.test(dev.modelData.icon) ? "\u{F0297}" : "\u{F00AF}"
                        font.pixelSize: parent.width * 0.32
                        color: Theme.text
                    }
                }
                Label {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Math.round(dev.level * 100) + "%"
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                }
                Label {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Math.min(implicitWidth, 110)
                    elide: Text.ElideRight
                    text: dev.modelData.name
                    font.pixelSize: 11
                    color: Theme.textMuted
                }
            }
        }
    }
}
