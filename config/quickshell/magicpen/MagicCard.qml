import QtQuick
import qs.common
import qs.widgets

// The magic pen's card in onmeds (Super+Ctrl+S; beside the pick, from
// RegionOverlay.qml); other styles have their own PenCard.qml, the work is
// Pen.qml's.
//   ┌──────────────────────────────────────────────────────┐
//   │ the words, read from the pick and editable            │
//   │ Search    Google  YouTube  Brave Search  Wikipedia    │
//   │ Ask       Gemini  ChatGPT  Perplexity                 │
//   │ Look up   Translate  Arch Wiki  AUR  GitHub code      │
//   │ Here      ✦ Explain  Translate to English            │
//   │ ┌ the answer of the model on this machine ┐           │
//   │ Picture   Google  Gemini  ChatGPT  Translate  Copy…  │
//   │ Open in   Browser  Popup         Enter: Google  …    │
//   └──────────────────────────────────────────────────────┘
//
// Enter searches with the default (Settings → Services → Magic pen), Esc
// closes, a press outside picks again.
Rectangle {
    id: root

    required property var pen

    width: Math.min(600, pen.roomWidth - 32)
    height: column.implicitHeight + 32
    x: pen.placeX(width, height)
    y: pen.placeY(width, height)
    radius: 24
    color: Theme.surfaceContainer
    border.width: 1
    border.color: Theme.withAlpha(Theme.text, 0.1)

    // the keys come here at once (Esc closes); the words when they're read
    Component.onCompleted: field.forceActiveFocus()

    Connections {
        target: root.pen
        function onWordsRead(text) {
            field.text = text;
            field.selectAll();
        }
    }

    // A click on the card stays on the card.
    MouseArea {
        anchors.fill: parent
    }

    Column {
        id: column

        x: 16
        y: 16
        width: parent.width - 32
        spacing: 10

        // The words, editable.
        Rectangle {
            width: parent.width
            height: Math.max(44, field.contentHeight + 22)
            radius: 14
            color: Theme.surfaceContainerHighest

            TextEdit {
                id: field

                x: 14
                y: 11
                width: parent.width - 28
                wrapMode: TextEdit.Wrap
                textFormat: TextEdit.PlainText
                font.family: Theme.font
                font.pixelSize: 14
                color: Theme.text
                selectionColor: Theme.withAlpha(Theme.primary, 0.4)
                onTextChanged: root.pen.words = text
                Keys.onPressed: event => event.accepted = root.pen.handleKey(event)
            }

            Label {
                x: 14
                anchors.verticalCenter: parent.verticalCenter
                visible: field.text === ""
                text: root.pen.reading ? "Reading the words…" : "No words found. Type what to search"
                color: Theme.textMuted
            }
        }

        // The words to a search: a row per group.
        Repeater {
            model: root.pen.groups

            Line {
                id: group

                required property string modelData

                title: modelData.charAt(0).toUpperCase() + modelData.slice(1)

                Repeater {
                    model: root.pen.targets(group.modelData)

                    Choice {
                        required property var modelData
                        text: modelData.label
                        selected: modelData.id === root.pen.target.id
                        onClicked: root.pen.searchWords(modelData)
                    }
                }
            }
        }

        // The model on this machine: nothing leaves it.
        Line {
            title: "Here"

            Choice {
                icon: "\u{F0674}"
                text: "Explain"
                selected: root.pen.asked === "explain"
                onClicked: root.pen.ask("explain")
            }

            Choice {
                icon: "\u{F05CA}"
                text: "Translate to " + root.pen.languageName
                selected: root.pen.asked === "translate"
                onClicked: root.pen.ask("translate")
            }
        }

        // Its answer, as it comes.
        Rectangle {
            width: parent.width
            height: visible ? answerColumn.implicitHeight + 24 : 0
            visible: root.pen.asked !== ""
            radius: 14
            color: Theme.withAlpha(Theme.primary, 0.08)
            border.width: 1
            border.color: Theme.withAlpha(Theme.primary, 0.25)

            Column {
                id: answerColumn

                x: 14
                y: 12
                width: parent.width - 28
                spacing: 6

                Item {
                    width: parent.width
                    height: 22

                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        text: (root.pen.asked === "translate" ? "Translated" : "Explained") + (root.pen.model ? " by " + root.pen.model : "") + ", on this machine"
                        font.pixelSize: Theme.smallSize
                        color: Theme.textMuted
                    }

                    Row {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4

                        SmallButton {
                            visible: root.pen.answering
                            glyph: "\u{F04DB}"
                            onClicked: root.pen.stopAsking()
                        }

                        SmallButton {
                            visible: root.pen.answer !== ""
                            glyph: "\u{F018F}"
                            onClicked: root.pen.copyText(root.pen.answer)
                        }

                        SmallButton {
                            glyph: "\u{F0156}"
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
                    // follow the answer as it grows
                    onContentHeightChanged: if (root.pen.answering) contentY = Math.max(0, contentHeight - height)

                    TextEdit {
                        id: answerText

                        width: answerFlick.width
                        readOnly: true
                        selectByMouse: true
                        wrapMode: TextEdit.Wrap
                        textFormat: TextEdit.PlainText
                        text: root.pen.answerError !== "" ? root.pen.answerError : root.pen.answer !== "" ? root.pen.answer : "Thinking…"
                        font.family: Theme.font
                        font.pixelSize: 13
                        color: root.pen.answerError !== "" ? Theme.error : root.pen.answer !== "" ? Theme.text : Theme.textMuted
                        selectionColor: Theme.withAlpha(Theme.primary, 0.4)
                    }
                }
            }
        }

        // Or the picture.
        Line {
            title: "Picture"

            Repeater {
                model: root.pen.pictureTargets

                Choice {
                    required property var modelData
                    text: modelData.label
                    onClicked: root.pen.searchPicture(modelData)
                }
            }

            Choice {
                text: "Copy picture"
                onClicked: root.pen.copyPicture()
            }

            Choice {
                text: "Copy words"
                visible: field.text.trim() !== ""
                onClicked: root.pen.copyText(field.text)
            }
        }

        // Where pages open, and the keys.
        Item {
            width: parent.width
            height: 32

            Row {
                spacing: 6

                Label {
                    width: 64
                    height: 32
                    text: "Open in"
                    color: Theme.textMuted
                }

                Choice {
                    text: "Browser"
                    selected: Prefs.magicOpen !== "popup" || root.pen.popupCmd.length === 0
                    onClicked: Prefs.magicOpen = "browser"
                }

                Choice {
                    visible: root.pen.popupCmd.length > 0
                    text: "Popup"
                    selected: Prefs.magicOpen === "popup" && root.pen.popupCmd.length > 0
                    onClicked: Prefs.magicOpen = "popup"
                }
            }

            Label {
                anchors.right: parent.right
                height: 32
                text: "Enter: " + root.pen.target.label + "  ·  pick again to change"
                font.pixelSize: Theme.smallSize
                color: Theme.textMuted
            }
        }
    }

    // a row: its name at the left, its chips after it
    component Line: Row {
        id: line

        property string title
        default property alias chips: flow.data

        width: parent?.width ?? 0
        spacing: 6

        Label {
            width: 64
            height: 32
            text: line.title
            color: Theme.textMuted
        }

        Flow {
            id: flow
            width: line.width - 70
            spacing: 6
        }
    }

    component SmallButton: Rectangle {
        id: small

        property string glyph
        signal clicked

        width: 26
        height: 26
        radius: 13
        color: smallMouse.containsMouse ? Theme.tileFillHigh : "transparent"

        Icon {
            anchors.centerIn: parent
            text: small.glyph
            font.pixelSize: 14
            color: Theme.textMuted
        }

        MouseArea {
            id: smallMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: small.clicked()
        }
    }
}
