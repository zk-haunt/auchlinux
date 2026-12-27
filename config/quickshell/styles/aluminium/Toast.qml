import QtQuick
import Quickshell.Widgets
import qs.common
import qs.notifications

// A ChromeOS notification (notifications/Popups.qml): a rounded tonal card:
// app icon in a primary disc, name and age, ×; summary, body (four lines),
// the picture at the right, actions as primary words. A click runs the
// default action.
Rectangle {
    id: root

    required property var notification
    readonly property bool hovered: hover.hovered

    NotifInfo {
        id: info
        notification: root.notification
    }

    implicitHeight: content.implicitHeight + 32
    radius: 24
    color: Theme.surfaceContainerHigh
    border.width: info.critical ? 1.5 : 0
    border.color: Theme.error

    HoverHandler {
        id: hover
    }

    TapHandler {
        enabled: info.defaultAction !== null
        onTapped: info.invoke(info.defaultAction)
    }

    Column {
        id: content

        x: 16
        y: 16
        width: parent.width - 32
        spacing: 6

        // ── The app, the age, the × ────────────────────────────────────────
        Item {
            width: parent.width
            height: 24

            Rectangle {
                id: disc

                anchors.verticalCenter: parent.verticalCenter
                width: 24
                height: 24
                radius: 12
                color: info.critical ? Theme.error : Theme.primary

                IconImage {
                    id: appIcon

                    anchors.centerIn: parent
                    implicitSize: 14
                    visible: status === Image.Ready
                    source: info.iconSource
                    asynchronous: true
                }

                MIcon {
                    anchors.centerIn: parent
                    visible: !appIcon.visible
                    name: "notifications"
                    size: 15
                    fill: 1
                    color: info.critical ? Theme.errorContent : Theme.primaryContent
                }
            }

            Text {
                anchors.left: disc.right
                anchors.leftMargin: 10
                anchors.right: close.left
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                text: info.appName + " · " + info.age
                textFormat: Text.PlainText
                elide: Text.ElideRight
                font.family: "Google Sans Flex"
                font.pixelSize: 12
                color: Theme.textMuted
            }

            Rectangle {
                id: close

                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: 28
                height: 28
                radius: 14
                color: closeMouse.containsMouse ? Theme.withAlpha(Theme.text, 0.1) : "transparent"
                opacity: root.hovered ? 1 : 0.6

                MIcon {
                    anchors.centerIn: parent
                    name: "close"
                    size: 18
                    color: Theme.textMuted
                }

                MouseArea {
                    id: closeMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: info.dismiss()
                }
            }
        }

        // ── The words, the picture ─────────────────────────────────────────
        Item {
            width: parent.width
            height: Math.max(words.implicitHeight, picture.visible ? picture.height : 0)
            visible: info.summary !== "" || info.body !== "" || picture.visible

            Column {
                id: words

                anchors.left: parent.left
                anchors.right: picture.visible ? picture.left : parent.right
                anchors.rightMargin: picture.visible ? 12 : 0
                spacing: 2

                Text {
                    width: parent.width
                    visible: text !== ""
                    text: (info.glyph ? info.glyph + "  " : "") + info.summary
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    font.family: "Google Sans Flex"
                    font.pixelSize: 14
                    font.weight: Font.Medium
                    color: Theme.text
                }

                Text {
                    width: parent.width
                    visible: text !== ""
                    text: info.body
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    maximumLineCount: 4
                    elide: Text.ElideRight
                    font.family: "Google Sans Flex"
                    font.pixelSize: 13
                    color: Theme.textMuted
                }
            }

            ClippingRectangle {
                id: picture

                anchors.right: parent.right
                width: 48
                height: 48
                radius: 12
                visible: info.imageSource !== "" && pictureImage.status !== Image.Error
                color: Theme.surfaceContainerHighest

                Image {
                    id: pictureImage
                    anchors.fill: parent
                    source: info.imageSource
                    sourceSize.width: 96
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                }
            }
        }

        // ── The actions ────────────────────────────────────────────────────
        Flow {
            width: parent.width
            visible: info.buttons.length > 0
            topPadding: 4
            spacing: 4

            Repeater {
                model: info.buttons

                Rectangle {
                    id: action

                    required property var modelData

                    width: actionText.implicitWidth + 24
                    height: 32
                    radius: 16
                    color: actionMouse.containsMouse ? Theme.withAlpha(Theme.primary, 0.12) : "transparent"

                    Text {
                        id: actionText
                        anchors.centerIn: parent
                        text: action.modelData.text
                        textFormat: Text.PlainText
                        font.family: "Google Sans Flex"
                        font.pixelSize: 13
                        font.weight: Font.Medium
                        color: Theme.primary
                    }

                    MouseArea {
                        id: actionMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: info.invoke(action.modelData)
                    }
                }
            }
        }
    }
}
