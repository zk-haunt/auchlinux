import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Widgets
import qs.common
import qs.services
import qs.widgets
import "nd.js" as N

// The pacman app drawer (Super; the dock's dots): a black panel from the dock:
// a search field, then every app A to Z in greyscale, six a row; typing
// narrows to the best matches (Apps.qml's ranking).
//   type   search      arrows   move      Enter   open      Esc   close
NPanel {
    id: root

    property var dock: null
    property int current: 0

    readonly property var shown: field.text.trim() === ""
        ? Apps.all.slice().sort((a, b) => a.name.localeCompare(b.name))
        : Apps.query(field.text)
    readonly property int columns: 6

    function launch(i) {
        const e = root.shown[i];
        if (!e)
            return;
        Bus.card = "";
        Apps.launch(e);
    }

    // An app's right-click: open it, or pin it to the dock (or unpin).
    function openAppMenu(entry, item, m) {
        const p = item.mapToItem(appMenu, m.x, m.y);
        appMenu.popup(p.x, p.y, [
            { text: "Open", run: () => { Bus.card = ""; Apps.launch(entry); } },
            { separator: true },
            { text: Tasks.isPinnedEntry(entry) ? "Unpin from dock" : "Pin to dock", run: () => Tasks.setPinnedEntry(entry, !Tasks.isPinnedEntry(entry)) }
        ]);
    }

    function move(by) {
        if (root.shown.length === 0)
            return;
        root.current = Math.max(0, Math.min(root.shown.length - 1, root.current + by));
        grid.positionViewAtIndex(root.current, GridView.Contain);
    }

    name: Style.route("launcher").card
    bars: dock ? [dock] : []
    edge: "bottom"
    align: "center"
    keyboard: true
    panelWidth: Math.min(640, modelData.width - 40)
    panelHeight: Math.min(Math.round(modelData.height * 0.7), modelData.height - N.statusHeight - 140)

    onOpenChanged: if (open) {
        field.text = "";
        root.current = 0;
        grid.positionViewAtBeginning();
        Qt.callLater(() => field.forceActiveFocus());
    }

    Rectangle {
        id: search

        x: 20
        y: 20
        width: parent.width - 40
        height: 46
        radius: 23
        color: root.c.raised
        border.width: field.activeFocus ? 1 : 0
        border.color: root.c.text

        PhosphorIcon {
            id: glass

            x: 16
            anchors.verticalCenter: parent.verticalCenter
            name: "magnifying_glass"
            size: 18
            color: root.c.muted
        }

        TextInput {
            id: field

            anchors.left: glass.right
            anchors.leftMargin: 12
            anchors.right: parent.right
            anchors.rightMargin: 18
            anchors.verticalCenter: parent.verticalCenter
            color: root.c.text
            selectionColor: Theme.withAlpha(N.red, 0.5)
            selectedTextColor: root.c.text
            font.family: "Space Grotesk"
            font.pixelSize: 16
            clip: true
            onTextChanged: {
                root.current = 0;
                grid.positionViewAtBeginning();
            }

            Keys.onPressed: event => {
                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                    root.launch(root.current);
                else if (event.key === Qt.Key_Down)
                    root.move(root.columns);
                else if (event.key === Qt.Key_Up)
                    root.move(-root.columns);
                else if (event.key === Qt.Key_Right && field.cursorPosition === field.text.length)
                    root.move(1);
                else if (event.key === Qt.Key_Left && field.cursorPosition === 0)
                    root.move(-1);
                else if (event.key === Qt.Key_Tab)
                    root.move(1);
                else if (event.key === Qt.Key_Backtab)
                    root.move(-1);
                else
                    return;
                event.accepted = true;
            }

            DotText {
                anchors.verticalCenter: parent.verticalCenter
                visible: field.text === ""
                text: "SEARCH"
                size: 17
                color: root.c.muted
            }
        }
    }

    GridView {
        id: grid

        x: 12
        y: search.y + search.height + 14
        width: parent.width - 24
        height: parent.height - y - 12
        clip: true
        cellWidth: width / root.columns
        cellHeight: 96
        model: root.shown
        currentIndex: root.current
        boundsBehavior: Flickable.StopAtBounds

        delegate: Item {
            id: cell

            required property var modelData
            required property int index
            readonly property bool picked: index === root.current

            width: grid.cellWidth
            height: grid.cellHeight

            Rectangle {
                anchors.fill: parent
                anchors.margins: 4
                radius: 18
                color: cell.picked ? root.c.raised : "transparent"
                border.width: cell.picked ? 1 : 0
                border.color: root.c.line
            }

            IconImage {
                id: icon

                anchors.horizontalCenter: parent.horizontalCenter
                y: 14
                implicitSize: 40
                source: Quickshell.iconPath(cell.modelData.icon || "", "application-x-executable")
                asynchronous: true
                layer.enabled: true
                layer.effect: MultiEffect {
                    saturation: -1
                    contrast: 0.1
                }
            }

            // The app's name, from its desktop entry: plain text.
            Text {
                x: 6
                y: icon.y + icon.height + 8
                width: parent.width - 12
                horizontalAlignment: Text.AlignHCenter
                text: cell.modelData.name
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
                font.family: "Space Grotesk"
                font.pixelSize: 11
                color: root.c.text
            }

            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onEntered: root.current = cell.index
                onClicked: m => {
                    if (m.button === Qt.RightButton)
                        root.openAppMenu(cell.modelData, cell, m);
                    else
                        root.launch(cell.index);
                }
            }
        }

        Text {
            anchors.centerIn: parent
            visible: root.shown.length === 0
            text: "Nothing matches “" + field.text + "”"
            textFormat: Text.PlainText
            font.family: "Space Grotesk"
            color: root.c.muted
        }
    }

    // Monochrome: the row under the pointer white (black on light).
    ContextMenu {
        id: appMenu

        fill: root.c.raised
        line: root.c.line
        ink: root.c.text
        mutedInk: root.c.muted
        hoverFill: root.c.on
        hoverInk: root.c.onInk
        radius: 16
        rowRadius: 10
        fontFamily: "Space Grotesk"
    }
}
