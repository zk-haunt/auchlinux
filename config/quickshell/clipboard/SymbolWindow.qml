import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.common
import qs.widgets
import Quickshell.Io

// Emoji/glyph picker window (SymbolView) under the bar on the focused screen.
// Esc or a click outside closes.
DropWindow {
    id: root

    property string kind: "emoji"

    open: Bus.card === root.kind && onScreen
    cardView: view

    WlrLayershell.namespace: "auch-" + root.kind

    HyprlandFocusGrab {
        active: root.open
        windows: [root]
        onCleared: if (Bus.card === root.kind) Bus.card = ""
    }

    SymbolView {
        id: view
        kind: root.kind
        open: root.open
    }

    // Emoji (Super+.) and glyph (Super+,) picker view, `kind` "emoji"/"glyph":
    // search (plus skin tone), group tabs, grid, name of the current one; recent first.
    //   Enter, click  type it (wtype)   Shift+Enter, right click  copy
    //   Ctrl+Enter    copy its code (\u{F02A4})
    //   arrows        move              Tab   next group     Esc  clear, close
    // Data: clipboard/data/emoji.tsv and glyph.tsv; recents in ~/.cache/rofi_*_recent,
    // shared with the fallback picker scripts.
    component SymbolView: Rectangle {
        id: view

        property bool open: false
        // hanging from the strip: the frame draws the surface
        property bool bare: false
        // "emoji" or "glyph"
        property string kind: "emoji"
        readonly property bool isEmoji: kind === "emoji"
        // index into layout.flat
        property int current: 0
        property bool tonesOpen: false
        // search text
        property alias text: search.text

        readonly property int cols: 10
        readonly property int cell: 46
        readonly property int headHeight: 30
        readonly property int visibleRows: 7

        readonly property var groups: isEmoji ? emojiGroups : glyphGroups
        readonly property var emojiGroups: [
            { id: "recent", label: "Recent", icon: "\u{F02DA}" },
            { id: "smileys", label: "Smileys", icon: "\u{F01F5}" },
            { id: "people", label: "People", icon: "\u{F1822}" },
            { id: "nature", label: "Nature", icon: "\u{F03E9}" },
            { id: "food", label: "Food", icon: "\u{F0C84}" },
            { id: "travel", label: "Travel", icon: "\u{F14ED}" },
            { id: "activities", label: "Activities", icon: "\u{F0806}" },
            { id: "objects", label: "Objects", icon: "\u{F0336}" },
            { id: "symbols", label: "Symbols", icon: "\u{F02D5}" },
            { id: "flags", label: "Flags", icon: "\u{F023D}" }
        ]
        // Nerd Font sets, a glyph on each tab
        readonly property var glyphGroups: [
            { id: "recent", label: "Recent", icon: "\u{F02DA}" },
            { id: "md", label: "Material Design", icon: "\u{F0986}" },
            { id: "fa", label: "Font Awesome", icon: "\u{F2B4}" },
            { id: "dev", label: "Devicons", icon: "\u{E702}" },
            { id: "cod", label: "Codicons", icon: "\u{EAC4}" },
            { id: "oct", label: "Octicons", icon: "\u{F408}" },
            { id: "weather", label: "Weather", icon: "\u{E302}" },
            { id: "seti", label: "Seti", icon: "\u{E615}" },
            { id: "linux", label: "Linux logos", icon: "\u{F303}" },
            { id: "power", label: "Powerline", icon: "\u{E0B0}" },
            { id: "other", label: "Other", icon: "\u{E62B}" }
        ]
        // none, light ... dark
        readonly property var toneColors: ["#FFC83D", "#F7DECE", "#F3D2A2", "#D5AB88", "#AF7E57", "#7C533E"]
        readonly property var toneNames: ["No skin tone", "Light", "Medium-light", "Medium", "Medium-dark", "Dark"]
        readonly property int tone: isEmoji ? Math.max(0, Math.min(5, Prefs.emojiTone)) : 0

        // { e, group, name, key, words, tones, title, sub }; key/words lowercased
        property var all: []
        property var byGroup: ({})
        // bare emoji -> entry
        property var byBare: ({})
        // newest first: { e, name, words, tones: [] }
        property var recent: []

        readonly property string recentPath: Paths.home + (isEmoji ? "/.cache/rofi_emoji_recent" : "/.cache/rofi_glyph_recent")

        // strip variation selector and tone (not named "bare": that clashes with
        // the frame looks' property and broke loading)
        function plainEmoji(s) {
            return s.replace(/\uFE0F|\uD83C[\uDFFB-\uDFFF]/g, "");
        }

        function searchable(s) {
            return (s ?? "").toLowerCase().replace(/[-_]+/g, " ");
        }

        // bottom heading and line
        function describe(e) {
            if (isEmoji) {
                e.title = e.name.charAt(0).toUpperCase() + e.name.slice(1);
                e.sub = shortcode(e);
            } else {
                e.title = e.name;
                e.sub = "U+" + e.e.codePointAt(0).toString(16).toUpperCase() + "  ·  " + (glyphGroups.find(g => g.id === e.group)?.label ?? "");
            }
            return e;
        }

        // emoji.tsv: emoji, group, name, words, tones; glyph.tsv: glyph, set, name, aliases
        function parseAll(text) {
            const list = [], groups = {}, bareMap = {};
            for (const line of text.split("\n")) {
                const f = line.split("\t");
                if (f.length < (isEmoji ? 5 : 4) || f[0] === "")
                    continue;
                const key = searchable(f[2]);
                // name without its set counts most
                const e = describe({ e: f[0], group: f[1], name: f[2], key: key, base: isEmoji ? key : key.replace(/^\S+ /, ""), words: searchable(f[3]), tones: isEmoji && f[4] ? f[4].split(",") : [] });
                list.push(e);
                (groups[e.group] = groups[e.group] ?? []).push(e);
                bareMap[plainEmoji(e.e)] = bareMap[plainEmoji(e.e)] ?? e;
            }
            all = list;
            byGroup = groups;
            byBare = bareMap;
            parseRecent(recentFile.text());
        }

        function parseRecent(text) {
            const out = [];
            for (const line of (text ?? "").split("\n")) {
                const ch = line.split(/[\t ]/)[0];
                if (!ch || out.some(r => r.e === ch))
                    continue;
                const known = byBare[plainEmoji(ch)];
                const name = known?.name ?? line.slice(ch.length).trim();
                out.push(describe({ e: ch, group: known?.group ?? "", name: name, key: "", base: "", words: "", tones: [] }));
            }
            recent = out.slice(0, 30);
        }

        // with the chosen skin tone
        function shown(entry) {
            return entry && tone > 0 && entry.tones.length === 5 ? entry.tones[tone - 1] : entry?.e ?? "";
        }

        // QML/JS code, one per code point
        function code(ch) {
            // Markup.chars: Array.from splits code points past U+FFFF
            return Markup.chars(ch).map(c => "\\u{" + c.codePointAt(0).toString(16).toUpperCase() + "}").join("");
        }

        function shortcode(entry) {
            return entry ? ":" + entry.name.normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase().replace(/[^a-z0-9]+/g, "_").replace(/^_+|_+$/g, "") + ":" : "";
        }

        // match order: name, prefix, word, anywhere, other words
        // (":relieved_face:" and "md-github" work too)
        readonly property string query: searchable(search.text.trim().replace(/^:+|:+$/g, "")).trim()

        function score(entry, q) {
            const n = entry.base;
            if (n === q || entry.key === q)
                return 0;
            if (n.startsWith(q))
                return 1;
            if ((" " + n).includes(" " + q))
                return 2;
            if (n.includes(q))
                return 3;
            if ((" " + entry.words).includes(" " + q))
                return 4;
            return -1;
        }

        // groups, or search results
        readonly property var sections: {
            if (query !== "") {
                const parts = query.split(/\s+/);
                // bucketed by score, list order within
                const buckets = [[], [], [], [], [], []];
                for (const e of all) {
                    const s = score(e, query);
                    if (s >= 0) {
                        buckets[s].push(e);
                    } else if (parts.length > 1) {
                        const hay = " " + e.key + " " + e.words;
                        if (parts.every(p => hay.includes(" " + p)))
                            buckets[5].push(e);
                    }
                }
                return [{ id: "results", label: "", items: [].concat(...buckets) }];
            }
            const out = [];
            if (recent.length > 0)
                out.push({ id: "recent", label: "Recent", items: recent });
            for (const g of groups.slice(1))
                out.push({ id: g.id, label: g.label, items: byGroup[g.id] ?? [] });
            return out;
        }

        // rows: a heading or up to `cols` emoji
        readonly property var layout: {
            const rows = [], flat = [], rowOf = [], sectionRow = {};
            for (const s of sections) {
                if (s.items.length === 0)
                    continue;
                sectionRow[s.id] = rows.length;
                if (s.label !== "")
                    rows.push({ head: true, label: s.label, section: s.id });
                for (let i = 0; i < s.items.length; i += cols) {
                    const n = Math.min(cols, s.items.length - i);
                    for (let k = 0; k < n; k++) {
                        rowOf.push(rows.length);
                        flat.push(s.items[i + k]);
                    }
                    rows.push({ head: false, section: s.id, first: flat.length - n, count: n });
                }
            }
            return { rows: rows, flat: flat, rowOf: rowOf, sectionRow: sectionRow };
        }
        readonly property var selected: layout.flat[current] ?? null

        // group at the top (lit tab)
        readonly property string atSection: {
            const r = layout.rows[list.indexAt(8, list.contentY + 4)];
            return r ? r.section : "";
        }

        function close() {
            Bus.card = "";
        }

        function reveal() {
            const r = layout.rowOf[current];
            if (r === undefined)
                return;
            // with its heading on the first row
            const prev = layout.rows[r - 1];
            list.positionViewAtIndex(prev?.head ? r - 1 : r, ListView.Contain);
            if (prev?.head)
                list.positionViewAtIndex(r, ListView.Contain);
        }

        function move(dx, dy) {
            const n = layout.flat.length;
            if (n === 0)
                return;
            if (dy === 0) {
                current = Math.max(0, Math.min(n - 1, current + dx));
            } else {
                const r = layout.rowOf[current];
                const col = current - layout.rows[r].first;
                let t = r + dy;
                while (t >= 0 && t < layout.rows.length && layout.rows[t].head)
                    t += dy;
                if (t < 0 || t >= layout.rows.length)
                    return;
                current = layout.rows[t].first + Math.min(col, layout.rows[t].count - 1);
            }
            reveal();
        }

        function jump(id) {
            if (search.text !== "") {
                search.text = "";
                Qt.callLater(() => jump(id));
                return;
            }
            const r = layout.sectionRow[id];
            if (r === undefined)
                return;
            list.positionViewAtIndex(r, ListView.Beginning);
            const row = layout.rows[r].head ? layout.rows[r + 1] : layout.rows[r];
            if (row)
                current = row.first;
        }

        // Tab: next group (Shift: previous)
        function cycle(by) {
            const ids = sections.filter(s => s.items.length > 0).map(s => s.id);
            if (ids.length === 0 || query !== "")
                return;
            const at = Math.max(0, ids.indexOf(layout.rows[layout.rowOf[current]]?.section ?? ids[0]));
            jump(ids[(at + by + ids.length) % ids.length]);
        }

        // type, copy or copy code, and move it first in recents
        function use(entry, how) {
            if (!entry)
                return;
            const ch = shown(entry);
            close();
            if (how === "code")
                Quickshell.execDetached(["sh", "-c", 'printf %s "$1" | wl-copy', "sh", code(ch)]);
            else
                Quickshell.execDetached(["sh", "-c", how === "copy" || !hasWtype
                    ? 'printf %s "$1" | wl-copy'
                    : 'sleep 0.3; wtype "$1"', "sh", ch]);
            // tab-separated for the fallback menus
            remember.command = ["sh", "-c", 'f=$1; mkdir -p "${f%/*}"; { printf "%s\\t%s\\n" "$2" "$3"; cat "$f" 2>/dev/null; } | awk "!seen[\\$1]++" | head -n 30 >"$f.tmp" && mv "$f.tmp" "$f"', "sh", recentPath, ch, entry.name];
            remember.running = true;
        }

        property bool hasWtype: true

        // read on first open (glyphs: 10 000 entries, kept)
        property bool wanted: false

        onOpenChanged: {
            if (open) {
                wanted = true;
                search.text = "";
                tonesOpen = false;
                current = 0;
                recentFile.reload();
                list.positionViewAtBeginning();
                search.forceActiveFocus();
            }
        }
        onLayoutChanged: if (current >= layout.flat.length) current = Math.max(0, layout.flat.length - 1)

        FileView {
            path: view.wanted ? Paths.script(view.isEmoji ? "clipboard/data/emoji.tsv" : "clipboard/data/glyph.tsv") : ""
            printErrors: false
            onLoaded: view.parseAll(text())
        }

        FileView {
            id: recentFile
            path: view.recentPath
            printErrors: false
            watchChanges: true
            onFileChanged: reload()
            onLoaded: view.parseRecent(text())
            onLoadFailed: view.recent = []
        }

        Process {
            id: remember
        }

        Process {
            command: ["sh", "-c", "command -v wtype"]
            running: true
            onExited: code => view.hasWtype = code === 0
        }

        width: cols * cell + 28
        height: column.implicitHeight + 28
        radius: 30
        color: bare ? "transparent" : Theme.cardFill
        border.color: Theme.islandBorder
        border.width: bare ? 0 : 1
        opacity: view.open || view.bare ? 1 : 0
        transform: Translate {
            y: view.open || view.bare ? 0 : -12
            Behavior on y {
                NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
            }
        }
        Behavior on opacity {
            NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
        }

        Column {
            id: column

            x: 14
            y: 14
            width: parent.width - 28
            spacing: 10

            // ── Search, and the skin tone ─────────────────────────────────
            Search.Box {
                width: parent.width
                height: 50
                radius: height / 2
                focused: search.activeFocus

                Icon {
                    id: glyph
                    x: 18
                    anchors.verticalCenter: parent.verticalCenter
                    text: "\u{F0349}"
                    font.pixelSize: 19
                    color: Theme.primary
                }

                TextInput {
                    id: search

                    anchors.left: glyph.right
                    anchors.leftMargin: 12
                    anchors.right: view.isEmoji ? toneButton.left : parent.right
                    anchors.rightMargin: 10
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
                        const shift = event.modifiers & Qt.ShiftModifier;
                        const ctrl = event.modifiers & Qt.ControlModifier;
                        if (event.key === Qt.Key_Escape) {
                            if (view.tonesOpen)
                                view.tonesOpen = false;
                            else if (search.text)
                                search.text = "";
                            else
                                view.close();
                        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                            view.use(view.selected, ctrl ? "code" : shift ? "copy" : "type");
                        } else if (event.key === Qt.Key_Down) {
                            view.move(0, 1);
                        } else if (event.key === Qt.Key_Up) {
                            view.move(0, -1);
                        } else if (event.key === Qt.Key_Right && search.cursorPosition === search.text.length) {
                            view.move(1, 0);
                        } else if (event.key === Qt.Key_Left && search.cursorPosition === 0) {
                            view.move(-1, 0);
                        } else if (event.key === Qt.Key_PageDown) {
                            view.move(0, view.visibleRows);
                        } else if (event.key === Qt.Key_PageUp) {
                            view.move(0, -view.visibleRows);
                        } else if (event.key === Qt.Key_Tab) {
                            view.cycle(1);
                        } else if (event.key === Qt.Key_Backtab) {
                            view.cycle(-1);
                        } else {
                            return;
                        }
                        event.accepted = true;
                    }

                    Search.Hint {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: search.text === ""
                        pixelSize: 16
                        parts: [view.isEmoji ? "Search emoji" : `Search ${view.all.length.toLocaleString(Qt.locale("en_US"), "f", 0)} glyphs: github, arch, folder…`]
                    }
                }

                // skin tone; a click shows the six in place of the tabs
                Rectangle {
                    id: toneButton

                    visible: view.isEmoji
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    width: 30
                    height: 30
                    radius: 9
                    color: toneArea.containsMouse || view.tonesOpen ? Theme.tileFillHigh : "transparent"

                    Rectangle {
                        anchors.centerIn: parent
                        width: 18
                        height: 18
                        radius: 6
                        color: view.toneColors[view.tone]
                    }

                    MouseArea {
                        id: toneArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            view.tonesOpen = !view.tonesOpen;
                            search.forceActiveFocus();
                        }
                    }
                }
            }

            // ── The groups, or the six skin tones ─────────────────────────
            Item {
                width: parent.width
                height: 36

                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 2
                    visible: !view.tonesOpen

                    Repeater {
                        model: view.groups.filter(g => g.id !== "recent" || view.recent.length > 0)

                        Rectangle {
                            id: tab

                            required property var modelData
                            readonly property bool lit: view.query === "" && view.atSection === modelData.id

                            width: 40
                            height: 36
                            radius: 12
                            color: lit ? Theme.withAlpha(Theme.primary, 0.16) : tabArea.containsMouse ? Theme.tileFillHigh : "transparent"

                            Icon {
                                anchors.centerIn: parent
                                text: tab.modelData.icon
                                font.pixelSize: 18
                                color: tab.lit ? Theme.primary : Theme.textMuted
                            }

                            MouseArea {
                                id: tabArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    view.jump(tab.modelData.id);
                                    search.forceActiveFocus();
                                }
                            }

                            Tooltip {
                                target: tab
                                text: tab.modelData.label
                                hovered: tabArea.containsMouse
                            }
                        }
                    }
                }

                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 8
                    visible: view.tonesOpen

                    Repeater {
                        model: 6

                        Rectangle {
                            id: swatch

                            required property int index

                            anchors.verticalCenter: parent.verticalCenter
                            width: 34
                            height: 34
                            radius: 11
                            color: view.tone === index ? Theme.withAlpha(Theme.primary, 0.18) : swatchArea.containsMouse ? Theme.tileFillHigh : "transparent"
                            border.color: view.tone === index ? Theme.primary : "transparent"
                            border.width: 1.5

                            Text {
                                anchors.centerIn: parent
                                text: swatch.index === 0 ? "✋" : "✋" + String.fromCodePoint(0x1F3FA + swatch.index)
                                font.family: "Noto Color Emoji"
                                font.pixelSize: 20
                            }

                            MouseArea {
                                id: swatchArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    Prefs.emojiTone = swatch.index;
                                    view.tonesOpen = false;
                                    search.forceActiveFocus();
                                }
                            }

                            Tooltip {
                                target: swatch
                                text: view.toneNames[swatch.index]
                                hovered: swatchArea.containsMouse
                            }
                        }
                    }
                }
            }

            // ── The emoji ─────────────────────────────────────────────────
            ListView {
                id: list

                width: parent.width
                height: view.visibleRows * view.cell
                clip: true
                model: view.layout.rows
                boundsBehavior: Flickable.StopAtBounds
                cacheBuffer: 400

                delegate: Item {
                    id: row

                    required property var modelData

                    width: ListView.view.width
                    height: modelData.head ? view.headHeight : view.cell

                    Label {
                        visible: row.modelData.head
                        x: 8
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 6
                        text: (row.modelData.label ?? "").toUpperCase()
                        font.pixelSize: Theme.smallSize
                        font.weight: Font.Bold
                        font.letterSpacing: 0.8
                        color: Theme.textMuted
                    }

                    Row {
                        visible: !row.modelData.head

                        Repeater {
                            model: row.modelData.head ? 0 : row.modelData.count

                            Rectangle {
                                id: cellItem

                                required property int index
                                readonly property int flatIndex: row.modelData.first + index
                                readonly property var entry: view.layout.flat[flatIndex] ?? null
                                readonly property bool picked: flatIndex === view.current

                                width: view.cell
                                height: view.cell
                                radius: 12
                                color: picked ? Theme.withAlpha(Theme.primary, 0.18) : "transparent"

                                Text {
                                    anchors.centerIn: parent
                                    text: view.shown(cellItem.entry)
                                    font.family: view.isEmoji ? "Noto Color Emoji" : Theme.iconFont
                                    font.pixelSize: view.isEmoji ? 28 : 22
                                    color: cellItem.picked ? Theme.primary : Theme.text
                                    scale: cellArea.pressed ? 0.88 : cellItem.picked ? 1.12 : 1
                                    Behavior on scale {
                                        NumberAnimation { duration: 110; easing.type: Easing.OutCubic }
                                    }
                                }

                                MouseArea {
                                    id: cellArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    cursorShape: Qt.PointingHandCursor
                                    onEntered: view.current = cellItem.flatIndex
                                    onClicked: mouse => view.use(cellItem.entry, mouse.button === Qt.RightButton ? "copy" : "type")
                                }
                            }
                        }
                    }
                }

                Label {
                    anchors.centerIn: parent
                    visible: view.layout.flat.length === 0
                    text: view.all.length === 0 ? `The list is missing (hypr/scripts/data/${view.kind}.tsv)` : `No ${view.isEmoji ? "emoji" : "glyphs"} for “${search.text.trim()}”`
                    font.pixelSize: 14
                    color: Theme.textMuted
                }
            }

            // ── The one picked ────────────────────────────────────────────
            Rectangle {
                width: parent.width
                height: 56
                radius: 20
                color: Theme.tileFill

                Text {
                    id: big
                    x: 12
                    anchors.verticalCenter: parent.verticalCenter
                    width: 40
                    horizontalAlignment: Text.AlignHCenter
                    text: view.shown(view.selected)
                    font.family: view.isEmoji ? "Noto Color Emoji" : Theme.iconFont
                    font.pixelSize: view.isEmoji ? 32 : 28
                    color: Theme.primary
                }

                Column {
                    anchors.left: big.right
                    anchors.leftMargin: 12
                    anchors.right: hint.left
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 1

                    Label {
                        width: parent.width
                        text: view.selected?.title ?? ""
                        elide: Text.ElideRight
                        font.pixelSize: 14
                        font.weight: Font.DemiBold
                    }

                    Label {
                        width: parent.width
                        text: view.selected?.sub ?? ""
                        elide: Text.ElideRight
                        font.pixelSize: Theme.smallSize
                        color: Theme.textMuted
                    }
                }

                Label {
                    id: hint
                    anchors.right: parent.right
                    anchors.rightMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    text: (view.hasWtype ? "Enter types · Shift+Enter copies" : "Enter copies") + (view.isEmoji ? "" : "\nCtrl+Enter copies " + view.code(view.shown(view.selected)))
                    horizontalAlignment: Text.AlignRight
                    lineHeight: 1.15
                    font.pixelSize: Theme.smallSize
                    color: Theme.textMuted
                }
            }
        }
    }
}
