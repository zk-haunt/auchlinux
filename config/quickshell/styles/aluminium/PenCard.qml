import QtQuick
import QtQuick.Effects
import qs.common

// The magic pen's card in aluminium (the work is Pen.qml's): Circle to
// Search's sheet as a ChromeOS card: a search pill with the words, Material 3
// chips under small headings, "On this device" in the Gemini gradient with the
// local model's answer.
Rectangle {
    id: root

    required property var pen
    readonly property string font: "Google Sans Flex"

    width: Math.min(600, pen.roomWidth - 32)
    height: column.implicitHeight + 40
    x: pen.placeX(width, height)
    y: pen.placeY(width, height)
    radius: 28
    color: Theme.surfaceContainerHigh
    layer.enabled: true
    layer.effect: MultiEffect {
        shadowEnabled: true
        shadowBlur: 0.7
        shadowColor: Qt.rgba(0, 0, 0, 0.4)
        shadowVerticalOffset: 6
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

        x: 20
        y: 20
        width: parent.width - 40
        spacing: 14

        // ── The search pill ───────────────────────────────────────────────
        Rectangle {
            width: parent.width
            height: Math.max(52, field.contentHeight + 30)
            radius: Math.min(26, height / 2)
            color: Theme.surfaceContainerHighest

            MIcon {
                id: lens
                x: 18
                anchors.verticalCenter: parent.verticalCenter
                name: "search"
                size: 22
                color: Theme.textMuted
            }

            TextEdit {
                id: field

                anchors.left: lens.right
                anchors.leftMargin: 12
                anchors.right: parent.right
                anchors.rightMargin: 20
                anchors.verticalCenter: parent.verticalCenter
                wrapMode: TextEdit.Wrap
                textFormat: TextEdit.PlainText
                font.family: root.font
                font.pixelSize: 15
                color: Theme.text
                selectionColor: Theme.withAlpha(Theme.primary, 0.4)
                onTextChanged: root.pen.words = text
                Keys.onPressed: event => event.accepted = root.pen.handleKey(event)
            }

            Text {
                anchors.left: field.left
                anchors.verticalCenter: parent.verticalCenter
                visible: field.text === ""
                text: root.pen.reading ? "Reading the words…" : "No words found. Type what to search"
                font.family: root.font
                font.pixelSize: 15
                color: Theme.textMuted
            }
        }

        // ── The searches ──────────────────────────────────────────────────
        Repeater {
            model: root.pen.groups

            Section {
                id: group

                required property string modelData

                title: modelData.charAt(0).toUpperCase() + modelData.slice(1)

                Repeater {
                    model: root.pen.targets(group.modelData)

                    Chip {
                        required property var modelData
                        text: modelData.label
                        checked: modelData.id === root.pen.target.id
                        onClicked: root.pen.searchWords(modelData)
                    }
                }
            }
        }

        // ── On this device: the Gemini gradient ───────────────────────────
        Rectangle {
            width: parent.width
            height: here.implicitHeight + 24
            radius: 20
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: Theme.withAlpha("#4796E3", 0.16) }
                GradientStop { position: 0.5; color: Theme.withAlpha("#9177C7", 0.14) }
                GradientStop { position: 1; color: Theme.withAlpha("#CA6673", 0.12) }
            }

            Column {
                id: here

                x: 14
                y: 12
                width: parent.width - 28
                spacing: 10

                Item {
                    width: parent.width
                    height: 32

                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8

                        MIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            name: "auto_awesome"
                            size: 18
                            fill: 1
                            color: "#9177C7"
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "On this device"
                            font.family: root.font
                            font.pixelSize: 13
                            font.weight: Font.Medium
                            color: Theme.text
                        }

                        Chip {
                            icon: "auto_awesome"
                            text: "Explain"
                            checked: root.pen.asked === "explain"
                            onClicked: root.pen.ask("explain")
                        }

                        Chip {
                            icon: "translate"
                            text: "Translate to " + root.pen.languageName
                            checked: root.pen.asked === "translate"
                            onClicked: root.pen.ask("translate")
                        }
                    }
                }

                // the answer, as it comes
                Column {
                    width: parent.width
                    visible: root.pen.asked !== ""
                    spacing: 6

                    Item {
                        width: parent.width
                        height: 28

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: (root.pen.asked === "translate" ? "Translated" : "Explained") + (root.pen.model ? " by " + root.pen.model : "")
                            font.family: root.font
                            font.pixelSize: 12
                            color: Theme.textMuted
                        }

                        Row {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter

                            IconButton {
                                visible: root.pen.answering
                                name: "stop_circle"
                                onClicked: root.pen.stopAsking()
                            }

                            IconButton {
                                visible: root.pen.answer !== ""
                                name: "content_copy"
                                onClicked: root.pen.copyText(root.pen.answer)
                            }

                            IconButton {
                                name: "close"
                                onClicked: root.pen.forget()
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
                            font.family: root.font
                            font.pixelSize: 14
                            color: root.pen.answerError ? Theme.error : root.pen.answer ? Theme.text : Theme.textMuted
                            selectionColor: Theme.withAlpha(Theme.primary, 0.4)
                        }
                    }
                }
            }
        }

        // ── The picture ───────────────────────────────────────────────────
        Section {
            title: "Picture"

            Repeater {
                model: root.pen.pictureTargets

                Chip {
                    required property var modelData
                    icon: "image"
                    text: modelData.label
                    onClicked: root.pen.searchPicture(modelData)
                }
            }

            Chip {
                icon: "content_copy"
                text: "Copy picture"
                onClicked: root.pen.copyPicture()
            }

            Chip {
                icon: "content_copy"
                text: "Copy words"
                visible: field.text.trim() !== ""
                onClicked: root.pen.copyText(field.text)
            }
        }

        // ── Where pages open, and the keys ────────────────────────────────
        Item {
            width: parent.width
            height: 36

            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Open in"
                    font.family: root.font
                    font.pixelSize: 13
                    color: Theme.textMuted
                }

                Chip {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Browser"
                    checked: Prefs.magicOpen !== "popup" || root.pen.popupCmd.length === 0
                    onClicked: Prefs.magicOpen = "browser"
                }

                Chip {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.pen.popupCmd.length > 0
                    text: "Popup"
                    checked: Prefs.magicOpen === "popup" && root.pen.popupCmd.length > 0
                    onClicked: Prefs.magicOpen = "popup"
                }
            }

            Text {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: "Enter: " + root.pen.target.label
                font.family: root.font
                font.pixelSize: 12
                color: Theme.textMuted
            }
        }
    }

    // a heading over its chips
    component Section: Column {
        id: section

        property string title
        default property alias chips: flow.data

        width: parent?.width ?? 0
        spacing: 8

        Text {
            text: section.title
            font.family: root.font
            font.pixelSize: 13
            font.weight: Font.Medium
            color: Theme.primary
        }

        Flow {
            id: flow
            width: section.width
            spacing: 8
        }
    }

    // a Material 3 filter chip: outlined, filled with the tonal colour when on
    component Chip: Rectangle {
        id: chip

        property string text
        property string icon: ""
        property bool checked: false
        signal clicked

        width: chipRow.implicitWidth + 32
        height: 32
        radius: 8
        color: checked ? Theme.secondaryContainer : chipMouse.containsMouse ? Theme.withAlpha(Theme.text, 0.08) : "transparent"
        border.width: checked ? 0 : 1
        border.color: Theme.outlineVariant

        Row {
            id: chipRow

            anchors.centerIn: parent
            spacing: 8

            MIcon {
                anchors.verticalCenter: parent.verticalCenter
                visible: chip.icon !== "" || chip.checked
                name: chip.checked ? "check" : chip.icon
                size: 18
                color: chip.checked ? Theme.secondaryContainerContent : Theme.primary
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: chip.text
                font.family: root.font
                font.pixelSize: 13
                font.weight: Font.Medium
                color: chip.checked ? Theme.secondaryContainerContent : Theme.text
            }
        }

        MouseArea {
            id: chipMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: chip.clicked()
        }
    }

    component IconButton: Rectangle {
        id: ib

        property string name
        signal clicked

        width: 32
        height: 32
        radius: 16
        color: ibMouse.containsMouse ? Theme.withAlpha(Theme.text, 0.1) : "transparent"

        MIcon {
            anchors.centerIn: parent
            name: ib.name
            size: 18
            color: Theme.textMuted
        }

        MouseArea {
            id: ibMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: ib.clicked()
        }
    }
}
