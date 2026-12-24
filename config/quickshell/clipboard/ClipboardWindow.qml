import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.common
import qs.widgets
import qs.services

// Clipboard history window, under the bar (ClipboardView). Super+V: all;
// Super+Shift+V: pinned. Esc or a click outside closes.
DropWindow {
    id: root

    open: (Bus.card === "clipboard" || Bus.card === "pins") && onScreen
    cardView: view

    WlrLayershell.namespace: "auch-clipboard"

    HyprlandFocusGrab {
        active: root.open
        windows: [root]
        onCleared: if (Bus.card === "clipboard" || Bus.card === "pins") Bus.card = ""
    }

    // Super+Shift+V while open toggles pins
    Connections {
        target: Bus
        function onCardChanged() {
            if (Bus.card === "pins")
                view.mode = "pinned";
            else if (Bus.card === "clipboard")
                view.mode = "all";
        }
    }

    ClipboardView {
        id: view
        open: root.open
    }

    // Clipboard view (data in services/Clipboard.qml):
    // search, views (all, pinned, images), entries.
    //   Enter        paste into the previous window   Shift+Enter  copy only
    //   Up/Down      move                             Tab          next view
    //   Ctrl+P       save as a snippet                Delete       delete (unpin)
    //   Alt+O        OCR an image                     Alt+Q        QR read/make
    //   F3           preview pane                     Esc          unmark, clear, close
    // Marking (Enter pastes them joined, Delete deletes, Ctrl+P saves):
    //   Ctrl+Space/Insert  mark   Shift+Up/Down  run   Ctrl+A  all   Ctrl/Shift+click
    // Clear history keeps pins; in Images it deletes only pictures.
    component ClipboardView: Rectangle {
        id: view

        property bool open: false
        // hanging from the strip: the frame draws the surface
        property bool bare: false
        // "all", "pinned" or "images"
        property string mode: "all"
        property int current: 0
        // Clear asks twice: a separate click within a few seconds (not a double-click)
        property bool wipeArmed: false
        property real wipeArmedAt: 0
        // marked keys ("e<id>", "p<line>") in order; `anchor`: Shift run start
        property var marked: []
        property int anchor: -1
        // preview text, once read
        readonly property bool preview: Prefs.clipPreview
        property string fullText: ""
        property string fullFor: ""

        readonly property var modes: Clipboard.pins.length > 0 ? [["all", "All"], ["pinned", "Pinned"], ["images", "Images"]] : [["all", "All"], ["images", "Images"]]
        readonly property int rowHeight: mode === "images" ? 112 : 56
        readonly property int visibleRows: mode === "images" ? 4 : 7

        // { entry } or { pin }, filtered
        readonly property var rows: {
            const q = search.text.trim().toLowerCase();
            const has = s => !q || s.toLowerCase().includes(q);
            if (mode === "pinned")
                return Clipboard.pins.filter(p => has(p.text)).map(p => ({ pin: p }));
            const list = mode === "images" ? Clipboard.images : Clipboard.visibleEntries;
            return list.filter(e => e.image ? has("image " + e.image.format) : has(e.text)).map(e => ({ entry: e }));
        }
        readonly property var selected: rows[current] ?? null
        readonly property var markedRows: marked.map(k => rows.find(r => keyOf(r) === k)).filter(r => r)

        function keyOf(row) {
            return row?.pin ? "p" + row.pin.line : row?.entry ? "e" + row.entry.id : "";
        }

        function isMarked(row) {
            return marked.includes(keyOf(row));
        }

        function toggleMark(row) {
            const k = keyOf(row);
            if (!k)
                return;
            marked = marked.includes(k) ? marked.filter(m => m !== k) : marked.concat([k]);
            anchor = current;
        }

        // run from the anchor to `to`
        function markTo(to) {
            if (anchor < 0)
                anchor = current;
            current = Math.max(0, Math.min(rows.length - 1, to));
            const a = Math.min(anchor, current), b = Math.max(anchor, current);
            const run = rows.slice(a, b + 1).map(keyOf);
            marked = marked.filter(k => !run.includes(k)).concat(anchor <= current ? run : run.slice().reverse());
        }

        function markAll() {
            marked = marked.length === rows.length ? [] : rows.map(keyOf);
        }

        function unmark() {
            marked = [];
            anchor = -1;
        }

        function close() {
            Bus.card = "";
        }

        function move(by) {
            if (rows.length > 0)
                current = Math.max(0, Math.min(rows.length - 1, current + by));
        }

        function cycle(by) {
            const i = modes.findIndex(m => m[0] === mode);
            mode = modes[(i + by + modes.length) % modes.length][0];
        }

        function use(row, copyOnly) {
            if (markedRows.length > 0) {
                const pins = markedRows.filter(r => r.pin).map(r => r.pin);
                const entries = markedRows.filter(r => r.entry).map(r => r.entry);
                close();
                if (pins.length)
                    Clipboard.usePins(pins, copyOnly);
                else
                    Clipboard.useMany(entries, copyOnly);
                return;
            }
            if (!row)
                return;
            close();
            if (row.pin)
                Clipboard.usePin(row.pin, copyOnly);
            else
                Clipboard.use(row.entry, copyOnly);
        }

        // texts saved as snippets; old pins unpinned
        function togglePin(row) {
            if (markedRows.length > 0) {
                Snippets.fromClipboard(markedRows.filter(r => r.entry && !r.entry.image && !r.entry.binary).map(r => r.entry.id));
                unmark();
                return;
            }
            if (!row)
                return;
            if (row.pin)
                Clipboard.unpin(row.pin);
            else if (!row.entry.image && !row.entry.binary)
                Snippets.fromClipboard([row.entry.id]);
        }

        function remove(row) {
            if (markedRows.length > 0) {
                const pins = markedRows.filter(r => r.pin).map(r => r.pin);
                const entries = markedRows.filter(r => r.entry).map(r => r.entry);
                if (pins.length)
                    Clipboard.unpinMany(pins);
                if (entries.length)
                    Clipboard.removeMany(entries);
                unmark();
                return;
            }
            if (!row)
                return;
            // keep the selection in range
            if (row.pin)
                Clipboard.unpin(row.pin);
            else
                Clipboard.remove(row.entry);
        }

        function scan(row, qr) {
            // text: its QR code in the tools card
            if (qr && row?.entry && !row.entry.image && !row.entry.binary) {
                Clipboard.fullText(row.entry, t => {
                    close();
                    Bus.qrText = t;
                    Bus.show("hub");
                    Bus.cardPage = "qr";
                });
                return;
            }
            if (!row?.entry?.image)
                return;
            close();
            if (qr)
                Clipboard.qr(row.entry);
            else
                Clipboard.ocr(row.entry);
        }

        onOpenChanged: {
            if (open) {
                search.text = "";
                current = 0;
                wipeArmed = false;
                unmark();
                Clipboard.refresh();
                search.forceActiveFocus();
            }
        }
        onModeChanged: {
            wipeArmed = false;
            unmark();
            current = 0;
            list.positionViewAtBeginning();
        }
        onRowsChanged: if (current >= rows.length) current = Math.max(0, rows.length - 1)

        // read once the selection settles
        onSelectedChanged: readFull.restart()
        onPreviewChanged: readFull.restart()

        Timer {
            id: readFull
            interval: 120
            onTriggered: {
                const row = view.selected, k = view.keyOf(row);
                if (!view.preview || !row || k === view.fullFor)
                    return;
                if (row.pin) {
                    view.fullText = row.pin.text;
                    view.fullFor = k;
                } else if (!row.entry.image && !row.entry.binary) {
                    Clipboard.fullText(row.entry, t => {
                        if (view.keyOf(view.selected) === k) {
                            view.fullText = t;
                            view.fullFor = k;
                        }
                    });
                } else {
                    view.fullText = "";
                    view.fullFor = k;
                }
            }
        }

        Timer {
            id: disarm
            interval: 4000
            onTriggered: view.wipeArmed = false
        }

        width: 640 + (preview ? 380 : 0)
        height: column.implicitHeight + 28
        Behavior on width {
            NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
        }
        radius: 30
        color: bare ? "transparent" : Theme.cardFill
        border.color: Theme.islandBorder
        border.width: bare ? 0 : 1
        opacity: view.open || view.bare ? 1 : 0
        transform: Translate {
            y: view.open || view.bare ? 0 : -12
            Behavior on y {
                NumberAnimation { duration: Theme.normal; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.emphasized }
            }
        }
        Behavior on opacity {
            NumberAnimation { duration: Theme.normal; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.emphasized }
        }

        Column {
            id: column

            x: 14
            y: 14
            width: 612
            spacing: 10

            // ── Search ────────────────────────────────────────────────────
            Search.Box {
                width: parent.width
                height: 52
                radius: height / 2
                focused: search.activeFocus

                Icon {
                    id: glyph
                    x: 18
                    anchors.verticalCenter: parent.verticalCenter
                    text: "\u{F0147}"
                    font.pixelSize: 19
                    color: Theme.primary
                }

                TextInput {
                    id: search

                    anchors.left: glyph.right
                    anchors.leftMargin: 14
                    anchors.right: count.left
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    color: Theme.text
                    selectionColor: Theme.withAlpha(Theme.primary, 0.4)
                    selectedTextColor: Theme.text
                    font.family: Theme.font
                    font.pixelSize: 16
                    font.weight: Font.Medium
                    clip: true
                    focus: view.open

                    onTextChanged: {
                        view.current = 0;
                        list.positionViewAtBeginning();
                    }

                    Keys.onPressed: event => {
                        const ctrl = event.modifiers & Qt.ControlModifier;
                        const alt = event.modifiers & Qt.AltModifier;
                        const shift = event.modifiers & Qt.ShiftModifier;
                        if (event.key === Qt.Key_Escape) {
                            if (view.marked.length)
                                view.unmark();
                            else if (search.text)
                                search.text = "";
                            else
                                view.close();
                        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                            view.use(view.selected, shift);
                        } else if (shift && event.key === Qt.Key_Down) {
                            view.markTo(view.current + 1);
                        } else if (shift && event.key === Qt.Key_Up) {
                            view.markTo(view.current - 1);
                        } else if (event.key === Qt.Key_Down || (ctrl && event.key === Qt.Key_J)) {
                            view.anchor = -1;
                            view.move(1);
                        } else if (event.key === Qt.Key_Up || (ctrl && event.key === Qt.Key_K)) {
                            view.anchor = -1;
                            view.move(-1);
                        } else if ((ctrl && event.key === Qt.Key_Space) || event.key === Qt.Key_Insert) {
                            view.toggleMark(view.selected);
                            if (event.key === Qt.Key_Insert)
                                view.move(1);
                        } else if (ctrl && event.key === Qt.Key_A) {
                            view.markAll();
                        } else if (event.key === Qt.Key_F3) {
                            Prefs.clipPreview = !Prefs.clipPreview;
                        } else if (event.key === Qt.Key_PageDown) {
                            view.move(view.visibleRows);
                        } else if (event.key === Qt.Key_PageUp) {
                            view.move(-view.visibleRows);
                        } else if (event.key === Qt.Key_Tab) {
                            view.cycle(1);
                        } else if (event.key === Qt.Key_Backtab) {
                            view.cycle(-1);
                        } else if (ctrl && event.key === Qt.Key_P) {
                            view.togglePin(view.selected);
                        } else if (event.key === Qt.Key_Delete) {
                            view.remove(view.selected);
                        } else if (alt && event.key === Qt.Key_O) {
                            view.scan(view.selected, false);
                        } else if (alt && event.key === Qt.Key_Q) {
                            view.scan(view.selected, true);
                        } else {
                            return;
                        }
                        event.accepted = true;
                    }

                    Search.Hint {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: search.text === ""
                        pixelSize: 16
                        parts: ["Search the clipboard"]
                    }
                }

                Label {
                    id: count
                    anchors.right: parent.right
                    anchors.rightMargin: 20
                    anchors.verticalCenter: parent.verticalCenter
                    text: view.rows.length + (view.rows.length === 1 ? " item" : " items")
                    font.pixelSize: Theme.smallSize
                    color: Theme.textMuted
                }
            }

            // ── Views ─────────────────────────────────────────────────────
            Item {
                width: parent.width
                height: 32

                Row {
                    x: 4
                    spacing: 8

                    Repeater {
                        model: view.modes

                        Choice {
                            required property var modelData
                            readonly property int n: modelData[0] === "pinned" ? Clipboard.pins.length : modelData[0] === "images" ? Clipboard.images.length : Clipboard.visibleEntries.length
                            text: modelData[1] + (n ? "  " + n : "")
                            selected: view.mode === modelData[0]
                            onClicked: {
                                view.mode = modelData[0];
                                search.forceActiveFocus();
                            }
                        }
                    }
                }

                // clear history (pins stay); Images view: pictures only
                Rectangle {
                    id: wipeButton

                    readonly property bool pictures: view.mode === "images"

                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    visible: pictures ? Clipboard.images.length > 0 : view.mode !== "pinned" && Clipboard.visibleEntries.length > 0
                    width: wipeRow.implicitWidth + 24
                    height: 32
                    radius: 16
                    color: view.wipeArmed ? Theme.errorContainer : wipeArea.containsMouse ? Theme.tileFillHigh : "transparent"

                    Row {
                        id: wipeRow
                        anchors.centerIn: parent
                        spacing: 6

                        Icon {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "\u{F05E9}"
                            font.pixelSize: 14
                            color: view.wipeArmed ? Theme.errorContainerContent : Theme.textMuted
                        }

                        Label {
                            anchors.verticalCenter: parent.verticalCenter
                            text: wipeButton.pictures ? (view.wipeArmed ? "Click again to delete them" : "Delete images") : (view.wipeArmed ? "Click again to clear" : "Clear history")
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            color: view.wipeArmed ? Theme.errorContainerContent : Theme.textMuted
                        }
                    }

                    MouseArea {
                        id: wipeArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (view.wipeArmed) {
                                if (Date.now() - view.wipeArmedAt < 500)
                                    return;
                                view.wipeArmed = false;
                                if (wipeButton.pictures)
                                    Clipboard.removeImages();
                                else
                                    Clipboard.wipe();
                            } else {
                                view.wipeArmed = true;
                                view.wipeArmedAt = Date.now();
                                disarm.restart();
                            }
                            search.forceActiveFocus();
                        }
                        onDoubleClicked: {}
                    }
                }
            }

            // ── Entries ───────────────────────────────────────────────────
            ListView {
                id: list

                width: parent.width
                height: Math.max(1, Math.min(view.rows.length, view.visibleRows)) * view.rowHeight
                clip: true
                model: view.rows
                currentIndex: view.current
                // a new model resets the list index: rebind
                onModelChanged: currentIndex = Qt.binding(() => view.current)
                highlightMoveDuration: 120
                highlightFollowsCurrentItem: true
                boundsBehavior: Flickable.StopAtBounds

                highlight: Rectangle {
                    radius: 18
                    color: Theme.withAlpha(Theme.primary, 0.14)

                    Rectangle {
                        x: 4
                        anchors.verticalCenter: parent.verticalCenter
                        width: 4
                        height: 22
                        radius: 2
                        color: Theme.primary
                    }
                }

                delegate: Item {
                    id: row

                    required property var modelData
                    required property int index
                    readonly property var entry: modelData.entry ?? null
                    readonly property var pin: modelData.pin ?? null
                    readonly property var image: entry?.image ?? null
                    readonly property bool selected: index === view.current
                    readonly property bool big: view.mode === "images"
                    readonly property bool marked: view.marked.includes(view.keyOf(modelData))

                    width: ListView.view.width
                    height: view.rowHeight

                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: 2
                        radius: 16
                        visible: row.marked
                        color: Theme.withAlpha(Theme.tertiary, 0.13)
                        border.width: 1
                        border.color: Theme.withAlpha(Theme.tertiary, 0.45)
                    }

                    // image thumbnail, else an icon tile
                    Rectangle {
                        id: lead

                        x: 16
                        anchors.verticalCenter: parent.verticalCenter
                        width: row.image ? (row.big ? 168 : 68) : 40
                        height: row.image ? (row.big ? 94 : 40) : 40
                        radius: 10
                        color: Theme.tileFill
                        clip: true

                        Image {
                            anchors.fill: parent
                            visible: row.image !== null && source !== ""
                            source: row.entry?.thumb ?? ""
                            sourceSize.width: row.big ? 336 : 136
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                        }

                        Icon {
                            anchors.centerIn: parent
                            visible: !row.image || !row.entry?.thumb
                            text: row.pin ? "\u{F0403}" : row.image ? "\u{F02E9}" : row.entry?.binary ? "\u{F0214}" : "\u{F09A8}"
                            font.pixelSize: 17
                            color: row.pin ? Theme.primary : Theme.textMuted
                        }

                        // marked: tick and order number
                        Rectangle {
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 3
                            width: 18
                            height: 18
                            radius: 9
                            visible: row.marked
                            color: Theme.tertiary

                            Label {
                                anchors.centerIn: parent
                                text: view.marked.indexOf(view.keyOf(row.modelData)) + 1
                                font.pixelSize: 10
                                font.weight: Font.Bold
                                color: Theme.tertiaryContent
                            }
                        }
                    }

                    Column {
                        anchors.left: lead.right
                        anchors.leftMargin: 14
                        anchors.right: actions.left
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2

                        Label {
                            width: parent.width
                            text: row.pin ? row.pin.text.replace(/\s+/g, " ").trim() : row.image ? "Image" : row.entry?.binary ? "Binary data" : row.entry?.text ?? ""
                            elide: Text.ElideRight
                            font.pixelSize: 13
                            font.weight: row.image ? Font.DemiBold : Font.Medium
                            color: row.selected ? Theme.primary : Theme.text
                        }

                        Label {
                            width: parent.width
                            visible: text !== ""
                            text: row.image ? `${row.image.format.toUpperCase()} · ${row.image.width}×${row.image.height} · ${row.image.size}` : row.entry?.binary ? row.entry.text : row.entry && Clipboard.isPinned(row.entry) ? "Pinned" : ""
                            elide: Text.ElideRight
                            font.pixelSize: Theme.smallSize
                            font.weight: Font.Normal
                            color: Theme.textMuted
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                        onEntered: view.current = row.index
                        // middle click copies; Ctrl+click marks; Shift+click marks a run
                        onClicked: m => {
                            if (m.modifiers & Qt.ControlModifier) {
                                view.current = row.index;
                                view.toggleMark(row.modelData);
                            } else if (m.modifiers & Qt.ShiftModifier) {
                                view.markTo(row.index);
                            } else {
                                view.use(view.marked.length ? null : row.modelData, m.button === Qt.MiddleButton);
                            }
                            search.forceActiveFocus();
                        }
                    }

                    // actions on the selected row
                    Row {
                        id: actions

                        anchors.right: parent.right
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4
                        opacity: row.selected ? 1 : 0
                        visible: opacity > 0

                        Behavior on opacity {
                            NumberAnimation { duration: Theme.fast }
                        }

                        Repeater {
                            model: {
                                if (row.pin)
                                    return [["unpin", "\u{F0404}", "Unpin (Delete)"]];
                                if (row.image)
                                    return [["ocr", "\u{F113A}", "Copy the text in it (Alt+O)"], ["qr", "\u{F0432}", "Copy its QR code (Alt+Q)"], ["delete", "\u{F01B4}", "Delete (Delete)"]];
                                if (row.entry?.binary)
                                    return [["delete", "\u{F01B4}", "Delete (Delete)"]];
                                return [["pin", "\u{F0AB7}", "Save as a snippet (Ctrl+P; Super+I)"], ["qr", "\u{F0432}", "Its QR code (Alt+Q)"], ["delete", "\u{F01B4}", "Delete (Delete)"]];
                            }

                            Rectangle {
                                id: action

                                required property var modelData

                                width: 30
                                height: 30
                                radius: 15
                                color: actionArea.containsMouse ? (modelData[0] === "delete" ? Theme.errorContainer : Theme.tileFillHigh) : "transparent"

                                Icon {
                                    anchors.centerIn: parent
                                    text: action.modelData[1]
                                    font.pixelSize: 15
                                    color: actionArea.containsMouse && action.modelData[0] === "delete" ? Theme.errorContainerContent : Theme.textMuted
                                }

                                MouseArea {
                                    id: actionArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        const what = action.modelData[0];
                                        if (what === "pin" || what === "unpin")
                                            view.togglePin(row.modelData);
                                        else if (what === "delete")
                                            view.remove(row.modelData);
                                        else
                                            view.scan(row.modelData, what === "qr");
                                        search.forceActiveFocus();
                                    }
                                }

                                Tooltip {
                                    target: action
                                    text: action.modelData[2]
                                    hovered: actionArea.containsMouse
                                }
                            }
                        }
                    }
                }

                Column {
                    anchors.centerIn: parent
                    visible: view.rows.length === 0
                    spacing: 12

                    Label {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: Clipboard.loading ? "Reading the history…" : search.text ? "Nothing matches “" + search.text + "”" : view.mode === "pinned" ? "Nothing pinned yet: Ctrl+P on an entry pins it"
                            : view.mode === "images" && Prefs.clipHideImages ? "Pictures are kept out of the history (Settings → General → Work safety)"
                            : view.mode === "images" ? "No images copied lately" : "The clipboard history is empty"
                        font.weight: Font.Normal
                        color: Theme.textMuted
                    }

                    // hidden on purpose: one click shows them
                    BarButton {
                        anchors.horizontalCenter: parent.horizontalCenter
                        visible: view.mode === "images" && Prefs.clipHideImages && !Clipboard.loading && !search.text
                        icon: "\u{F02E9}"
                        text: "Show pictures"
                        onClicked: Prefs.clipHideImages = false
                    }
                }

                SmoothWheel {
                    flickable: list
                }
            }

            // ── Keys ──────────────────────────────────────────────────────
            Row {
                anchors.right: parent.right
                rightPadding: 6
                spacing: 14

                Repeater {
                    model: view.marked.length ? [[String(view.marked.length), "marked"], ["↵", "paste all"], ["⇧↵", "copy all"], ["^P", "to snippets"], ["del", "delete all"], ["esc", "unmark"]]
                        : [["↵", "paste"], ["⇧↵", "copy"], ["^␣", "mark"], ["^P", "to snippets"], ["del", "delete"], ["F3", "preview"], ["tab", "view"], ["esc", "close"]]

                    Row {
                        required property var modelData
                        spacing: 5

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: key.implicitWidth + 10
                            height: 18
                            radius: 6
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

        // ── Preview (F3, remembered) ──
        // text with length and lines, or the image with its size
        Rectangle {
            id: pane

            readonly property var row: view.selected
            readonly property var image: row?.entry?.image ?? null
            readonly property bool binary: row?.entry?.binary ?? false
            readonly property bool ready: view.fullFor === view.keyOf(row)
            readonly property string body: ready ? view.fullText : ""

            onBodyChanged: paneText.contentY = 0

            x: 640
            y: 14
            width: 366
            height: column.height
            radius: 22
            color: Theme.tileFill
            visible: view.preview && view.width >= 1000
            clip: true

            Label {
                id: paneHead
                x: 16
                y: 14
                width: parent.width - 32
                text: !pane.row ? "" : pane.image ? `${pane.image.format.toUpperCase()} · ${pane.image.width}×${pane.image.height} · ${pane.image.size}`
                    : pane.binary ? "Binary data" : !pane.ready ? "Reading…"
                    : pane.body.length + (pane.body.length === 1 ? " character" : " characters") + " · " + pane.body.split("\n").length + (pane.body.split("\n").length === 1 ? " line" : " lines")
                elide: Text.ElideRight
                font.pixelSize: 10
                font.weight: Font.Bold
                font.letterSpacing: 0.6
                font.capitalization: Font.AllUppercase
                color: Theme.textMuted
            }

            Image {
                anchors.top: paneHead.bottom
                anchors.topMargin: 12
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 14
                anchors.left: parent.left
                anchors.leftMargin: 14
                anchors.right: parent.right
                anchors.rightMargin: 14
                visible: pane.image !== null
                source: pane.image ? (pane.row.entry.thumb ?? "") : ""
                sourceSize.width: 700
                fillMode: Image.PreserveAspectFit
                asynchronous: true
            }

            Flickable {
                id: paneText

                anchors.top: paneHead.bottom
                anchors.topMargin: 10
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 12
                x: 16
                width: parent.width - 28
                visible: !pane.image && !pane.binary
                contentHeight: fullLabel.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                // plain text, never formatted
                Text {
                    id: fullLabel
                    width: paneText.width - 6
                    text: pane.body
                    textFormat: Text.PlainText
                    wrapMode: Text.WrapAnywhere
                    font.family: Theme.monoFont
                    font.pixelSize: 12
                    color: Theme.text
                }
            }

            Label {
                anchors.centerIn: parent
                visible: !pane.row
                text: "Nothing selected"
                font.weight: Font.Normal
                color: Theme.textMuted
            }
        }
    }
}
