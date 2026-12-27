import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.common
import qs.services
import qs.widgets
import "m3.js" as M3

// The aluminium launcher (Super; the taskbar's pill): a panel from the taskbar,
// three quarters of the screen tall: a "Search…" pill, then every app A to Z,
// six a row; typing narrows to the best matches (Apps.qml's ranking).
//   type     search        arrows   move
//   Enter    open the one picked        Esc   close
GPanel {
    id: root

    property var taskbar: null
    property int current: 0

    // Folders (as ChromeOS's; Prefs.appFolders): first in the grid, their apps out
    // of it; search looks through all. An app's right-click files it, a folder's
    // opens or ungroups it.
    readonly property var folders: (Prefs.appFolders ?? []).filter(f => f && (f.apps ?? []).length)
    readonly property var foldered: [].concat(...folders.map(f => f.apps))
    property int openFolder: -1
    readonly property var folderApps: openFolder >= 0 && folders[openFolder] ? folders[openFolder].apps.map(id => Apps.all.find(e => e.id === id)).filter(e => e) : []

    readonly property var shown: field.text.trim() === ""
        ? folders.map((f, i) => ({ folder: f, index: i, name: f.name })).concat(Apps.all.filter(e => !foldered.includes(e.id)).sort((a, b) => a.name.localeCompare(b.name)))
        : Apps.query(field.text)

    function saveFolders(list) {
        Prefs.appFolders = list.filter(f => (f.apps ?? []).length);
    }

    function addToFolder(entry, i) {
        const list = (Prefs.appFolders ?? []).map(f => ({ name: f.name, apps: f.apps.filter(id => id !== entry.id) }));
        if (i < 0) {
            let n = list.length + 1;
            while (list.some(f => f.name === "Folder " + n))
                n++;
            list.push({ name: "Folder " + n, apps: [entry.id] });
        }
        else
            list[i].apps.push(entry.id);
        saveFolders(list);
    }

    function removeFromFolders(entry) {
        saveFolders((Prefs.appFolders ?? []).map(f => ({ name: f.name, apps: f.apps.filter(id => id !== entry.id) })));
    }
    readonly property int columns: 6

    function launch(i) {
        const e = root.shown[i];
        if (!e)
            return;
        if (e.folder) {
            root.openFolder = e.index;
            return;
        }
        Bus.card = "";
        Apps.launch(e);
    }

    // An app's right-click: open it, or pin it to the taskbar (or unpin).
    function openAppMenu(entry, item, m) {
        const p = item.mapToItem(appMenu, m.x, m.y);
        if (entry.folder) {
            const i = entry.index;
            appMenu.popup(p.x, p.y, [
                { text: "Open", run: () => root.openFolder = i },
                { separator: true },
                { text: "Ungroup", run: () => root.saveFolders((Prefs.appFolders ?? []).filter((_, j) => j !== i)) }
            ]);
            return;
        }
        const inFolder = root.foldered.includes(entry.id);
        appMenu.popup(p.x, p.y, [
            { text: "Open", run: () => { Bus.card = ""; Apps.launch(entry); } },
            { separator: true },
            { text: Tasks.isPinnedEntry(entry) ? "Unpin from taskbar" : "Pin to taskbar", run: () => Tasks.setPinnedEntry(entry, !Tasks.isPinnedEntry(entry)) },
            { separator: true }
        ].concat(root.folders.map((f, i) => ({ f: f, i: i })).filter(x => !x.f.apps.includes(entry.id)).map(x => ({ text: "Move to " + x.f.name, run: () => root.addToFolder(entry, x.i) })))
            .concat([{ text: "New folder with it", run: () => root.addToFolder(entry, -1) }])
            .concat(inFolder ? [{ text: "Take out of its folder", run: () => root.removeFromFolders(entry) }] : []));
    }

    function move(by) {
        if (root.shown.length === 0)
            return;
        root.current = Math.max(0, Math.min(root.shown.length - 1, root.current + by));
        grid.positionViewAtIndex(root.current, GridView.Contain);
    }

    name: Style.route("launcher").card
    bars: taskbar ? [taskbar] : []
    edge: "bottom"
    align: "left"
    offset: taskbar ? taskbar.launcherX : M3.sideMargin
    keyboard: true
    panelWidth: Math.min(600, modelData.width - 2 * M3.sideMargin)
    panelHeight: Math.min(Math.round(modelData.height * 0.75), modelData.height - M3.statusHeight - M3.taskbarHeight - 40)

    onOpenFolderChanged: if (openFolder < 0 && open) field.forceActiveFocus()

    onOpenChanged: if (open) {
        root.openFolder = -1;
        field.text = "";
        root.current = 0;
        grid.positionViewAtBeginning();
        Qt.callLater(() => field.forceActiveFocus());
    }

    // ── Search ────────────────────────────────────────────────────────────
    Rectangle {
        id: search

        x: 24
        y: 24
        width: parent.width - 48
        height: 48
        radius: 24
        color: Theme.surfaceContainerHighest
        border.width: field.activeFocus ? 2 : 0
        border.color: Theme.primary

        MIcon {
            id: glass

            x: 16
            anchors.verticalCenter: parent.verticalCenter
            name: "search"
            size: 22
            color: Theme.textMuted
        }

        TextInput {
            id: field

            anchors.left: glass.right
            anchors.leftMargin: 12
            anchors.right: parent.right
            anchors.rightMargin: 20
            anchors.verticalCenter: parent.verticalCenter
            color: Theme.text
            selectionColor: Theme.withAlpha(Theme.primary, 0.4)
            selectedTextColor: Theme.text
            font.family: Theme.font
            font.pixelSize: 16
            clip: true
            onTextChanged: {
                root.current = 0;
                grid.positionViewAtBeginning();
            }

            Keys.onPressed: event => {
                if (event.key === Qt.Key_Escape && root.openFolder >= 0)
                    root.openFolder = -1;
                else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                    root.launch(root.current);
                else if (event.key === Qt.Key_Down)
                    root.move(root.columns);
                else if (event.key === Qt.Key_Up)
                    root.move(-root.columns);
                else if (event.key === Qt.Key_Right && field.cursorPosition === field.text.length)
                    root.move(1);
                else if (event.key === Qt.Key_Left && field.cursorPosition === 0)
                    root.move(-1);
                else if (event.key === Qt.Key_Tab)
                    root.move(1);
                else if (event.key === Qt.Key_Backtab)
                    root.move(-1);
                else
                    return;
                event.accepted = true;
            }

            Label {
                anchors.verticalCenter: parent.verticalCenter
                visible: field.text === ""
                text: "Search…"
                font.pixelSize: 16
                color: Theme.textMuted
            }
        }
    }

    // ── The apps ──────────────────────────────────────────────────────────
    GridView {
        id: grid

        x: 16
        y: search.y + search.height + 16
        width: parent.width - 32
        height: parent.height - y - 16
        clip: true
        cellWidth: width / root.columns
        cellHeight: 100
        model: root.shown
        currentIndex: root.current
        boundsBehavior: Flickable.StopAtBounds

        delegate: Item {
            id: cell

            required property var modelData
            required property int index
            readonly property bool picked: index === root.current

            width: grid.cellWidth
            height: grid.cellHeight

            Rectangle {
                anchors.fill: parent
                anchors.margins: 4
                radius: 20
                color: cell.picked ? Theme.withAlpha(Theme.primary, 0.14) : mouse.containsMouse ? Theme.hoverLayer : "transparent"
            }

            IconImage {
                id: icon

                anchors.horizontalCenter: parent.horizontalCenter
                y: 14
                implicitSize: 40
                visible: !cell.modelData.folder
                source: cell.modelData.folder ? "" : Quickshell.iconPath(cell.modelData.icon || "", "application-x-executable")
                asynchronous: true
            }

            // a folder: up to four of its apps, small, on a tonal square
            Rectangle {
                visible: !!cell.modelData.folder
                anchors.horizontalCenter: parent.horizontalCenter
                y: 12
                width: 44
                height: 44
                radius: 14
                color: Theme.withAlpha(Theme.primary, 0.16)

                Grid {
                    anchors.centerIn: parent
                    columns: 2
                    spacing: 3

                    Repeater {
                        model: cell.modelData.folder ? cell.modelData.folder.apps.slice(0, 4) : []

                        IconImage {
                            required property string modelData
                            implicitSize: 17
                            source: Quickshell.iconPath(Apps.all.find(e => e.id === modelData)?.icon || "", "application-x-executable")
                        }
                    }
                }
            }

            // The app's name: plain text, from its desktop entry.
            Label {
                x: 6
                y: icon.y + icon.height + 8
                width: parent.width - 12
                horizontalAlignment: Text.AlignHCenter
                text: cell.modelData.name
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
                font.pixelSize: 12
                lineHeight: 0.95
            }

            MouseArea {
                id: mouse

                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onEntered: root.current = cell.index
                onClicked: m => {
                    if (m.button === Qt.RightButton)
                        root.openAppMenu(cell.modelData, cell, m);
                    else
                        root.launch(cell.index);
                }
            }
        }

        Label {
            anchors.centerIn: parent
            visible: root.shown.length === 0
            text: "No apps match “" + field.text + "”"
            textFormat: Text.PlainText
            color: Theme.textMuted
        }
    }

    // ── An open folder ────────────────────────────────────────────────────
    Rectangle {
        anchors.fill: parent
        visible: root.openFolder >= 0
        color: Theme.withAlpha(Theme.surfaceContainerLow, 0.85)
        radius: 28

        MouseArea {
            anchors.fill: parent
            onClicked: root.openFolder = -1
        }

        Rectangle {
            id: folderCard

            anchors.centerIn: parent
            width: Math.min(parent.width - 48, 4 * 92 + 32)
            height: folderGrid.y + Math.ceil(Math.max(1, root.folderApps.length) / 4) * 100 + 20
            radius: 28
            color: Theme.surfaceContainerHigh

            MouseArea {
                anchors.fill: parent
            }

            // its name: click to rename
            TextInput {
                id: folderName

                x: 20
                y: 18
                width: parent.width - 40
                horizontalAlignment: TextInput.AlignHCenter
                text: root.folders[root.openFolder]?.name ?? ""
                color: Theme.text
                font.family: "Google Sans Flex"
                font.pixelSize: 18
                selectByMouse: true
                Keys.onEscapePressed: root.openFolder = -1
                onEditingFinished: {
                    const list = (Prefs.appFolders ?? []).map(f => ({ name: f.name, apps: f.apps.slice() }));
                    const i = root.openFolder;
                    if (i >= 0 && i < list.length && text.trim() !== "" && text.trim() !== list[i].name) {
                        list[i].name = text.trim();
                        root.saveFolders(list);
                    }
                }
            }

            Grid {
                id: folderGrid

                x: 16
                y: 58
                columns: 4

                Repeater {
                    model: root.folderApps

                    Item {
                        id: fcell

                        required property var modelData

                        width: 92
                        height: 100

                        Rectangle {
                            anchors.fill: parent
                            anchors.margins: 4
                            radius: 20
                            color: fmouse.containsMouse ? Theme.hoverLayer : "transparent"
                        }

                        IconImage {
                            id: ficon
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: 14
                            implicitSize: 40
                            source: Quickshell.iconPath(fcell.modelData.icon || "", "application-x-executable")
                        }

                        Label {
                            x: 6
                            y: ficon.y + ficon.height + 8
                            width: parent.width - 12
                            horizontalAlignment: Text.AlignHCenter
                            text: fcell.modelData.name
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            font.pixelSize: 12
                        }

                        MouseArea {
                            id: fmouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onClicked: m => {
                                if (m.button === Qt.RightButton) {
                                    root.removeFromFolders(fcell.modelData);
                                    return;
                                }
                                root.openFolder = -1;
                                Bus.card = "";
                                Apps.launch(fcell.modelData);
                            }
                        }
                    }
                }
            }
        }
    }

    ContextMenu {
        id: appMenu

        hoverFill: Theme.withAlpha(Theme.text, 0.08)
        hoverInk: Theme.text
        radius: 16
        rowRadius: 12
        fontFamily: "Google Sans Flex"
    }
}
