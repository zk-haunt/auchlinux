import QtQuick
import QtQuick.Effects
import Quickshell.Widgets
import qs.common
import qs.notifications
import "nd.js" as N
import qs.widgets

// A Nothing notification (notifications/Popups.qml, top right): a black card,
// hairline edge, 24 px corners: grey app icon, name and age in dot-matrix
// type (a red dot if critical), summary, grey body (four lines), picture,
// actions. A click runs the default action.
Rectangle {
    id: root

    required property var notification
    readonly property bool hovered: hover.hovered
    readonly property var c: N.palette(Theme.dark)

    NotifInfo {
        id: info
        notification: root.notification
    }

    implicitHeight: content.implicitHeight + 32
    radius: N.panelRadius
    color: root.c.surface
    border.width: 1
    border.color: info.critical ? N.red : root.c.line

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
        spacing: 8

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
                color: root.c.raised

                IconImage {
                    id: appIcon

                    anchors.centerIn: parent
                    implicitSize: 16
                    visible: status === Image.Ready
                    source: info.iconSource
                    asynchronous: true
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        saturation: -1
                    }
                }

                PhosphorIcon {
                    anchors.centerIn: parent
                    visible: !appIcon.visible
                    name: "bell"
                    size: 13
                    color: root.c.text
                }
            }

            Rectangle {
                id: redDot

                anchors.left: disc.right
                anchors.leftMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                visible: info.critical
                width: visible ? 6 : 0
                height: 6
                radius: 3
                color: N.red
            }

            DotText {
                anchors.left: redDot.right
                anchors.leftMargin: info.critical ? 6 : 0
                anchors.right: ageText.left
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                text: info.appName.toUpperCase()
                textFormat: Text.PlainText
                elide: Text.ElideRight
                size: 14
                weight: 900
                color: root.c.text
            }

            DotText {
                id: ageText

                anchors.right: close.left
                anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                text: info.age.toUpperCase()
                size: 14
                weight: 800
                color: root.c.muted
            }

            Rectangle {
                id: close

                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: 24
                height: 24
                radius: 12
                color: closeMouse.containsMouse ? Theme.withAlpha(root.c.text, 0.1) : "transparent"
                opacity: root.hovered ? 1 : 0.5

                PhosphorIcon {
                    anchors.centerIn: parent
                    name: "x"
                    size: 13
                    color: root.c.text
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
                spacing: 3

                Text {
                    width: parent.width
                    visible: text !== ""
                    text: (info.glyph ? info.glyph + "  " : "") + info.summary
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    font.family: "Space Grotesk"
                    font.pixelSize: 15
                    font.weight: Font.Medium
                    color: root.c.text
                }

                Text {
                    width: parent.width
                    visible: text !== ""
                    text: info.body
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    maximumLineCount: 4
                    elide: Text.ElideRight
                    font.family: "Space Grotesk"
                    font.pixelSize: 13
                    color: root.c.muted
                }
            }

            ClippingRectangle {
                id: picture

                anchors.right: parent.right
                width: 48
                height: 48
                radius: 12
                visible: info.imageSource !== "" && pictureImage.status !== Image.Error
                color: root.c.raised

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

        // ── The actions: outlined pills ────────────────────────────────────
        Flow {
            width: parent.width
            visible: info.buttons.length > 0
            spacing: 6

            Repeater {
                model: info.buttons

                Rectangle {
                    id: action

                    required property var modelData

                    width: actionText.implicitWidth + 24
                    height: 30
                    radius: 15
                    color: actionMouse.containsMouse ? root.c.on : "transparent"
                    border.width: 1
                    border.color: actionMouse.containsMouse ? root.c.on : root.c.line

                    Text {
                        id: actionText
                        anchors.centerIn: parent
                        text: action.modelData.text.toUpperCase()
                        textFormat: Text.PlainText
                        font.family: "Space Grotesk"
                        font.pixelSize: 11
                        font.weight: Font.Bold
                        font.letterSpacing: 1.2
                        color: actionMouse.containsMouse ? root.c.onInk : root.c.text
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
