import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.common
import qs.services
import qs.widgets

// Slim notification over fullscreen (Prefs.fullscreenPopups "small"): one
// line at the top, icon, app, summary. Click closes; it stays in the list.
Item {
    id: root

    required property var notification
    readonly property bool hovered: hover.hovered

    NotifInfo {
        id: info
        notification: root.notification
    }

    implicitHeight: 36

    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.min(parent.width, line.implicitWidth + 30)
        height: parent.height
        radius: Theme.box(height / 2)
        color: Theme.popupFill
        border.width: 1
        border.color: info.critical ? Theme.error : Theme.islandBorder

        Row {
            id: line

            anchors.verticalCenter: parent.verticalCenter
            x: 14
            spacing: 8

            Item {
                anchors.verticalCenter: parent.verticalCenter
                width: 18
                height: 18

                IconImage {
                    anchors.fill: parent
                    visible: info.glyph === "" && info.iconSource !== "" && status === Image.Ready
                    source: info.glyph === "" ? info.iconSource : ""
                    asynchronous: true
                }

                Icon {
                    anchors.centerIn: parent
                    visible: info.glyph !== "" || info.iconSource === ""
                    text: info.glyph || "\u{F009A}"
                    font.pixelSize: 15
                    color: Theme.primary
                }
            }

            // plain text (Label)
            Label {
                anchors.verticalCenter: parent.verticalCenter
                text: info.appName
                font.pixelSize: 12
                font.weight: Font.Bold
            }

            Label {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, root.width - 90 - x)
                text: info.summary || info.body
                elide: Text.ElideRight
                font.pixelSize: 12
                font.weight: Font.Normal
                color: Theme.textMuted
            }
        }
    }

    HoverHandler {
        id: hover
    }

    TapHandler {
        onTapped: Notifs.removePopup(root.notification)
    }
}
