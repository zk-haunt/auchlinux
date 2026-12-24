import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Widgets
import qs.common
import qs.services
import qs.widgets

// App folder (after DoodlebookOS): bubble with four icons; click opens a grid
// (click launches, right-click removes, search adds). `apps` + `text`.
// Styles: bubble, glass.
Item {
    id: root

    property var config
    property string liveOn: ""

    readonly property string style: config?.style ?? "bubble"
    readonly property var ids: config?.apps ?? []
    readonly property var apps: ids.map(id => Apps.all.find(e => e.id === id)).filter(e => e)
    property bool open: false
    property string filter: ""

    function save(list) {
        if (root.liveOn !== "" && root.config?.id)
            WidgetStore.update(root.liveOn, root.config.id, { apps: list });
    }

    WidgetCard {
        visible: root.style === "glass"
    }

    Rectangle {
        id: bubble

        readonly property real size: Math.min(root.width, root.height - 24) * 0.82

        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.max(4, (root.height - 24 - size) / 2)
        width: size
        height: size
        radius: size * 0.3
        color: root.style === "glass" ? Theme.withAlpha(Theme.text, 0.08) : Theme.withAlpha(Theme.primaryContainer, 0.85)

        Grid {
            anchors.centerIn: parent
            columns: 2
            spacing: bubble.size * 0.06

            Repeater {
                model: root.apps.slice(0, 4)

                IconImage {
                    required property var modelData
                    implicitSize: bubble.size * 0.34
                    source: Quickshell.iconPath(modelData.icon || "", "application-x-executable")
                }
            }
        }

        Icon {
            anchors.centerIn: parent
            visible: root.apps.length === 0
            text: "\u{F0257}"
            font.pixelSize: bubble.size * 0.4
            color: Theme.primaryContainerContent
        }
    }

    // its name: what you typed for it (plain text)
    Label {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        text: (root.config?.text ?? "") || "Apps"
        elide: Text.ElideRight
        font.pixelSize: 12
        font.weight: Font.DemiBold
        color: root.style === "glass" ? Theme.text : "white"
        style: root.style === "glass" ? Text.Normal : Text.Raised
        styleColor: Qt.rgba(0, 0, 0, 0.4)
    }

    MouseArea {
        anchors.fill: parent
        enabled: root.liveOn !== ""
        cursorShape: Qt.PointingHandCursor
        onClicked: root.open = !root.open
    }

    LazyLoader {
        active: root.open

        PopupWindow {
            anchor.item: root
            anchor.rect.y: root.height + 8
            anchor.rect.width: root.width
            anchor.edges: Edges.Bottom
            anchor.gravity: Edges.Bottom
            implicitWidth: 4 * 84 + 32
            implicitHeight: folderColumn.implicitHeight + 32
            color: "transparent"
            visible: true

            HyprlandFocusGrab {
                active: root.open
                windows: [panel.QsWindow.window]
                onCleared: root.open = false
            }

            Rectangle {
                id: panel

                anchors.fill: parent
                radius: 24
                color: Theme.withAlpha(Theme.surfaceContainer, 0.98)
                border.width: 1
                border.color: Theme.islandBorder

                Column {
                    id: folderColumn

                    x: 16
                    y: 16
                    width: parent.width - 32
                    spacing: 10

                    Label {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: (root.config?.text ?? "") || "Apps"
                        font.pixelSize: 16
                        font.weight: Font.DemiBold
                    }

                    Grid {
                        columns: 4

                        Repeater {
                            model: root.apps

                            Item {
                                id: app

                                required property var modelData

                                width: 84
                                height: 88

                                Rectangle {
                                    anchors.fill: parent
                                    anchors.margins: 3
                                    radius: 16
                                    color: appMouse.containsMouse ? Theme.hoverLayer : "transparent"
                                }

                                IconImage {
                                    id: appIcon
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    y: 10
                                    implicitSize: 40
                                    source: Quickshell.iconPath(app.modelData.icon || "", "application-x-executable")
                                }

                                Label {
                                    x: 4
                                    y: appIcon.y + appIcon.height + 6
                                    width: parent.width - 8
                                    horizontalAlignment: Text.AlignHCenter
                                    text: app.modelData.name
                                    elide: Text.ElideRight
                                    font.pixelSize: 11
                                }

                                MouseArea {
                                    id: appMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    onClicked: m => {
                                        if (m.button === Qt.RightButton) {
                                            root.save(root.ids.filter(id => id !== app.modelData.id));
                                        } else {
                                            root.open = false;
                                            Apps.launch(app.modelData);
                                        }
                                    }
                                }
                            }
                        }
                    }

                    Rectangle {
                        width: parent.width
                        height: 34
                        radius: 17
                        color: Theme.withAlpha(Theme.text, 0.07)

                        TextInput {
                            id: addField
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 14
                            verticalAlignment: TextInput.AlignVCenter
                            color: Theme.text
                            font.family: Theme.font
                            font.pixelSize: 12
                            onTextChanged: root.filter = text.toLowerCase()

                            Label {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: !addField.text
                                text: "+ Add an app: type its name"
                                font.pixelSize: 12
                                color: Theme.textMuted
                            }
                        }
                    }

                    Flow {
                        width: parent.width
                        spacing: 6

                        Repeater {
                            model: root.filter === "" ? [] : Apps.all.filter(e => !root.ids.includes(e.id) && e.name.toLowerCase().includes(root.filter)).slice(0, 8)

                            Choice {
                                required property var modelData
                                text: "+ " + modelData.name
                                onClicked: {
                                    root.save(root.ids.concat([modelData.id]));
                                    addField.text = "";
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
