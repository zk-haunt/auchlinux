import QtQuick
import Quickshell
import qs.common
import qs.services
import qs.widgets
import qs.notifications

// Notifications card: newest first, DND and Clear all. Two or more from an
// app stack (after Caelestia and Android); click expands; group x clears.
Column {
    id: root

    spacing: 12

    // the apps whose stacks are open: key -> true
    property var opened: ({})
    // max height before scrolling
    property real listHeight: 460

    function toggle(key) {
        const next = Object.assign({}, opened);
        if (next[key])
            delete next[key];
        else
            next[key] = true;
        opened = next;
    }

    Item {
        width: parent.width
        height: 30

        Label {
            anchors.verticalCenter: parent.verticalCenter
            leftPadding: 4
            text: "Notifications"
            font.pixelSize: 14
            font.weight: Font.Bold
        }

        Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6

            BarButton {
                icon: Notifs.dnd ? "\u{F009B}" : "\u{F009A}"
                text: "Silent"
                active: Notifs.dnd
                tooltip: Notifs.dnd ? "Popups are off; notifications still collect here" : "Hold popups back"
                onClicked: Notifs.dnd = !Notifs.dnd
            }

            BarButton {
                visible: Notifs.count > 0
                icon: "\u{F0E8F}"
                text: "Clear"
                active: true
                activeFill: Theme.tileFillHigh
                activeContent: Theme.text
                onClicked: Notifs.clearAll()
            }
        }
    }

    Item {
        width: parent.width
        height: Notifs.count === 0 ? 150 : Math.min(list.contentHeight, root.listHeight)

        Column {
            anchors.centerIn: parent
            visible: Notifs.count === 0
            spacing: 10

            Icon {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "\u{F009B}"
                font.pixelSize: 40
                color: Theme.withAlpha(Theme.textMuted, 0.4)
            }

            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "You're all caught up."
                font.weight: Font.Normal
                color: Theme.textMuted
            }
        }

        ListView {
            id: list

            anchors.fill: parent
            visible: Notifs.count > 0
            clip: true
            spacing: 8
            // new array each change; ScriptModel keeps groups and scroll
            model: ScriptModel {
                values: Notifs.groups
                objectProp: "key"
            }
            boundsBehavior: Flickable.StopAtBounds

            delegate: Column {
                id: group

                required property var modelData
                readonly property var items: modelData.items
                readonly property bool many: items.length > 1
                readonly property bool open: !!root.opened[modelData.key]

                width: ListView.view.width
                spacing: 0

                // the app's name, how many, open or fold, clear them all
                Item {
                    visible: group.many
                    width: parent.width
                    height: visible ? 30 : 0

                    Label {
                        anchors.left: parent.left
                        anchors.leftMargin: 6
                        anchors.right: groupButtons.left
                        anchors.verticalCenter: parent.verticalCenter
                        text: group.modelData.app + "  ·  " + group.items.length
                        elide: Text.ElideRight
                        font.pixelSize: Theme.smallSize + 1
                        font.weight: Font.DemiBold
                        color: Theme.textMuted
                    }

                    Row {
                        id: groupButtons

                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4

                        BarButton {
                            icon: group.open ? "\u{F0143}" : "\u{F0140}"
                            text: group.open ? "Fold" : (group.items.length - 1) + " more"
                            onClicked: root.toggle(group.modelData.key)
                        }

                        BarButton {
                            icon: "\u{F0156}"
                            tooltip: "Clear " + group.modelData.app + "'s " + group.items.length
                            onClicked: Notifs.dismissAll(group.items)
                        }
                    }
                }

                Column {
                    width: parent.width
                    spacing: 6

                    Repeater {
                        model: group.many && !group.open ? [group.items[0]] : group.items

                        NotificationCard {
                            required property var modelData
                            width: group.width
                            notification: modelData
                            maxBodyLines: 8
                            replyHere: false
                            color: Theme.tileFill
                            border.width: 0
                        }
                    }
                }

                // the folded rest, peeking out under the newest
                Item {
                    visible: group.many && !group.open
                    width: parent.width
                    height: visible ? 10 : 0

                    Rectangle {
                        x: 12
                        width: parent.width - 24
                        height: 5
                        radius: Theme.cr(3)
                        color: Theme.withAlpha(Theme.text, 0.10)
                    }

                    Rectangle {
                        x: 24
                        y: 5
                        width: parent.width - 48
                        height: 4
                        radius: Theme.cr(2)
                        color: Theme.withAlpha(Theme.text, 0.06)
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.toggle(group.modelData.key)
                    }
                }
            }

            SmoothWheel {
                flickable: list
            }
        }
    }
}
