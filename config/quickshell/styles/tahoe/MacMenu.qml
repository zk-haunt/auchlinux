import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland
import qs.common
import qs.widgets

// A menu-bar menu: glass, rows lit in the accent, separators. `items`:
//   { text, run, shortcut?, enabled? } a row; { separator: true } a line.
// Closes on a pick, a click elsewhere or a panel opening; `up` opens it above
// (the dock's).
PopupWindow {
    id: root

    required property Item anchorItem
    property var items: []
    property bool open: false
    // Clicks on these don't close it (the menu bar: its titles switch menus).
    property var keep: []
    property bool up: false

    signal dismissed

    anchor.item: anchorItem
    anchor.rect.y: up ? -6 : anchorItem.height + 2
    anchor.rect.width: up ? anchorItem.width : 0
    anchor.edges: up ? Edges.Top : Edges.Top | Edges.Left
    anchor.gravity: up ? Edges.Top : Edges.Bottom | Edges.Right
    implicitWidth: 248
    implicitHeight: column.implicitHeight + 12
    color: "transparent"
    visible: open

    onOpenChanged: if (!open) dismissed()

    Connections {
        target: Bus
        function onCardChanged() {
            root.open = false;
        }
    }

    HyprlandFocusGrab {
        active: root.open
        windows: [root].concat(root.keep.filter(k => k))
        onCleared: root.open = false
    }

    Glass {
        anchors.fill: parent
        radius: 12
        thickness: Theme.dark ? 0.7 : 0.78
    }

    Column {
        id: column

        x: 6
        y: 6
        width: parent.width - 12

        Repeater {
            model: root.items

            delegate: Item {
                id: row

                required property var modelData
                readonly property bool line: modelData.separator === true
                readonly property bool enabled: !line && modelData.enabled !== false

                width: column.width
                height: line ? 11 : 26

                Rectangle {
                    visible: row.line
                    x: 8
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 16
                    height: 1
                    color: Theme.withAlpha(Theme.text, 0.14)
                }

                Rectangle {
                    visible: !row.line
                    anchors.fill: parent
                    radius: 6
                    color: mouse.containsMouse && row.enabled ? Theme.primary : "transparent"
                }

                Label {
                    visible: !row.line
                    x: 10
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 20 - shortcut.implicitWidth
                    text: row.modelData.text ?? ""
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    font.pixelSize: 13
                    color: !row.enabled ? Theme.withAlpha(Theme.text, 0.35)
                        : mouse.containsMouse ? Theme.primaryContent : Theme.text
                }

                Label {
                    id: shortcut

                    visible: !row.line && !!row.modelData.shortcut
                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    text: row.modelData.shortcut ?? ""
                    font.pixelSize: 12
                    color: mouse.containsMouse && row.enabled ? Theme.primaryContent : Theme.textMuted
                }

                MouseArea {
                    id: mouse

                    anchors.fill: parent
                    enabled: !row.line
                    hoverEnabled: true
                    onClicked: {
                        if (!row.enabled)
                            return;
                        root.open = false;
                        row.modelData.run?.();
                    }
                }
            }
        }
    }
}
