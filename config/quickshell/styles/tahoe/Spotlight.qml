import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.common
import qs.services
import qs.widgets
import Quickshell.Io
import "mac.js" as M
import "../../launcher/engines.js" as Engines

// tahoe's Spotlight (Super, the menu bar's magnifier, the dock's Apps): a glass
// search bar a fifth of the way down. Sections as macOS Tahoe's: a sum worked
// out as you type (own parser, never eval; Enter copies), Applications (or
// Actions after ">"), Files in your home (fd), Clipboard, Emoji, web search.
//   arrows  move      Enter  open (or copy the answer)      Esc  close
MPanel {
    id: root

    property var menuBar: null
    property int current: 0

    readonly property string query: field.text.trim()
    readonly property var answer: calc(query)
    readonly property bool acting: Apps.prefixIdOf(query) === "actions"
    readonly property var apps: query === "" ? [] : Apps.query(query).slice(0, acting ? 8 : 6)
    // files from fd (filled a moment after typing stops), [path]
    property var files: []
    // emoji.tsv: [{ ch, name, words }], read the first time Spotlight opens
    property var emoji: []
    readonly property var emojiHits: {
        const q = query.toLowerCase();
        if (q.length < 2 || acting || answer !== null)
            return [];
        return emoji.filter(e => e.name.startsWith(q) || e.words.includes(q)).slice(0, 4);
    }
    readonly property var clipHits: {
        const q = query.toLowerCase();
        if (q.length < 3 || acting)
            return [];
        return Clipboard.visibleEntries.filter(e => !e.image && !e.binary && e.text.toLowerCase().includes(q)).slice(0, 3);
    }
    // The rows, in sections: { kind: "header", label } before each kind.
    readonly property var rows: {
        const out = [];
        const section = (label, list) => {
            if (list.length) {
                out.push({ kind: "header", label: label });
                for (const r of list)
                    out.push(r);
            }
        };
        if (answer !== null)
            section("Calculator", [{ kind: "sum", value: answer }]);
        section(acting ? "Actions" : "Applications", apps.map(a => ({ kind: "app", entry: a })));
        if (!acting) {
            section("Files", files.map(f => ({ kind: "file", path: f })));
            section("Clipboard", clipHits.map(e => ({ kind: "clip", entry: e })));
            section("Emoji", emojiHits.map(e => ({ kind: "emoji", ch: e.ch, name: e.name })));
            if (query.length > 0)
                section("Web", [{ kind: "web" }]);
        }
        return out;
    }
    // the next row that can be picked (not a header), from `i` by `d`
    function step(i, d) {
        let j = i;
        do {
            j += d;
        } while (j >= 0 && j < rows.length && rows[j].kind === "header");
        return j >= 0 && j < rows.length ? j : i;
    }
    readonly property int first: rows.findIndex(r => r.kind !== "header")

    // a file's icon from the theme, by its kind
    function fileIcon(path) {
        if (path.endsWith("/"))
            return "folder";
        const ext = (path.split(".").pop() ?? "").toLowerCase();
        if (["png", "jpg", "jpeg", "webp", "gif", "svg", "bmp"].includes(ext))
            return "image-x-generic";
        if (["mp4", "mkv", "webm", "mov", "avi"].includes(ext))
            return "video-x-generic";
        if (["mp3", "flac", "ogg", "wav", "m4a", "opus"].includes(ext))
            return "audio-x-generic";
        if (ext === "pdf")
            return "application-pdf";
        if (["zip", "tar", "gz", "xz", "7z", "zst"].includes(ext))
            return "package-x-generic";
        return "text-x-generic";
    }

    Timer {
        id: fdLater
        interval: 260
        onTriggered: {
            const q = root.query;
            if (q.length < 2 || root.acting || root.answer !== null) {
                root.files = [];
                return;
            }
            fdRun.command = ["fd", "--color", "never", "--absolute-path", "--max-results", "5", "--ignore-case", "--fixed-strings", "--", q, Paths.home];
            fdRun.running = true;
        }
    }

    Process {
        id: fdRun
        stdout: StdioCollector {
            onStreamFinished: root.files = text.split("\n").filter(l => l !== "")
        }
    }

    FileView {
        id: emojiFile
        path: root.open && root.emoji.length === 0 ? Paths.script("clipboard/data/emoji.tsv") : ""
        printErrors: false
        onLoaded: {
            const list = [];
            for (const line of emojiFile.text().split("\n")) {
                const f = line.split("\t");
                if (f.length >= 4 && f[0])
                    list.push({ ch: f[0], name: f[2].toLowerCase(), words: (f[2] + " " + f[3]).toLowerCase() });
            }
            root.emoji = list;
        }
    }

    // A sum, or null: numbers, + - * / % ^ and brackets only; anything else
    // isn't a sum. Shunting-yard into reverse Polish, then worked out.
    function calc(text) {
        if (!/^[0-9.+\-*/%^()\s]+$/.test(text) || !/[+\-*/%^]/.test(text) || !/\d/.test(text))
            return null;
        const tokens = text.match(/\d*\.?\d+|[+\-*/%^()]/g) ?? [];
        // "neg" is a minus in front of a number: tighter than * and /,
        // looser than ^ (so -2^2 is -4, as in maths).
        const prec = { "+": 1, "-": 1, "*": 2, "/": 2, "%": 2, "neg": 2.5, "^": 3 };
        const out = [], ops = [];
        let prev = null;
        for (const t of tokens) {
            if (/\d/.test(t)) {
                out.push(Number(t));
            } else if (t === "(") {
                ops.push(t);
            } else if (t === ")") {
                while (ops.length && ops[ops.length - 1] !== "(")
                    out.push(ops.pop());
                if (!ops.length)
                    return null;
                ops.pop();
            } else if (t === "-" && (prev === null || prev in prec || prev === "(")) {
                // A minus with nothing before it to subtract from.
                ops.push("neg");
            } else {
                while (ops.length && ops[ops.length - 1] !== "(" && (prec[ops[ops.length - 1]] > prec[t]
                    || (prec[ops[ops.length - 1]] === prec[t] && t !== "^")))
                    out.push(ops.pop());
                ops.push(t);
            }
            prev = t;
        }
        while (ops.length) {
            const o = ops.pop();
            if (o === "(")
                return null;
            out.push(o);
        }
        const st = [];
        for (const t of out) {
            if (typeof t === "number") {
                st.push(t);
                continue;
            }
            if (t === "neg") {
                if (st.length < 1)
                    return null;
                st.push(-st.pop());
                continue;
            }
            if (st.length < 2)
                return null;
            const b = st.pop(), a = st.pop();
            st.push(t === "+" ? a + b : t === "-" ? a - b : t === "*" ? a * b : t === "/" ? a / b
                : t === "%" ? a % b : Math.pow(a, b));
        }
        if (st.length !== 1 || !isFinite(st[0]))
            return null;
        return Math.round(st[0] * 1e10) / 1e10;
    }

    // An app's right-click: open it, or keep it in the dock (or take it out).
    function openAppMenu(entry, item, m) {
        const p = item.mapToItem(appMenu, m.x, m.y);
        appMenu.popup(p.x, p.y, [
            { text: "Open", run: () => { Bus.card = ""; Apps.launch(entry); } },
            { separator: true },
            { text: Tasks.isPinnedEntry(entry) ? "Remove from Dock" : "Keep in Dock", run: () => Tasks.setPinnedEntry(entry, !Tasks.isPinnedEntry(entry)) }
        ]);
    }

    function pick(i) {
        const r = root.rows[i];
        if (!r || r.kind === "header")
            return;
        Bus.card = "";
        if (r.kind === "sum")
            Quickshell.clipboardText = String(r.value);
        else if (r.kind === "file")
            Quickshell.execDetached(["xdg-open", r.path]);
        else if (r.kind === "clip")
            Clipboard.use(r.entry, true);
        else if (r.kind === "emoji")
            Quickshell.clipboardText = r.ch;
        else if (r.kind === "web")
            Quickshell.execDetached(["xdg-open", Engines.url(Prefs.searchEngine, root.query)]);
        else
            Apps.launch(r.entry);
    }

    name: Style.route("launcher").card
    bars: menuBar ? [menuBar] : []
    align: "center"
    top: Math.round(modelData.height * 0.18)
    keyboard: true
    radius: 26
    panelWidth: Math.min(660, modelData.width - 80)
    panelHeight: 52 + (rows.length > 0 ? list.height + 10 : 0)

    onOpenChanged: if (open) {
        field.text = "";
        root.current = 0;
        root.files = [];
        if (Clipboard.entries.length === 0)
            Clipboard.refresh();
        Qt.callLater(() => field.forceActiveFocus());
    }

    // ── The bar ───────────────────────────────────────────────────────────
    Item {
        width: parent.width
        height: 52

        PhosphorIcon {
            id: glass

            x: 18
            anchors.verticalCenter: parent.verticalCenter
            name: "magnifying_glass"
            size: 20
            color: Theme.textMuted
        }

        TextInput {
            id: field

            anchors.left: glass.right
            anchors.leftMargin: 12
            anchors.right: parent.right
            anchors.rightMargin: 18
            anchors.verticalCenter: parent.verticalCenter
            color: Theme.text
            selectionColor: Theme.withAlpha(Theme.primary, 0.4)
            selectedTextColor: Theme.text
            font.family: Theme.font
            font.pixelSize: 20
            clip: true
            onTextChanged: {
                root.files = [];
                fdLater.restart();
                Qt.callLater(() => root.current = Math.max(0, root.first));
            }

            Keys.onPressed: event => {
                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                    root.pick(root.current);
                else if (event.key === Qt.Key_Down || event.key === Qt.Key_Tab)
                    root.current = root.step(root.current, 1);
                else if (event.key === Qt.Key_Up || event.key === Qt.Key_Backtab)
                    root.current = root.step(root.current, -1);
                else
                    return;
                event.accepted = true;
            }

            Label {
                anchors.verticalCenter: parent.verticalCenter
                visible: field.text === ""
                text: "Spotlight Search"
                font.pixelSize: 20
                color: Theme.withAlpha(Theme.textMuted, 0.7)
            }
        }
    }

    // ── The results ───────────────────────────────────────────────────────
    Rectangle {
        visible: root.rows.length > 0
        x: 12
        y: 52
        width: parent.width - 24
        height: 1
        color: Theme.withAlpha(Theme.text, 0.1)
    }

    ListView {
        id: list

        x: 8
        y: 58
        width: parent.width - 16
        height: Math.min(contentHeight, 460)
        model: root.rows
        currentIndex: root.current
        interactive: contentHeight > height
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        delegate: Item {
            id: row

            required property var modelData
            required property int index
            readonly property bool picked: index === root.current

            readonly property bool header: modelData.kind === "header"

            width: ListView.view.width
            height: header ? 26 : 40

            // a section's name
            Label {
                visible: row.header
                x: 12
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 4
                text: row.modelData.label ?? ""
                font.pixelSize: 11
                font.weight: Font.DemiBold
                color: Theme.textMuted
            }

            Rectangle {
                anchors.fill: parent
                visible: !row.header
                radius: 10
                color: row.picked ? Theme.primary : rowMouse.containsMouse ? Theme.withAlpha(Theme.text, 0.08) : "transparent"
            }

            // an app's MacTahoe icon when that set has it (as the dock)
            Image {
                id: macRowIcon

                readonly property string name: row.modelData.kind === "app" ? (row.modelData.entry.icon || "") : ""
                x: 10
                anchors.verticalCenter: parent.verticalCenter
                width: 26
                height: 26
                source: name && !name.startsWith("/") ? "file://" + Paths.home + "/.local/share/icons/MacTahoe/apps/scalable/" + name + ".svg" : ""
                sourceSize.width: 64
                sourceSize.height: 64
                asynchronous: true
                smooth: true
                visible: status === Image.Ready
            }

            IconImage {
                id: rowIcon

                visible: (row.modelData.kind === "app" || row.modelData.kind === "file") && !macRowIcon.visible
                x: 10
                anchors.verticalCenter: parent.verticalCenter
                implicitSize: 26
                source: row.modelData.kind === "app" ? Quickshell.iconPath(row.modelData.entry.icon || "", "application-x-executable")
                    : row.modelData.kind === "file" ? Quickshell.iconPath(root.fileIcon(row.modelData.path), "text-x-generic") : ""
                asynchronous: true
            }

            Label {
                visible: row.modelData.kind === "emoji"
                x: 10
                width: 26
                anchors.verticalCenter: parent.verticalCenter
                horizontalAlignment: Text.AlignHCenter
                text: row.modelData.ch ?? ""
                font.pixelSize: 20
            }

            PhosphorIcon {
                visible: row.modelData.kind === "clip" || row.modelData.kind === "web"
                x: 13
                anchors.verticalCenter: parent.verticalCenter
                name: row.modelData.kind === "web" ? "globe" : "copy"
                size: 20
                color: row.picked ? Theme.primaryContent : Theme.textMuted
            }

            Label {
                visible: row.modelData.kind === "sum"
                x: 10
                width: 26
                anchors.verticalCenter: parent.verticalCenter
                horizontalAlignment: Text.AlignHCenter
                text: "="
                font.pixelSize: 20
                font.weight: Font.Bold
                color: row.picked ? Theme.primaryContent : Theme.primary
            }

            // An app's name, a file's, a copied text: plain text.
            Label {
                visible: !row.header
                x: 46
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - x - kindLabel.implicitWidth - 24
                text: {
                    const r = row.modelData;
                    if (r.kind === "sum")
                        return String(r.value);
                    if (r.kind === "file")
                        return r.path.replace(/\/$/, "").split("/").pop() + "   " + r.path.replace(Paths.home, "~").replace(/\/[^/]*\/?$/, "");
                    if (r.kind === "clip")
                        return r.entry.text;
                    if (r.kind === "emoji")
                        return r.name;
                    if (r.kind === "web")
                        return "Search the web for “" + root.query + "”";
                    return r.entry?.name ?? "";
                }
                textFormat: Text.PlainText
                elide: Text.ElideRight
                font.pixelSize: 14
                font.weight: row.modelData.kind === "sum" ? Font.Bold : Font.Normal
                color: row.picked ? Theme.primaryContent : Theme.text
            }

            Label {
                id: kindLabel

                anchors.right: parent.right
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                visible: !row.header
                text: ({ sum: "Copy Answer", file: "Open", clip: "Copy", emoji: "Copy", web: Engines.byId(Prefs.searchEngine)?.label ?? "Web" })[row.modelData.kind]
                    ?? (root.acting ? "Action" : "Application")
                font.pixelSize: 12
                color: row.picked ? Theme.withAlpha(Theme.primaryContent, 0.8) : Theme.textMuted
            }

            MouseArea {
                id: rowMouse

                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                enabled: !row.header
                onEntered: root.current = row.index
                onClicked: m => {
                    if (m.button === Qt.RightButton && row.modelData.kind === "app")
                        root.openAppMenu(row.modelData.entry, row, m);
                    else if (m.button === Qt.LeftButton)
                        root.pick(row.index);
                }
            }
        }
    }

    // A macOS menu: the accent under the pointer.
    ContextMenu {
        id: appMenu

        fill: Theme.withAlpha(Theme.surfaceContainerHigh, 0.97)
        radius: 12
        rowRadius: 6
    }
}
