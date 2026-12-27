import QtQuick
import qs.common
import "nd.js" as N
import qs.widgets

// The magic pen's card in pacman (the work is Pen.qml's): Nothing OS's black
// monochrome card, dot-matrix capital headings, and one red: the dot marking
// Return's search, blinking while the pick is read or the model thinks.
Rectangle {
    id: root

    required property var pen
    readonly property var c: N.palette(Theme.dark)
    readonly property bool working: pen.reading || pen.answering

    width: Math.min(600, pen.roomWidth - 32)
    height: column.implicitHeight + 36
    x: pen.placeX(width, height)
    y: pen.placeY(width, height)
    radius: N.panelRadius
    color: c.surface
    border.width: 1
    border.color: c.line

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

        x: 18
        y: 18
        width: parent.width - 36
        spacing: 12

        // ── The name, the red dot ─────────────────────────────────────────
        Row {
            spacing: 8

            DotText {
                anchors.verticalCenter: parent.verticalCenter
                text: "MAGIC PEN"
                size: 18
                weight: 900
                color: root.c.text
            }

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 8
                height: 8
                radius: 4
                color: N.red
                opacity: root.working ? blink.value : 1

                // blinks while it works
                QtObject {
                    id: blink
                    property real value: 1
                }

                SequentialAnimation {
                    running: root.working
                    loops: Animation.Infinite
                    NumberAnimation { target: blink; property: "value"; to: 0.15; duration: 420 }
                    NumberAnimation { target: blink; property: "value"; to: 1; duration: 420 }
                }
            }
        }

        // ── The words ─────────────────────────────────────────────────────
        Rectangle {
            width: parent.width
            height: Math.max(46, field.contentHeight + 24)
            radius: 16
            color: root.c.raised

            TextEdit {
                id: field

                x: 16
                y: 12
                width: parent.width - 32
                wrapMode: TextEdit.Wrap
                textFormat: TextEdit.PlainText
                font.family: Theme.font
                font.pixelSize: 15
                color: root.c.text
                selectionColor: root.c.on
                selectedTextColor: root.c.onInk
                onTextChanged: root.pen.words = text
                Keys.onPressed: event => event.accepted = root.pen.handleKey(event)
            }

            Text {
                x: 16
                anchors.verticalCenter: parent.verticalCenter
                visible: field.text === ""
                text: root.pen.reading ? "Reading the words…" : "No words found. Type what to search"
                font.family: Theme.font
                font.pixelSize: 15
                color: root.c.muted
            }
        }

        // ── The searches ──────────────────────────────────────────────────
        Repeater {
            model: root.pen.groups

            Line {
                id: group

                required property string modelData

                title: modelData.toUpperCase()

                Repeater {
                    model: root.pen.targets(group.modelData)

                    Pill {
                        required property var modelData
                        text: modelData.label
                        marked: modelData.id === root.pen.target.id
                        onClicked: root.pen.searchWords(modelData)
                    }
                }
            }
        }

        // ── On this device ────────────────────────────────────────────────
        Line {
            title: "ON DEVICE"

            Pill {
                icon: "sparkle"
                text: "Explain"
                lit: root.pen.asked === "explain"
                onClicked: root.pen.ask("explain")
            }

            Pill {
                icon: "translate"
                text: "Translate to " + root.pen.languageName
                lit: root.pen.asked === "translate"
                onClicked: root.pen.ask("translate")
            }
        }

        Rectangle {
            width: parent.width
            height: visible ? answerColumn.implicitHeight + 28 : 0
            visible: root.pen.asked !== ""
            radius: 16
            color: root.c.raised

            Column {
                id: answerColumn

                x: 16
                y: 14
                width: parent.width - 32
                spacing: 8

                Item {
                    width: parent.width
                    height: 20

                    DotText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: (root.pen.asked === "translate" ? "TRANSLATED" : "EXPLAINED") + (root.pen.model ? " · " + root.pen.model.toUpperCase() : "")
                        size: 13
                        weight: 800
                        color: root.c.muted
                    }

                    Row {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 12

                        Repeater {
                            model: [["stop_circle", "stop"], ["copy", "copy"], ["x", "close"]]

                            PhosphorIcon {
                                id: small

                                required property var modelData

                                visible: modelData[1] === "stop" ? root.pen.answering : modelData[1] === "copy" ? root.pen.answer !== "" : true
                                name: modelData[0]
                                size: 15
                                color: smallMouse.containsMouse ? root.c.text : root.c.muted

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
                        font.family: Theme.font
                        font.pixelSize: 14
                        color: root.pen.answerError ? N.red : root.pen.answer ? root.c.text : root.c.muted
                        selectionColor: root.c.on
                        selectedTextColor: root.c.onInk
                    }
                }
            }
        }

        // ── The picture ───────────────────────────────────────────────────
        Line {
            title: "PICTURE"

            Repeater {
                model: root.pen.pictureTargets

                Pill {
                    required property var modelData
                    icon: "image"
                    text: modelData.label
                    onClicked: root.pen.searchPicture(modelData)
                }
            }

            Pill {
                icon: "copy"
                text: "Copy picture"
                onClicked: root.pen.copyPicture()
            }

            Pill {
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

            Line {
                title: "OPEN IN"
                width: parent.width - hint.width - 8

                Pill {
                    text: "Browser"
                    lit: Prefs.magicOpen !== "popup" || root.pen.popupCmd.length === 0
                    onClicked: Prefs.magicOpen = "browser"
                }

                Pill {
                    visible: root.pen.popupCmd.length > 0
                    text: "Popup"
                    lit: Prefs.magicOpen === "popup" && root.pen.popupCmd.length > 0
                    onClicked: Prefs.magicOpen = "popup"
                }
            }

            DotText {
                id: hint
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: "RETURN: " + root.pen.target.label.toUpperCase()
                size: 12
                weight: 800
                color: root.c.muted
            }
        }
    }

    // a section: its dot-matrix name in the margin, its pills after it
    component Line: Row {
        id: line

        property string title
        default property alias pills: flow.data

        width: parent?.width ?? 0
        spacing: 8

        DotText {
            width: 92
            height: 32
            verticalAlignment: Text.AlignVCenter
            text: line.title
            size: 13
            weight: 800
            color: root.c.muted
        }

        Flow {
            id: flow
            width: line.width - 100
            spacing: 6
        }
    }

    // Nothing's pill: an outline, white when on; `marked` puts the red dot
    // in front (what Return does)
    component Pill: Rectangle {
        id: pill

        property string text
        property string icon: ""
        property bool lit: false
        property bool marked: false
        signal clicked

        width: pillRow.implicitWidth + 26
        height: 32
        radius: 16
        color: lit ? root.c.on : pillMouse.containsMouse ? root.c.raised : "transparent"
        border.width: lit ? 0 : 1
        border.color: root.c.line

        Row {
            id: pillRow

            anchors.centerIn: parent
            spacing: 7

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                visible: pill.marked
                width: 6
                height: 6
                radius: 3
                color: N.red
            }

            PhosphorIcon {
                anchors.verticalCenter: parent.verticalCenter
                visible: pill.icon !== ""
                name: pill.icon
                size: 14
                color: pill.lit ? root.c.onInk : root.c.text
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: pill.text.toUpperCase()
                font.family: Theme.font
                font.pixelSize: 12
                font.weight: Font.Medium
                font.letterSpacing: 0.6
                color: pill.lit ? root.c.onInk : root.c.text
            }
        }

        MouseArea {
            id: pillMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: pill.clicked()
        }
    }
}
