import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.common
import qs.widgets
import Quickshell.Io
import qs.services

// Snippets window (Super+I; SnippetsView), under the bar or above a taskbar.
// Esc or a click outside closes.
DropWindow {
    id: root

    open: Bus.card === "snippets" && onScreen
    cardView: view
    floatEdge: Theme.flyoutEdge === "bottom" ? "bottom" : "top"

    WlrLayershell.namespace: "auch-snippets"

    HyprlandFocusGrab {
        active: root.open
        windows: [root]
        onCleared: if (Bus.card === "snippets") Bus.card = ""
    }

    SnippetsView {
        id: view
        open: root.open
    }

    // Snippets view (Super+I; data in services/Snippets.qml): your links (a
    // snippet that is one address) with their site icons, then the texts;
    // pinned then most used in each. Typing searches titles; Tab adds texts.
    //   Enter       copy (a link: open)  Shift+Enter  paste into the previous window
    //   Alt+Enter   edit once, copy    Ctrl+O       open a link
    //   Ctrl+N      new (from clipboard) Ctrl+P     pin
    //   Ctrl+E      edit               Delete       delete (twice)
    //   Ctrl+T      next #tag          Esc          clear, close
    //   ⋮           export/import Markdown
    // Fill-ins: {date}, {time}, {clipboard}, {setup}, {?name} (asked first).
    // Editor: Ctrl+Enter/Ctrl+S saves; Esc back (twice if changed); Tab cycles
    // title, text, buttons.
    component SnippetsView: Rectangle {
        id: view

        property bool open: false
        // hanging from the strip: the frame draws the surface
        property bool bare: false
        property int current: 0
        // Tab: search texts too
        property bool everywhere: false
        // editor: "" list, "new", "edit" or "once" (unsaved copy)
        property string editing: ""
        property string editId: ""
        property string origTitle: ""
        property string origText: ""
        // Esc with changes: again drops them
        property bool dropArmed: false
        // Delete armed: again removes
        property string deleteArmed: ""
        property string note: ""
        // tag filter ("" all)
        property string tag: ""
        readonly property string tagNow: Snippets.tags.some(t => t.tag === tag) ? tag : ""
        // fill form: names, text, copy or paste
        property var fillNames: []
        property string fillText: ""
        property string fillHow: "copy"
        property int fillTick: 0

        readonly property var shown: Snippets.matches(search.text, everywhere, tagNow)
        readonly property var selected: shown[current] ?? null
        readonly property var editingSnippet: Snippets.byId(editId)
        readonly property bool changed: editing !== "" && editing !== "fill" && (bodyEdit.text !== origText || (editing !== "once" && titleInput.text !== origTitle))
        readonly property int rowHeight: 58
        readonly property int visibleRows: 7

        function close() {
            Bus.card = "";
        }

        // the links' site icons: address → file (apps-config.py link-icons, cached)
        property var icons: ({})

        function fetchIcons() {
            const urls = Snippets.items.filter(x => Snippets.isLink(x)).map(x => x.text.trim());
            if (urls.length === 0 || iconsProc.running)
                return;
            iconsProc.command = [Paths.script("apps/apps-config.py"), "link-icons"].concat(urls);
            iconsProc.running = true;
        }

        function host(url) {
            const m = /^(?:[a-z]+:\/\/)?(?:www\.)?([^\/?#\s]+)/i.exec(url.trim());
            return m ? m[1] : url;
        }

        Process {
            id: iconsProc
            stdout: StdioCollector {
                onStreamFinished: {
                    try {
                        view.icons = JSON.parse(text);
                    } catch (e) {}
                }
            }
        }

        function move(by) {
            deleteArmed = "";
            if (shown.length > 0)
                current = Math.max(0, Math.min(shown.length - 1, current + by));
        }

        function select(id) {
            const i = shown.findIndex(s => s.id === id);
            current = Math.max(0, i);
            Qt.callLater(() => list.positionViewAtIndex(current, ListView.Contain));
        }

        // ── Using one ──
        // ({?...} blanks ask first: Snippets.request)
        function copy(s) {
            if (s && Snippets.isLink(s))
                Snippets.open(s);
            else if (s && Snippets.deliver(s, null, "copy"))
                close();
        }

        function paste(s) {
            if (s)
                Snippets.deliver(s, null, "paste");
        }

        function nextTag() {
            const t = Snippets.tags.map(x => x.tag);
            const i = t.indexOf(tagNow);
            tag = !t.length ? "" : i < 0 ? t[0] : i + 1 < t.length ? t[i + 1] : "";
            current = 0;
        }

        function askDelete(s) {
            if (!s)
                return;
            if (deleteArmed === s.id) {
                deleteArmed = "";
                Snippets.remove(s.id);
                current = Math.min(current, Math.max(0, shown.length - 1));
            } else {
                deleteArmed = s.id;
                disarm.restart();
            }
        }

        // ── The editor ───────────────────────────────────────────────────────
        function startNew() {
            editing = "new";
            editId = "";
            origTitle = "";
            origText = "";
            titleInput.text = "";
            bodyEdit.text = "";
            dropArmed = false;
            note = "";
            clipText.running = true;
            titleInput.forceActiveFocus();
        }

        function startEdit(s) {
            if (!s)
                return;
            editing = "edit";
            editId = s.id;
            origTitle = s.title;
            origText = s.text;
            titleInput.text = s.title;
            bodyEdit.text = s.text;
            dropArmed = false;
            note = "";
            bodyEdit.forceActiveFocus();
            bodyEdit.cursorPosition = bodyEdit.text.length;
        }

        function startOnce(s) {
            if (!s)
                return;
            editing = "once";
            editId = s.id;
            origTitle = s.title;
            origText = s.text;
            titleInput.text = s.title;
            bodyEdit.text = s.text;
            dropArmed = false;
            note = "";
            bodyEdit.forceActiveFocus();
            bodyEdit.cursorPosition = bodyEdit.text.length;
        }

        // ── Fill form ──
        function startFill(r) {
            const s = Snippets.byId(r.id);
            if (!s)
                return;
            editing = "fill";
            editId = s.id;
            origTitle = Snippets.plainTitle(s) || s.title;
            origText = r.text;
            fillText = r.text;
            fillHow = r.how;
            fillNames = Snippets.asks(r.text);
            dropArmed = false;
            note = "";
            Qt.callLater(() => fillRepeater.itemAt(0)?.field.forceActiveFocus());
        }

        function fillAnswers() {
            const a = {};
            for (let i = 0; i < fillNames.length; i++)
                a[fillNames[i]] = fillRepeater.itemAt(i)?.field.text ?? "";
            return a;
        }

        function finishFill(pasteIt) {
            const s = editingSnippet;
            if (!s)
                return;
            const answers = fillAnswers();
            const text = fillText;
            leave();
            Snippets.deliver(s, text, pasteIt ? "paste" : "copy", answers);
            if (!pasteIt)
                close();
        }

        // requested: fill form, or new from a selection
        function takeRequest() {
            const r = Snippets.request;
            if (!r || !open)
                return;
            Snippets.request = null;
            if (r.kind === "fill") {
                startFill(r);
            } else if (r.kind === "new") {
                startNew();
                bodyEdit.text = r.text;
                origText = r.text;
            }
        }

        Connections {
            target: Snippets
            function onRequestChanged() {
                view.takeRequest();
            }
        }

        // insert a fill-in at the caret ({?name} with the name selected)
        function insertFill(f) {
            const at = bodyEdit.cursorPosition;
            bodyEdit.insert(at, f);
            if (f === "{?name}")
                bodyEdit.select(at + 2, at + 6);
            bodyEdit.forceActiveFocus();
        }

        function save() {
            if (editing === "fill")
                return finishFill(false);
            if (editing === "once")
                return useOnce(false);
            if (bodyEdit.text.trim() === "") {
                note = "Nothing to keep: the text is empty";
                return;
            }
            const title = titleInput.text.trim() || Snippets.autoTitle(bodyEdit.text);
            let id = editId;
            if (editing === "new")
                id = Snippets.add(title, bodyEdit.text);
            else
                Snippets.update(editId, title, bodyEdit.text);
            leave();
            search.text = "";
            Qt.callLater(() => select(id));
        }

        // once: copy or paste, snippet unchanged
        function useOnce(pasteIt) {
            const s = editingSnippet;
            if (!s || bodyEdit.text === "")
                return;
            const text = bodyEdit.text;
            leave();
            // (then its blanks, if any)
            if (Snippets.deliver(s, text, pasteIt ? "paste" : "copy") && !pasteIt)
                close();
        }

        function cancel() {
            if (changed && !dropArmed) {
                dropArmed = true;
                note = "Changed: Esc again drops it";
                return;
            }
            leave();
        }

        // Tab cycles title, text, buttons (no tab typed)
        function focusChain() {
            if (editing === "fill") {
                const fields = [];
                for (let i = 0; i < fillNames.length; i++)
                    fields.push(fillRepeater.itemAt(i).field);
                return fields.concat([cancelButton, pasteButton, saveButton]);
            }
            return (editing === "once" ? [] : [titleInput]).concat([bodyEdit, cancelButton])
                .concat(editing === "once" ? [pasteButton] : []).concat([saveButton]);
        }

        function step(from, by) {
            const c = focusChain();
            const i = Math.max(0, c.indexOf(from));
            c[(i + by + c.length) % c.length].forceActiveFocus();
        }

        // focused button: Enter or Space
        function buttonKey(button, event) {
            const ctrl = event.modifiers & Qt.ControlModifier;
            const enter = event.key === Qt.Key_Return || event.key === Qt.Key_Enter;
            if (event.key === Qt.Key_Tab)
                step(button, 1);
            else if (event.key === Qt.Key_Backtab)
                step(button, -1);
            else if (event.key === Qt.Key_Escape)
                cancel();
            else if ((ctrl && enter) || (ctrl && event.key === Qt.Key_S))
                save();
            else if (enter || event.key === Qt.Key_Space)
                button.clicked();
            else if (event.key === Qt.Key_Left)
                step(button, -1);
            else if (event.key === Qt.Key_Right)
                step(button, 1);
            else
                return;
            event.accepted = true;
        }

        function leave() {
            editing = "";
            dropArmed = false;
            note = "";
            search.forceActiveFocus();
        }

        onOpenChanged: {
            if (open) {
                editing = "";
                note = "";
                deleteArmed = "";
                search.text = "";
                current = 0;
                search.forceActiveFocus();
                Qt.callLater(takeRequest);
                fetchIcons();
            }
        }

        // Ctrl+N starts from the last copied text (never a password manager's)
        Process {
            id: clipText

            command: ["sh", "-c", 't=$(wl-paste --list-types 2>/dev/null); case $t in *x-kde-passwordManagerHint*) exit 0 ;; esac; '
                + 'printf %s "$t" | grep -q "^text/" || exit 0; wl-paste -n -t text 2>/dev/null | head -c 20000']
            stdout: StdioCollector {
                onStreamFinished: {
                    if (view.editing === "new" && bodyEdit.text === "" && text.trim() !== "") {
                        bodyEdit.text = text;
                        view.origText = text;
                    }
                }
            }
        }

        Timer {
            id: disarm
            interval: 3000
            onTriggered: view.deleteArmed = ""
        }

        width: 640
        height: column.implicitHeight + 28
        radius: Theme.r(30)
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
            width: parent.width - 28
            spacing: 10

            // ── Search ────────────────────────────────────────────────────
            Search.Box {
                id: searchBox

                visible: view.editing === ""
                width: parent.width
                height: 52
                radius: Theme.pill(height)
                focused: search.activeFocus

                Icon {
                    id: glyph
                    x: searchBox.plain ? Math.round(36 - width / 2) : 18
                    anchors.verticalCenter: parent.verticalCenter
                    text: "\u{F0AB7}"
                    font.pixelSize: 19
                    color: Theme.primary
                }

                TextInput {
                    id: search

                    anchors.left: parent.left
                    anchors.leftMargin: searchBox.plain ? 70 : glyph.x + glyph.width + 14
                    anchors.right: modeChip.left
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    color: Theme.text
                    selectionColor: Theme.withAlpha(Theme.primary, 0.4)
                    selectedTextColor: Theme.text
                    font.family: Theme.font
                    font.pixelSize: 16
                    font.weight: Font.Medium
                    clip: true
                    focus: view.open && view.editing === ""

                    onTextChanged: {
                        view.current = 0;
                        view.deleteArmed = "";
                        list.positionViewAtBeginning();
                    }

                    Keys.onPressed: event => {
                        const ctrl = event.modifiers & Qt.ControlModifier;
                        const shift = event.modifiers & Qt.ShiftModifier;
                        const alt = event.modifiers & Qt.AltModifier;
                        const enter = event.key === Qt.Key_Return || event.key === Qt.Key_Enter;
                        if (event.key === Qt.Key_Escape) {
                            if (view.deleteArmed)
                                view.deleteArmed = "";
                            else if (search.text)
                                search.text = "";
                            else
                                view.close();
                        } else if (enter && alt) {
                            view.startOnce(view.selected);
                        } else if (enter && shift) {
                            view.paste(view.selected);
                        } else if (enter) {
                            view.copy(view.selected);
                        } else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
                            view.everywhere = !view.everywhere;
                        } else if (event.key === Qt.Key_Down || (ctrl && event.key === Qt.Key_J)) {
                            view.move(1);
                        } else if (event.key === Qt.Key_Up || (ctrl && event.key === Qt.Key_K)) {
                            view.move(-1);
                        } else if (event.key === Qt.Key_PageDown) {
                            view.move(view.visibleRows);
                        } else if (event.key === Qt.Key_PageUp) {
                            view.move(-view.visibleRows);
                        } else if (ctrl && event.key === Qt.Key_N) {
                            view.startNew();
                        } else if (ctrl && event.key === Qt.Key_E) {
                            view.startEdit(view.selected);
                        } else if (ctrl && event.key === Qt.Key_P && view.selected) {
                            Snippets.togglePin(view.selected.id);
                        } else if (ctrl && event.key === Qt.Key_O) {
                            Snippets.open(view.selected);
                        } else if (ctrl && event.key === Qt.Key_T) {
                            view.nextTag();
                        } else if (event.key === Qt.Key_Delete && (search.text === "" || search.cursorPosition === search.text.length)) {
                            view.askDelete(view.selected);
                        } else {
                            return;
                        }
                        event.accepted = true;
                    }

                    Search.Hint {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: search.text === ""
                        parts: view.everywhere ? ["Search titles and texts", "·", { key: "Tab" }, "titles only"] : ["Search titles", "·", { key: "Tab" }, "the texts too"]
                    }
                }

                // titles, or texts too
                Rectangle {
                    id: modeChip

                    anchors.right: moreButton.left
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    width: modeRow.implicitWidth + 22
                    height: 28
                    radius: Theme.r(14)
                    color: view.everywhere ? Theme.withAlpha(Theme.primary, 0.16) : modeMouse.containsMouse ? Theme.tileFillHigh : Theme.tileFill

                    Row {
                        id: modeRow
                        anchors.centerIn: parent
                        spacing: 6

                        Icon {
                            anchors.verticalCenter: parent.verticalCenter
                            text: view.everywhere ? "\u{F13B8}" : "\u{F05F4}"
                            font.pixelSize: 14
                            color: view.everywhere ? Theme.primary : Theme.textMuted
                        }

                        Label {
                            anchors.verticalCenter: parent.verticalCenter
                            text: view.everywhere ? "Everything" : "Titles"
                            font.pixelSize: Theme.smallSize
                            font.weight: Font.DemiBold
                            color: view.everywhere ? Theme.primary : Theme.textMuted
                        }
                    }

                    MouseArea {
                        id: modeMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            view.everywhere = !view.everywhere;
                            search.forceActiveFocus();
                        }
                    }
                }

                // export or import Markdown
                Rectangle {
                    id: moreButton

                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    width: 30
                    height: 30
                    radius: Theme.pill(height)
                    color: moreMouse.containsMouse ? Theme.tileFillHigh : "transparent"

                    Icon {
                        anchors.centerIn: parent
                        text: "\u{F01D9}"
                        font.pixelSize: 17
                        color: Theme.textMuted
                    }

                    MouseArea {
                        id: moreMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            const p = moreButton.mapToItem(moreMenu, moreButton.width, moreButton.height + 4);
                            moreMenu.popup(p.x - 180, p.y, [
                                { text: "Export to a file…", run: () => Snippets.exportFile(), enabled: Snippets.items.length > 0 },
                                { text: "Import from a file…", run: () => Snippets.importFile() }
                            ]);
                        }
                    }

                    Tooltip {
                        target: moreButton
                        hovered: moreMouse.containsMouse
                        text: "Export or import (a Markdown file)"
                    }
                }
            }

            // ── #tags as chips ──
            Flow {
                visible: view.editing === "" && Snippets.tags.length > 0
                width: parent.width
                leftPadding: 6
                spacing: 6

                Repeater {
                    model: [{ tag: "", count: Snippets.items.length }].concat(Snippets.tags)

                    Rectangle {
                        id: tagChip

                        required property var modelData
                        readonly property bool on: view.tagNow === modelData.tag

                        width: tagLabel.implicitWidth + 20
                        height: 26
                        radius: Theme.pill(height)
                        color: on ? Theme.withAlpha(Theme.primary, 0.18) : tagMouse.containsMouse ? Theme.tileFillHigh : Theme.tileFill

                        Label {
                            id: tagLabel
                            anchors.centerIn: parent
                            text: (tagChip.modelData.tag ? "#" + tagChip.modelData.tag : "All") + "  " + tagChip.modelData.count
                            font.pixelSize: Theme.smallSize
                            font.weight: tagChip.on ? Font.DemiBold : Font.Normal
                            color: tagChip.on ? Theme.primary : Theme.textMuted
                        }

                        MouseArea {
                            id: tagMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                view.tag = tagChip.modelData.tag;
                                view.current = 0;
                                search.forceActiveFocus();
                            }
                        }
                    }
                }
            }

            // ── Snippets ──
            ListView {
                id: list

                visible: view.editing === ""
                width: parent.width
                height: visible ? Math.max(2, Math.min(view.shown.length, view.visibleRows)) * view.rowHeight : 0
                clip: true
                model: view.shown
                currentIndex: view.current
                highlightMoveDuration: 120
                highlightFollowsCurrentItem: true
                boundsBehavior: Flickable.StopAtBounds

                highlight: Rectangle {
                    radius: Theme.r(18)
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
                    readonly property bool isCurrent: index === view.current
                    readonly property bool link: Snippets.isLink(modelData)
                    readonly property bool code: !link && Snippets.isCode(modelData)
                    readonly property bool arming: view.deleteArmed === modelData.id
                    readonly property var lines: modelData.text.split("\n")
                    readonly property string firstLine: lines.find(l => l.trim() !== "")?.trim() ?? ""

                    width: ListView.view.width
                    height: view.rowHeight

                    MouseArea {
                        id: rowMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                        onEntered: view.current = row.index
                        // click copies (a link opens), middle click pastes
                        onClicked: m => m.button === Qt.MiddleButton ? view.paste(row.modelData) : view.copy(row.modelData)
                    }

                    Rectangle {
                        id: kindTile
                        x: 16
                        anchors.verticalCenter: parent.verticalCenter
                        width: 40
                        height: 40
                        radius: Theme.r(12)
                        color: row.arming ? Theme.withAlpha(Theme.error, 0.18) : Theme.tileFill

                        Image {
                            id: favicon
                            anchors.centerIn: parent
                            width: 24
                            height: 24
                            visible: row.link && !row.arming && status === Image.Ready
                            source: row.link && view.icons[row.modelData.text.trim()] ? "file://" + view.icons[row.modelData.text.trim()] : ""
                            sourceSize.width: 48
                            sourceSize.height: 48
                            fillMode: Image.PreserveAspectFit
                            asynchronous: true
                            smooth: true
                        }

                        Icon {
                            anchors.centerIn: parent
                            visible: !favicon.visible
                            text: row.arming ? "\u{F09E7}" : row.link ? "\u{F059F}" : row.code ? "\u{F0169}" : "\u{F09A8}"
                            font.pixelSize: 19
                            color: row.arming ? Theme.error : row.isCurrent || row.link ? Theme.primary : Theme.textMuted
                        }
                    }

                    Column {
                        anchors.left: kindTile.right
                        anchors.leftMargin: 14
                        anchors.right: actions.visible ? actions.left : parent.right
                        anchors.rightMargin: actions.visible ? 10 : 16
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2

                        Row {
                            width: parent.width
                            spacing: 6

                            Icon {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: row.modelData.pinned
                                text: "\u{F0403}"
                                font.pixelSize: 13
                                color: Theme.primary
                            }

                            Label {
                                width: Math.min(implicitWidth, parent.width - (row.modelData.pinned ? 19 : 0) - (rowTags.visible ? rowTags.width + 6 : 0))
                                text: row.arming ? "Delete “" + (row.modelData.title || row.firstLine) + "”? Delete again" : (Snippets.plainTitle(row.modelData) || row.firstLine || "(empty)")
                                elide: Text.ElideRight
                                font.pixelSize: 14
                                font.weight: Font.DemiBold
                                color: row.arming ? Theme.error : row.isCurrent ? Theme.primary : Theme.text
                            }

                            Row {
                                id: rowTags
                                anchors.verticalCenter: parent.verticalCenter
                                visible: !row.arming && Snippets.tagsOf(row.modelData).length > 0
                                spacing: 4

                                Repeater {
                                    model: Snippets.tagsOf(row.modelData)

                                    Rectangle {
                                        required property string modelData
                                        width: rowTagLabel.implicitWidth + 12
                                        height: 18
                                        radius: Theme.pill(height)
                                        color: Theme.tileFillHigh

                                        Label {
                                            id: rowTagLabel
                                            anchors.centerIn: parent
                                            text: "#" + parent.modelData
                                            font.pixelSize: 10
                                            font.weight: Font.DemiBold
                                            color: Theme.textMuted
                                        }
                                    }
                                }
                            }
                        }

                        Label {
                            width: parent.width
                            text: row.link ? view.host(row.modelData.text) : row.lines.map(l => l.trim()).filter(l => l !== "").join("  ·  ")
                            elide: Text.ElideRight
                            font.family: row.code ? Theme.monoFont : Theme.font
                            font.pixelSize: Theme.smallSize
                            font.weight: Font.Normal
                            color: Theme.textMuted
                        }
                    }

                    // hover: open, pin, edit, delete
                    Row {
                        id: actions

                        anchors.right: parent.right
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2
                        opacity: rowMouse.containsMouse || hoverHere.hovered || row.arming ? 1 : 0
                        visible: opacity > 0

                        HoverHandler {
                            id: hoverHere
                        }

                        Behavior on opacity {
                            NumberAnimation { duration: Theme.fast }
                        }

                        Repeater {
                            model: [
                                { id: "copy", icon: "\u{F018F}", tip: "Copy the address", show: row.link },
                                { id: "pin", icon: "\u{F0403}", tip: row.modelData.pinned ? "Unpin (Ctrl+P)" : "Pin to the top (Ctrl+P)", show: true },
                                { id: "once", icon: "\u{F018F}", tip: "Change a copy, just this once (Alt+Enter)", show: true },
                                { id: "edit", icon: "\u{F03EB}", tip: "Edit (Ctrl+E)", show: true },
                                { id: "delete", icon: "\u{F09E7}", tip: "Delete (Delete, twice)", show: true }
                            ].filter(a => a.show)

                            Rectangle {
                                id: action

                                required property var modelData

                                width: 30
                                height: 30
                                radius: Theme.r(15)
                                color: actionMouse.containsMouse ? (modelData.id === "delete" ? Theme.withAlpha(Theme.error, 0.18) : Theme.tileFillHigh) : "transparent"

                                Icon {
                                    anchors.centerIn: parent
                                    text: action.modelData.icon
                                    font.pixelSize: 16
                                    color: action.modelData.id === "delete" && (row.arming || actionMouse.containsMouse) ? Theme.error
                                        : action.modelData.id === "pin" && row.modelData.pinned ? Theme.primary : Theme.textMuted
                                }

                                MouseArea {
                                    id: actionMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        const s = row.modelData;
                                        view.current = row.index;
                                        if (action.modelData.id === "copy") {
                                            Snippets.copy(s);
                                            view.close();
                                        } else if (action.modelData.id === "open")
                                            Snippets.open(s);
                                        else if (action.modelData.id === "pin")
                                            Snippets.togglePin(s.id);
                                        else if (action.modelData.id === "once")
                                            view.startOnce(s);
                                        else if (action.modelData.id === "edit")
                                            view.startEdit(s);
                                        else
                                            view.askDelete(s);
                                    }
                                }

                                Tooltip {
                                    target: action
                                    hovered: actionMouse.containsMouse
                                    text: action.modelData.tip
                                }
                            }
                        }
                    }
                }

                // nothing to show
                Column {
                    anchors.centerIn: parent
                    visible: view.shown.length === 0
                    spacing: 4

                    Label {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: Snippets.broken ? "The snippets file couldn't be read"
                            : Snippets.items.length === 0 ? "No snippets yet"
                            : "Nothing with “" + search.text.trim() + "” in the " + (view.everywhere ? "titles or texts" : "titles")
                        font.weight: Font.DemiBold
                        color: Theme.text
                    }

                    Label {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: Snippets.broken ? "It isn't written over: fix or move ~/.local/state/auch/snippets.json"
                            : Snippets.items.length === 0 ? "Ctrl+N makes one, filled with what you last copied"
                            : view.everywhere ? "Ctrl+N makes one" : "Tab searches the texts too"
                        font.pixelSize: Theme.smallSize
                        font.weight: Font.Normal
                        color: Theme.textMuted
                    }
                }

                SmoothWheel {
                    flickable: list
                }
            }

            // ── The editor ────────────────────────────────────────────────
            Column {
                id: editor

                visible: view.editing !== ""
                width: parent.width
                spacing: 10

                // new, edit or once
                Row {
                    x: 6
                    spacing: 8

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: kindLabel.implicitWidth + 20
                        height: 26
                        radius: Theme.r(13)
                        color: view.editing === "once" || view.editing === "fill" ? Theme.withAlpha(Theme.primary, 0.16) : Theme.tileFill

                        Label {
                            id: kindLabel
                            anchors.centerIn: parent
                            text: view.editing === "new" ? "New snippet" : view.editing === "edit" ? "Edit" : view.editing === "fill" ? "Fill in" : "Just this once"
                            font.pixelSize: Theme.smallSize
                            font.weight: Font.DemiBold
                            color: view.editing === "once" || view.editing === "fill" ? Theme.primary : Theme.text
                        }
                    }

                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        width: editor.width - kindLabel.implicitWidth - 50
                        text: view.editing === "fill" ? "“" + view.origTitle + "”: what goes in each blank"
                            : view.editing === "once" ? "A copy of “" + view.origTitle + "”: copied as you change it, the snippet stays as it was"
                            : view.editing === "edit" ? "Saving replaces “" + view.origTitle + "”" : "Kept on this machine only"
                        elide: Text.ElideRight
                        font.pixelSize: Theme.smallSize
                        font.weight: Font.Normal
                        color: Theme.textMuted
                    }
                }

                // a field per blank, and the result
                Repeater {
                    id: fillRepeater

                    model: view.editing === "fill" ? view.fillNames : []

                    Rectangle {
                        id: blank

                        required property string modelData
                        required property int index
                        property alias field: blankInput

                        width: editor.width
                        height: 44
                        radius: Theme.r(14)
                        color: Theme.tileFill
                        border.width: 1.5
                        border.color: blankInput.activeFocus ? Theme.withAlpha(Theme.primary, 0.55) : "transparent"

                        Label {
                            id: blankName
                            x: 16
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.min(implicitWidth, 160)
                            text: blank.modelData
                            elide: Text.ElideRight
                            font.weight: Font.DemiBold
                            color: Theme.primary
                        }

                        TextInput {
                            id: blankInput

                            anchors.left: blankName.right
                            anchors.leftMargin: 14
                            anchors.right: parent.right
                            anchors.rightMargin: 16
                            anchors.verticalCenter: parent.verticalCenter
                            color: Theme.text
                            selectionColor: Theme.withAlpha(Theme.primary, 0.4)
                            selectedTextColor: Theme.text
                            font.family: Theme.font
                            font.pixelSize: 15
                            clip: true
                            onTextChanged: view.fillTick++

                            Keys.onPressed: event => {
                                const shift = event.modifiers & Qt.ShiftModifier;
                                const enter = event.key === Qt.Key_Return || event.key === Qt.Key_Enter;
                                if (event.key === Qt.Key_Escape) {
                                    view.cancel();
                                } else if (enter && shift) {
                                    view.finishFill(true);
                                } else if (enter) {
                                    // next blank, or done
                                    if (blank.index + 1 < view.fillNames.length)
                                        fillRepeater.itemAt(blank.index + 1).field.forceActiveFocus();
                                    else
                                        view.finishFill(view.fillHow === "paste");
                                } else if (event.key === Qt.Key_Tab) {
                                    view.step(blankInput, 1);
                                } else if (event.key === Qt.Key_Backtab) {
                                    view.step(blankInput, -1);
                                } else {
                                    return;
                                }
                                event.accepted = true;
                            }
                        }
                    }
                }

                Label {
                    visible: view.editing === "fill"
                    x: 6
                    width: editor.width - 12
                    // unfilled blank shows its name
                    text: {
                        view.fillTick;
                        if (view.editing !== "fill")
                            return "";
                        const a = view.fillAnswers();
                        for (const k in a)
                            if (a[k] === "")
                                a[k] = "‹" + k + "›";
                        return Snippets.fill(view.fillText, a, "‹clipboard›");
                    }
                    wrapMode: Text.Wrap
                    maximumLineCount: 5
                    elide: Text.ElideRight
                    font.family: Snippets.isCode({ text: view.fillText }) ? Theme.monoFont : Theme.font
                    font.pixelSize: Theme.smallSize
                    font.weight: Font.Normal
                    color: Theme.textMuted
                }

                // title (not for once)
                Rectangle {
                    visible: view.editing !== "once" && view.editing !== "fill"
                    width: parent.width
                    height: 44
                    radius: Theme.r(14)
                    color: Theme.tileFill
                    border.width: 1.5
                    border.color: titleInput.activeFocus ? Theme.withAlpha(Theme.primary, 0.55) : "transparent"

                    TextInput {
                        id: titleInput

                        anchors.left: parent.left
                        anchors.leftMargin: 16
                        anchors.right: parent.right
                        anchors.rightMargin: 16
                        anchors.verticalCenter: parent.verticalCenter
                        color: Theme.text
                        selectionColor: Theme.withAlpha(Theme.primary, 0.4)
                        selectedTextColor: Theme.text
                        font.family: Theme.font
                        font.pixelSize: 15
                        font.weight: Font.DemiBold
                        clip: true

                        Keys.onPressed: event => {
                            const ctrl = event.modifiers & Qt.ControlModifier;
                            const enter = event.key === Qt.Key_Return || event.key === Qt.Key_Enter;
                            if (event.key === Qt.Key_Escape) {
                                view.cancel();
                            } else if ((ctrl && enter) || (ctrl && event.key === Qt.Key_S)) {
                                view.save();
                            } else if (event.key === Qt.Key_Backtab) {
                                view.step(titleInput, -1);
                            } else if (enter || event.key === Qt.Key_Tab || event.key === Qt.Key_Down) {
                                bodyEdit.forceActiveFocus();
                            } else {
                                return;
                            }
                            event.accepted = true;
                        }

                        Search.Hint {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: titleInput.text === ""
                            pixelSize: 15
                            parts: ["Title: what you'll search for (empty: its first line)"]
                        }
                    }
                }

                // the text
                Rectangle {
                    visible: view.editing !== "fill"
                    width: parent.width
                    height: 220
                    radius: Theme.r(16)
                    color: Theme.tileFill
                    border.width: 1.5
                    border.color: bodyEdit.activeFocus ? Theme.withAlpha(Theme.primary, 0.55) : "transparent"

                    Flickable {
                        id: bodyFlick

                        anchors.fill: parent
                        anchors.margins: 14
                        contentWidth: width
                        contentHeight: bodyEdit.implicitHeight
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds

                        // keep the caret visible
                        function follow(r) {
                            if (contentY >= r.y)
                                contentY = r.y;
                            else if (contentY + height <= r.y + r.height)
                                contentY = r.y + r.height - height;
                        }

                        TextEdit {
                            id: bodyEdit

                            width: bodyFlick.width
                            color: Theme.text
                            selectionColor: Theme.withAlpha(Theme.primary, 0.4)
                            selectedTextColor: Theme.text
                            font.family: Snippets.isCode({ text: text }) ? Theme.monoFont : Theme.font
                            font.pixelSize: 14
                            wrapMode: TextEdit.Wrap
                            selectByMouse: true
                            textFormat: TextEdit.PlainText
                            onCursorRectangleChanged: bodyFlick.follow(cursorRectangle)
                            onTextChanged: view.dropArmed = false

                            Keys.onPressed: event => {
                                const ctrl = event.modifiers & Qt.ControlModifier;
                                const shift = event.modifiers & Qt.ShiftModifier;
                                const enter = event.key === Qt.Key_Return || event.key === Qt.Key_Enter;
                                if (event.key === Qt.Key_Escape) {
                                    view.cancel();
                                } else if (ctrl && enter && shift && view.editing === "once") {
                                    view.useOnce(true);
                                } else if ((ctrl && enter) || (ctrl && event.key === Qt.Key_S)) {
                                    view.save();
                                } else if (event.key === Qt.Key_Tab) {
                                    view.step(bodyEdit, 1);
                                } else if (event.key === Qt.Key_Backtab) {
                                    view.step(bodyEdit, -1);
                                } else {
                                    return;
                                }
                                event.accepted = true;
                            }

                            Search.Hint {
                                y: 2
                                visible: bodyEdit.text === ""
                                pixelSize: 14
                                parts: ["The text or link to keep"]
                            }
                        }
                    }

                    SmoothWheel {
                        flickable: bodyFlick
                    }
                }

                // fill-ins to insert
                Row {
                    visible: view.editing !== "fill"
                    x: 6
                    spacing: 6

                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Fill-ins"
                        font.pixelSize: Theme.smallSize
                        font.weight: Font.Normal
                        color: Theme.textMuted
                    }

                    Repeater {
                        model: [
                            { f: "{date}", tip: "Today's date, when it's used" },
                            { f: "{time}", tip: "The time, when it's used" },
                            { f: "{clipboard}", tip: "What's copied, when it's used" },
                            { f: "{setup}", tip: "This computer: " + AiChat.machine(false) },
                            { f: "{?name}", tip: "A blank asked for each time (type over “name”: {?client}, {?link})" }
                        ]

                        Rectangle {
                            id: fillChip

                            required property var modelData

                            width: fillLabel.implicitWidth + 16
                            height: 24
                            radius: Theme.pill(height)
                            color: fillMouse.containsMouse ? Theme.tileFillHigh : Theme.tileFill

                            Label {
                                id: fillLabel
                                anchors.centerIn: parent
                                text: fillChip.modelData.f
                                font.family: Theme.monoFont
                                font.pixelSize: 11
                                color: Theme.text
                            }

                            MouseArea {
                                id: fillMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: view.insertFill(fillChip.modelData.f)
                            }

                            Tooltip {
                                target: fillChip
                                hovered: fillMouse.containsMouse
                                text: fillChip.modelData.tip
                            }
                        }
                    }
                }

                // error or Esc warning, then buttons
                Item {
                    width: parent.width
                    height: 34

                    Label {
                        x: 6
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - buttons.width - 16
                        text: view.note
                        elide: Text.ElideRight
                        font.pixelSize: Theme.smallSize
                        font.weight: Font.Normal
                        color: view.dropArmed ? Theme.primary : Theme.error
                    }

                    Row {
                        id: buttons

                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8

                        // (Tab from the text; a ring shows focus)
                        Choice {
                            id: cancelButton
                            text: "Cancel"
                            border.width: activeFocus ? 2 : 0
                            border.color: Theme.primary
                            Keys.onPressed: event => view.buttonKey(cancelButton, event)
                            onClicked: view.leave()
                        }

                        Choice {
                            id: pasteButton
                            visible: view.editing === "once" || view.editing === "fill"
                            icon: "\u{F0192}"
                            text: "Paste"
                            border.width: activeFocus ? 2 : 0
                            border.color: Theme.primary
                            Keys.onPressed: event => view.buttonKey(pasteButton, event)
                            onClicked: view.editing === "fill" ? view.finishFill(true) : view.useOnce(true)
                        }

                        Choice {
                            id: saveButton
                            icon: view.editing === "once" || view.editing === "fill" ? "\u{F018F}" : "\u{F0193}"
                            text: view.editing === "once" || view.editing === "fill" ? "Copy" : "Save"
                            selected: true
                            border.width: activeFocus ? 2 : 0
                            border.color: Theme.text
                            Keys.onPressed: event => view.buttonKey(saveButton, event)
                            onClicked: view.save()
                        }
                    }
                }
            }

            // ── Keys ──────────────────────────────────────────────────────
            Flow {
                width: parent.width
                layoutDirection: Qt.RightToLeft
                spacing: 12
                rightPadding: 6

                Repeater {
                    model: view.editing === "fill" ? [["esc", "back"], ["tab", "next"], ["⇧↵", "paste"], ["↵", "next blank, then copy"]]
                        : view.editing === "once" ? [["esc", "back"], ["tab", "next"], ["⇧^↵", "paste"], ["^↵", "copy"]]
                        : view.editing !== "" ? [["esc", "back"], ["tab", "next"], ["^↵", "save"]]
                        : [["del", "delete"], ["^P", "pin"], ["^E", "edit"], ["^N", "new"], ["alt ↵", "change & copy"], ["⇧↵", "paste"], ["↵", view.selected && Snippets.isLink(view.selected) ? "open" : "copy"]]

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

        ContextMenu {
            id: moreMenu
        }
    }
}
