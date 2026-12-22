import QtQuick
import qs.common

// A menu's search field: Search.Box (the ground under it) and Search.Hint
// (what it says while empty). Inline components; nothing makes a Search.
QtObject {
    // The ground under a search field. In onmeds there is none (Theme.menu.plain):
    // a faint line under it, halfway down `gap`. Other styles: a
    // filled field, outlined or `underline`d in the accent while typing.
    component Box: Rectangle {
        id: root

        // typing in it now
        property bool focused: false
        // the focus mark is a bottom line instead of an outline
        property bool underline: false
        readonly property bool plain: Theme.menu.plain
        property real gap: 10

        color: plain ? "transparent" : Theme.tileFill
        border.color: !plain && focused && !underline ? Theme.withAlpha(Theme.primary, 0.55) : "transparent"
        border.width: 1.5

        Rectangle {
            visible: root.plain
            y: root.height + Math.floor(root.gap / 2)
            width: root.width
            height: 1
            color: Theme.withAlpha(Theme.text, 0.08)
        }

        Rectangle {
            visible: !root.plain && root.underline
            x: root.radius / 2
            anchors.bottom: parent.bottom
            width: root.width - root.radius
            height: root.focused ? 2 : 1
            color: root.focused ? Theme.primary : Theme.withAlpha(Theme.text, 0.4)
        }
    }

    // What an empty field says, keys drawn as keycaps:
    //   parts: ["Search apps", "·", { key: "?" }, "for more"]
    // Goes inside the TextInput, a hair right of the caret.
    component Hint: Row {
        id: root

        property var parts: []
        property int pixelSize: 16
        property color color: Theme.withAlpha(Theme.textMuted, 0.72)

        x: 2
        spacing: 7

        Repeater {
            model: root.parts

            Item {
                id: part

                required property var modelData
                readonly property bool isKey: typeof modelData === "object" && modelData !== null

                anchors.verticalCenter: parent.verticalCenter
                width: isKey ? cap.width : words.implicitWidth
                height: isKey ? cap.height : words.implicitHeight

                Label {
                    id: words
                    visible: !part.isKey
                    text: part.isKey ? "" : String(part.modelData)
                    font.pixelSize: root.pixelSize
                    font.weight: Font.Normal
                    color: root.color
                }

                Rectangle {
                    id: cap
                    visible: part.isKey
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(height, keyText.implicitWidth + 12)
                    height: Math.round(root.pixelSize * 1.3)
                    radius: Theme.box(6)
                    color: Theme.tileFillHigh
                    border.width: 1
                    border.color: Theme.withAlpha(Theme.text, 0.12)

                    Label {
                        id: keyText
                        anchors.centerIn: parent
                        text: part.isKey ? part.modelData.key : ""
                        font.pixelSize: Math.round(root.pixelSize * 0.75)
                        font.weight: Font.Bold
                        color: Theme.textMuted
                    }
                }
            }
        }
    }
}
