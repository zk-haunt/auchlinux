import QtQuick
import QtQuick.Effects
import qs.common
import qs.widgets

// The magic pen's card in tahoe (the work is Pen.qml's): frosted glass, as
// Spotlight and Look Up; the frozen screen behind is blurred into it
// (Pen.backdrop) under Glass.qml's tint. macOS push buttons; the default
// (Return) in the accent.
Item {
    id: root

    required property var pen

    width: Math.min(580, pen.roomWidth - 32)
    height: column.implicitHeight + 28
    x: pen.placeX(width, height)
    y: pen.placeY(width, height)

    Component.onCompleted: field.forceActiveFocus()

    Connections {
        target: root.pen
        function onWordsRead(text) {
            field.text = text;
            field.selectAll();
        }
    }

    // ── The glass: what's behind, blurred, tinted ─────────────────────────
    ShaderEffectSource {
        id: behind

        sourceItem: root.pen.backdrop
        sourceRect: Qt.rect(root.x, root.y, root.width, root.height)
        visible: false
    }

    Rectangle {
        id: corners

        anchors.fill: parent
        radius: 16
        visible: false
        layer.enabled: true
    }

    MultiEffect {
        anchors.fill: parent
        visible: root.pen.backdrop !== null
        source: behind
        blurEnabled: true
        blur: 1
        blurMax: 64
        saturation: 0.4
        maskEnabled: true
        maskSource: corners
    }

    Glass {
        anchors.fill: parent
        radius: 16
        thickness: Theme.dark ? 0.62 : 0.7
    }

    MouseArea {
        anchors.fill: parent
    }

    Column {
        id: column

        x: 14
        y: 14
        width: parent.width - 28
        spacing: 10

        // ── The words, as Spotlight's line ────────────────────────────────
        Item {
            width: parent.width
            height: Math.max(36, field.contentHeight + 12)

            PhosphorIcon {
                id: glass
                anchors.verticalCenter: parent.verticalCenter
                name: "magnifying_glass"
                size: 20
                color: Theme.textMuted
            }

            TextEdit {
                id: field

                anchors.left: glass.right
                anchors.leftMargin: 10
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                wrapMode: TextEdit.Wrap
                textFormat: TextEdit.PlainText
                font.family: "Inter"
                font.pixelSize: 18
                color: Theme.text
                selectionColor: Theme.withAlpha(Theme.primary, 0.45)
                onTextChanged: root.pen.words = text
                Keys.onPressed: event => event.accepted = root.pen.handleKey(event)
            }

            Text {
                anchors.left: field.left
                anchors.verticalCenter: parent.verticalCenter
                visible: field.text === ""
                text: root.pen.reading ? "Reading the words…" : "No words found. Type what to search"
                font.family: "Inter"
                font.pixelSize: 18
                color: Theme.textMuted
            }
        }

        Rectangle {
            width: parent.width
            height: 1
            color: Theme.dark ? Qt.rgba(1, 1, 1, 0.1) : Qt.rgba(0, 0, 0, 0.1)
        }

        // ── The searches ──────────────────────────────────────────────────
        Repeater {
            model: root.pen.groups

            Line {
                id: group

                required property string modelData

                title: modelData.charAt(0).toUpperCase() + modelData.slice(1)

                Repeater {
                    model: root.pen.targets(group.modelData)

                    Push {
                        required property var modelData
                        text: modelData.label
                        isDefault: modelData.id === root.pen.target.id
                        onClicked: root.pen.searchWords(modelData)
                    }
                }
            }
        }

        // ── On this Mac ───────────────────────────────────────────────────
        Line {
            title: "On this Mac"

            Push {
                icon: "sparkle"
                text: "Explain"
                isDefault: root.pen.asked === "explain"
                onClicked: root.pen.ask("explain")
            }

            Push {
                icon: "translate"
                text: "Translate to " + root.pen.languageName
                isDefault: root.pen.asked === "translate"
                onClicked: root.pen.ask("translate")
            }
        }

        Rectangle {
            width: parent.width
            height: visible ? answerColumn.implicitHeight + 20 : 0
            visible: root.pen.asked !== ""
            radius: 10
            color: Theme.dark ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(0, 0, 0, 0.04)
            border.width: 1
            border.color: Theme.dark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.06)

            Column {
                id: answerColumn

                x: 12
                y: 10
                width: parent.width - 24
                spacing: 6

                Item {
                    width: parent.width
                    height: 20

                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 6

                        PhosphorIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            name: "sparkle"
                            fill: true
                            size: 13
                            color: Theme.primary
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: (root.pen.asked === "translate" ? "Translated" : "Explained") + (root.pen.model ? " by " + root.pen.model : "")
                            font.family: "Inter"
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            color: Theme.textMuted
                        }
                    }

                    Row {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 10

                        Repeater {
                            model: [["stop_circle", "stop"], ["copy", "copy"], ["x", "close"]]

                            PhosphorIcon {
                                id: small

                                required property var modelData

                                visible: modelData[1] === "stop" ? root.pen.answering : modelData[1] === "copy" ? root.pen.answer !== "" : true
                                name: modelData[0]
                                size: 14
                                color: smallMouse.containsMouse ? Theme.text : Theme.textMuted

                                MouseArea {
                                    id: smallMouse
                                    anchors.fill: parent
                                    anchors.margins: -4
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (small.modelData[1] === "stop")
                                            root.pen.stopAsking();
                                        else if (small.modelData[1] === "copy")
                                            root.pen.copyText(root.pen.answer);
                                        else
                                            root.pen.forget();
                                    }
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
                        font.family: "Inter"
                        font.pixelSize: 13
                        color: root.pen.answerError ? Theme.error : root.pen.answer ? Theme.text : Theme.textMuted
                        selectionColor: Theme.withAlpha(Theme.primary, 0.45)
                    }
                }
            }
        }

        // ── The picture ───────────────────────────────────────────────────
        Line {
            title: "Picture"

            Repeater {
                model: root.pen.pictureTargets

                Push {
                    required property var modelData
                    icon: "image"
                    text: modelData.label
                    onClicked: root.pen.searchPicture(modelData)
                }
            }

            Push {
                icon: "copy"
                text: "Copy Picture"
                onClicked: root.pen.copyPicture()
            }

            Push {
                icon: "copy"
                text: "Copy Words"
                visible: field.text.trim() !== ""
                onClicked: root.pen.copyText(field.text)
            }
        }

        // ── Where pages open, and the keys ────────────────────────────────
        Item {
            width: parent.width
            height: 26

            Line {
                title: "Open in"
                width: parent.width - hint.width - 8

                Push {
                    text: "Browser"
                    isDefault: Prefs.magicOpen !== "popup" || root.pen.popupCmd.length === 0
                    onClicked: Prefs.magicOpen = "browser"
                }

                Push {
                    visible: root.pen.popupCmd.length > 0
                    text: "Popup"
                    isDefault: Prefs.magicOpen === "popup" && root.pen.popupCmd.length > 0
                    onClicked: Prefs.magicOpen = "popup"
                }
            }

            Text {
                id: hint
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: "⏎  " + root.pen.target.label
                font.family: "Inter"
                font.pixelSize: 11
                color: Theme.textMuted
            }
        }
    }

    // a section: its name in the margin, its buttons after it
    component Line: Row {
        id: line

        property string title
        default property alias buttons: flow.data

        width: parent?.width ?? 0
        spacing: 8

        Text {
            width: 84
            height: 26
            verticalAlignment: Text.AlignVCenter
            text: line.title
            font.family: "Inter"
            font.pixelSize: 11
            font.weight: Font.DemiBold
            color: Theme.textMuted
        }

        Flow {
            id: flow
            width: line.width - 92
            spacing: 6
        }
    }

    // a macOS push button: rounded, a light fill; the default one in the accent
    component Push: Rectangle {
        id: push

        property string text
        property string icon: ""
        property bool isDefault: false
        signal clicked

        width: pushRow.implicitWidth + 20
        height: 26
        radius: 6
        color: isDefault ? Theme.primary
            : pushMouse.pressed ? (Theme.dark ? Qt.rgba(1, 1, 1, 0.22) : Qt.rgba(0, 0, 0, 0.12))
            : pushMouse.containsMouse ? (Theme.dark ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(0, 0, 0, 0.08))
            : (Theme.dark ? Qt.rgba(1, 1, 1, 0.1) : Qt.rgba(1, 1, 1, 0.8))
        border.width: isDefault || Theme.dark ? 0 : 1
        border.color: Qt.rgba(0, 0, 0, 0.1)

        Row {
            id: pushRow

            anchors.centerIn: parent
            spacing: 5

            PhosphorIcon {
                anchors.verticalCenter: parent.verticalCenter
                visible: push.icon !== ""
                name: push.icon
                size: 13
                color: push.isDefault ? Theme.primaryContent : Theme.text
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: push.text
                font.family: "Inter"
                font.pixelSize: 12
                font.weight: Font.Medium
                color: push.isDefault ? Theme.primaryContent : Theme.text
            }
        }

        MouseArea {
            id: pushMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: push.clicked()
        }
    }
}
