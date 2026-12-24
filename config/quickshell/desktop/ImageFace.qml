import QtQuick
import qs.common
import qs.services
import qs.widgets

// A picture on the desktop (config.path; the editor picks it).
//   rounded    rounded corners
//   circle     round (square)
//   polaroid   a white frame, wider at the bottom, with the file's name
Item {
    id: root

    property var config
    readonly property string style: config?.style ?? "rounded"
    readonly property string path: config?.path ?? ""
    readonly property real frame: style === "polaroid" ? Math.max(8, width * 0.05) : 0

    Rectangle {
        anchors.fill: parent
        visible: root.style === "polaroid"
        radius: 6
        color: "#f4f1ea"
    }

    Item {
        id: picture

        x: root.frame
        y: root.frame
        width: root.width - 2 * root.frame
        height: root.height - root.frame - (root.style === "polaroid" ? root.frame * 3.5 : root.frame)

        Rectangle {
            anchors.fill: parent
            visible: image.status !== Image.Ready
            radius: root.style === "circle" ? width / 2 : 18
            color: Theme.withAlpha(Theme.surfaceContainerLowest, 0.72)
            border.width: 1
            border.color: Theme.islandBorder

            Column {
                anchors.centerIn: parent
                spacing: 6

                Icon {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "\u{F02E9}"
                    font.pixelSize: Math.min(picture.width, picture.height) * 0.2
                    color: Theme.textMuted
                }

                Label {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root.path ? "Can't open it" : "Pick a picture (Super+Shift+D)"
                    font.weight: Font.Normal
                    color: Theme.textMuted
                }
            }
        }

        Image {
            id: image

            anchors.fill: parent
            source: Wallpapers.thumb(root.path)
            sourceSize.width: Math.max(256, width * 2)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            visible: status === Image.Ready
            layer.enabled: true
            layer.effect: RoundMask {
                radius: root.style === "polaroid" ? 2 : Math.min(24, picture.width / 8)
                circle: root.style === "circle"
            }
        }
    }

    Label {
        anchors.bottom: parent.bottom
        anchors.bottomMargin: root.frame * 1.1
        anchors.horizontalCenter: parent.horizontalCenter
        width: parent.width - 2 * root.frame
        horizontalAlignment: Text.AlignHCenter
        visible: root.style === "polaroid" && root.path !== ""
        text: Wallpapers.name(root.path)
        elide: Text.ElideRight
        font.pixelSize: Math.max(10, root.frame * 1.2)
        font.weight: Font.DemiBold
        color: "#3a3630"
    }
}
