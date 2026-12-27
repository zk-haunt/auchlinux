import QtQuick
import QtQuick.Effects
import qs.common
import "fluent.js" as F

// The magic pen's card in spyms (the work is Pen.qml's): a Fluent flyout on
// acrylic (radius 8, hairline edge), as Windows 11's pop-ups. Enter's search
// is the accent button; the rest are Fluent's standard ones.
Rectangle {
    id: root

    required property var pen
    readonly property var captions: ({ search: "Search the web", ask: "Ask", "look up": "Look up" })

    width: Math.min(600, pen.roomWidth - 32)
    height: column.implicitHeight + 32
    x: pen.placeX(width, height)
    y: pen.placeY(width, height)
    radius: F.radius
    color: Theme.withAlpha(Theme.surfaceContainer, 0.98)
    border.width: 1
    border.color: Theme.withAlpha(Theme.text, F.fill.stroke)
    layer.enabled: true
    layer.effect: MultiEffect {
        shadowEnabled: true
        shadowBlur: 0.6
        shadowColor: Qt.rgba(0, 0, 0, 0.45)
        shadowVerticalOffset: 4
    }

    Component.onCompleted: field.forceActiveFocus()

    Connections {
        target: root.pen
        function onWordsRead(text) {
            field.text = text;
            field.selectAll();
        }
    }

    MouseArea {
        anchors.fill: parent
    }

    Column {
        id: column

        x: 16
        y: 16
        width: parent.width - 32
        spacing: 12

        // ── The title ─────────────────────────────────────────────────────
        Item {
            width: parent.width
            height: 28

            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8

                FIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    name: "sparkle"
                    filled: true
                    size: 18
                    color: Theme.primary
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Magic pen"
                    font.family: Theme.font
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                    color: Theme.text
                }
            }

            FButton {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: 28
                height: 28
                onClicked: root.pen.done()

                FIcon {
                    anchors.centerIn: parent
                    name: "dismiss"
                    size: 14
                }
            }
        }

        // ── The words: a Fluent text box ──────────────────────────────────
        Rectangle {
            width: parent.width
            height: Math.max(36, field.contentHeight + 18)
            radius: F.controlRadius
            color: field.activeFocus ? Theme.withAlpha(Theme.surfaceContainerLowest, 0.9) : Theme.withAlpha(Theme.text, F.fill.rest)
            border.width: 1
            border.color: Theme.withAlpha(Theme.text, F.fill.stroke)
            clip: true

            TextEdit {
                id: field

                x: 11
                y: 9
                width: parent.width - 22
                wrapMode: TextEdit.Wrap
                textFormat: TextEdit.PlainText
                font.family: Theme.font
                font.pixelSize: 14
                color: Theme.text
                selectionColor: Theme.primary
                selectedTextColor: Theme.primaryContent
                onTextChanged: root.pen.words = text
                Keys.onPressed: event => event.accepted = root.pen.handleKey(event)
            }

            Text {
                x: 11
                anchors.verticalCenter: parent.verticalCenter
                visible: field.text === ""
                text: root.pen.reading ? "Reading the words…" : "No words found. Type what to search"
                font.family: Theme.font
                font.pixelSize: 14
                color: Theme.textMuted
            }

            // the accent line under a focused box
            Rectangle {
                anchors.bottom: parent.bottom
                width: parent.width
                height: field.activeFocus ? 2 : 1
                color: field.activeFocus ? Theme.primary : Theme.withAlpha(Theme.text, 0.3)
            }
        }

        // ── The searches ──────────────────────────────────────────────────
        Repeater {
            model: root.pen.groups

            Group {
                id: group

                required property string modelData

                title: root.captions[modelData] ?? modelData

                Repeater {
                    model: root.pen.targets(group.modelData)

                    Btn {
                        required property var modelData
                        text: modelData.label
                        icon: modelData.id === "translate" ? "translate" : modelData.group === "search" ? "search" : modelData.group === "ask" ? "sparkle" : "globe"
                        accent: modelData.id === root.pen.target.id
                        onClicked: root.pen.searchWords(modelData)
                    }
                }
            }
        }

        // ── On this PC ────────────────────────────────────────────────────
        Group {
            title: "On this PC"

            Btn {
                icon: "sparkle"
                text: "Explain"
                accent: root.pen.asked === "explain"
                onClicked: root.pen.ask("explain")
            }

            Btn {
                icon: "translate"
                text: "Translate to " + root.pen.languageName
                accent: root.pen.asked === "translate"
                onClicked: root.pen.ask("translate")
            }
        }

        // its answer: a card on the flyout
        Rectangle {
            width: parent.width
            height: visible ? answerColumn.implicitHeight + 24 : 0
            visible: root.pen.asked !== ""
            radius: F.radius
            color: Theme.withAlpha(Theme.text, F.fill.card)
            border.width: 1
            border.color: Theme.withAlpha(Theme.text, F.fill.stroke)

            Column {
                id: answerColumn

                x: 12
                y: 12
                width: parent.width - 24
                spacing: 6

                Item {
                    width: parent.width
                    height: 24

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: (root.pen.asked === "translate" ? "Translated" : "Explained") + (root.pen.model ? " by " + root.pen.model : "") + ", on this PC"
                        font.family: Theme.font
                        font.pixelSize: 12
                        color: Theme.textMuted
                    }

                    Row {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2

                        Repeater {
                            model: [["stop", "stop"], ["copy", "copy"], ["dismiss", "close"]]

                            FButton {
                                id: small

                                required property var modelData

                                visible: modelData[1] === "stop" ? root.pen.answering : modelData[1] === "copy" ? root.pen.answer !== "" : true
                                width: 26
                                height: 26
                                onClicked: {
                                    if (modelData[1] === "stop")
                                        root.pen.stopAsking();
                                    else if (modelData[1] === "copy")
                                        root.pen.copyText(root.pen.answer);
                                    else
                                        root.pen.forget();
                                }

                                FIcon {
                                    anchors.centerIn: parent
                                    name: small.modelData[0]
                                    size: 14
                                    color: Theme.textMuted
                                }
                            }
                        }
                    }
                }

                Flickable {
                    id: answerFlick

                    width: parent.width
                    height: Math.min(answerText.implicitHeight, 220)
                    contentHeight: answerText.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    onContentHeightChanged: if (root.pen.answering) contentY = Math.max(0, contentHeight - height)

                    TextEdit {
                        id: answerText

                        width: answerFlick.width
                        readOnly: true
                        selectByMouse: true
                        wrapMode: TextEdit.Wrap
                        textFormat: TextEdit.PlainText
                        text: root.pen.answerError || root.pen.answer || "Thinking…"
                        font.family: Theme.font
                        font.pixelSize: 14
                        color: root.pen.answerError ? Theme.error : root.pen.answer ? Theme.text : Theme.textMuted
                        selectionColor: Theme.primary
                        selectedTextColor: Theme.primaryContent
                    }
                }
            }
        }

        // ── The picture ───────────────────────────────────────────────────
        Group {
            title: "Picture"

            Repeater {
                model: root.pen.pictureTargets

                Btn {
                    required property var modelData
                    icon: "image"
                    text: modelData.label
                    onClicked: root.pen.searchPicture(modelData)
                }
            }

            Btn {
                icon: "copy"
                text: "Copy picture"
                onClicked: root.pen.copyPicture()
            }

            Btn {
                icon: "copy"
                text: "Copy words"
                visible: field.text.trim() !== ""
                onClicked: root.pen.copyText(field.text)
            }
        }

        // ── Where pages open, and the keys ────────────────────────────────
        Item {
            width: parent.width
            height: 32

            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    rightPadding: 4
                    text: "Open in"
                    font.family: Theme.font
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    color: Theme.textMuted
                }

                Btn {
                    icon: "open"
                    text: "Browser"
                    accent: Prefs.magicOpen !== "popup" || root.pen.popupCmd.length === 0
                    onClicked: Prefs.magicOpen = "browser"
                }

                Btn {
                    visible: root.pen.popupCmd.length > 0
                    icon: "window_multiple"
                    text: "Popup"
                    accent: Prefs.magicOpen === "popup" && root.pen.popupCmd.length > 0
                    onClicked: Prefs.magicOpen = "popup"
                }
            }

            Text {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: "Enter: " + root.pen.target.label
                font.family: Theme.font
                font.pixelSize: 12
                color: Theme.textMuted
            }
        }
    }

    // a caption over its buttons
    component Group: Column {
        id: caption

        property string title
        default property alias buttons: flow.data

        width: parent?.width ?? 0
        spacing: 6

        Text {
            text: caption.title
            font.family: Theme.font
            font.pixelSize: 12
            font.weight: Font.DemiBold
            color: Theme.textMuted
        }

        Flow {
            id: flow
            width: caption.width
            spacing: 6
        }
    }

    // a Fluent button: standard (a light plate, a hairline) or accent
    component Btn: Rectangle {
        id: btn

        property string text
        property string icon: ""
        property bool accent: false
        signal clicked

        width: btnRow.implicitWidth + 24
        height: 32
        radius: F.controlRadius
        color: accent ? (btnMouse.pressed ? Theme.withAlpha(Theme.primary, 0.8) : btnMouse.containsMouse ? Theme.withAlpha(Theme.primary, 0.9) : Theme.primary)
            : Theme.withAlpha(Theme.text, btnMouse.pressed ? F.fill.pressed : btnMouse.containsMouse ? F.fill.hover : F.fill.rest)
        border.width: 1
        border.color: accent ? Theme.withAlpha(Theme.primaryContent, 0.12) : Theme.withAlpha(Theme.text, F.fill.stroke)

        Row {
            id: btnRow

            anchors.centerIn: parent
            spacing: 8

            FIcon {
                anchors.verticalCenter: parent.verticalCenter
                visible: btn.icon !== ""
                name: btn.icon
                size: 16
                color: btn.accent ? Theme.primaryContent : Theme.text
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: btn.text
                font.family: Theme.font
                font.pixelSize: 13
                color: btn.accent ? Theme.primaryContent : Theme.text
            }
        }

        MouseArea {
            id: btnMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: btn.clicked()
        }
    }
}
