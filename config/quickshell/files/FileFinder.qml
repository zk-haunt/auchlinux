import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.common
import qs.widgets
import Quickshell.Io
import Quickshell.Widgets

// File finder window (Super+Shift+E), under the bar; view in FilesView.
// Esc or a click outside closes.
DropWindow {
    id: root

    open: Bus.card === "files" && onScreen
    cardView: view

    WlrLayershell.namespace: "auch-files"

    HyprlandFocusGrab {
        active: root.open
        windows: [root]
        onCleared: if (Bus.card === "files") Bus.card = ""
    }

    FilesView {
        id: view
        open: root.open
    }

    // File finder view: one folder, filtered,
    // or everywhere under home (fd).
    //   type        filter / search        Tab          folder <-> everywhere
    //   Enter       open (folders: go in)  Backspace    up (empty search; Alt+Up)
    //   Ctrl+Enter  show in Dolphin        Shift+Enter  copy path
    //   Ctrl+H      hidden files           Esc          clear, then close
    //   "~/.../" or "/.../" typed: go there
    component FilesView: Rectangle {
        id: view

        property bool open: false
        // hanging from the strip: the frame draws the surface
        property bool bare: false
        // in another shell's panel (Eclipse's Convex centre): closing asks it
        property bool hosted: false
        signal closeRequested

        function close() {
            if (hosted)
                closeRequested();
            else
                Bus.card = "";
        }
        // Eclipse: the launcher's minflair look (soft search pill, plain highlight)
        readonly property bool eclipse: Style.current === "eclipse"
        // current folder, kept between openings
        property string folder: Paths.home
        property bool everywhere: false
        property bool hidden: false
        property int current: 0
        property var found: []          // everywhere: absolute paths
        property bool searching: false
        readonly property int rowHeight: 52
        readonly property int visibleRows: 8

        // { path, name, dir, size, modified }: folders first, then by name. Read with
        // `find`: FolderListModel can't open paths with "#", "?" or "%".
        property var listed: []
        readonly property var shown: {
            const q = search.text.trim().toLowerCase();
            if (everywhere)
                return found.map(p => ({ path: p.replace(/\/$/, ""), name: p.replace(/\/$/, "").split("/").pop(), dir: p.endsWith("/"), size: -1, modified: null }));
            if (!q)
                return listed;
            // prefix matches first, then contains
            const starts = listed.filter(f => f.name.toLowerCase().startsWith(q));
            return starts.concat(listed.filter(f => !f.name.toLowerCase().startsWith(q) && f.name.toLowerCase().includes(q)));
        }
        readonly property var selected: shown[current] ?? null

        function tilde(p) {
            return p === Paths.home ? "~" : p.startsWith(Paths.home + "/") ? "~" + p.slice(Paths.home.length) : p;
        }

        // normalised `dir` (".", "..", slashes)
        function go(dir) {
            const out = [];
            for (const part of dir.split("/")) {
                if (part === "..")
                    out.pop();
                else if (part && part !== ".")
                    out.push(part);
            }
            folder = "/" + out.join("/");
            everywhere = false;
            search.text = "";
            current = 0;
        }

        // set here, not bound, so it never runs with the old folder
        function relist() {
            lister.running = false;
            lister.forFolder = folder;
            lister.command = ["find", folder, "-mindepth", "1", "-maxdepth", "1", "-printf", "%Y\t%s\t%T@\t%f\\0"];
            lister.running = true;
        }

        function up() {
            if (folder === "/")
                return;
            go(folder.slice(0, folder.lastIndexOf("/")) || "/");
        }

        function activate(f) {
            if (!f)
                return;
            if (f.dir) {
                go(f.path);
                return;
            }
            Run.app(["xdg-open", f.path]);
            close();
        }

        function reveal(f) {
            Run.app(f ? ["dolphin", "--select", f.path] : ["dolphin", folder]);
            close();
        }

        function copyPath(f) {
            Quickshell.execDetached(["wl-copy", "--", f ? f.path : folder]);
            close();
        }

        function size(n) {
            if (n < 0)
                return "";
            const u = ["B", "KB", "MB", "GB", "TB"];
            let i = 0;
            while (n >= 1024 && i < u.length - 1) {
                n /= 1024;
                i++;
            }
            return (i ? n.toFixed(n < 10 ? 1 : 0) : n) + " " + u[i];
        }

        // theme icon by file name
        function iconFor(f) {
            if (f.dir) {
                const special = { Downloads: "folder-download", Documents: "folder-documents", Pictures: "folder-pictures", Music: "folder-music", Videos: "folder-videos", Desktop: "user-desktop" };
                return f.path === Paths.home ? "user-home" : (special[f.name] ?? "folder");
            }
            const ext = f.name.includes(".") ? f.name.split(".").pop().toLowerCase() : "";
            const kinds = [
                [["png", "jpg", "jpeg", "gif", "webp", "svg", "bmp", "avif", "heic"], "image-x-generic"],
                [["mp4", "mkv", "webm", "mov", "avi"], "video-x-generic"],
                [["mp3", "flac", "ogg", "opus", "wav", "m4a"], "audio-x-generic"],
                [["pdf"], "application-pdf"],
                [["zip", "tar", "gz", "xz", "zst", "7z", "rar", "bz2"], "package-x-generic"],
                [["doc", "docx", "odt", "rtf"], "x-office-document"],
                [["xls", "xlsx", "ods", "csv"], "x-office-spreadsheet"],
                [["ppt", "pptx", "odp"], "x-office-presentation"],
                [["iso", "img"], "media-optical"],
                [["sh", "py", "js", "ts", "qml", "lua", "c", "cpp", "h", "rs", "go", "java", "kt"], "text-x-script"],
                [["appimage", "exe"], "application-x-executable"]
            ];
            for (const [exts, icon] of kinds)
                if (exts.includes(ext))
                    return icon;
            return "text-x-generic";
        }

        function move(by) {
            if (shown.length > 0)
                current = Math.max(0, Math.min(shown.length - 1, current + by));
        }

        onOpenChanged: {
            if (open) {
                search.text = "";
                everywhere = false;
                current = 0;
                relist();
                search.forceActiveFocus();
            }
        }
        onShownChanged: {
            if (current >= shown.length)
                current = Math.max(0, shown.length - 1);
            Qt.callLater(() => list.currentIndex = Qt.binding(() => view.current));
        }
        onEverywhereChanged: {
            found = [];
            current = 0;
            if (everywhere)
                fdDebounce.restart();
        }

        onFolderChanged: relist()
        onHiddenChanged: relist()

        // type (d = folder), size, mtime, name; NUL-separated
        Process {
            id: lister

            property string forFolder: ""

            stdout: StdioCollector {
                onStreamFinished: {
                    if (lister.forFolder !== view.folder)
                        return;   // an older folder's answer
                    const base = view.folder === "/" ? "" : view.folder;
                    view.listed = text.split("\0").filter(l => l).map(l => {
                        const [type, size, mtime, ...rest] = l.split("\t");
                        const name = rest.join("\t");
                        return { path: base + "/" + name, name: name, dir: type === "d", size: Number(size), modified: new Date(Number(mtime) * 1000) };
                    }).filter(f => view.hidden || !f.name.startsWith(".")).sort((a, b) => (b.dir - a.dir) || a.name.localeCompare(b.name, undefined, { sensitivity: "base", numeric: true }));
                }
            }
        }

        // everywhere: fd under home, max 200
        Timer {
            id: fdDebounce
            interval: 220
            onTriggered: {
                const q = search.text.trim();
                if (!view.everywhere || q.length < 2) {
                    view.found = [];
                    return;
                }
                // literal text, not a regex; with "/", matched on the whole path
                fd.command = ["fd", "--color", "never", "--absolute-path", "--max-results", "200", "--ignore-case", "--fixed-strings"]
                    .concat(q.includes("/") ? ["--full-path"] : []).concat(view.hidden ? ["--hidden"] : []).concat(["--", q, Paths.home]);
                view.searching = true;
                fd.running = true;
            }
        }

        Process {
            id: fd
            stdout: StdioCollector {
                onStreamFinished: {
                    view.searching = false;
                    if (view.everywhere)
                        view.found = text.split("\n").filter(l => l);
                }
            }
        }

        implicitWidth: 680
        implicitHeight: column.implicitHeight + 28
        width: implicitWidth
        height: implicitHeight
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
            spacing: view.eclipse ? 12 : 10

            // ── Search ────────────────────────────────────────────────────
            Search.Box {
                width: parent.width
                height: view.eclipse ? 40 : 52
                radius: view.eclipse ? 14 : height / 2
                focused: search.activeFocus && !view.eclipse

                Icon {
                    id: glyph
                    x: view.eclipse ? 16 : 18
                    anchors.verticalCenter: parent.verticalCenter
                    text: view.everywhere ? "\u{F0349}" : "\u{F024B}"
                    font.pixelSize: view.eclipse ? 16 : 19
                    color: view.eclipse ? Theme.textMuted : Theme.primary
                }

                TextInput {
                    id: search

                    anchors.left: glyph.right
                    anchors.leftMargin: 14
                    anchors.right: modeChip.left
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    color: Theme.text
                    selectionColor: Theme.withAlpha(Theme.primary, 0.4)
                    selectedTextColor: Theme.text
                    font.family: Theme.font
                    font.pixelSize: view.eclipse ? 14 : 16
                    font.weight: view.eclipse ? Font.Normal : Font.Medium
                    clip: true
                    focus: view.open

                    onTextChanged: {
                        // typed path ending in "/": go there ("~/" and "/" absolute, else relative)
                        const t = text;
                        if (t.length > 1 && t.endsWith("/")) {
                            if (t.startsWith("~/"))
                                view.go(Paths.home + t.slice(1));
                            else if (t.startsWith("/"))
                                view.go(t);
                            else
                                view.go(view.folder + "/" + t);
                            return;
                        }
                        view.current = 0;
                        list.positionViewAtBeginning();
                        if (view.everywhere)
                            fdDebounce.restart();
                    }

                    Keys.onPressed: event => {
                        const ctrl = event.modifiers & Qt.ControlModifier;
                        const shift = event.modifiers & Qt.ShiftModifier;
                        const alt = event.modifiers & Qt.AltModifier;
                        if (event.key === Qt.Key_Escape) {
                            if (search.text)
                                search.text = "";
                            else
                                view.close();
                        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                            if (ctrl)
                                view.reveal(view.selected);
                            else if (shift)
                                view.copyPath(view.selected);
                            else
                                view.activate(view.selected);
                        } else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
                            view.everywhere = !view.everywhere;
                        } else if (event.key === Qt.Key_Down || (ctrl && event.key === Qt.Key_J)) {
                            view.move(1);
                        } else if (event.key === Qt.Key_Up && alt) {
                            view.up();
                        } else if (event.key === Qt.Key_Up || (ctrl && event.key === Qt.Key_K)) {
                            view.move(-1);
                        } else if (event.key === Qt.Key_PageDown) {
                            view.move(view.visibleRows);
                        } else if (event.key === Qt.Key_PageUp) {
                            view.move(-view.visibleRows);
                        } else if (event.key === Qt.Key_Backspace && search.text === "" && !view.everywhere && !event.isAutoRepeat) {
                            view.up();
                        } else if (ctrl && event.key === Qt.Key_H) {
                            view.hidden = !view.hidden;
                            if (view.everywhere)
                                fdDebounce.restart();
                        } else {
                            return;
                        }
                        event.accepted = true;
                    }

                    Search.Hint {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: search.text === ""
                        pixelSize: view.eclipse ? 14 : 16
                        parts: [view.everywhere ? "Search everywhere in ~" : "Filter " + view.tilde(view.folder)]
                    }
                }

                // Tab: folder <-> everywhere
                Rectangle {
                    id: modeChip
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    width: modeText.implicitWidth + 20
                    height: 28
                    radius: 14
                    color: view.everywhere ? Theme.primary : Theme.tileFillHigh

                    Label {
                        id: modeText
                        anchors.centerIn: parent
                        text: view.everywhere ? "Everywhere" : "This folder"
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        color: view.everywhere ? Theme.primaryContent : Theme.textMuted
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            view.everywhere = !view.everywhere;
                            search.forceActiveFocus();
                        }
                    }
                }
            }

            // ── Where ─────────────────────────────────────────────────────
            Item {
                width: parent.width
                height: 22

                Row {
                    x: 8
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - itemCount.implicitWidth - 30
                    clip: true
                    spacing: 2

                    // clickable path parts
                    Repeater {
                        model: {
                            if (view.everywhere)
                                return [{ label: "~", path: Paths.home }];
                            const t = view.tilde(view.folder);
                            const parts = t.split("/").filter((p, i) => p || i === 0);
                            let acc = t.startsWith("~") ? Paths.home : "";
                            const crumbs = parts.map((p, i) => {
                                if (i === 0)
                                    return { label: p || "/", path: t.startsWith("~") ? Paths.home : "/" };
                                acc = acc + "/" + p;
                                return { label: p, path: acc };
                            });
                            // deep folders: start, "...", last three
                            return crumbs.length > 5 ? [crumbs[0], { label: "…", path: crumbs[crumbs.length - 4].path }].concat(crumbs.slice(-3)) : crumbs;
                        }

                        Row {
                            required property var modelData
                            required property int index
                            spacing: 2

                            Label {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: index > 0
                                text: "›"
                                color: Theme.textMuted
                            }

                            Label {
                                anchors.verticalCenter: parent.verticalCenter
                                text: modelData.label
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                                color: crumbArea.containsMouse ? Theme.primary : Theme.text
                                leftPadding: 3
                                rightPadding: 3

                                MouseArea {
                                    id: crumbArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        view.go(modelData.path);
                                        search.forceActiveFocus();
                                    }
                                }
                            }
                        }
                    }
                }

                Label {
                    id: itemCount
                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    text: (view.searching ? "Searching… " : "") + view.shown.length + (view.shown.length === 1 ? " item" : " items") + (view.hidden ? " · hidden shown" : "")
                    font.pixelSize: Theme.smallSize
                    color: Theme.textMuted
                }
            }

            // ── Files ─────────────────────────────────────────────────────
            ListView {
                id: list

                width: parent.width
                height: Math.max(1, Math.min(view.shown.length, view.visibleRows)) * view.rowHeight
                clip: true
                model: view.shown
                currentIndex: view.current
                highlightMoveDuration: 100
                highlightFollowsCurrentItem: true
                boundsBehavior: Flickable.StopAtBounds

                highlight: Rectangle {
                    radius: 16
                    color: view.eclipse ? Theme.tileFill : Theme.withAlpha(Theme.primary, 0.14)

                    Rectangle {
                        visible: !view.eclipse
                        x: 4
                        anchors.verticalCenter: parent.verticalCenter
                        width: 4
                        height: 20
                        radius: 2
                        color: Theme.primary
                    }
                }

                delegate: Item {
                    id: row

                    required property var modelData
                    required property int index
                    readonly property bool selected: index === view.current

                    width: ListView.view.width
                    height: view.rowHeight

                    IconImage {
                        id: icon
                        x: 18
                        anchors.verticalCenter: parent.verticalCenter
                        implicitSize: 28
                        source: Quickshell.iconPath(view.iconFor(row.modelData), "text-x-generic")
                        asynchronous: true
                    }

                    Column {
                        anchors.left: icon.right
                        anchors.leftMargin: 14
                        anchors.right: parent.right
                        anchors.rightMargin: 16
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 1

                        Label {
                            width: parent.width
                            text: row.modelData.name + (row.modelData.dir ? "/" : "")
                            elide: Text.ElideMiddle
                            font.pixelSize: 13
                            font.weight: row.modelData.dir ? Font.DemiBold : Font.Medium
                            color: row.selected ? Theme.primary : Theme.text
                        }

                        Label {
                            width: parent.width
                            visible: text !== ""
                            text: view.everywhere ? view.tilde(row.modelData.path.slice(0, row.modelData.path.lastIndexOf("/")) || "/") : row.modelData.dir ? "" : [view.size(row.modelData.size), row.modelData.modified ? Qt.formatDateTime(row.modelData.modified, "d MMM yyyy, hh:mm") : ""].filter(s => s).join("  ·  ")
                            elide: Text.ElideMiddle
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
                        // middle click: show in Dolphin
                        onClicked: m => m.button === Qt.MiddleButton ? view.reveal(row.modelData) : view.activate(row.modelData)
                    }
                }

                Label {
                    anchors.centerIn: parent
                    visible: view.shown.length === 0
                    text: view.everywhere ? (search.text.trim().length < 2 ? "Type at least 2 letters" : view.searching ? "Searching…" : "Nothing found under ~") : search.text ? "Nothing here matches “" + search.text + "”" : "This folder is empty"
                    font.weight: Font.Normal
                    color: Theme.textMuted
                }

                SmoothWheel {
                    flickable: list
                }
            }

            // ── Keys ──────────────────────────────────────────────────────
            Row {
                anchors.right: parent.right
                rightPadding: 6
                spacing: 12

                Repeater {
                    model: [["↵", "open"], ["⌫", "up"], ["tab", "everywhere"], ["^↵", "Dolphin"], ["⇧↵", "copy path"], ["^H", "hidden"], ["esc", "close"]]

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
    }
}
