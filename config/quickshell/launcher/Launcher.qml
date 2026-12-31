import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.common
import qs.services
import qs.widgets
import Quickshell.Widgets
import "engines.js" as Engines

// App launcher (Super+D or the bar's launcher button), under the bar.
// Type to filter; Up/Down, Tab or Ctrl+J/K move; Enter opens; Esc or a click
// outside closes. Empty search: all apps, most used first.
DropWindow {
    id: root

    open: Bus.card === "launcher" && onScreen
    cardView: view

    WlrLayershell.namespace: "auch-launcher"

    HyprlandFocusGrab {
        active: root.open
        windows: [root]
        onCleared: if (Bus.card === "launcher") Bus.card = ""
    }

    LauncherView {
        id: view
        open: root.open
    }

    // Launcher view: field, results, key hints.
    component LauncherView: Rectangle {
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
        property var results: []
        property int current: 0
        // Eclipse: minflair's own launcher look (one line a row, the name lit
        // in the accent, the search in a soft pill, no key hints)
        readonly property bool eclipse: Style.current === "eclipse"
        readonly property int rowHeight: eclipse ? 44 : 56
        readonly property int rowGap: eclipse ? 8 : 0
        readonly property int visibleRows: eclipse ? 8 : 7

        // right-click menu: open, or add to/remove from Quick apps
        function openAppMenu(entry, item, m) {
            const p = item.mapToItem(appMenu, m.x, m.y);
            appMenu.popup(p.x, p.y, [
                { text: "Open", run: () => view.launch(entry) },
                { separator: true },
                { text: Apps.isFavourite(entry) ? "Remove from Quick apps" : "Add to Quick apps", run: () => Apps.setFavourite(entry, !Apps.isFavourite(entry)) }
            ]);
        }

        function refresh() {
            results = Apps.query(search.text);
            current = 0;
            list.positionViewAtBeginning();
        }

        // late answers (=, :) show when they arrive
        Connections {
            target: Apps
            function onUpdated() {
                if (Apps.prefixOf(search.text) !== "")
                    view.results = Apps.query(search.text);
            }
        }

        function move(by) {
            if (results.length > 0)
                current = (current + by + results.length) % results.length;
        }

        function launch(entry) {
            if (!entry)
                return;
            view.close();
            Apps.launch(entry);
        }

        // the active prefix { id, key, name, hint, icon }, or null for apps
        readonly property var mode: {
            const id = Apps.prefixIdOf(search.text);
            return id ? Apps.prefixes.find(p => p.id === id) ?? null : null;
        }
        // greyed example after the prefix until you type
        readonly property string example: {
            if (!mode || !mode.hint.includes("%"))
                return "";
            if (search.text.replace(/^\s+/, "").slice(mode.key.length).trim() !== "")
                return "";
            return mode.hint.split(": ")[0].split("%").join("");
        }

        // no match: Enter searches the web (Settings > Services > Search)
        readonly property bool webSearch: Prefs.launcherWeb && results.length === 0 && search.text.trim() !== ""

        function searchWeb() {
            view.close();
            Quickshell.execDetached(["xdg-open", Engines.url(Prefs.searchEngine, search.text.trim())]);
        }

        onOpenChanged: {
            if (open) {
                search.text = Bus.launcherText;
                Bus.launcherText = "";
                refresh();
                search.forceActiveFocus();
            }
        }

        // hosted and already open: a prefix sent in (Bus.show with launcherText)
        Connections {
            target: Bus
            enabled: view.hosted && view.open
            function onLauncherTextChanged() {
                if (Bus.launcherText === "")
                    return;
                search.text = Bus.launcherText;
                Bus.launcherText = "";
                search.forceActiveFocus();
            }
        }

        // app list loads in the background and follows installs
        Connections {
            target: Apps
            function onAllChanged() {
                if (view.open)
                    view.refresh();
            }
        }

        implicitWidth: eclipse ? 700 : 620
        implicitHeight: column.implicitHeight + 28
        width: implicitWidth
        height: implicitHeight
        radius: Theme.box(30)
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
            spacing: view.eclipse ? 12 : 10

            // ── Search ──
            Search.Box {
                id: searchBox

                width: parent.width
                height: view.eclipse ? 40 : 52
                radius: view.eclipse ? 14 : Theme.box(height / 2)
                focused: search.activeFocus && !view.eclipse

                Icon {
                    id: glass
                    x: searchBox.plain ? Math.round(36 - width / 2) : view.eclipse ? 16 : 18
                    anchors.verticalCenter: parent.verticalCenter
                    text: "\u{F0349}"
                    font.pixelSize: view.eclipse ? 16 : 19
                    color: view.eclipse ? Theme.textMuted : Theme.primary
                }

                TextInput {
                    id: search

                    anchors.left: parent.left
                    anchors.leftMargin: searchBox.plain ? 70 : glass.x + glass.width + 14
                    anchors.right: count.left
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

                    onTextChanged: view.refresh()

                    Keys.onPressed: event => {
                        const ctrl = event.modifiers & Qt.ControlModifier;
                        if (event.key === Qt.Key_Escape) {
                            view.close();
                        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                            if (view.webSearch)
                                view.searchWeb();
                            else
                                view.launch(view.results[view.current]);
                        } else if (event.key === Qt.Key_Down || event.key === Qt.Key_Tab || (ctrl && event.key === Qt.Key_J)) {
                            view.move(1);
                        } else if (event.key === Qt.Key_Up || event.key === Qt.Key_Backtab || (ctrl && event.key === Qt.Key_K)) {
                            view.move(-1);
                        } else if (event.key === Qt.Key_PageDown) {
                            view.current = Math.min(view.results.length - 1, view.current + view.visibleRows);
                        } else if (event.key === Qt.Key_PageUp) {
                            view.current = Math.max(0, view.current - view.visibleRows);
                        } else {
                            return;
                        }
                        event.accepted = true;
                    }

                    Search.Hint {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: search.text === ""
                        parts: Apps.keyFor("help") !== "" ? ["Search apps", "·", { key: Apps.keyFor("help").trim() }, "for more"] : ["Search apps"]
                    }

                    // prefix example
                    Label {
                        x: search.contentWidth + 6
                        anchors.verticalCenter: parent.verticalCenter
                        visible: view.example !== ""
                        text: view.example
                        font.pixelSize: 16
                        font.weight: Font.Normal
                        color: Theme.withAlpha(Theme.textMuted, 0.5)
                    }
                }

                // match count, or the active prefix (accent); Eclipse: the prefix only
                Rectangle {
                    id: count
                    visible: !view.eclipse || !!view.mode
                    anchors.right: parent.right
                    anchors.rightMargin: view.mode ? 12 : 14
                    anchors.verticalCenter: parent.verticalCenter
                    width: countText.implicitWidth + (view.mode ? 22 : 12)
                    height: 26
                    radius: Theme.box(13)
                    color: view.mode ? Theme.withAlpha(Theme.primary, 0.16) : "transparent"

                    Label {
                        id: countText
                        anchors.centerIn: parent
                        text: view.mode ? view.mode.name : view.results.length + (view.results.length === 1 ? " app" : " apps")
                        font.pixelSize: Theme.smallSize
                        font.weight: view.mode ? Font.DemiBold : Font.Normal
                        color: view.mode ? Theme.primary : Theme.textMuted
                    }
                }
            }

            // ── Results ───────────────────────────────────────────────────
            ListView {
                id: list

                readonly property int rows: Math.max(1, Math.min(view.results.length, view.visibleRows))

                width: parent.width
                height: rows * view.rowHeight + (rows - 1) * view.rowGap
                spacing: view.rowGap
                clip: true
                model: view.results
                currentIndex: view.current
                highlightMoveDuration: 120
                highlightFollowsCurrentItem: true
                boundsBehavior: Flickable.StopAtBounds

                highlight: Rectangle {
                    radius: view.eclipse ? 16 : Theme.box(18)
                    color: view.eclipse ? Theme.tileFill : Theme.withAlpha(Theme.primary, 0.14)

                    Rectangle {
                        visible: !view.eclipse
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
                    readonly property bool selected: index === view.current

                    width: ListView.view.width
                    height: view.rowHeight

                    Rectangle {
                        id: iconTile
                        visible: !view.eclipse
                        x: 16
                        anchors.verticalCenter: parent.verticalCenter
                        width: 40
                        height: 40
                        radius: Theme.box(12)
                        color: Theme.tileFill

                        IconImage {
                            anchors.centerIn: parent
                            implicitSize: 30
                            source: Quickshell.iconPath(row.modelData.icon, "application-x-executable")
                            asynchronous: true
                        }
                    }

                    Column {
                        visible: !view.eclipse
                        anchors.left: iconTile.right
                        anchors.leftMargin: 14
                        anchors.right: parent.right
                        anchors.rightMargin: 16
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2

                        Label {
                            width: parent.width
                            text: row.modelData.name
                            elide: Text.ElideRight
                            font.pixelSize: 14
                            font.weight: Font.DemiBold
                            color: row.selected ? Theme.primary : Theme.text
                        }

                        Label {
                            width: parent.width
                            visible: text !== ""
                            text: row.modelData.comment || row.modelData.genericName || ""
                            elide: Text.ElideRight
                            font.pixelSize: Theme.smallSize
                            font.weight: Font.Normal
                            color: Theme.textMuted
                        }
                    }

                    // Eclipse: icon, name (accent and bold when picked), a short
                    // muted description at the end
                    Item {
                        visible: view.eclipse
                        anchors.fill: parent
                        anchors.leftMargin: 16
                        anchors.rightMargin: 16

                        IconImage {
                            id: flatIcon
                            anchors.verticalCenter: parent.verticalCenter
                            implicitSize: 24
                            source: Quickshell.iconPath(row.modelData.icon, "application-x-executable")
                            asynchronous: true
                        }

                        Label {
                            anchors.left: flatIcon.right
                            anchors.leftMargin: 16
                            anchors.right: about.visible ? about.left : parent.right
                            anchors.rightMargin: 12
                            anchors.verticalCenter: parent.verticalCenter
                            text: row.modelData.name
                            elide: Text.ElideRight
                            font.pixelSize: 14
                            font.weight: row.selected ? Font.Bold : Font.Normal
                            color: row.selected ? Theme.primary : Theme.text
                            scale: row.selected ? 1.02 : 1
                            transformOrigin: Item.Left
                            Behavior on color {
                                ColorAnimation { duration: Theme.normal }
                            }
                            Behavior on scale {
                                NumberAnimation { duration: Theme.normal; easing.type: Easing.OutQuint }
                            }
                        }

                        Label {
                            id: about
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.min(implicitWidth, parent.width / 3)
                            visible: text !== ""
                            text: row.modelData.genericName || row.modelData.comment || ""
                            elide: Text.ElideRight
                            horizontalAlignment: Text.AlignRight
                            font.pixelSize: 12
                            font.weight: Font.Normal
                            color: Theme.textMuted
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onEntered: view.current = row.index
                        onClicked: m => {
                            if (m.button === Qt.RightButton)
                                view.openAppMenu(row.modelData, row, m);
                            else
                                view.launch(row.modelData);
                        }
                    }
                }

                Label {
                    anchors.centerIn: parent
                    visible: view.results.length === 0
                    text: (view.eclipse ? "No results found" : "No app matches “" + search.text + "”") + (view.webSearch ? "\n↵ searches " + Engines.byId(Prefs.searchEngine).label : "")
                    horizontalAlignment: Text.AlignHCenter
                    font.weight: Font.Normal
                    color: Theme.textMuted
                }

                SmoothWheel {
                    flickable: list
                }
            }

            // ── Keys ──────────────────────────────────────────────────────
            Row {
                visible: !view.eclipse
                anchors.right: parent.right
                rightPadding: 6
                spacing: 14

                Repeater {
                    model: [["↑ ↓", "move"], ["↵", "open"], ["esc", "close"]]

                    Row {
                        required property var modelData
                        spacing: 5

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: key.implicitWidth + 10
                            height: 18
                            radius: Theme.box(6)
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
            id: appMenu
        }
    }
}
