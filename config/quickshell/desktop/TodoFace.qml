import QtQuick
import Quickshell
import qs.common
import qs.services
import qs.widgets

// The to-do list on the desktop (services/Todo.qml, the planner's To Do tab):
// the open items, a click ticks one off (and back), and a line to add one.
// Styles: "card" (on glass) and "plain" (on the wallpaper, with a shadow).
Item {
    id: root

    property var config
    readonly property string style: config?.style ?? "card"
    readonly property real pad: Math.max(14, Math.min(width, height) * 0.08)
    readonly property bool plain: style === "plain"
    readonly property color ink: plain ? (!probe.known || probe.dark ? "white" : "#16161a") : Theme.text

    // plain: ink follows the picture (WallpaperProbe; after iNiR)
    WallpaperProbe {
        id: probe

        readonly property var monitor: QsWindow.window?.screen ?? null

        path: root.plain ? Wallpapers.picture : ""
        screen: monitor ? Qt.size(monitor.width, monitor.height) : Qt.size(1920, 1080)
        patch: Qt.rect((root.config?.x ?? 0) * screen.width, (root.config?.y ?? 0) * screen.height, root.width, root.height)
    }

    WidgetCard {
        visible: !root.plain
    }

    Column {
        x: root.pad
        y: root.pad
        width: parent.width - 2 * root.pad
        height: parent.height - 2 * root.pad
        spacing: 6

        Row {
            width: parent.width
            spacing: 8

            Icon {
                anchors.verticalCenter: parent.verticalCenter
                text: "\u{F0C52}"
                font.pixelSize: 16
                color: root.plain ? "white" : Theme.primary
            }

            Label {
                anchors.verticalCenter: parent.verticalCenter
                text: "To do" + (Todo.open.length ? "  ·  " + Todo.open.length : "")
                font.pixelSize: 14
                font.weight: Font.Bold
                color: root.ink
            }
        }

        ListView {
            id: list

            width: parent.width
            height: parent.height - 30 - adder.height
            clip: true
            model: Todo.items.filter(i => !i.done).concat(Todo.items.filter(i => i.done).slice(-3))
            spacing: 2
            boundsBehavior: Flickable.StopAtBounds

            delegate: Item {
                id: item

                required property var modelData

                width: ListView.view.width
                height: 28

                Rectangle {
                    anchors.fill: parent
                    radius: 8
                    color: itemMouse.containsMouse ? Theme.withAlpha(root.ink, 0.08) : "transparent"
                }

                Icon {
                    id: box
                    x: 4
                    anchors.verticalCenter: parent.verticalCenter
                    text: item.modelData.done ? "\u{F0135}" : "\u{F0131}"
                    font.pixelSize: 16
                    color: item.modelData.done ? Theme.withAlpha(root.ink, 0.45) : (root.plain ? "white" : Theme.primary)
                }

                // what you typed: plain text (Label)
                Label {
                    anchors.left: box.right
                    anchors.leftMargin: 8
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    text: item.modelData.text
                    elide: Text.ElideRight
                    font.pixelSize: 13
                    font.strikeout: item.modelData.done
                    color: item.modelData.done ? Theme.withAlpha(root.ink, 0.45) : root.ink
                }

                MouseArea {
                    id: itemMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Todo.toggle(item.modelData.id)
                }
            }

            Label {
                anchors.centerIn: parent
                visible: Todo.items.length === 0
                text: "Nothing to do"
                font.pixelSize: 12
                color: Theme.withAlpha(root.ink, 0.6)
            }
        }

        Rectangle {
            id: adder

            width: parent.width
            height: 30
            radius: 15
            color: Theme.withAlpha(root.ink, adderInput.activeFocus ? 0.14 : 0.08)

            TextInput {
                id: adderInput
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                verticalAlignment: TextInput.AlignVCenter
                color: root.ink
                font.family: Theme.font
                font.pixelSize: 12
                clip: true
                onAccepted: {
                    if (text.trim() !== "")
                        Todo.add(text);
                    text = "";
                }

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !adderInput.text && !adderInput.activeFocus
                    text: "+ Add one"
                    font.pixelSize: 12
                    color: Theme.withAlpha(root.ink, 0.6)
                }
            }
        }
    }
}
