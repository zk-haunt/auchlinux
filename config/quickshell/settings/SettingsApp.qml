import QtQuick
import Quickshell
import Quickshell.Io
import qs.common
import qs.services
import qs.widgets

// Settings app (Super+S): a floating window ("auch-settings" rule) with a
// sidebar of pages; changes save at once (Prefs or the owning script).
//   Ctrl+Tab / Ctrl+Shift+Tab, Ctrl+PgDn / PgUp   next / previous page
//   Home, End, PgUp, PgDn (Ctrl too)              scroll
//   Ctrl+F                                         search all settings
//   Esc, Ctrl+W                                    close
// Search reads every page file's rows on first use (no list to keep); Enter
// opens the page, scrolls to the row and lights it.
FloatingWindow {
    id: root

    readonly property var pages: [
        { name: "welcome", label: "Welcome", icon: "\u{F06A1}" },
        { name: "general", label: "General", icon: "\u{F0A1D}" },
        { name: "display", label: "Display", icon: "\u{F0379}" },
        { name: "input", label: "Keyboard & mouse", icon: "\u{F030C}" },
        { name: "keys", label: "Keys", icon: "\u{F09F9}" },
        { name: "layouts", label: "Layouts", icon: "\u{F0570}" },
        { name: "bar", label: "Appearance", icon: "\u{F1513}" },
        { name: "services", label: "Services", icon: "\u{F08BB}" },
        { name: "apps", label: "Apps", icon: "\u{F003B}" },
        { name: "terminal", label: "Terminal", icon: "\u{F018D}" },
        { name: "wellbeing", label: "Wellbeing", icon: "\u{F05F6}" },
        { name: "about", label: "About", icon: "\u{F02FC}" }
    ]
    // old page names
    readonly property var renamed: ({ theme: "display", idle: "display", osd: "display", notifications: "general", launcher: "services", fastfetch: "terminal" })
    readonly property int pageIndex: Math.max(0, pages.findIndex(p => p.name === (renamed[Bus.settingsPage] ?? Bus.settingsPage)))

    function go(i) {
        Bus.settingsPage = pages[(i + pages.length) % pages.length].name;
    }

    // ── Back and forward (the Mac look's toolbar, as System Settings') ────
    property var backStack: []
    property var forwardStack: []
    property int shownPage: -1
    property bool stepping: false
    Component.onCompleted: shownPage = pageIndex

    onPageIndexChanged: {
        if (stepping)
            stepping = false;
        else if (shownPage >= 0 && shownPage !== pageIndex) {
            backStack = backStack.concat([shownPage]).slice(-30);
            forwardStack = [];
        }
        shownPage = pageIndex;
    }

    function step(by) {
        const from = by < 0 ? backStack : forwardStack;
        if (!from.length)
            return;
        const i = from[from.length - 1];
        if (by < 0) {
            backStack = backStack.slice(0, -1);
            forwardStack = forwardStack.concat([pageIndex]);
        } else {
            forwardStack = forwardStack.slice(0, -1);
            backStack = backStack.concat([pageIndex]);
        }
        if (i !== pageIndex) {
            stepping = true;
            Bus.settingsPage = pages[i].name;
        }
    }

    // ── You (the Mac look's account row): your name and picture ───────────
    property string fullName: ""
    readonly property string userName: Quickshell.env("USER") ?? ""

    Process {
        command: ["sh", "-c", "getent passwd \"$USER\" | cut -d: -f5 | cut -d, -f1"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: root.fullName = text.trim()
        }
    }

    // ── Search ─────────────────────────────────────────────────────────────
    property string query: ""
    property bool searched: false
    property int pick: 0
    // { name → [{ page, label, pageIcon, section, title, text, icon }] }
    property var rowsByPage: ({})
    property var jumpTo: null
    property int jumpTries: 0

    readonly property var found: {
        const words = query.toLowerCase().split(/\s+/).filter(w => w);
        if (!words.length)
            return [];
        const all = [].concat(...pages.map(p => rowsByPage[p.name] ?? []));
        const scored = [];
        for (const r of all) {
            const title = r.title.toLowerCase(), rest = (r.text + " " + r.section + " " + r.label).toLowerCase();
            if (!words.every(w => title.includes(w) || rest.includes(w)))
                continue;
            scored.push({ r: r, s: (words.every(w => title.includes(w)) ? 0 : 1) + (title.startsWith(words[0]) ? 0 : 0.5) });
        }
        return scored.sort((a, b) => a.s - b.s).slice(0, 40).map(x => x.r);
    }
    onQueryChanged: pick = 0

    // a page file's rows: each SettingRow's title, text, icon and Section
    // (string literals only)
    function indexPage(page, src) {
        const lit = s => {
            const parts = s.match(/"((?:[^"\\]|\\.)*)"/g) ?? [];
            return parts.map(x => x.slice(1, -1).replace(/\\u\{[0-9A-Fa-f]+\}/g, "").replace(/\\"/g, '"')).filter(x => x.trim()).join(" / ");
        };
        const out = [];
        let section = "", sectionIndent = -1, row = null;
        for (const line of src.split("\n")) {
            const indent = line.search(/\S/), t = line.trim();
            if (/^Section \{/.test(t)) {
                sectionIndent = indent;
                section = "";
                row = null;
                continue;
            }
            if (/^SettingRow \{/.test(t)) {
                row = { page: page.name, label: page.label, pageIcon: page.icon, section: section, title: "", text: "", icon: "", indent: indent };
                out.push(row);
                continue;
            }
            let m;
            if (indent === sectionIndent + 4 && (m = /^title:\s*(.+)$/.exec(t))) {
                section = lit(m[1]);
                for (const r of out)
                    if (r.section === "" && r.indent > sectionIndent)
                        r.section = section;
            } else if (row && indent === row.indent + 4) {
                if (!row.title && (m = /^title:\s*(.+)$/.exec(t)))
                    row.title = lit(m[1]);
                else if (!row.text && (m = /^text:\s*(.+)$/.exec(t)))
                    row.text = lit(m[1]);
                else if (!row.icon && (m = /^icon:\s*"(\\u\{[0-9A-Fa-f]+\})"/.exec(t)))
                    row.icon = String.fromCodePoint(parseInt(m[1].slice(3, -1), 16));
            }
        }
        const o = Object.assign({}, rowsByPage);
        o[page.name] = out.filter(r => r.title);
        rowsByPage = o;
    }

    function jump(r) {
        if (!r)
            return;
        query = "";
        searchInput.text = "";
        keys.forceActiveFocus();
        Bus.settingsPage = r.page;
        jumpTo = r;
        jumpTries = 0;
        jumpTimer.restart();
    }

    function findRow(item, title) {
        for (const c of item?.children ?? []) {
            if (c.settingRow === true && c.title === title)
                return c;
            const deeper = findRow(c, title);
            if (deeper)
                return deeper;
        }
        return null;
    }

    Timer {
        id: jumpTimer
        interval: 120
        onTriggered: {
            const page = pageLoaders.itemAt(root.pageIndex)?.item;
            const row = page ? root.findRow(page, root.jumpTo?.title) : null;
            if (!row) {
                if (++root.jumpTries < 8)
                    jumpTimer.restart();
                return;
            }
            const f = page.scroll?.flickable;
            if (f) {
                const at = row.mapToItem(f.contentItem, 0, 0);
                // clear of the page's pinned section buttons
                f.contentY = Math.max(0, Math.min(at.y - 30 - (f.pinnedHeight || 60), f.contentHeight - f.height));
            }
            row.flash();
        }
    }

    Instantiator {
        model: root.searched ? root.pages : []

        FileView {
            required property var modelData
            path: Quickshell.shellDir + "/settings/Page" + modelData.name.charAt(0).toUpperCase() + modelData.name.slice(1) + ".qml"
            printErrors: false
            onLoaded: root.indexPage(modelData, text())
        }
    }

    // Home/End/PgUp/PgDn glide the page; a text field keeps its Home/End
    function scrollPage(what) {
        const page = pageLoaders.itemAt(pageIndex)?.item;
        if (!page || !page.scroll)
            return;
        if (what === "top")
            page.scroll.toTop();
        else if (what === "bottom")
            page.scroll.toBottom();
        else
            page.scroll.page(what);
    }

    title: "Settings"
    visible: Bus.settingsOpen
    implicitWidth: 980
    implicitHeight: 680
    minimumSize: Qt.size(760, 480)
    color: Look.windowFill

    // Closed by Hyprland (Super+Shift+Q): the next Super+S opens it again.
    onClosed: Bus.settingsOpen = false
    onVisibleChanged: if (visible) keys.forceActiveFocus()

    Item {
        id: keys

        anchors.fill: parent
        focus: true

        Keys.onPressed: event => {
            const ctrl = event.modifiers & Qt.ControlModifier;
            if (event.key === Qt.Key_Escape || (ctrl && event.key === Qt.Key_W))
                Bus.settingsOpen = false;
            else if (ctrl && event.key === Qt.Key_F)
                searchInput.forceActiveFocus();
            else if (ctrl && (event.key === Qt.Key_Tab || event.key === Qt.Key_PageDown))
                root.go(root.pageIndex + 1);
            else if (ctrl && (event.key === Qt.Key_Backtab || event.key === Qt.Key_PageUp))
                root.go(root.pageIndex - 1);
            else if (event.key === Qt.Key_Home)
                root.scrollPage("top");
            else if (event.key === Qt.Key_End)
                root.scrollPage("bottom");
            else if (event.key === Qt.Key_PageUp)
                root.scrollPage(-1);
            else if (event.key === Qt.Key_PageDown)
                root.scrollPage(1);
            else
                return;
            event.accepted = true;
        }

        // the window colour as an item, so window captures include it
        Rectangle {
            anchors.fill: parent
            color: Look.windowFill
        }

        // ── Sidebar ────────────────────────────────────────────────────────
        // The head: icon and name (mac: traffic lights, only red works;
        // pacman: dot-matrix name, red dot). < folds to an icon rail
        // (Prefs.settingsRail); the icon unfolds it.
        Rectangle {
            id: sidebar

            readonly property bool rail: Prefs.settingsRail

            width: rail ? 64 : 196
            height: parent.height
            color: Look.sidebarFill
            clip: true

            Behavior on width {
                NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
            }

            // the < (mac: top right; pacman: bottom); folded, the icon (or a
            // gear in mac and pacman) unfolds
            Rectangle {
                visible: !sidebar.rail || Look.mac || Look.pacman
                x: sidebar.rail ? (sidebar.width - width) / 2 : Look.mac || Look.pacman ? sidebar.width - width - 14 : 19
                y: Look.pacman && !sidebar.rail ? sidebar.height - height - 14 : Look.mac ? (sidebar.rail ? 40 : 14) : Look.pacman ? 24 : 25
                z: 1
                width: 36
                height: 36
                radius: 18
                color: railMouse.containsMouse ? Theme.hoverLayer : "transparent"

                Icon {
                    anchors.centerIn: parent
                    text: sidebar.rail ? "\u{F0493}" : "\u{F0141}"
                    font.pixelSize: sidebar.rail ? 18 : 22
                    color: Look.text
                }

                MouseArea {
                    id: railMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Prefs.settingsRail = !Prefs.settingsRail
                }
            }

            Rectangle {
                visible: Look.mac
                anchors.right: parent.right
                width: 1
                height: parent.height
                color: Look.divider
            }

            Row {
                visible: Look.mac
                x: 20
                y: 20
                spacing: 8

                Repeater {
                    model: 3

                    Rectangle {
                        required property int index

                        width: 12
                        height: 12
                        radius: 6
                        color: index === 0 ? "#FF5F57" : Theme.withAlpha(Theme.text, 0.2)
                        border.width: 1
                        border.color: Qt.rgba(0, 0, 0, 0.12)

                        Text {
                            visible: index === 0 && lightMouse.containsMouse
                            anchors.centerIn: parent
                            text: "×"
                            font.pixelSize: 11
                            font.bold: true
                            color: "#5a0d0b"
                        }

                        MouseArea {
                            id: lightMouse
                            anchors.fill: parent
                            enabled: index === 0
                            hoverEnabled: true
                            onClicked: Bus.settingsOpen = false
                        }
                    }
                }
            }

            // mac: your account row under the search; a click shows About
            Rectangle {
                visible: Look.mac && !sidebar.rail
                x: 10
                y: 90
                width: sidebar.width - 20
                height: 52
                radius: 8
                color: Bus.settingsPage === "about" ? Theme.withAlpha(Theme.primary, 0.85) : accountMouse.containsMouse ? Theme.hoverLayer : "transparent"

                Rectangle {
                    id: avatar

                    x: 8
                    anchors.verticalCenter: parent.verticalCenter
                    width: 36
                    height: 36
                    radius: 18
                    color: Theme.primaryContainer
                    clip: true

                    Label {
                        anchors.centerIn: parent
                        visible: face.status !== Image.Ready
                        text: (root.fullName || root.userName).split(/\s+/).filter(w => w).slice(0, 2).map(w => w[0].toUpperCase()).join("")
                        font.pixelSize: 14
                        font.weight: Font.DemiBold
                        color: Theme.primaryContainerContent
                    }

                    Image {
                        id: face
                        anchors.fill: parent
                        source: User.face
                        fillMode: Image.PreserveAspectCrop
                        sourceSize: Qt.size(72, 72)
                        asynchronous: true
                        cache: false
                    }
                }

                Column {
                    anchors.left: avatar.right
                    anchors.leftMargin: 10
                    anchors.right: parent.right
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 1

                    Label {
                        width: parent.width
                        elide: Text.ElideRight
                        text: root.fullName || root.userName
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        color: Bus.settingsPage === "about" ? "white" : Look.text
                    }

                    Label {
                        width: parent.width
                        elide: Text.ElideRight
                        text: "This computer"
                        font.pixelSize: 11
                        color: Bus.settingsPage === "about" ? Qt.rgba(1, 1, 1, 0.8) : Look.muted
                    }
                }

                MouseArea {
                    id: accountMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Bus.settingsPage = "about"
                }
            }

            Row {
                visible: Look.pacman && !sidebar.rail
                x: 22
                y: 24
                spacing: 6

                Text {
                    text: "SETTINGS"
                    font.family: "Doto"
                    font.pixelSize: 26
                    font.variableAxes: ({ "ROND": 100, "wght": 900 })
                    renderType: Text.NativeRendering
                    color: Look.text
                }

                Rectangle {
                    y: 4
                    width: 6
                    height: 6
                    radius: 3
                    color: "#D71921"
                }
            }

            // icon and name under the <; folded, just the icon (unfolds)
            Row {
                visible: !Look.mac && !Look.pacman
                x: sidebar.rail ? 15 : 20
                y: sidebar.rail ? 26 : 72
                spacing: 10

                Behavior on x {
                    NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
                }

                Behavior on y {
                    NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
                }

                Rectangle {
                    width: 34
                    height: 34
                    radius: Look.pixel ? 17 : Theme.r(11)
                    color: Theme.primary

                    Icon {
                        anchors.centerIn: parent
                        text: "\u{F0493}"
                        font.pixelSize: 18
                        color: Theme.primaryContent
                    }

                    // hover state layer while folded
                    Rectangle {
                        anchors.fill: parent
                        radius: parent.radius
                        color: Theme.withAlpha(Theme.primaryContent, 0.1)
                        visible: unfoldMouse.containsMouse
                    }

                    MouseArea {
                        id: unfoldMouse
                        anchors.fill: parent
                        enabled: sidebar.rail
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Prefs.settingsRail = false
                    }
                }

                Label {
                    visible: !sidebar.rail
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Settings"
                    font.pixelSize: Look.pixel ? 20 : 17
                    font.weight: Look.pixel ? Font.Normal : Font.Bold
                }
            }

            // The pages, in the middle of what the head leaves of the sidebar;
            // short of room, from leastY down.
            Column {
                // head end, list start, room end (pacman's < sits at the bottom)
                readonly property bool twoRows: !sidebar.rail && !Look.mac && !Look.pacman
                // mac unfolded: search and account row under the buttons
                readonly property real headEnd: Look.mac ? (sidebar.rail ? 76 : 150) : twoRows ? 106 : 60
                readonly property real leastY: Look.mac ? (sidebar.rail ? 88 : 152) : twoRows ? 130 : 84
                readonly property real roomEnd: sidebar.height - (Look.pacman && !sidebar.rail ? 50 : 0)

                x: sidebar.rail ? 8 : Look.mac ? 10 : 12
                // mac unfolded: under the account row
                y: Look.mac && !sidebar.rail ? leastY : Math.max(leastY, Math.round(headEnd + (roomEnd - headEnd - height) / 2))
                width: parent.width - 2 * x
                spacing: Look.pixel || Look.pacman ? 4 : Look.panel ? 6 : 2

                Repeater {
                    model: root.pages

                    delegate: Rectangle {
                        id: item

                        required property var modelData
                        required property int index
                        readonly property bool current: index === root.pageIndex

                        // spyms: light fill and an accent bar
                        readonly property bool marked: current && !Theme.settings.indicator

                        width: parent.width
                        height: sidebar.rail ? 44 : Theme.settings.nav
                        radius: sidebar.rail ? Math.min(Theme.settings.navRadius, 16) : Theme.settings.navRadius
                        color: item.marked ? Look.navFill : current ? Theme.tileFillHigh : mouse.containsMouse ? (Look.pacman ? Theme.withAlpha(Look.nd.text, 0.08) : Theme.hoverLayer) : "transparent"
                        Behavior on color {
                            ColorAnimation { duration: Theme.fast }
                        }

                        Rectangle {
                            visible: item.current && Theme.settings.indicator
                            anchors.verticalCenter: parent.verticalCenter
                            width: 3
                            height: 16
                            radius: 1.5
                            color: Theme.primary
                        }

                        // mac: icons on coloured tiles
                        Rectangle {
                            visible: Look.mac
                            x: sidebar.rail ? (parent.width - width) / 2 : 8
                            y: (parent.height - height) / 2
                            width: 22
                            height: 22
                            radius: 6
                            color: Look.macTiles[item.index % Look.macTiles.length]
                        }

                        Icon {
                            x: sidebar.rail ? (parent.width - width) / 2 : Look.mac ? 8 + (22 - width) / 2 : 16
                            y: (parent.height - height) / 2
                            text: item.modelData.icon
                            font.pixelSize: Look.mac ? 13 : Look.pixel || Look.panel ? 18 : 16
                            color: Look.mac ? "white" : item.marked ? Look.navInk : Theme.settings.indicator ? Theme.text : Look.pacman ? Look.text : Theme.textMuted
                        }

                        Label {
                            visible: !sidebar.rail
                            x: Look.mac ? 38 : Look.pixel ? 52 : 48
                            y: (parent.height - height) / 2
                            text: item.modelData.label
                            font.pixelSize: Look.pixel || Look.panel ? 14 : 13
                            font.weight: Theme.settings.indicator || Look.mac ? Theme.weight : Look.pixel ? (item.current ? Font.Medium : Font.Normal) : item.current ? Font.Bold : Font.DemiBold
                            color: item.marked ? Look.navInk : Look.text
                        }

                        MouseArea {
                            id: mouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.go(item.index)
                        }
                    }
                }
            }
        }

        // ── The page ───────────────────────────────────────────────────────
        // Pages made on first open and kept; `shown` = in front. On a panel
        // the title sits above it and the page scrolls under.
        Item {
            id: content

            anchors.left: sidebar.right
            anchors.right: parent.right
            height: parent.height

            // level with the page's column (SettingsPage.columnX)
            Label {
                visible: Look.panel
                x: pageLoaders.itemAt(root.pageIndex)?.item?.columnX ?? 32
                y: 43 - height / 2
                width: parent.width - x - 64
                elide: Text.ElideRight
                text: pageLoaders.itemAt(root.pageIndex)?.item?.title || root.pages[root.pageIndex].label
                font.pixelSize: Theme.settings.title.size
                font.weight: Theme.settings.title.weight
                color: Look.text
            }

            // mac toolbar: back/forward through visited pages
            Row {
                visible: Look.mac
                z: 2
                x: (pageLoaders.itemAt(root.pageIndex)?.item?.columnX ?? 32) - 4
                y: 26
                spacing: 0

                Repeater {
                    model: [{ by: -1, glyph: "\u{F0141}", tip: "Back" }, { by: 1, glyph: "\u{F0142}", tip: "Forward" }]

                    Rectangle {
                        id: navButton

                        required property var modelData
                        readonly property bool can: modelData.by < 0 ? root.backStack.length > 0 : root.forwardStack.length > 0

                        width: 28
                        height: 28
                        radius: 6
                        color: navMouse.containsMouse && can ? Theme.hoverLayer : "transparent"

                        Icon {
                            anchors.centerIn: parent
                            text: navButton.modelData.glyph
                            font.pixelSize: 22
                            color: Look.text
                            opacity: navButton.can ? 0.9 : 0.25
                        }

                        MouseArea {
                            id: navMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            enabled: navButton.can
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.step(navButton.modelData.by)
                        }
                    }
                }
            }

            // × closes the window, as Esc does, at the strip's right end
            Rectangle {
                visible: Look.panel
                x: parent.width - 12 - width
                y: 43 - height / 2
                width: 36
                height: 36
                radius: 18
                color: closeMouse.containsMouse ? Theme.hoverLayer : "transparent"

                Icon {
                    anchors.centerIn: parent
                    text: "\u{F0156}"
                    font.pixelSize: 20
                    color: Look.text
                }

                MouseArea {
                    id: closeMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Bus.settingsOpen = false
                }
            }

            // ── Search ────────────────────────────────────────────────────
            // search pill (Ctrl+F): matches from every page, over the page
            Rectangle {
                id: searchPill

                readonly property bool active: searchInput.activeFocus || root.query !== ""

                // mac unfolded: top of the sidebar, under the buttons
                readonly property bool inSidebar: Look.mac && !sidebar.rail

                z: 3
                x: inSidebar ? -sidebar.width + 10 : parent.width - width - (Look.panel ? 60 : 20)
                y: inSidebar ? 44 : Look.panel ? 43 - height / 2 : 18
                width: inSidebar ? sidebar.width - 20 : active ? 320 : 200
                height: inSidebar ? 30 : 36
                radius: inSidebar ? 8 : 18
                color: active ? Look.windowFill : Theme.withAlpha(Look.text, 0.06)
                border.width: active ? 1 : 0
                border.color: Theme.withAlpha(Theme.primary, 0.6)

                Behavior on width {
                    NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
                }

                Icon {
                    id: searchGlyph
                    x: 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: "\u{F0349}"
                    font.pixelSize: 16
                    color: Look.muted
                }

                TextInput {
                    id: searchInput

                    anchors.left: searchGlyph.right
                    anchors.leftMargin: 8
                    anchors.right: parent.right
                    anchors.rightMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    color: Look.text
                    font.family: Theme.font
                    font.pixelSize: 13
                    clip: true
                    selectByMouse: true
                    onActiveFocusChanged: if (activeFocus) root.searched = true
                    onTextChanged: root.query = text

                    Keys.onPressed: event => {
                        if (event.key === Qt.Key_Escape) {
                            if (text !== "")
                                text = "";
                            else
                                keys.forceActiveFocus();
                        } else if (event.key === Qt.Key_Down) {
                            root.pick = Math.min(root.found.length - 1, root.pick + 1);
                        } else if (event.key === Qt.Key_Up) {
                            root.pick = Math.max(0, root.pick - 1);
                        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                            root.jump(root.found[root.pick]);
                        } else {
                            return;
                        }
                        event.accepted = true;
                    }

                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: !searchInput.text
                        text: searchPill.active ? "Search every setting" : "Search  ·  Ctrl+F"
                        font.pixelSize: 13
                        font.weight: Font.Normal
                        color: Look.muted
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    visible: !searchInput.activeFocus
                    cursorShape: Qt.IBeamCursor
                    onClicked: searchInput.forceActiveFocus()
                }
            }

            Rectangle {
                id: results

                z: 3
                visible: root.query.trim() !== ""
                x: Math.max(12, searchPill.x + searchPill.width - width)
                y: searchPill.y + searchPill.height + 8
                width: Math.min(460, parent.width - 24)
                height: Math.min(440, (root.found.length ? list.contentHeight : 64) + 16)
                radius: 18
                color: Look.windowFill
                border.width: 1
                border.color: Theme.withAlpha(Look.text, 0.14)

                Label {
                    anchors.centerIn: parent
                    visible: root.found.length === 0
                    text: "No setting matches “" + root.query.trim() + "”"
                    font.weight: Font.Normal
                    color: Look.muted
                }

                ListView {
                    id: list

                    anchors.fill: parent
                    anchors.margins: 8
                    clip: true
                    model: root.found
                    currentIndex: root.pick
                    boundsBehavior: Flickable.StopAtBounds

                    delegate: Rectangle {
                        id: hit

                        required property var modelData
                        required property int index

                        width: ListView.view.width
                        height: hitText.implicitHeight + 16
                        radius: 12
                        color: index === root.pick ? Theme.withAlpha(Theme.primary, 0.14) : hitMouse.containsMouse ? Theme.hoverLayer : "transparent"

                        Icon {
                            id: hitIcon
                            x: 10
                            anchors.verticalCenter: parent.verticalCenter
                            text: hit.modelData.icon || hit.modelData.pageIcon
                            font.pixelSize: 16
                            color: Look.rowIcon
                        }

                        Column {
                            id: hitText
                            anchors.left: hitIcon.right
                            anchors.leftMargin: 12
                            anchors.right: parent.right
                            anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 1

                            Label {
                                width: parent.width
                                text: hit.modelData.title
                                elide: Text.ElideRight
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                                color: Look.text
                            }

                            Label {
                                width: parent.width
                                text: hit.modelData.label + (hit.modelData.section ? "  ›  " + hit.modelData.section : "")
                                elide: Text.ElideRight
                                font.pixelSize: 11
                                font.weight: Font.Normal
                                color: Theme.primary
                            }

                            Label {
                                width: parent.width
                                visible: text !== ""
                                text: hit.modelData.text
                                elide: Text.ElideRight
                                font.pixelSize: 11
                                font.weight: Font.Normal
                                color: Look.muted
                            }
                        }

                        MouseArea {
                            id: hitMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.jump(hit.modelData)
                        }
                    }
                }
            }

            Rectangle {
                id: panel

                y: Look.panel ? 72 : 0
                width: parent.width - (Look.panel ? 12 : 0)
                height: parent.height - y - (Look.panel ? 12 : 0)
                radius: Look.panel ? Look.panelRadius : 0
                color: Look.panelFill
                clip: true

                Repeater {
                    id: pageLoaders

                    model: root.pages

                    delegate: Loader {
                        id: loader

                        required property var modelData
                        required property int index
                        readonly property bool current: index === root.pageIndex
                        property bool made: false

                        anchors.fill: parent
                        active: current || made
                        visible: current
                        // "display" → PageDisplay.qml
                        source: "Page" + modelData.name.charAt(0).toUpperCase() + modelData.name.slice(1) + ".qml"
                        onCurrentChanged: if (current) made = true
                        Component.onCompleted: if (current) made = true

                        Binding {
                            when: loader.item !== null && ("shown" in loader.item)
                            target: loader.item
                            property: "shown"
                            value: loader.current && root.visible
                        }
                    }
                }
            }
        }
    }
}
