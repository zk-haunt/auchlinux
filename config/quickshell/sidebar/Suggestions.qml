import QtQuick
import qs.common
import qs.widgets

// "/" helper over a sidebar box (after end-4): matching chips, the picked
// one's description on top. The box moves (move()) and takes (take()) the
// pick; a click takes too.
Rectangle {
    id: root

    // { name, desc, args }: args ones fill the box; `count` shows beside (tag posts)
    property var items: []
    property int current: 0

    signal chosen(var item)

    function move(step) {
        if (items.length)
            current = (current + step + items.length) % items.length;
    }

    function take() {
        if (items.length)
            chosen(items[Math.min(current, items.length - 1)]);
    }

    onItemsChanged: current = 0

    visible: items.length > 0
    height: column.implicitHeight + 24
    radius: 18
    color: Theme.surfaceContainerHigh
    border.color: Theme.islandBorder
    border.width: 1

    Column {
        id: column

        x: 12
        y: 12
        width: parent.width - 24
        spacing: 10

        Item {
            width: parent.width
            height: Math.max(desc.implicitHeight, keys.height)

            Label {
                id: desc
                anchors.left: parent.left
                anchors.right: keys.left
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                text: root.items[root.current]?.desc ?? ""
                elide: Text.ElideRight
                font.pixelSize: Theme.smallSize
                color: Theme.textMuted
            }

            Row {
                id: keys

                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4

                Repeater {
                    model: ["↑", "↓"]

                    Rectangle {
                        required property string modelData
                        width: 20
                        height: 20
                        radius: 5
                        color: "transparent"
                        border.width: 1
                        border.color: Theme.withAlpha(Theme.text, 0.4)

                        Label {
                            anchors.centerIn: parent
                            text: parent.modelData
                            font.pixelSize: 11
                        }
                    }
                }

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    rightPadding: 6
                    text: "pick"
                    font.pixelSize: 11
                    color: Theme.textMuted
                }

                Rectangle {
                    width: tabLabel.implicitWidth + 12
                    height: 20
                    radius: 5
                    color: "transparent"
                    border.width: 1
                    border.color: Theme.withAlpha(Theme.text, 0.4)

                    Label {
                        id: tabLabel
                        anchors.centerIn: parent
                        text: "Tab"
                        font.pixelSize: 11
                    }
                }

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "take"
                    font.pixelSize: 11
                    color: Theme.textMuted
                }
            }
        }

        Flow {
            width: parent.width
            spacing: 6

            Repeater {
                model: root.items

                Rectangle {
                    id: chip

                    required property var modelData
                    required property int index
                    readonly property bool picked: index === root.current

                    width: chipRow.implicitWidth + 22
                    height: 32
                    radius: 10
                    color: picked ? Theme.secondaryContainer : chipArea.containsMouse ? Theme.tileFillHigh : Theme.tileFill

                    Row {
                        id: chipRow

                        anchors.centerIn: parent
                        spacing: 6

                        Label {
                            id: chipLabel
                            text: chip.modelData.label ?? chip.modelData.name
                            color: chip.picked ? Theme.secondaryContainerContent : Theme.text
                        }

                        Label {
                            anchors.baseline: chipLabel.baseline
                            visible: chip.modelData.count !== undefined
                            text: typeof chip.modelData.count === "number" ? chip.modelData.count.toLocaleString(Qt.locale(), "f", 0) : String(chip.modelData.count ?? "")
                            font.pixelSize: 11
                            font.weight: Font.Normal
                            color: chip.picked ? Theme.withAlpha(Theme.secondaryContainerContent, 0.7) : Theme.textMuted
                        }
                    }

                    MouseArea {
                        id: chipArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: root.current = chip.index
                        onClicked: root.chosen(chip.modelData)
                    }
                }
            }
        }
    }
}
