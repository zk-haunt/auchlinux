import QtQuick
import Quickshell
import Quickshell.Io
import qs.common
import qs.services
import qs.widgets

// Planner's To Do tab (after end-4): To do, Doing, Done lanes (after
// impasto); each item has edit, tick, copy, bin; + opens a new-item line.
// Edit in place: Enter saves, Shift+Enter newline, Esc cancels.
// Notes tab (services/Notes.qml): title and text, saved once both exist; Esc
// back (asks before dropping an unsaveable one). Prefs.notesPaper: pastel
// paper (after impasto). The search filters by all words; Esc clears, again
// closes.
Item {
    id: root

    property string tab: "open"
    // what the search holds ("" for everything), and the words in it
    property string query: ""
    readonly property var words: query.trim().toLowerCase().split(/\s+/).filter(w => w !== "")
    function matches(text) {
        const t = String(text).toLowerCase();
        return words.every(w => t.includes(w));
    }
    function found(items) {
        return words.length ? items.filter(i => matches(i.text)) : items;
    }
    readonly property var shown: found(tab === "open" ? Todo.waiting : tab === "doing" ? Todo.doing : Todo.done)
    readonly property var shownNotes: found(Notes.notes)
    // tab count: matches while searching, else open items
    function tabCount(key) {
        if (words.length) {
            const items = key === "open" ? Todo.waiting : key === "doing" ? Todo.doing : key === "done" ? Todo.done : Notes.notes;
            return String(found(items).length);
        }
        const n = key === "open" ? Todo.waiting.length : key === "doing" ? Todo.doing.length : 0;
        return n ? String(n) : "";
    }
    readonly property bool paper: Prefs.notesPaper ?? true
    // the paper's colours, one per note by its file name, and the ink
    readonly property var sheets: ["#FFF3C9", "#FDE0E3", "#DCF2E1", "#DCE9FB", "#E8E0FA", "#FFE3CA"]
    readonly property color ink: "#2E2A26"
    function sheet(path) {
        let h = 0;
        for (const c of String(path))
            h = (h * 31 + c.charCodeAt(0)) >>> 0;
        return sheets[h % sheets.length];
    }
    // the words under the title, for the paper's few lines
    function body(text) {
        const lines = String(text).split("\n");
        const first = lines.findIndex(l => l.trim() !== "");
        return lines.slice(first + 1).join("\n").trim().slice(0, 240);
    }
    // the item being edited ("" for none)
    property string editingId: ""
    // last copied (todo id, note path, "open"): shows a tick briefly
    property string copiedKey: ""
    Timer {
        id: copiedTimer
        interval: 1500
        onTriggered: root.copiedKey = ""
    }
    function copyText(key, text) {
        Quickshell.execDetached(["wl-copy", "--", String(text).replace(/\s+$/, "")]);
        copiedKey = key;
        copiedTimer.restart();
    }
    // a note as words to paste: its title on the first line, without the "#"
    function noteText(text) {
        const p = Notes.split(text);
        return p.title ? p.title + "\n\n" + p.body : p.body;
    }
    // open note ("" none), new or not, its file text, changed since
    property string notePath: ""
    property bool noteIsNew: false
    property string noteSavedText: ""
    property bool noteDirty: false
    property bool noteLoading: false
    // a title and some words: only then is it saved
    readonly property bool noteHasTitle: noteTitle.text.trim() !== ""
    readonly property bool noteHasWords: noteEdit.text.trim() !== ""
    // Back pressed on changes that can't be saved: pressed again, it leaves
    property bool leaveArmed: false

    implicitHeight: 360

    Component.onCompleted: Notes.reload()
    // the card going: nothing written is lost (no title: the next number)
    Component.onDestruction: saveNote(Notes.nextNumber())

    onTabChanged: {
        editingId = "";
        leaveNote();
        if (tab === "notes") {
            adding.visible = false;
            Notes.reload();
        }
    }

    // (the line to type in takes the search's place, so the search goes)
    function startAdding() {
        tab = "open";
        query = "";
        adding.visible = true;
        input.forceActiveFocus();
    }

    function openNote(path, text, isNew) {
        noteSave.stop();
        const parts = Notes.split(text);
        noteLoading = true;
        notePath = path;
        noteIsNew = isNew;
        noteSavedText = text;
        noteTitle.text = parts.title;
        noteEdit.text = parts.body;
        noteLoading = false;
        noteDirty = false;
        leaveArmed = false;
        noteEdit.cursorPosition = noteEdit.length;
        // a new one (or one without a title) starts at its title
        if (parts.title === "")
            noteTitle.forceActiveFocus();
        else
            noteEdit.forceActiveFocus();
    }

    function noteEdited() {
        if (noteLoading || notePath === "")
            return;
        noteDirty = true;
        leaveArmed = false;
        noteSave.restart();
    }

    // written once it has title and text (fallbackTitle on close); new notes
    // get a file only then
    function saveNote(fallbackTitle) {
        noteSave.stop();
        const title = noteHasTitle ? noteTitle.text : (fallbackTitle ?? "");
        if (notePath === "" || !noteDirty || title.trim() === "" || !noteHasWords)
            return;
        const text = Notes.compose(title, noteEdit.text);
        noteDirty = false;
        if (text === noteSavedText)
            return;
        noteFile.setText(text);
        noteSavedText = text;
        noteIsNew = false;
        Notes.saved(notePath, text);
    }

    // Back/Esc saves and closes; unsaveable changes need a second Back
    function closeNote() {
        saveNote();
        if (noteDirty && (noteHasTitle || noteHasWords) && !leaveArmed) {
            leaveArmed = true;
            leaveReset.restart();
            return;
        }
        leaveArmed = false;
        noteDirty = false;
        notePath = "";
    }

    // another tab: closed at once, nothing written lost (as the card going)
    function leaveNote() {
        saveNote(Notes.nextNumber());
        leaveArmed = false;
        noteDirty = false;
        notePath = "";
    }

    Timer {
        id: noteSave
        interval: 600
        onTriggered: root.saveNote()
    }

    Timer {
        id: leaveReset
        interval: 4000
        onTriggered: root.leaveArmed = false
    }

    // blockWrites: the write must land on the note it was for
    FileView {
        id: noteFile
        path: root.notePath
        preload: false
        blockWrites: true
        printErrors: false
    }

    // ── Unfinished | Done | Notes ─────────────────────────────────────────
    Row {
        id: tabs

        width: parent.width

        Repeater {
            model: [["open", "\u{F0756}", "To do"], ["doing", "\u{F040A}", "Doing"], ["done", "\u{F05E1}", "Done"], ["notes", "\u{F039E}", "Notes"]]

            Item {
                id: tabItem

                required property var modelData
                readonly property bool current: root.tab === modelData[0]

                width: parent.width / 4
                height: 40

                Row {
                    anchors.centerIn: parent
                    spacing: 8

                    Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        text: tabItem.modelData[1]
                        font.pixelSize: 16
                        color: tabItem.current ? Theme.primary : Theme.textMuted
                    }

                    Label {
                        readonly property string count: root.tabCount(tabItem.modelData[0])
                        anchors.verticalCenter: parent.verticalCenter
                        text: tabItem.modelData[2] + (count !== "" ? "  " + count : "")
                        color: tabItem.current ? Theme.primary : Theme.textMuted
                    }
                }

                Rectangle {
                    anchors.bottom: parent.bottom
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: tabItem.current ? parent.width * 0.7 : 0
                    height: 3
                    radius: Theme.cr(1.5)
                    color: Theme.primary
                    Behavior on width {
                        NumberAnimation { duration: Theme.fast; easing.type: Easing.OutCubic }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.tab = tabItem.modelData[0]
                }
            }
        }
    }

    // ── The items ─────────────────────────────────────────────────────────
    ListView {
        id: list

        visible: root.tab !== "notes"
        anchors.top: tabs.bottom
        anchors.topMargin: 10
        // above the bottom row: the search (or the line to type in) and +
        anchors.bottom: addButton.top
        anchors.bottomMargin: 10
        width: parent.width
        clip: true
        spacing: 6
        model: root.shown

        delegate: Rectangle {
            id: row

            required property var modelData
            readonly property bool editing: root.editingId === modelData.id

            // the row is rebuilt by the change: end editing first
            function save() {
                const id = modelData.id, words = edit.text;
                root.editingId = "";
                Todo.edit(id, words);
            }

            function startEditing() {
                edit.text = modelData.text;
                edit.cursorPosition = edit.length;
                edit.forceActiveFocus();
            }

            width: list.width
            height: Math.max(56, (editing ? edit.implicitHeight : text.implicitHeight) + 34)
            radius: Theme.r(14)
            color: editing ? Theme.tileFillHigh : Theme.tileFill
            border.width: editing ? 1 : 0
            border.color: Theme.primary

            onEditingChanged: if (editing) startEditing()
            Component.onCompleted: if (editing) startEditing()

            // the words stop short of the buttons and wrap there
            Label {
                id: text

                x: 14
                y: 10
                width: buttons.x - x - 12
                visible: !row.editing
                text: row.modelData.text
                wrapMode: Text.Wrap
                font.strikeout: row.modelData.done
                color: row.modelData.done ? Theme.textMuted : Theme.text

                MouseArea {
                    anchors.fill: parent
                    onDoubleClicked: root.editingId = row.modelData.id
                }
            }

            TextEdit {
                id: edit

                x: 14
                y: 10
                width: buttons.x - x - 12
                visible: row.editing
                wrapMode: TextEdit.Wrap
                textFormat: TextEdit.PlainText
                font.family: Theme.font
                font.pixelSize: Theme.textSize
                font.weight: Theme.weight
                color: Theme.text
                selectByMouse: true
                selectionColor: Theme.primary
                selectedTextColor: Theme.primaryContent
                Keys.onPressed: event => {
                    if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && !(event.modifiers & Qt.ShiftModifier)) {
                        row.save();
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Escape) {
                        root.editingId = "";
                        event.accepted = true;
                    }
                }
            }

            Row {
                id: buttons

                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: 6
                spacing: 2

                // editing: save or leave it
                ItemButton {
                    visible: row.editing
                    glyph: "\u{F012C}"
                    glyphColor: Theme.primary
                    onClicked: row.save()
                }

                ItemButton {
                    visible: row.editing
                    glyph: "\u{F0156}"
                    onClicked: root.editingId = ""
                }

                ItemButton {
                    visible: !row.editing
                    glyph: "\u{F03EB}"
                    onClicked: root.editingId = row.modelData.id
                }

                // start on it, or put it back to wait
                ItemButton {
                    visible: !row.editing && !row.modelData.done
                    glyph: row.modelData.doing ? "\u{F03E4}" : "\u{F040A}"
                    glyphColor: row.modelData.doing ? Theme.text : Theme.primary
                    onClicked: Todo.setDoing(row.modelData.id, !row.modelData.doing)
                }

                ItemButton {
                    visible: !row.editing
                    glyph: row.modelData.done ? "\u{F0450}" : "\u{F012C}"
                    onClicked: Todo.toggle(row.modelData.id)
                }

                ItemButton {
                    visible: !row.editing
                    glyph: root.copiedKey === row.modelData.id ? "\u{F012C}" : "\u{F018F}"
                    glyphColor: root.copiedKey === row.modelData.id ? Theme.primary : Theme.text
                    onClicked: root.copyText(row.modelData.id, row.modelData.text)
                }

                ItemButton {
                    visible: !row.editing
                    glyph: "\u{F0A7A}"
                    onClicked: Todo.remove(row.modelData.id)
                }
            }
        }

        Label {
            anchors.centerIn: parent
            visible: list.count === 0
            text: root.words.length ? "Nothing here holds \u201C" + root.query.trim() + "\u201D"
                : root.tab === "open" ? "Nothing to do" : root.tab === "doing" ? "Nothing started: ▶ on a to-do starts it" : "Nothing done yet"
            color: Theme.textMuted
        }

        SmoothWheel {
            flickable: list
        }
    }

    // ── The notes ─────────────────────────────────────────────────────────
    ListView {
        id: noteList

        visible: root.tab === "notes" && root.notePath === "" && !root.paper
        anchors.top: tabs.bottom
        anchors.topMargin: 10
        anchors.bottom: addButton.top
        anchors.bottomMargin: 10
        width: parent.width
        clip: true
        spacing: 6
        model: root.shownNotes

        delegate: Rectangle {
            id: note

            required property var modelData

            width: noteList.width
            height: Math.max(56, noteText.implicitHeight + 24)
            radius: Theme.r(14)
            color: noteArea.containsMouse ? Theme.tileFillHigh : Theme.tileFill

            MouseArea {
                id: noteArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.openNote(note.modelData.path, note.modelData.text, false)
            }

            Column {
                id: noteText

                x: 14
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 28 - noteButtons.width
                spacing: 2

                Label {
                    width: parent.width
                    text: Notes.title(note.modelData.text) || "An empty note"
                    elide: Text.ElideRight
                    color: Notes.title(note.modelData.text) ? Theme.text : Theme.textMuted
                }

                Label {
                    width: parent.width
                    visible: text !== ""
                    text: Notes.preview(note.modelData.text)
                    elide: Text.ElideRight
                    font.pixelSize: Theme.smallSize
                    color: Theme.textMuted
                }
            }

            // how old, pin it to the screen (a sticky window), bin it
            Row {
                id: noteButtons

                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.rightMargin: 6
                spacing: 2

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    rightPadding: 6
                    text: Notes.age(note.modelData.time)
                    font.pixelSize: Theme.smallSize
                    color: Theme.textMuted
                }

                ItemButton {
                    glyph: "\u{F0403}"
                    onClicked: Notes.pin(note.modelData.path)
                }

                ItemButton {
                    glyph: root.copiedKey === note.modelData.path ? "\u{F012C}" : "\u{F018F}"
                    glyphColor: root.copiedKey === note.modelData.path ? Theme.primary : Theme.text
                    onClicked: root.copyText(note.modelData.path, root.noteText(note.modelData.text))
                }

                ItemButton {
                    glyph: "\u{F0A7A}"
                    onClicked: Notes.trash(note.modelData.path)
                }
            }
        }

        Label {
            anchors.centerIn: parent
            visible: noteList.count === 0
            text: root.words.length ? "No note holds \u201C" + root.query.trim() + "\u201D" : "No notes yet"
            color: Theme.textMuted
        }

        SmoothWheel {
            flickable: noteList
        }
    }

    // ── The notes on paper ────────────────────────────────────────────────
    GridView {
        id: noteGrid

        visible: root.tab === "notes" && root.notePath === "" && root.paper
        anchors.top: tabs.bottom
        anchors.topMargin: 10
        anchors.bottom: addButton.top
        anchors.bottomMargin: 10
        width: parent.width
        clip: true
        cellWidth: width / 2
        cellHeight: 138
        model: root.shownNotes

        delegate: Item {
            id: sheetCell

            required property var modelData
            required property int index

            width: noteGrid.cellWidth
            height: noteGrid.cellHeight

            Rectangle {
                id: paperSheet

                anchors.fill: parent
                anchors.margins: 4
                radius: Theme.cr(6)
                color: root.sheet(sheetCell.modelData.path)
                // a sheet leans a little, as if laid down by hand
                rotation: sheetArea.containsMouse ? 0 : [-1.2, 0.8, -0.5, 1.1, -0.9, 0.6][sheetCell.index % 6]
                scale: sheetArea.containsMouse ? 1.02 : 1

                Behavior on rotation {
                    NumberAnimation { duration: Theme.fast }
                }
                Behavior on scale {
                    NumberAnimation { duration: Theme.fast }
                }

                MouseArea {
                    id: sheetArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.openNote(sheetCell.modelData.path, sheetCell.modelData.text, false)
                }

                Label {
                    id: sheetTitle

                    x: 12
                    y: 10
                    width: parent.width - 24 - sheetAge.width
                    text: Notes.title(sheetCell.modelData.text) || "An empty note"
                    elide: Text.ElideRight
                    font.weight: Font.Bold
                    color: root.ink
                    renderType: Text.QtRendering
                }

                Label {
                    id: sheetAge

                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    anchors.verticalCenter: sheetTitle.verticalCenter
                    text: Notes.age(sheetCell.modelData.time)
                    font.family: Theme.monoFont
                    font.pixelSize: 10
                    color: Qt.alpha(root.ink, 0.5)
                }

                Text {
                    x: 12
                    anchors.top: sheetTitle.bottom
                    anchors.topMargin: 4
                    width: parent.width - 24
                    height: parent.height - y - 8
                    text: root.body(sheetCell.modelData.text)
                    wrapMode: Text.Wrap
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                    font.family: Theme.font
                    font.pixelSize: 14
                    lineHeight: 1.05
                    color: root.ink
                    clip: true
                }

                // on hover: pin it to the screen, copy it, bin it
                Row {
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.margins: 4
                    visible: sheetArea.containsMouse || pinArea.containsMouse || copyArea.containsMouse || binArea.containsMouse || root.copiedKey === sheetCell.modelData.path

                    Rectangle {
                        width: 26
                        height: 26
                        radius: Theme.cr(13)
                        color: pinArea.containsMouse ? Qt.alpha(root.ink, 0.1) : "transparent"
                        Icon {
                            anchors.centerIn: parent
                            text: "\u{F0403}"
                            font.pixelSize: 14
                            color: root.ink
                        }
                        MouseArea {
                            id: pinArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Notes.pin(sheetCell.modelData.path)
                        }
                    }

                    Rectangle {
                        width: 26
                        height: 26
                        radius: Theme.cr(13)
                        color: copyArea.containsMouse ? Qt.alpha(root.ink, 0.1) : "transparent"
                        Icon {
                            anchors.centerIn: parent
                            text: root.copiedKey === sheetCell.modelData.path ? "\u{F012C}" : "\u{F018F}"
                            font.pixelSize: 14
                            color: root.ink
                        }
                        MouseArea {
                            id: copyArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.copyText(sheetCell.modelData.path, root.noteText(sheetCell.modelData.text))
                        }
                    }

                    Rectangle {
                        width: 26
                        height: 26
                        radius: Theme.cr(13)
                        color: binArea.containsMouse ? Qt.alpha(root.ink, 0.1) : "transparent"
                        Icon {
                            anchors.centerIn: parent
                            text: "\u{F0A7A}"
                            font.pixelSize: 14
                            color: root.ink
                        }
                        MouseArea {
                            id: binArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Notes.trash(sheetCell.modelData.path)
                        }
                    }
                }
            }
        }

        Label {
            anchors.centerIn: parent
            visible: noteGrid.count === 0
            text: root.words.length ? "No note holds \u201C" + root.query.trim() + "\u201D" : "No notes yet"
            color: Theme.textMuted
        }

        SmoothWheel {
            flickable: noteGrid
        }
    }

    // ── A note open to write in ───────────────────────────────────────────
    Rectangle {
        id: noteEditor

        visible: root.tab === "notes" && root.notePath !== ""
        anchors.top: tabs.bottom
        anchors.topMargin: 10
        anchors.bottom: parent.bottom
        width: parent.width
        radius: Theme.r(14)
        color: root.paper ? root.sheet(root.notePath) : Theme.tileFill
        border.width: Theme.tileEdge
        border.color: Theme.tileEdgeColor

        // back to the list (saving it), and on the right pin and bin
        Row {
            id: noteBar

            x: 6
            y: 6
            spacing: 4

            ItemButton {
                glyph: "\u{F004D}"
                glyphColor: root.paper ? root.ink : Theme.text
                onClicked: root.closeNote()
            }

            Label {
                anchors.verticalCenter: parent.verticalCenter
                text: root.noteIsNew ? "New note" : "All notes"
                font.pixelSize: Theme.smallSize
                color: root.paper ? Qt.alpha(root.ink, 0.6) : Theme.textMuted
            }
        }

        Row {
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 6
            spacing: 2

            ItemButton {
                visible: !root.noteIsNew
                glyph: "\u{F0403}"
                glyphColor: root.paper ? root.ink : Theme.text
                onClicked: {
                    root.saveNote();
                    Notes.pin(root.notePath);
                }
            }

            ItemButton {
                glyph: root.copiedKey === "open" ? "\u{F012C}" : "\u{F018F}"
                glyphColor: root.paper ? root.ink : root.copiedKey === "open" ? Theme.primary : Theme.text
                onClicked: root.copyText("open", noteTitle.text.trim() ? noteTitle.text.trim() + "\n\n" + noteEdit.text : noteEdit.text)
            }

            ItemButton {
                glyph: "\u{F0A7A}"
                glyphColor: root.paper ? root.ink : Theme.text
                onClicked: {
                    noteSave.stop();
                    if (!root.noteIsNew)
                        Notes.trash(root.notePath);
                    root.noteDirty = false;
                    root.leaveArmed = false;
                    root.notePath = "";
                }
            }
        }

        // the title, one line (Enter or Tab goes on to the words)
        TextInput {
            id: noteTitle

            anchors.top: noteBar.bottom
            anchors.topMargin: 4
            x: 14
            width: parent.width - 28
            font.family: Theme.font
            font.pixelSize: root.paper ? 19 : 17
            font.weight: Font.Bold
            color: root.paper ? root.ink : Theme.text
            selectByMouse: true
            selectionColor: Theme.primary
            selectedTextColor: Theme.primaryContent
            maximumLength: 120
            clip: true
            onTextChanged: root.noteEdited()
            Keys.onReturnPressed: noteEdit.forceActiveFocus()
            Keys.onEnterPressed: noteEdit.forceActiveFocus()
            Keys.onEscapePressed: root.closeNote()
            KeyNavigation.tab: noteEdit

            Label {
                visible: noteTitle.text === ""
                text: "Title"
                font: noteTitle.font
                color: root.paper ? Qt.alpha(root.ink, 0.45) : Theme.textMuted
            }
        }

        Rectangle {
            id: titleRule
            anchors.top: noteTitle.bottom
            anchors.topMargin: 6
            x: 14
            width: parent.width - 28
            height: 1
            color: root.paper ? Qt.alpha(root.ink, 0.15) : Theme.islandBorder
        }

        // what it needs before it's saved
        Label {
            id: noteNeeds

            anchors.bottom: parent.bottom
            anchors.bottomMargin: 10
            x: 14
            width: parent.width - 28
            visible: root.leaveArmed || root.noteDirty && (root.noteHasTitle !== root.noteHasWords)
            text: root.leaveArmed ? "Not saved: a note needs a title and some words. Back again leaves it."
                : !root.noteHasTitle ? "Give it a title to save it" : "Write something under the title to save it"
            wrapMode: Text.Wrap
            font.pixelSize: Theme.smallSize
            color: root.leaveArmed ? Theme.error : root.paper ? Qt.alpha(root.ink, 0.6) : Theme.textMuted
        }

        Flickable {
            id: noteFlick

            anchors.top: titleRule.bottom
            anchors.topMargin: 8
            anchors.bottom: noteNeeds.visible ? noteNeeds.top : parent.bottom
            anchors.bottomMargin: noteNeeds.visible ? 6 : 12
            x: 14
            width: parent.width - 28
            contentHeight: noteEdit.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            TextEdit {
                id: noteEdit

                width: noteFlick.width
                wrapMode: TextEdit.Wrap
                font.family: Theme.font
                font.pixelSize: root.paper ? 15 : 14
                color: root.paper ? root.ink : Theme.text
                selectByMouse: true
                selectionColor: Theme.primary
                selectedTextColor: Theme.primaryContent
                onTextChanged: root.noteEdited()
                Keys.onEscapePressed: root.closeNote()
                // keep the line being typed on screen
                onCursorRectangleChanged: {
                    const r = cursorRectangle;
                    if (r.y < noteFlick.contentY)
                        noteFlick.contentY = r.y;
                    else if (r.y + r.height > noteFlick.contentY + noteFlick.height)
                        noteFlick.contentY = r.y + r.height - noteFlick.height;
                }
            }

            Label {
                visible: noteEdit.text === ""
                text: "Write anything"
                font.family: Theme.font
                font.pixelSize: root.paper ? 15 : Theme.textSize
                color: root.paper ? Qt.alpha(root.ink, 0.45) : Theme.textMuted
            }

            SmoothWheel {
                flickable: noteFlick
            }
        }
    }

    // ── Adding one ────────────────────────────────────────────────────────
    Rectangle {
        id: adding

        visible: false
        anchors.verticalCenter: addButton.verticalCenter
        width: parent.width - addButton.width - 10
        height: 48
        radius: Theme.r(14)
        color: Theme.tileFillHigh
        border.width: 1
        border.color: Theme.primary

        TextInput {
            id: input

            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            verticalAlignment: TextInput.AlignVCenter
            font.family: Theme.font
            font.pixelSize: 14
            color: Theme.text
            clip: true
            Keys.onReturnPressed: { Todo.add(text); text = ""; }
            Keys.onEnterPressed: { Todo.add(text); text = ""; }
            Keys.onEscapePressed: { text = ""; adding.visible = false; }
        }

        Label {
            x: 14
            anchors.verticalCenter: parent.verticalCenter
            visible: input.text === ""
            text: "Something to do, then Enter"
            color: Theme.textMuted
        }
    }

    // ── The search, bottom left ───────────────────────────────────────────
    Rectangle {
        id: search

        visible: !adding.visible && !noteEditor.visible
        anchors.verticalCenter: addButton.verticalCenter
        width: parent.width - addButton.width - 10
        height: 48
        radius: Theme.r(14)
        color: Theme.tileFill
        border.width: find.activeFocus ? 1 : 0
        border.color: Theme.primary

        Icon {
            id: findGlyph
            x: 16
            anchors.verticalCenter: parent.verticalCenter
            text: "\u{F0349}"
            font.pixelSize: 16
            color: find.activeFocus ? Theme.primary : Theme.textMuted
        }

        TextInput {
            id: find

            anchors.left: findGlyph.right
            anchors.leftMargin: 10
            anchors.right: clearFind.visible ? clearFind.left : parent.right
            anchors.rightMargin: clearFind.visible ? 4 : 16
            anchors.verticalCenter: parent.verticalCenter
            font.family: Theme.font
            font.pixelSize: 14
            color: Theme.text
            selectByMouse: true
            selectionColor: Theme.primary
            selectedTextColor: Theme.primaryContent
            clip: true
            // cleared via root.query so + clears the search too
            text: root.query
            onTextChanged: root.query = text
            // Esc clears it; empty, the Esc goes on (and closes the card)
            Keys.onPressed: event => {
                if (event.key === Qt.Key_Escape && text !== "") {
                    root.query = "";
                    event.accepted = true;
                }
            }
        }

        Label {
            anchors.left: find.left
            anchors.verticalCenter: parent.verticalCenter
            visible: find.text === ""
            text: root.tab === "notes" ? "Search the notes" : "Search the to-dos"
            color: Theme.textMuted
        }

        // a click anywhere focuses the text
        MouseArea {
            anchors.fill: parent
            z: -1
            cursorShape: Qt.IBeamCursor
            onClicked: find.forceActiveFocus()
        }

        ItemButton {
            id: clearFind
            visible: find.text !== ""
            anchors.right: parent.right
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            glyph: "\u{F0156}"
            onClicked: {
                root.query = "";
                find.forceActiveFocus();
            }
        }
    }

    // the + button, bottom right: a to-do, or on Notes a new note
    Rectangle {
        id: addButton

        visible: !noteEditor.visible
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        width: 52
        height: 52
        radius: Theme.r(16)
        color: Theme.primaryContainer

        Icon {
            anchors.centerIn: parent
            text: adding.visible && root.tab !== "notes" ? "\u{F012C}" : "\u{F0415}"
            font.pixelSize: 22
            color: Theme.primaryContainerContent
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                if (root.tab === "notes") {
                    root.openNote(Notes.newPath(), "", true);
                } else if (adding.visible) {
                    Todo.add(input.text);
                    input.text = "";
                } else {
                    root.startAdding();
                }
            }
        }
    }

    // a small round button on an item: edit, tick, copy or delete
    component ItemButton: Rectangle {
        id: btn

        property string glyph
        property color glyphColor: Theme.text
        signal clicked

        width: 28
        height: 28
        radius: Theme.cr(14)
        color: btnArea.containsMouse ? Theme.tileFillHigh : "transparent"

        Icon {
            anchors.centerIn: parent
            text: btn.glyph
            font.pixelSize: 15
            color: btn.glyphColor
        }

        MouseArea {
            id: btnArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: btn.clicked()
        }
    }
}
