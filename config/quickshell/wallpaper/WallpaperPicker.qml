import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.common
import qs.services
import qs.widgets

// Wallpaper picker (Super+Shift+W): tabs Wallpapers, Favourites, Online;
// folder, order and view; theme colours, effects, lists. Layer
// "auch-wallpaper" (blurred by hyprland.lua); a click off it closes it.
//   ←/→ move  ↑/↓ row  Enter set+close  Space set  Esc clear/close
//   Ctrl+G view  Ctrl+S order  Ctrl+H heart  Ctrl+O/L/F tabs  Ctrl+R random
//   Ctrl+1…5 colour  Ctrl+C path  Ctrl+N new list  Ctrl+P any file
PanelWindow {
    id: win

    required property ShellScreen modelData

    readonly property bool open: Bus.card === "wallpaper" && (Quickshell.screens.length === 1 || Hyprland.focusedMonitor?.name === modelData.name)

    screen: modelData
    visible: open || root.opacity > 0.01
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.namespace: "auch-wallpaper"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    MouseArea {
        anchors.fill: parent
        onClicked: Bus.card = ""
    }

    // ── A chip in the bar ─────────────────────────────────────────────────
    component PickerChip: Rectangle {
        id: chip

        property string icon: ""
        property string text: ""
        property bool on: false
        property bool small: false
        // greyed, says why on hover
        property string blocked: ""
        signal clicked

        opacity: blocked ? 0.45 : 1
        width: chipRow.implicitWidth + (small ? 18 : 22)
        height: small ? 26 : 28
        radius: Theme.pill(height)
        // the folders' row sits on the desktop: its own backing
        color: on ? Theme.primary
            : small ? (chipArea.containsMouse ? Qt.tint(Theme.withAlpha(Theme.surfaceContainerLowest, 0.85), Theme.withAlpha(Theme.text, 0.12)) : Theme.withAlpha(Theme.surfaceContainerLowest, 0.82))
            : chipArea.containsMouse ? Theme.withAlpha(Theme.text, 0.14) : Theme.withAlpha(Theme.text, 0.06)

        Row {
            id: chipRow
            anchors.centerIn: parent
            spacing: 6

            Icon {
                anchors.verticalCenter: parent.verticalCenter
                visible: chip.icon !== ""
                text: chip.icon
                font.pixelSize: 13
                color: chip.on ? Theme.primaryContent : Theme.text
            }

            Label {
                anchors.verticalCenter: parent.verticalCenter
                text: chip.text
                font.pixelSize: chip.small ? 11 : Theme.smallSize
                font.weight: chip.on ? Font.DemiBold : Font.Normal
                color: chip.on ? Theme.primaryContent : Theme.text
            }
        }

        MouseArea {
            id: chipArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: chip.blocked ? Qt.ForbiddenCursor : Qt.PointingHandCursor
            onClicked: if (!chip.blocked) chip.clicked()
        }

        Tooltip {
            target: chip
            text: chip.blocked
            hovered: chipArea.containsMouse && chip.blocked !== ""
        }
    }

    // ── A picture: local (path) or online (post) ───────────────────────────
    component PickerCard: Item {
        id: card

        property string path: ""
        property var post: null
        property bool selected: false
        property bool big: false
        property real inset: 0
        signal picked

        // what this screen shows
        property string shownPath: Wallpapers.current
        readonly property bool isCurrent: path !== "" && path === shownPath
        // handed in: inline components can't see the file's ids
        property string downloading: ""
        readonly property bool isApplying: path !== "" ? path === Wallpapers.applying : post !== null && post.file === downloading
        readonly property var dots: path !== "" ? (Wallpapers.paletteOf(path)?.colours ?? []) : []
        // the desktop it would make (glass and accent)
        readonly property color seed: dots.length ? dots[0] : "#808080"
        readonly property real hue: Math.max(0, seed.hslHue)
        readonly property color glass: Theme.dark ? Qt.hsla(hue, Math.min(0.35, seed.hslSaturation), 0.12, 0.9) : Qt.hsla(hue, Math.min(0.4, seed.hslSaturation), 0.93, 0.9)
        readonly property color accent: Theme.dark ? Qt.hsla(hue, Math.max(0.45, seed.hslSaturation), 0.78, 1) : Qt.hsla(hue, Math.max(0.45, seed.hslSaturation), 0.38, 1)

        // opaque even while loading
        Rectangle {
            id: face

            anchors.fill: parent
            anchors.margins: card.inset + (card.selected ? (card.big ? 6 : 4) : 0)
            radius: Theme.r(card.selected ? 7 : 10)
            color: card.dots.length ? card.dots[0] : Theme.surfaceContainer
            clip: true

            Behavior on anchors.margins {
                NumberAnimation { duration: Theme.fast; easing.type: Easing.OutCubic }
            }

            Image {
                anchors.fill: parent
                source: card.path !== "" ? Wallpapers.thumb(card.path) : (card.post?.preview ?? "")
                sourceSize.width: card.big ? 520 : 360
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                opacity: status === Image.Ready ? 1 : 0
                Behavior on opacity {
                    NumberAnimation { duration: Theme.normal }
                }
            }
        }

        Rectangle {
            anchors.fill: parent
            anchors.margins: card.inset
            radius: Theme.r(12)
            color: "transparent"
            border.width: 2
            border.color: Theme.withAlpha(Theme.text, 0.9)
            opacity: card.selected ? 1 : 0
            Behavior on opacity {
                NumberAnimation { duration: Theme.fast }
            }
        }

        Rectangle {
            x: card.inset + 10
            y: card.inset + 10
            visible: card.isCurrent || card.isApplying
            width: badge.implicitWidth + 16
            height: 22
            radius: Theme.pill(height)
            color: Theme.withAlpha(Theme.surfaceContainerLowest, 0.75)

            Label {
                id: badge
                anchors.centerIn: parent
                text: card.isApplying ? (card.post ? "Downloading…" : "Setting…") : "Now"
                font.pixelSize: 10
                font.weight: Font.Bold
                color: Theme.text
            }
        }

        // its colours along its foot
        Rectangle {
            x: face.x
            width: face.width
            height: card.big ? 24 : 20
            y: face.y + face.height - height
            visible: card.dots.length > 0
            color: card.glass
            bottomLeftRadius: face.radius
            bottomRightRadius: face.radius

            Row {
                x: 9
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: card.big ? 26 : 20
                    height: card.big ? 8 : 7
                    radius: Theme.pill(height)
                    color: card.accent
                }

                Repeater {
                    model: card.dots.slice(1)

                    Rectangle {
                        required property string modelData
                        anchors.verticalCenter: parent.verticalCenter
                        width: card.big ? 9 : 8
                        height: width
                        radius: Theme.pill(height)
                        color: modelData
                        border.width: 1
                        border.color: Qt.rgba(1, 1, 1, 0.35)
                    }
                }
            }
        }

        Rectangle {
            visible: card.path !== "" && (Wallpapers.isFavourite(card.path) || hover.containsMouse)
            x: parent.width - card.inset - width - 8
            y: card.inset + 8
            width: 26
            height: 26
            radius: Theme.pill(height)
            color: Theme.withAlpha(Theme.surfaceContainerLowest, 0.7)
            z: 2

            Icon {
                anchors.centerIn: parent
                text: Wallpapers.isFavourite(card.path) ? "\u{F02D1}" : "\u{F02D5}"
                font.pixelSize: 14
                color: Wallpapers.isFavourite(card.path) ? Theme.error : Theme.text
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: Wallpapers.toggleFavourite(card.path)
            }
        }

        MouseArea {
            id: hover
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: card.picked()
        }
    }

    // ── The picker itself ─────────────────────────────────────────────────
    Item {
        id: root

        anchors.centerIn: parent
        // centre the glass, not the whole item
        anchors.verticalCenterOffset: height / 2 - panelCentre
        opacity: open ? 1 : 0
        scale: open ? 1 : 0.96
        onCloseRequested: Bus.card = ""

        Behavior on opacity {
            NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
        }
        Behavior on scale {
            NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
        }


        property bool open: win.open
        property string query: ""
        property string tab: "local"        // local, favs, online
        property string folder: "*"         // "*" all, "" the top of the folder, or a folder's name
        property string list: ""            // Favourites: "" the hearted ones, or a list's name
        readonly property string view: tab === "online" ? "grid" : Prefs.wallPickerView
        readonly property string sort: Prefs.wallPickerSort

        // the local list, filtered and ordered
        readonly property var shown: {
            let l = tab !== "favs" ? Wallpapers.files
                : list !== "" ? (Wallpapers.lists[list] ?? []).filter(f => Wallpapers.files.includes(f))
                : Wallpapers.files.filter(f => Wallpapers.favourites[f] === true);
            if (tab === "local" && folder !== "*")
                l = l.filter(f => Wallpapers.folderOf(f) === folder);
            const q = query.toLowerCase();
            if (q && tab !== "online")
                l = l.filter(f => Wallpapers.name(f).toLowerCase().includes(q) || Wallpapers.folderOf(f).toLowerCase().includes(q));
            if (sort === "colour") {
                const key = new Map(l.map(f => [f, Wallpapers.paletteOf(f)?.key ?? 999]));
                l = l.slice().sort((a, b) => key.get(a) - key.get(b));
            } else if (sort === "newest") {
                l = l.slice().sort((a, b) => (Wallpapers.mtimes[b] ?? 0) - (Wallpapers.mtimes[a] ?? 0));
            }
            return l;
        }
        readonly property int count: tab === "online" ? online.posts.length : shown.length
        property int current: 0
        readonly property string selected: tab === "online" ? "" : (shown[current] ?? "")
        readonly property var selectedPost: tab === "online" ? (online.posts[current] ?? null) : null
        // follows the wallpaper on screen until you move
        property bool following: true

        // strip: glass 5:1, three pictures
        property real panelWidth: Math.min(1400, win.modelData.width * 0.72)
        property real screenWidth: win.modelData.width
        property real screenHeight: win.modelData.height
        readonly property real stripHeight: Math.round(panelWidth / 5)
        readonly property real pad: 30
        readonly property real gap: 22
        readonly property real thumbW: Math.max(40, (panelWidth - 2 * pad - 2 * gap) / 3)
        readonly property real thumbH: Math.max(24, stripHeight - 2 * pad)
        // grid: five across
        readonly property real gridWidth: Math.round(Math.min(1560, screenWidth * 0.84))
        readonly property real gridHeight: Math.round(Math.min(screenHeight * 0.62, 780))
        readonly property int columns: gridWidth > 1300 ? 5 : 4
        readonly property real panelHeight: view === "grid" ? gridHeight : stripHeight
        readonly property real panelCentre: panel.y + panelHeight / 2
        readonly property real panelW: view === "grid" ? gridWidth : panelWidth
        // cells only once sized (else one per wallpaper: a freeze)
        readonly property bool ready: open && panelWidth > 300

        // several screens: "This screen" sets it there only
        property string screenName: win.modelData.name
        readonly property string onScreen: Wallpapers.currentFor(screenName)
        readonly property bool manyScreens: Quickshell.screens.length > 1
        property bool oneScreen: false

        signal closeRequested

        function reset() {
            query = "";
            following = true;
            if (tab === "online")
                tab = "local";
            follow();
            keys.forceActiveFocus();
        }

        function follow() {
            current = Math.max(0, shown.indexOf(onScreen));
            Qt.callLater(() => {
                strip.positionViewAtIndex(current, ListView.Center);
                grid.positionViewAtIndex(current, GridView.Center);
            });
        }

        function move(by) {
            following = false;
            if (count)
                current = Math.max(0, Math.min(count - 1, current + by));
            if (tab === "online" && current >= count - columns)
                online.more();
        }

        function set(close) {
            if (tab === "online") {
                online.take(selectedPost);
                if (close)
                    closeRequested();
                return;
            }
            if (selected && oneScreen && manyScreens)
                Wallpapers.applyTo(screenName, selected);
            else if (selected)
                Wallpapers.apply(selected);
            if (close)
                closeRequested();
        }

        function random() {
            following = false;
            if (count < 2)
                return;
            let i = current;
            while (i === current)
                i = Math.floor(Math.random() * count);
            current = i;
        }

        function setTab(t) {
            if (tab === t)
                return;
            tab = t;
            following = false;
            current = 0;
            if (t === "online" && online.posts.length === 0)
                online.search();
            if (t !== "online" && onScreen && shown.includes(onScreen))
                follow();
        }

        Connections {
            target: Wallpapers
            function onListsChanged() {
                if (root.list !== "" && !Wallpapers.lists[root.list])
                    root.list = "";
            }
        }

        function nextSort() {
            const order = ["name", "colour", "newest"];
            Prefs.wallPickerSort = order[(order.indexOf(sort) + 1) % order.length];
        }

        function toggleView() {
            if (tab === "online")
                return;
            Prefs.wallPickerView = Prefs.wallPickerView === "grid" ? "strip" : "grid";
            Qt.callLater(follow);
        }

        onOpenChanged: {
            if (open) {
                Wallpapers.refresh();
                Qt.callLater(() => {
                    reset();
                    takeChosen();
                });
            } else {
                Wallpapers.chosen = "";
            }
        }

        // a file from Pick a file…: selected once listed
        function takeChosen() {
            const p = Wallpapers.chosen;
            if (!open || p === "")
                return;
            tab = "local";
            folder = "*";
            query = "";
            const i = shown.indexOf(p);
            if (i < 0)
                return;
            Wallpapers.chosen = "";
            following = false;
            current = i;
            Qt.callLater(() => {
                strip.positionViewAtIndex(current, ListView.Center);
                grid.positionViewAtIndex(current, GridView.Center);
            });
        }
        onQueryChanged: if (tab !== "online") {
            following = false;
            current = 0;
        }
        onFolderChanged: {
            following = false;
            current = 0;
        }
        onSortChanged: Qt.callLater(follow)
        onSelectedChanged: {
            if (open && selected)
                Wallpapers.loadColours(selected);
            precut.restart();
            naming = false;
        }

        Connections {
            target: Wallpapers
            function onFilesChanged() {
                if (root.open && Wallpapers.chosen !== "")
                    Qt.callLater(root.takeChosen);
                else if (root.open && root.following && !root.query)
                    Qt.callLater(root.follow);
            }
        }

        // ── Online ─────────────────────────────────────────────────────────────
        QtObject {
            id: online

            // sources (anime hidden by Work safety; Unsplash/Pexels need a key)
            readonly property var sites: ["wallart", "unsplash", "pexels", "bing", "spotlight", "earthview", "chromecast", "konachan", "picsum", "nasa", "wikimedia"]
                .filter(id => Booru.sites.some(s => s.id === id))
                .filter(id => !Prefs.wallHideBooru || !(Booru.sites.find(s => s.id === id)?.anime))
            property string site: "wallart"
            readonly property bool isWallhaven: site === "wallart"
            // Wallhaven's filters, within the policies
            readonly property string cats: Prefs.wallHideBooru ? Prefs.wallhavenCats.slice(0, 1) + "0" + Prefs.wallhavenCats.slice(2) : Prefs.wallhavenCats
            readonly property string purity: Booru.wallNsfwAllowed ? Prefs.wallhavenPurity : "100"

            // flip a bit, never all off
            function flip(bits, i) {
                const next = bits.slice(0, i) + (bits[i] === "1" ? "0" : "1") + bits.slice(i + 1);
                return /1/.test(next) ? next : bits;
            }

            function toggleCat(i) {
                Prefs.wallhavenCats = flip(Prefs.wallhavenCats, i);
                search();
            }

            function togglePurity(i) {
                Prefs.wallhavenPurity = flip(Prefs.wallhavenPurity.slice(0, 2), i) + "0";
                search();
            }

            property var posts: []
            property int page: 0
            property bool loading: false
            property bool done: false
            property string error: ""
            property string asked: ""
            property int serial: 0
            property string setting: ""

            function search() {
                asked = root.query;
                page = 0;
                posts = [];
                done = false;
                root.current = 0;
                more();
            }

            function more() {
                if (loading || done)
                    return;
                loading = true;
                error = "";
                const mine = ++serial;
                const next = page + 1;
                Booru.query(site, asked, next, r => {
                    if (mine !== online.serial)
                        return;
                    online.loading = false;
                    const got = (r.posts ?? []).filter(p => p.file);
                    if (got.length === 0) {
                        online.done = true;
                        if (online.posts.length === 0)
                            online.error = r.error || "Nothing found";
                        return;
                    }
                    online.page = next;
                    // keep the scroll on a new list
                    const y = grid.contentY;
                    online.posts = online.posts.concat(got);
                    if (next > 1)
                        Qt.callLater(() => grid.contentY = y);
                }, isWallhaven ? { cats: cats, purity: purity } : null);
            }

            function take(p) {
                if (!p || !p.file)
                    return;
                setting = p.file;
                Booru.toWallpapers(p, true);
                settle.restart();
            }

            onSiteChanged: search()
        }

        Timer {
            id: settle
            interval: 30000
            onTriggered: online.setting = ""
        }

        // cut out a picture you stop on (1.5 s) for the trace transition
        Timer {
            id: precut
            interval: 1500
            onTriggered: {
                const pic = root.selected;
                if (!root.open || pic === "" || pic === Wallpapers.current || Wallpapers.isVideo(pic))
                    return;
                Quickshell.execDetached(["sh", "-c",
                    't=$(cat "${XDG_STATE_HOME:-$HOME/.local/state}/auch/wallpaper-transition" 2>/dev/null); '
                    + 'case "$t" in ""|trace|random) exec "$0" map "$1" --wait 0 ;; esac',
                    Paths.script("wallpaper/wall-fx.py"), pic]);
            }
        }

        Connections {
            target: Wallpapers
            function onCurrentChanged() {
                online.setting = "";
            }
        }

        implicitWidth: panelW
        implicitHeight: bar.height + 12 + panel.height + 16 + caption.height + (effectsRow.visible ? 8 + effectsRow.height : 0)

        // ── The bar: tabs, folder, order, view ─────────────────────────────────
        Rectangle {
            id: bar

            anchors.horizontalCenter: panel.horizontalCenter
            width: Math.min(root.panelW, barRow.implicitWidth + 20)
            height: 40
            radius: Theme.pill(height)
            color: Theme.withAlpha(Theme.surfaceContainerLowest, 0.78)

            MouseArea {
                anchors.fill: parent
            }

            Row {
                id: barRow

                anchors.verticalCenter: parent.verticalCenter
                x: 10
                spacing: 6

                Repeater {
                    model: [{ id: "local", icon: "\u{F0976}", text: "Wallpapers", n: Wallpapers.files.length },
                        { id: "favs", icon: "\u{F02D1}", text: "Favourites", n: Object.keys(Wallpapers.favourites).length },
                        { id: "online", icon: "\u{F059F}", text: "Online", n: -1 }]

                    PickerChip {
                        required property var modelData
                        anchors.verticalCenter: parent.verticalCenter
                        icon: modelData.icon
                        text: modelData.text + (modelData.n >= 0 ? " " + modelData.n : "")
                        on: root.tab === modelData.id
                        onClicked: root.setTab(modelData.id)
                    }
                }

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 1
                    height: 18
                    color: Theme.withAlpha(Theme.text, 0.2)
                }

                // order and view (not online)
                Repeater {
                    model: root.tab === "online" ? [] : [{ id: "name", icon: "\u{F05BD}", text: "Name" }, { id: "colour", icon: "\u{F03D8}", text: "Colour" }, { id: "newest", icon: "\u{F0150}", text: "Newest" }]

                    PickerChip {
                        required property var modelData
                        anchors.verticalCenter: parent.verticalCenter
                        icon: modelData.icon
                        text: modelData.text
                        on: root.sort === modelData.id
                        onClicked: Prefs.wallPickerSort = modelData.id
                    }
                }

                PickerChip {
                    visible: root.tab !== "online"
                    anchors.verticalCenter: parent.verticalCenter
                    icon: root.view === "grid" ? "\u{F0570}" : "\u{F0571}"
                    text: root.view === "grid" ? "Grid" : "Strip"
                    on: false
                    onClicked: root.toggleView()
                }

                // any file, via the system chooser
                PickerChip {
                    visible: root.tab !== "online"
                    anchors.verticalCenter: parent.verticalCenter
                    icon: "\u{F0770}"
                    text: "Pick a file…"
                    on: false
                    onClicked: Wallpapers.chooseFile()
                }

                // several screens: this screen only
                PickerChip {
                    visible: root.manyScreens && root.tab !== "online"
                    anchors.verticalCenter: parent.verticalCenter
                    icon: "\u{F0379}"
                    text: "This screen"
                    on: root.oneScreen
                    onClicked: root.oneScreen = !root.oneScreen
                }

                PickerChip {
                    visible: root.manyScreens && Wallpapers.hasOwn(root.screenName)
                    anchors.verticalCenter: parent.verticalCenter
                    icon: "\u{F0450}"
                    text: "Same as the rest"
                    on: false
                    onClicked: Wallpapers.forgetScreen(root.screenName)
                }

                // online: the search being typed
                Rectangle {
                    visible: root.tab === "online"
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(180, searchText.implicitWidth + 40)
                    height: 28
                    radius: Theme.pill(height)
                    color: Theme.withAlpha(Theme.text, 0.08)

                    Icon {
                        x: 10
                        anchors.verticalCenter: parent.verticalCenter
                        text: "\u{F0349}"
                        font.pixelSize: 13
                        color: Theme.textMuted
                    }

                    Label {
                        id: searchText
                        x: 30
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.query !== "" ? root.query + (root.query !== online.asked ? "   ⏎" : "") : "type to search"
                        font.pixelSize: Theme.smallSize
                        color: root.query !== "" ? Theme.text : Theme.textMuted
                    }
                }
            }
        }

        // folders (online: sources)
        ListView {
            id: places

            anchors.top: bar.bottom
            anchors.topMargin: 6
            anchors.horizontalCenter: panel.horizontalCenter
            width: Math.min(root.panelW - 40, contentWidth)
            height: root.tab === "favs" && Wallpapers.listNames.length === 0 ? 0 : 30
            visible: height > 0
            orientation: ListView.Horizontal
            spacing: 6
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: !root.open ? [] : root.tab === "online"
                ? online.sites.map(id => ({ id: id, text: Booru.sites.find(s => s.id === id).name }))
                : root.tab === "favs"
                ? [{ id: "", text: "\u2665 Favourites " + Object.keys(Wallpapers.favourites).length }].concat(Wallpapers.listNames.map(n => ({ id: n, text: n + " " + (Wallpapers.lists[n] ?? []).length })))
                : [{ id: "*", text: "All " + Wallpapers.files.length }].concat(Wallpapers.folders.map(f => ({ id: f.name, text: (f.name || "loose") + " " + f.count })))

            delegate: PickerChip {
                required property var modelData
                small: true
                text: modelData.text
                on: root.tab === "online" ? online.site === modelData.id : root.tab === "favs" ? root.list === modelData.id : root.folder === modelData.id
                onClicked: {
                    if (root.tab === "online") {
                        online.site = modelData.id;
                    } else if (root.tab === "favs") {
                        root.list = modelData.id;
                        root.following = false;
                        root.current = 0;
                    } else {
                        root.folder = modelData.id;
                    }
                }
            }
        }

        // Wallhaven: kinds and SFW/Sketchy
        Row {
            id: whFilters

            anchors.top: places.bottom
            anchors.topMargin: 6
            anchors.horizontalCenter: panel.horizontalCenter
            visible: root.open && root.tab === "online" && online.isWallhaven
            height: visible ? 26 : 0
            spacing: 6

            Repeater {
                model: [{ i: 0, text: "General" }, { i: 1, text: "Anime" }, { i: 2, text: "People" }]

                PickerChip {
                    required property var modelData
                    blocked: modelData.i === 1 && Prefs.wallHideBooru ? "Off: Work safety hides anime wallpapers (Settings → General)" : ""
                    small: true
                    text: modelData.text
                    on: online.cats[modelData.i] === "1"
                    onClicked: online.toggleCat(modelData.i)
                }
            }

            Item {
                width: 8
                height: 1
            }

            PickerChip {
                small: true
                text: "SFW"
                on: online.purity[0] === "1"
                onClicked: online.togglePurity(0)
            }

            // past safe: not under Work safety
            PickerChip {
                blocked: Booru.wallNsfwAllowed ? "" : "Off: Work safety's No NSFW keeps wallpapers safe (Settings → General)"
                small: true
                text: "Sketchy"
                on: online.purity[1] === "1"
                onClicked: online.togglePurity(1)
            }
        }

        // ── The glass ──────────────────────────────────────────────────────────
        // alpha must stay above hyprland.lua's ignore_alpha
        Rectangle {
            id: panel

            y: bar.height + 12 + (places.visible ? places.height + 8 : 0) + (whFilters.visible ? whFilters.height + 6 : 0)
            width: root.panelW
            height: root.panelHeight
            radius: Theme.r(22)
            color: Theme.withAlpha(Theme.surfaceContainerLowest, 0.18)
            border.width: 2
            border.color: Theme.tileEdge ? Theme.tileEdgeColor : Theme.withAlpha(Qt.tint(Theme.text, Theme.withAlpha(Theme.primary, 0.45)), 0.6)

            Behavior on width {
                NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
            }
            Behavior on height {
                NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
            }

            // clicks between pictures stay here
            MouseArea {
                anchors.fill: parent
            }

            // strip: three, selected in the middle
            ListView {
                id: strip

                visible: root.view === "strip"
                x: root.pad
                y: root.pad
                width: parent.width - 2 * root.pad
                height: root.thumbH
                orientation: ListView.Horizontal
                spacing: root.gap
                clip: true
                model: root.ready && visible ? root.shown : []
                currentIndex: root.current
                highlightRangeMode: ListView.ApplyRange
                preferredHighlightBegin: root.thumbW + root.gap
                preferredHighlightEnd: 2 * root.thumbW + root.gap
                highlightMoveDuration: 260
                boundsBehavior: Flickable.StopAtBounds
                cacheBuffer: Math.max(0, Math.round(root.thumbW * 3))
                interactive: false

                delegate: PickerCard {
                    required property string modelData
                    required property int index
                    width: root.thumbW
                    height: root.thumbH
                    path: modelData
                    shownPath: root.onScreen
                    selected: index === root.current
                    big: true
                    onPicked: {
                        if (selected) {
                            root.set(true);
                        } else {
                            root.following = false;
                            root.current = index;
                        }
                    }
                }
            }

            // grid: rows of 16:9 cards
            GridView {
                id: grid

                visible: root.view === "grid"
                x: 18
                y: 18
                width: parent.width - 36
                height: parent.height - 36
                clip: true
                cellWidth: Math.floor(width / root.columns)
                cellHeight: Math.round(cellWidth * 9 / 16)
                model: !root.ready || !visible ? [] : root.tab === "online" ? online.posts : root.shown
                currentIndex: root.current
                highlightRangeMode: GridView.ApplyRange
                preferredHighlightBegin: cellHeight * 0.6
                preferredHighlightEnd: height - cellHeight * 1.6
                highlightMoveDuration: 200
                boundsBehavior: Flickable.StopAtBounds
                cacheBuffer: cellHeight * 2
                onAtYEndChanged: if (atYEnd && root.tab === "online")
                    online.more()

                delegate: PickerCard {
                    required property var modelData
                    required property int index
                    width: grid.cellWidth
                    height: grid.cellHeight
                    inset: 5
                    path: typeof modelData === "string" ? modelData : ""
                    post: typeof modelData === "string" ? null : modelData
                    downloading: online.setting
                    shownPath: root.onScreen
                    selected: index === root.current
                    onPicked: {
                        if (selected) {
                            root.set(true);
                        } else {
                            root.following = false;
                            root.current = index;
                        }
                    }
                }
            }

            WheelHandler {
                property real sum: 0
                enabled: root.view === "strip"
                onWheel: event => {
                    sum += Math.abs(event.angleDelta.x) > Math.abs(event.angleDelta.y) ? -event.angleDelta.x : event.angleDelta.y;
                    if (Math.abs(sum) >= 120) {
                        root.move(sum > 0 ? -1 : 1);
                        sum = 0;
                    }
                }
            }

            Label {
                anchors.centerIn: parent
                visible: root.count === 0
                width: parent.width - 80
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: root.tab === "online"
                    ? (online.loading ? "Asking " + (Booru.sites.find(s => s.id === online.site)?.name ?? "") + "…" : online.error || "Type what to look for, then Enter; or pick a source above")
                    : root.tab === "favs" && root.list !== "" ? (root.query ? "Nothing in " + root.list + " matches “" + root.query + "”" : "Nothing in " + root.list + " yet: pick a picture in Wallpapers and click " + root.list + " under it")
                    : root.tab === "favs" ? (root.query ? "No favourite matches “" + root.query + "”" : "No favourites yet: Ctrl+H, or the heart on a card, hearts one")
                    : root.query ? "No wallpaper matches “" + root.query + "”" : "No wallpapers in " + Wallpapers.dir.replace(Paths.home, "~")
                font.weight: Font.Normal
                color: Theme.text
            }
        }

        // ── Caption ───────────────────────────────────────────────────────────
        Rectangle {
            id: caption

            anchors.top: panel.bottom
            anchors.topMargin: 16
            anchors.horizontalCenter: panel.horizontalCenter
            width: Math.min(root.panelW, captionRow.implicitWidth + 28)
            height: 32
            radius: Theme.pill(height)
            color: Theme.withAlpha(Theme.surfaceContainerLowest, 0.72)
            visible: root.count > 0 || root.query !== ""
            clip: true

            MouseArea {
                anchors.fill: parent
            }

            Row {
                id: captionRow
                anchors.centerIn: parent
                spacing: 12

                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.query !== "" && root.tab !== "online"
                    text: "\u{F0349}"
                    font.pixelSize: 13
                    color: Theme.primary
                }

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.query !== "" && root.tab !== "online"
                    text: root.query
                    font.weight: Font.Bold
                    color: Theme.primary
                }

                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.selected !== "" && Wallpapers.isFavourite(root.selected)
                    text: "\u{F02D1}"
                    font.pixelSize: 13
                    color: Theme.error
                }

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.selected !== "" || root.selectedPost !== null
                    text: root.selectedPost ? (root.selectedPost.tags || root.selectedPost.siteName || "").slice(0, 70) : Wallpapers.name(root.selected)
                    font.weight: Font.DemiBold
                    color: Theme.text
                }

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.selectedPost !== null && root.selectedPost.width > 100
                    text: root.selectedPost ? root.selectedPost.width + "×" + root.selectedPost.height : ""
                    font.pixelSize: Theme.smallSize
                    font.weight: Font.Normal
                    color: Theme.textMuted
                }

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.count > 0
                    text: (root.current + 1) + " / " + root.count + (root.tab === "online" && !online.done ? "+" : "")
                    font.pixelSize: Theme.smallSize
                    font.weight: Font.Normal
                    color: Theme.textMuted
                }

                // theme colours; this wallpaper's ringed
                Row {
                    id: swatches

                    readonly property bool ready: Wallpapers.coloursOf === root.selected && Wallpapers.colours.length > 0

                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.selected !== ""
                    spacing: 6

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 1
                        height: 14
                        color: Theme.withAlpha(Theme.text, 0.25)
                    }

                    Item {
                        width: 2
                        height: 1
                    }

                    Repeater {
                        model: swatches.ready ? Wallpapers.colours : []

                        delegate: Rectangle {
                            id: swatch

                            required property string modelData
                            required property int index
                            readonly property bool chosen: index === Wallpapers.colourIndex(root.selected)

                            anchors.verticalCenter: parent.verticalCenter
                            width: 20
                            height: 20
                            radius: Theme.pill(height)
                            color: "transparent"
                            border.width: 2
                            border.color: chosen ? Theme.text : "transparent"

                            Rectangle {
                                anchors.centerIn: parent
                                width: swatch.chosen ? 12 : 16
                                height: width
                                radius: Theme.pill(height)
                                color: swatch.modelData
                                border.width: 1
                                border.color: Theme.withAlpha(Theme.text, 0.3)
                                Behavior on width {
                                    NumberAnimation { duration: Theme.fast; easing.type: Easing.OutCubic }
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                anchors.margins: -2
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Wallpapers.setColour(root.selected, swatch.index)
                            }
                        }
                    }

                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: !swatches.ready
                        text: "colours…"
                        font.pixelSize: Theme.smallSize
                        font.weight: Font.Normal
                        color: Theme.textMuted
                    }
                }
            }
        }

        // the path last copied, for "Copied"
        property string pathCopied: ""

        function copyPath() {
            if (!selected)
                return;
            Quickshell.execDetached(["wl-copy", "--", selected]);
            pathCopied = selected;
            copiedReset.restart();
        }

        Timer {
            id: copiedReset
            interval: 1600
            onTriggered: root.pathCopied = ""
        }

        // ── Effects ────────────────────────────────────────────────────────────
        // (an Item round the Row: a click area inside it loops the layout)
        Item {
            id: effectsRow

            anchors.top: caption.bottom
            anchors.topMargin: 8
            anchors.horizontalCenter: caption.horizontalCenter
            visible: root.open && root.tab !== "online" && root.selected !== ""
            width: effectChips.implicitWidth
            height: 26

            MouseArea {
                anchors.fill: parent
            }

            Row {
                id: effectChips
                spacing: 6

                Repeater {
                    model: Wallpapers.effects

                    PickerChip {
                        required property var modelData
                        readonly property bool making: Wallpapers.effecting === modelData.value && Wallpapers.effectingOf === root.selected
                        small: true
                        icon: modelData.icon
                        text: making ? modelData.label + "…" : modelData.label
                        on: making
                        blocked: Wallpapers.effecting !== "" && !making ? "Another one is being made" : ""
                        onClicked: Wallpapers.effect(root.selected, modelData.value)
                    }
                }

                // back to the original
                PickerChip {
                    visible: Wallpapers.sourceOf(root.selected) !== ""
                    small: true
                    icon: "\u{F099B}"
                    text: "Original"
                    onClicked: Wallpapers.original(root.selected)
                }

                Item {
                    width: 6
                    height: 1
                }

                PickerChip {
                    small: true
                    icon: root.pathCopied === root.selected ? "\u{F012C}" : "\u{F018F}"
                    text: root.pathCopied === root.selected ? "Copied" : "Path"
                    onClicked: root.copyPath()
                }
            }
        }

        // ── Lists ──────────────────────────────────────────────────────────────
        property bool naming: false

        function makeList(name) {
            if (Wallpapers.makeList(name, selected))
                naming = false;
            keys.forceActiveFocus();
        }

        Item {
            id: listsRow

            anchors.top: effectsRow.bottom
            anchors.topMargin: 6
            anchors.horizontalCenter: caption.horizontalCenter
            visible: root.open && root.tab !== "online" && root.selected !== ""
            width: listChips.implicitWidth
            height: 26

            MouseArea {
                anchors.fill: parent
            }

            Row {
                id: listChips
                spacing: 6

                PickerChip {
                    small: true
                    icon: Wallpapers.isFavourite(root.selected) ? "\u{F02D1}" : "\u{F02D5}"
                    text: "Favourite"
                    on: Wallpapers.isFavourite(root.selected)
                    onClicked: Wallpapers.toggleFavourite(root.selected)
                }

                Repeater {
                    model: Wallpapers.listNames

                    PickerChip {
                        required property string modelData
                        small: true
                        icon: Wallpapers.inList(modelData, root.selected) ? "\u{F012C}" : "\u{F0415}"
                        text: modelData
                        on: Wallpapers.inList(modelData, root.selected)
                        onClicked: Wallpapers.toggleInList(modelData, root.selected)
                    }
                }

                PickerChip {
                    visible: !root.naming
                    small: true
                    icon: "\u{F0412}"
                    text: Wallpapers.listNames.length ? "New list" : "Start a list"
                    onClicked: {
                        root.naming = true;
                        listName.text = "";
                        listName.forceActiveFocus();
                    }
                }

                // Enter makes the list with this picture
                Rectangle {
                    visible: root.naming
                    width: 200
                    height: 26
                    radius: Theme.pill(height)
                    color: Theme.withAlpha(Theme.surfaceContainerLowest, 0.85)
                    border.width: 1
                    border.color: Theme.withAlpha(Theme.primary, 0.6)

                    TextInput {
                        id: listName
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        verticalAlignment: TextInput.AlignVCenter
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: Theme.smallSize + 1
                        maximumLength: 40
                        clip: true
                        onAccepted: root.makeList(text)
                        Keys.onEscapePressed: {
                            root.naming = false;
                            keys.forceActiveFocus();
                        }

                        Label {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: listName.text === ""
                            text: "A name, then Enter"
                            font.pixelSize: Theme.smallSize
                            font.weight: Font.Normal
                            color: Theme.textMuted
                        }
                    }
                }

                // delete the list (pictures stay)
                PickerChip {
                    visible: root.tab === "favs" && root.list !== ""
                    small: true
                    icon: "\u{F0A7A}"
                    text: "Remove " + root.list
                    onClicked: Wallpapers.removeList(root.list)
                }
            }
        }

        // ── Keys ──────────────────────────────────────────────────────────────
        Item {
            id: keys

            focus: root.open

            Keys.onPressed: event => {
                const ctrl = event.modifiers & Qt.ControlModifier;
                const rows = root.view === "grid";
                if (event.key === Qt.Key_Escape) {
                    if (root.query)
                        root.query = "";
                    else
                        root.closeRequested();
                } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    if (root.tab === "online" && root.query !== online.asked)
                        online.search();
                    else
                        root.set(true);
                } else if (event.key === Qt.Key_Space && root.query === "") {
                    // nothing typed: Space sets it
                    root.set(false);
                } else if (event.key === Qt.Key_Right || event.key === Qt.Key_Tab) {
                    root.move(1);
                } else if (event.key === Qt.Key_Left || event.key === Qt.Key_Backtab) {
                    root.move(-1);
                } else if (event.key === Qt.Key_Down) {
                    root.move(rows ? root.columns : 1);
                } else if (event.key === Qt.Key_Up) {
                    root.move(rows ? -root.columns : -1);
                } else if (event.key === Qt.Key_PageDown) {
                    root.move(rows ? root.columns * 3 : 3);
                } else if (event.key === Qt.Key_PageUp) {
                    root.move(rows ? -root.columns * 3 : -3);
                } else if (event.key === Qt.Key_Home) {
                    root.move(-root.count);
                } else if (event.key === Qt.Key_End) {
                    root.move(root.count);
                } else if (ctrl && event.key === Qt.Key_G) {
                    root.toggleView();
                } else if (ctrl && event.key === Qt.Key_S) {
                    root.nextSort();
                } else if (ctrl && event.key === Qt.Key_H) {
                    Wallpapers.toggleFavourite(root.selected);
                } else if (ctrl && event.key === Qt.Key_O) {
                    root.setTab("online");
                } else if (ctrl && event.key === Qt.Key_L) {
                    root.setTab("local");
                } else if (ctrl && event.key === Qt.Key_F) {
                    root.setTab("favs");
                } else if (ctrl && event.key === Qt.Key_P) {
                    Wallpapers.chooseFile();
                } else if (ctrl && event.key === Qt.Key_R) {
                    root.random();
                } else if (ctrl && event.key === Qt.Key_C) {
                    root.copyPath();
                } else if (ctrl && event.key === Qt.Key_N && root.selected !== "" && root.tab !== "online") {
                    root.naming = true;
                    listName.text = "";
                    listName.forceActiveFocus();
                } else if (ctrl && event.key >= Qt.Key_1 && event.key <= Qt.Key_5) {
                    if (event.key - Qt.Key_1 < Wallpapers.colours.length && Wallpapers.coloursOf === root.selected)
                        Wallpapers.setColour(root.selected, event.key - Qt.Key_1);
                } else if (event.key === Qt.Key_Backspace) {
                    root.query = root.query.slice(0, -1);
                } else if (!ctrl && event.text && event.text.length === 1 && event.text >= " ") {
                    root.query += event.text;
                } else {
                    return;
                }
                event.accepted = true;
            }
        }
    }
}
