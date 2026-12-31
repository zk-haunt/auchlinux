import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets
import qs.common
import qs.services
import qs.widgets

// Window for the scripts' menus: under the bar like the cards, or above a
// taskbar. Takes the keyboard; a click outside cancels.
// Between two menus of one script it is held (mapped, faded, grab kept):
// reopening re-armed the focus grab, which cleared at once and cancelled the
// new menu. A clear right after arming is ignored for the same reason.
// A menu opened from a card gets "‹ Back" (Bus.menuFrom).
DropWindow {
    id: root

    readonly property bool shown: Menus.open && !Menus.hosted && onScreen
    readonly property bool held: shown || linger.running
    property real armedAt: 0

    open: held
    cardView: view
    floatEdge: Theme.flyoutEdge === "bottom" ? "bottom" : "top"

    WlrLayershell.namespace: "auch-menu"

    onShownChanged: {
        if (shown) {
            linger.stop();
            // Back only if the card closed just now
            if (Bus.menuFrom && Date.now() - Bus.menuFrom.at > 4000)
                Bus.menuFrom = null;
        } else {
            linger.restart();
        }
    }
    onHeldChanged: if (!held && !Menus.open) Bus.menuFrom = null

    // time for a script to build its next menu
    Timer {
        id: linger
        interval: 700
    }

    HyprlandFocusGrab {
        active: root.held
        windows: [root]
        onActiveChanged: if (active) root.armedAt = Date.now()
        onCleared: {
            if (Date.now() - root.armedAt < 400) {
                console.info("menu: ignored a focus-grab clear right after arming");
                return;
            }
            if (Menus.open) {
                console.info("menu: cancelled by a click outside it");
                Menus.cancel();
            }
        }
    }

    MenuView {
        id: view
        request: Menus.request
        opacity: root.shown ? 1 : 0
        Behavior on opacity {
            NumberAnimation { duration: Theme.fast }
        }
    }

    // one script menu: prompt, search, message, rows or picture grid
    component MenuView: Rectangle {
        id: view

        property var request: null
        // hanging from the strip: the frame draws the surface
        property bool bare: false
        readonly property var rows: request?.rows ?? []
        readonly property bool inputOnly: request?.input ?? false
        readonly property bool grid: rows.length > 0 && rows.every(r => r.icon)
        readonly property bool markup: request?.markup ?? false
        readonly property int rowHeight: Theme.menu.row
        readonly property int visibleRows: 9
        // Eclipse: the field as its launcher's (launcher/Launcher.qml): a soft
        // box, no accent ring, the prompt as the text it shows while empty
        readonly property bool eclipse: Style.current === "eclipse"

        // set only by reset(): a password stays dots while fading
        property bool masked: false

        // indices of `rows` matching the text
        property var shown: []
        property int current: 0

        function searchText(r) {
            return Markup.plain(r.text + " " + (r.meta ?? ""));
        }

        function refilter() {
            const rows = view.request?.rows ?? [];
            const typed = field.text;
            const insensitive = request?.caseInsensitive ?? false;
            const prefix = request?.matching === "prefix";
            const tokens = (insensitive ? typed.toLowerCase() : typed).split(/\s+/).filter(t => t);
            const out = [];
            for (let i = 0; i < rows.length; i++) {
                let hay = searchText(rows[i]);
                if (insensitive)
                    hay = hay.toLowerCase();
                const words = prefix ? hay.split(/[\s.,:;·|()\[\]\/_-]+/) : null;
                if (tokens.every(t => prefix ? words.some(w => w.startsWith(t)) : hay.includes(t)))
                    out.push(i);
            }
            shown = out;
            if (current >= out.length || rows[out[current]]?.nonselectable)
                current = firstSelectable(0, 1);
        }

        function firstSelectable(from, dir) {
            for (let k = 0; k < shown.length; k++) {
                const p = (from + dir * k + shown.length * 2) % shown.length;
                if (!rows[shown[p]]?.nonselectable)
                    return p;
            }
            return 0;
        }

        function move(by) {
            if (shown.length > 0)
                current = firstSelectable((current + by + shown.length) % shown.length, by > 0 ? 1 : -1);
        }

        function pick(pos) {
            const i = shown[pos];
            if (i === undefined || rows[i]?.nonselectable)
                return;
            Menus.accept({ index: i, typed: field.text });
        }

        function submit() {
            if (!inputOnly && shown.length > 0)
                pick(current);
            else if (inputOnly || !(request?.noCustom ?? false))
                Menus.accept({ index: -1, typed: field.text });
        }

        // file path or icon name
        function iconSource(icon) {
            if (!icon)
                return "";
            return icon.startsWith("/") ? "file://" + icon : Quickshell.iconPath(icon, true);
        }

        // new menu: prefilled text and row, deferred a tick
        function reset() {
            if (!request)
                return;
            masked = !!request.password;
            field.text = request.filter ?? "";
            current = 0;
            refilter();
            const want = shown.indexOf(request.selected ?? 0);
            current = want >= 0 ? want : firstSelectable(0, 1);
            field.forceActiveFocus();
        }

        // answered: clear the text (passwords)
        onRequestChanged: {
            if (!request)
                field.text = "";
            Qt.callLater(reset);
        }

        width: grid ? 700 : 640
        height: column.implicitHeight + 28
        radius: Theme.r(30)
        color: bare ? "transparent" : Theme.cardFill
        border.color: bare ? "transparent" : Theme.islandBorder
        border.width: 1

        Column {
            id: column

            x: 14
            y: 14
            width: parent.width - 28
            spacing: view.eclipse ? 12 : 10

            // back to the card it came from
            Item {
                width: parent.width
                height: visible ? 28 : 0
                visible: Bus.menuFrom !== null

                BarButton {
                    anchors.verticalCenter: parent.verticalCenter
                    icon: "\u{F0141}"
                    text: "Back to " + Bus.menuFromName()
                    onClicked: {
                        const from = Bus.menuFrom;
                        Menus.cancel();
                        Bus.reopen(from);
                    }
                }
            }

            // ── Prompt and field ──
            Search.Box {
                id: searchBox

                width: parent.width
                height: view.eclipse ? 40 : Theme.menu.field
                radius: view.eclipse ? 14 : Theme.pill(height)
                focused: field.activeFocus && !view.eclipse
                underline: Theme.menu.underline

                Rectangle {
                    id: promptChip
                    x: 7
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !view.eclipse && (view.request?.prompt ?? "") !== ""
                    width: visible ? promptLabel.implicitWidth + 24 : 0
                    height: parent.height - 14
                    radius: Theme.pill(height)
                    color: Theme.withAlpha(Theme.primary, 0.16)

                    Label {
                        id: promptLabel
                        anchors.centerIn: parent
                        text: view.request?.prompt ?? ""
                        font.weight: Font.Bold
                        color: Theme.primary
                    }
                }

                Icon {
                    id: glass
                    x: promptChip.visible ? promptChip.x + promptChip.width + 12 : searchBox.plain ? Math.round(26 - width / 2) : view.eclipse ? 16 : 18
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !view.inputOnly
                    text: "\u{F0349}"
                    font.pixelSize: view.eclipse ? 16 : 17
                    color: Theme.textMuted
                }

                TextInput {
                    id: field

                    anchors.left: glass.visible ? glass.right : promptChip.right
                    anchors.leftMargin: glass.visible ? (searchBox.plain && !promptChip.visible ? 50 - glass.x - glass.width : view.eclipse ? 14 : 12) : (promptChip.visible ? 14 : view.eclipse ? 9 : 20)
                    anchors.right: parent.right
                    anchors.rightMargin: 20
                    anchors.verticalCenter: parent.verticalCenter
                    color: Theme.text
                    selectionColor: Theme.withAlpha(Theme.primary, 0.4)
                    selectedTextColor: Theme.text
                    font.family: Theme.font
                    font.pixelSize: view.eclipse ? 14 : 15
                    echoMode: view.masked ? TextInput.Password : TextInput.Normal
                    clip: true

                    onTextChanged: if (!view.inputOnly) view.refilter()

                    Keys.onPressed: event => {
                        const ctrl = event.modifiers & Qt.ControlModifier;
                        const across = view.grid ? 4 : 1;
                        if (event.key === Qt.Key_Escape)
                            Menus.cancel();
                        else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                            view.submit();
                        else if (event.key === Qt.Key_Down || event.key === Qt.Key_Tab || (ctrl && event.key === Qt.Key_J))
                            view.move(across);
                        else if (event.key === Qt.Key_Up || event.key === Qt.Key_Backtab || (ctrl && event.key === Qt.Key_K))
                            view.move(-across);
                        else if (view.grid && event.key === Qt.Key_Right && field.cursorPosition === field.text.length)
                            view.move(1);
                        else if (view.grid && event.key === Qt.Key_Left && field.cursorPosition === 0)
                            view.move(-1);
                        else if (event.key === Qt.Key_PageDown)
                            view.move(view.visibleRows);
                        else if (event.key === Qt.Key_PageUp)
                            view.move(-view.visibleRows);
                        else
                            return;
                        event.accepted = true;
                    }

                    Search.Hint {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: field.text === ""
                        pixelSize: view.eclipse ? 16 : 15
                        parts: [view.eclipse && (view.request?.prompt ?? "") !== "" ? view.request.prompt : view.inputOnly ? "Type here" : "Type to filter"]
                    }
                }
            }

            // ── Message ──
            Label {
                width: parent.width
                visible: text !== ""
                leftPadding: 10
                rightPadding: 10
                text: Markup.pango(view.request?.mesg ?? "")
                textFormat: Text.StyledText
                wrapMode: Text.Wrap
                font.weight: Font.Normal
                lineHeight: 1.15
                color: Theme.textMuted
            }

            // ── Rows ──
            ListView {
                id: list

                width: parent.width
                height: Math.min(view.shown.length, view.visibleRows) * view.rowHeight
                visible: !view.inputOnly && !view.grid
                clip: true
                model: visible ? view.shown : []
                currentIndex: view.current
                highlightMoveDuration: 100
                boundsBehavior: Flickable.StopAtBounds

                // picked: accent tint, or a light fill with an accent bar
                highlight: Rectangle {
                    radius: Theme.menu.rowRadius
                    color: Theme.menu.indicator ? Theme.hoverLayer : Theme.withAlpha(Theme.primary, 0.14)

                    Rectangle {
                        visible: Theme.menu.indicator
                        anchors.verticalCenter: parent.verticalCenter
                        width: 3
                        height: 16
                        radius: 1.5
                        color: Theme.primary
                    }
                }

                delegate: Item {
                    id: row

                    required property int modelData
                    required property int index
                    readonly property var entry: view.rows[modelData] ?? {}

                    width: ListView.view.width
                    height: view.rowHeight
                    opacity: entry.nonselectable ? 0.45 : 1

                    Row {
                        x: 14
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 28
                        spacing: 12

                        IconImage {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: !!row.entry.icon
                            implicitSize: 24
                            source: view.iconSource(row.entry.icon)
                        }

                        Label {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - (row.entry.icon ? 36 : 0)
                            text: view.markup || row.entry.display ? Markup.pango(row.entry.display ?? row.entry.text ?? "") : (row.entry.text ?? "")
                            textFormat: view.markup || row.entry.display ? Text.StyledText : Text.PlainText
                            elide: Text.ElideRight
                            color: row.index === view.current ? Theme.text : Theme.withAlpha(Theme.text, 0.88)
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: row.entry.nonselectable ? Qt.ArrowCursor : Qt.PointingHandCursor
                        onEntered: if (!row.entry.nonselectable) view.current = row.index
                        onClicked: view.pick(row.index)
                    }
                }

                SmoothWheel {
                    flickable: list
                }
            }

            // ── Pictures ──
            GridView {
                id: gridView

                width: parent.width
                height: Math.min(Math.ceil(view.shown.length / 4), 3) * cellHeight
                visible: !view.inputOnly && view.grid
                clip: true
                cellWidth: width / 4
                cellHeight: 150
                model: visible ? view.shown : []
                currentIndex: view.current
                boundsBehavior: Flickable.StopAtBounds

                delegate: Item {
                    id: cell

                    required property int modelData
                    required property int index
                    readonly property var entry: view.rows[modelData] ?? {}
                    readonly property bool selected: index === view.current

                    width: gridView.cellWidth
                    height: gridView.cellHeight

                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: 4
                        radius: Theme.r(18)
                        color: cell.selected ? Theme.withAlpha(Theme.primary, 0.16) : "transparent"
                        border.color: cell.selected ? Theme.withAlpha(Theme.primary, 0.6) : "transparent"
                        border.width: 1.5
                    }

                    Rectangle {
                        x: 12
                        y: 12
                        width: parent.width - 24
                        height: 92
                        radius: Theme.r(12)
                        color: Theme.tileFill
                        clip: true

                        Image {
                            anchors.fill: parent
                            source: view.iconSource(cell.entry.icon)
                            sourceSize.width: 320
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                        }
                    }

                    Label {
                        x: 12
                        y: 112
                        width: parent.width - 24
                        text: Markup.plain(cell.entry.display ?? cell.entry.text)
                        elide: Text.ElideMiddle
                        horizontalAlignment: Text.AlignHCenter
                        font.pixelSize: Theme.smallSize
                        color: cell.selected ? Theme.primary : Theme.textMuted
                    }

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: view.current = cell.index
                        onClicked: view.pick(cell.index)
                    }
                }

                SmoothWheel {
                    flickable: gridView
                }
            }

            Label {
                width: parent.width
                visible: !view.inputOnly && view.shown.length === 0
                horizontalAlignment: Text.AlignHCenter
                topPadding: 8
                bottomPadding: 8
                text: "Nothing matches “" + field.text + "”"
                font.weight: Font.Normal
                color: Theme.textMuted
            }

            // ── Keys ──
            // type filters; arrows, Tab, Ctrl+J/K move; Enter or click picks; Esc cancels
            Row {
                anchors.right: parent.right
                rightPadding: 6
                spacing: 14

                Repeater {
                    model: view.inputOnly ? [["↵", "ok"], ["esc", "cancel"]] : [["↑ ↓", "move"], ["↵", "pick"], ["esc", "back"]]

                    Row {
                        required property var modelData
                        spacing: 5

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: key.implicitWidth + 10
                            height: 18
                            radius: Theme.r(6)
                            color: Theme.tileFillHigh

                            Label {
                                id: key
                                anchors.centerIn: parent
                                text: modelData[0]
                                font.pixelSize: 10
                                font.weight: Font.Bold
                                color: Theme.textMuted
                            }
                        }

                        Label {
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData[1]
                            font.pixelSize: 10
                            font.weight: Font.Normal
                            color: Theme.textMuted
                        }
                    }
                }
            }
        }
    }
}
