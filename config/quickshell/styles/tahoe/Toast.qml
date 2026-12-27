import QtQuick
import Quickshell.Widgets
import qs.common
import qs.notifications
import qs.widgets

// A macOS notification banner (notifications/Popups.qml, top right): glass,
// 16 px corners: a large app icon (a round × on hover), bold summary, age,
// body (four lines), picture, actions. A click runs the default action.
Item {
    id: root

    required property var notification
    readonly property bool hovered: hover.hovered

    NotifInfo {
        id: info
        notification: root.notification
    }

    implicitHeight: Math.max(content.implicitHeight, 40) + 24

    HoverHandler {
        id: hover
    }

    TapHandler {
        enabled: info.defaultAction !== null
        onTapped: info.invoke(info.defaultAction)
    }

    Glass {
        anchors.fill: parent
        radius: 16
        border.color: info.critical ? Theme.error : Theme.dark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0, 0, 0, 0.08)
    }

    // The app's icon.
    Item {
        id: iconBox

        x: 12
        y: 12
        width: 38
        height: 38

        IconImage {
            id: appIcon
            anchors.fill: parent
            visible: status === Image.Ready
            source: info.iconSource
            asynchronous: true
        }

        Rectangle {
            anchors.fill: parent
            visible: !appIcon.visible
            radius: 9
            color: Theme.primary

            PhosphorIcon {
                anchors.centerIn: parent
                name: "bell"
                size: 20
                fill: true
                color: Theme.primaryContent
            }
        }
    }

    Column {
        id: content

        anchors.left: iconBox.right
        anchors.leftMargin: 10
        anchors.right: parent.right
        anchors.rightMargin: 12
        y: 12
        spacing: 2

        Item {
            width: parent.width
            height: title.implicitHeight

            Text {
                id: title

                anchors.left: parent.left
                anchors.right: ageText.left
                anchors.rightMargin: 8
                text: info.summary !== "" ? (info.glyph ? info.glyph + "  " : "") + info.summary : info.appName
                textFormat: Text.PlainText
                elide: Text.ElideRight
                font.family: "Inter"
                font.pixelSize: 13
                font.weight: Font.DemiBold
                color: Theme.text
            }

            Text {
                id: ageText

                anchors.right: parent.right
                anchors.baseline: title.baseline
                text: info.age
                textFormat: Text.PlainText
                font.family: "Inter"
                font.pixelSize: 11
                color: Theme.textMuted
            }
        }

        Item {
            width: parent.width
            height: Math.max(bodyText.visible ? bodyText.implicitHeight : 0, picture.visible ? picture.height : 0)
            visible: bodyText.visible || picture.visible

            Text {
                id: bodyText

                anchors.left: parent.left
                anchors.right: picture.visible ? picture.left : parent.right
                anchors.rightMargin: picture.visible ? 10 : 0
                visible: text !== ""
                // With no summary the app's name is the title; the body
                // keeps its own place.
                text: info.body
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                maximumLineCount: 4
                elide: Text.ElideRight
                font.family: "Inter"
                font.pixelSize: 13
                color: Theme.text
                opacity: 0.85
            }

            ClippingRectangle {
                id: picture

                anchors.right: parent.right
                y: 2
                width: 40
                height: 40
                radius: 6
                visible: info.imageSource !== "" && pictureImage.status !== Image.Error
                color: "transparent"

                Image {
                    id: pictureImage
                    anchors.fill: parent
                    source: info.imageSource
                    sourceSize.width: 80
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                }
            }
        }

        Flow {
            width: parent.width
            visible: info.buttons.length > 0
            topPadding: 6
            spacing: 6

            Repeater {
                model: info.buttons

                Rectangle {
                    id: action

                    required property var modelData

                    width: actionText.implicitWidth + 20
                    height: 24
                    radius: 7
                    color: Theme.withAlpha(Theme.text, actionMouse.containsMouse ? 0.16 : 0.09)

                    Text {
                        id: actionText
                        anchors.centerIn: parent
                        text: action.modelData.text
                        textFormat: Text.PlainText
                        font.family: "Inter"
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        color: Theme.text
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

    // The × on the icon's corner, on hover.
    Rectangle {
        x: 4
        y: 4
        width: 20
        height: 20
        radius: 10
        visible: root.hovered
        color: Theme.dark ? Qt.rgba(0.25, 0.25, 0.27, 0.95) : Qt.rgba(0.97, 0.97, 0.97, 0.98)
        border.width: 1
        border.color: Theme.dark ? Qt.rgba(1, 1, 1, 0.15) : Qt.rgba(0, 0, 0, 0.12)

        PhosphorIcon {
            anchors.centerIn: parent
            name: "x"
            size: 11
            color: Theme.text
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: info.dismiss()
        }
    }
}
