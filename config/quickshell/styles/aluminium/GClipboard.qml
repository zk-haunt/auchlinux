import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.common
import qs.services
import qs.widgets
import "m3.js" as M3

// aluminium's clipboard (Super+V; Super+Shift+V pinned): a panel from the
// taskbar with your copies as cards, three a row, newest first; the same
// history as services/Clipboard.qml ("Full list" opens that one).
//   type          search            arrows    move
//   Enter         paste into the window you were in
//   Shift+Enter   copy only           Ctrl+P   pin or unpin
//   Delete        remove              Tab      All, Pinned, Images
//   Esc           close
GPanel {
    id: root

    property var taskbar: null
    property int current: 0
    readonly property string mode: Bus.cardPage === "pins" ? "pinned" : modeChoice
    property string modeChoice: "all"
    readonly property int columns: 3
    readonly property int tileHeight: 118

    // Cards: { entry } or { pin }, filtered by the search.
    readonly property var cards: {
        const q = field.text.trim().toLowerCase();
        const has = s => !q || s.toLowerCase().includes(q);
        if (mode === "pinned")
            return Clipboard.pins.filter(p => has(p.text)).map(p => ({ pin: p }));
        const list = mode === "images" ? Clipboard.images : Clipboard.visibleEntries;
        return list.filter(e => e.image ? has("image " + e.image.format) : has(e.text)).map(e => ({ entry: e }));
    }

    function pick(i, copyOnly) {
        const c = cards[i];
        if (!c)
            return;
        Bus.card = "";
        if (c.pin)
            Clipboard.usePin(c.pin, copyOnly);
        else
            Clipboard.use(c.entry, copyOnly);
    }

    function togglePin(c) {
        if (c?.pin)
            Clipboard.unpin(c.pin);
        else if (c?.entry && !c.entry.image && !c.entry.binary && !Clipboard.isPinned(c.entry))
            Clipboard.pin(c.entry);
    }

    function drop(c) {
        if (c?.pin)
            Clipboard.unpin(c.pin);
        else if (c?.entry)
            Clipboard.remove(c.entry);
    }

    function move(by) {
        if (cards.length === 0)
            return;
        current = Math.max(0, Math.min(cards.length - 1, current + by));
        grid.positionViewAtIndex(current, GridView.Contain);
    }

    // a link's site, for its card's footer
    function siteOf(text) {
        const m = /^\s*https?:\/\/(?:www\.)?([^\/\s?#]+)/i.exec(text ?? "");
        return m ? m[1] : "";
    }

    name: Style.route("clipboard").card
    bars: taskbar ? [taskbar] : []
    edge: "bottom"
    align: "center"
    keyboard: true
    panelWidth: Math.min(600, modelData.width - 2 * M3.sideMargin)
    panelHeight: Math.min(560, modelData.height - M3.statusHeight - M3.taskbarHeight - 40)

    onOpenChanged: if (open) {
        field.text = "";
        current = 0;
        if (Bus.cardPage !== "pins" && modeChoice === "pinned")
            modeChoice = "all";
        Clipboard.refresh();
        grid.positionViewAtBeginning();
        Qt.callLater(() => field.forceActiveFocus());
    }
    onModeChanged: current = 0

    // ── The head: search, then All / Pinned / Images ──────────────────────
    Rectangle {
        id: search

        x: 20
        y: 20
        width: parent.width - 40
        height: 44
        radius: 22
        color: Theme.surfaceContainerHighest
        border.width: field.activeFocus ? 2 : 0
        border.color: Theme.primary

        MIcon {
            id: glass

            x: 14
            anchors.verticalCenter: parent.verticalCenter
            name: "content_paste_search"
            size: 20
            color: Theme.textMuted
        }

        TextInput {
            id: field

            anchors.left: glass.right
            anchors.leftMargin: 10
            anchors.right: parent.right
            anchors.rightMargin: 18
            anchors.verticalCenter: parent.verticalCenter
            color: Theme.text
            selectionColor: Theme.withAlpha(Theme.primary, 0.4)
            selectedTextColor: Theme.text
            font.family: Theme.font
            font.pixelSize: 15
            clip: true
            onTextChanged: root.current = 0

            Keys.onPressed: event => {
                const c = root.cards[root.current];
                const ctrl = event.modifiers & Qt.ControlModifier;
                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                    root.pick(root.current, event.modifiers & Qt.ShiftModifier);
                else if (event.key === Qt.Key_Down)
                    root.move(root.columns);
                else if (event.key === Qt.Key_Up)
                    root.move(-root.columns);
                else if (event.key === Qt.Key_Right && field.cursorPosition === field.text.length)
                    root.move(1);
                else if (event.key === Qt.Key_Left && field.cursorPosition === 0)
                    root.move(-1);
                else if (event.key === Qt.Key_Delete && field.text === "")
                    root.drop(c);
                else if (ctrl && event.key === Qt.Key_P)
                    root.togglePin(c);
                else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
                    const order = ["all", "pinned", "images"];
                    const i = order.indexOf(root.mode) + (event.key === Qt.Key_Tab ? 1 : 2);
                    Bus.cardPage = "";
                    root.modeChoice = order[i % 3];
                } else
                    return;
                event.accepted = true;
            }

            Label {
                anchors.verticalCenter: parent.verticalCenter
                visible: field.text === ""
                text: "Search the clipboard…"
                font.pixelSize: 15
                color: Theme.textMuted
            }
        }
    }

    Row {
        id: chips

        x: 20
        y: search.y + search.height + 12
        spacing: 8

        Repeater {
            model: [["all", "All", Clipboard.visibleEntries.length], ["pinned", "Pinned", Clipboard.pins.length], ["images", "Images", Clipboard.images.length]]

            Rectangle {
                id: chip

                required property var modelData
                readonly property bool on: root.mode === modelData[0]

                width: chipLabel.implicitWidth + 28
                height: 32
                radius: 8
                color: on ? Theme.secondaryContainer : chipMouse.containsMouse ? Theme.hoverLayer : "transparent"
                border.width: on ? 0 : 1
                border.color: Theme.withAlpha(Theme.text, 0.18)

                Label {
                    id: chipLabel
                    anchors.centerIn: parent
                    text: chip.modelData[1] + (chip.modelData[2] ? "  " + chip.modelData[2] : "")
                    font.pixelSize: 13
                    font.weight: Font.Medium
                    color: chip.on ? Theme.secondaryContainerContent : Theme.text
                }

                MouseArea {
                    id: chipMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        Bus.cardPage = "";
                        root.modeChoice = chip.modelData[0];
                        field.forceActiveFocus();
                    }
                }
            }
        }
    }

    // the other styles' list, with marking and the preview pane
    GButton {
        anchors.right: parent.right
        anchors.rightMargin: 20
        y: chips.y
        width: fullLabel.implicitWidth + 24
        height: 32
        onClicked: Bus.card = "clipboard"

        Label {
            id: fullLabel
            anchors.centerIn: parent
            text: "Full list"
            font.pixelSize: 13
            color: Theme.primary
        }
    }

    // ── The cards ─────────────────────────────────────────────────────────
    GridView {
        id: grid

        x: 14
        y: chips.y + chips.height + 12
        width: parent.width - 28
        height: parent.height - y - 40
        clip: true
        cellWidth: width / root.columns
        cellHeight: root.tileHeight + 12
        model: root.cards
        currentIndex: root.current
        boundsBehavior: Flickable.StopAtBounds

        delegate: Item {
            id: cell

            required property var modelData
            required property int index
            readonly property var entry: modelData.entry ?? null
            readonly property var pin: modelData.pin ?? null
            readonly property bool picture: !!entry?.image
            readonly property bool picked: index === root.current
            readonly property string body: pin ? pin.text : entry?.binary ? "Binary data" : entry?.text ?? ""
            readonly property string site: picture ? "" : root.siteOf(body)
            readonly property bool pinned: !!pin || (!!entry && !picture && Clipboard.isPinned(entry))

            width: grid.cellWidth
            height: grid.cellHeight

            Rectangle {
                id: tile

                x: 6
                y: 6
                width: parent.width - 12
                height: root.tileHeight
                radius: 16
                color: cell.picked ? Theme.secondaryContainer : Theme.surfaceContainerHigh
                border.width: cell.picked ? 2 : 0
                border.color: Theme.primary
                clip: true

                // a picture fills its card
                ClippingRectangle {
                    anchors.fill: parent
                    anchors.margins: cell.picked ? 2 : 0
                    radius: tile.radius - anchors.margins
                    visible: cell.picture
                    color: "transparent"

                    Image {
                        anchors.fill: parent
                        source: cell.picture ? (cell.entry.thumb ?? "") : ""
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        sourceSize.width: 360
                    }
                }

                // a text: its first lines, as copied (plain text)
                Label {
                    x: 14
                    y: 12
                    width: parent.width - 28
                    height: parent.height - 24 - (foot.visible ? foot.height + 4 : 0)
                    visible: !cell.picture
                    verticalAlignment: Text.AlignTop
                    text: cell.body
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    elide: Text.ElideRight
                    maximumLineCount: foot.visible ? 3 : 4
                    font.pixelSize: 13
                    lineHeight: 1.1
                    color: cell.picked ? Theme.secondaryContainerContent : Theme.text
                }

                // a link's site, a picture's size, a pin
                Row {
                    id: foot

                    x: 14
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 10
                    spacing: 6
                    visible: cell.site !== "" || cell.picture

                    MIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        name: cell.picture ? "image" : "link"
                        size: 15
                        color: cell.picture ? "white" : Theme.primary
                    }

                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        text: cell.picture ? `${cell.entry.image.width}×${cell.entry.image.height}` : cell.site
                        textFormat: Text.PlainText
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        color: cell.picture ? "white" : Theme.primary
                        style: cell.picture ? Text.Outline : Text.Normal
                        styleColor: Qt.rgba(0, 0, 0, 0.5)
                    }
                }

                MIcon {
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.margins: 10
                    visible: cell.pinned && !tileMouse.containsMouse
                    name: "push_pin"
                    fill: 1
                    size: 16
                    color: Theme.primary
                }
            }

            MouseArea {
                id: tileMouse

                anchors.fill: tile
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onEntered: root.current = cell.index
                onClicked: m => root.pick(cell.index, m.modifiers & Qt.ShiftModifier)

                // on hover: pin and remove (inside it, so it stays hovered)
                Row {
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 6
                    spacing: 4
                    visible: tileMouse.containsMouse

                    Repeater {
                        model: [
                            { id: "pin", icon: "push_pin", show: !cell.picture && !cell.entry?.binary, on: cell.pinned },
                            { id: "remove", icon: "close", show: true, on: false }
                        ]

                        Rectangle {
                            id: action

                            required property var modelData

                            visible: modelData.show
                            width: 28
                            height: 28
                            radius: 14
                            color: actionMouse.containsMouse ? Theme.primary : Theme.withAlpha(Theme.surfaceContainerHighest, 0.92)

                            MIcon {
                                anchors.centerIn: parent
                                name: action.modelData.icon
                                fill: action.modelData.on ? 1 : 0
                                size: 16
                                color: actionMouse.containsMouse ? Theme.primaryContent : Theme.text
                            }

                            MouseArea {
                                id: actionMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: action.modelData.id === "pin" ? root.togglePin(cell.modelData) : root.drop(cell.modelData)
                            }
                        }
                    }
                }
            }
        }

        SmoothWheel {
            flickable: grid
        }
    }

    Column {
        anchors.centerIn: grid
        spacing: 8
        visible: root.cards.length === 0 && !Clipboard.loading

        MIcon {
            anchors.horizontalCenter: parent.horizontalCenter
            name: root.mode === "pinned" ? "push_pin" : root.mode === "images" ? "image" : "content_paste"
            size: 40
            color: Theme.textMuted
        }

        Label {
            anchors.horizontalCenter: parent.horizontalCenter
            text: field.text !== "" ? "Nothing matches" : root.mode === "pinned" ? "No pinned texts: Ctrl+P pins one" : root.mode === "images" && Prefs.clipHideImages ? "Pictures are kept out (Settings → General → Work safety)" : root.mode === "images" ? "No pictures copied" : "Nothing copied yet"
            color: Theme.textMuted
        }
    }

    // ── The keys ──────────────────────────────────────────────────────────
    Label {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 12
        text: "↵ paste   ⇧↵ copy   ^P pin   del remove   tab view   esc close"
        font.pixelSize: 11
        color: Theme.textMuted
    }
}
