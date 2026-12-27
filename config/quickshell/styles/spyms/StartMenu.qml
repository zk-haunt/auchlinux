import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Widgets
import qs.common
import qs.power
import qs.services
import qs.widgets
import "fluent.js" as F

// The Start menu, as Windows 11: a flyout over the taskbar's middle (Start,
// search, Super+D). Search on top, Pinned (Prefs.favourites, six a row), Most
// used, your picture and name (open Settings) and power (lock, sleep, sign
// out, restart, shut down).
// Typing anywhere searches; Up/Down or Tab move, Enter opens; Esc closes the
// power menu, then clears the search, then closes. All apps lists A to Z.
// Apps open only through their desktop entries; all text is plain.
Flyout {
    id: root

    // The page under the search field: "pinned" (with Most used) or "all".
    // While there is text, the search's results show instead.
    property string startPage: "pinned"
    // The highlighted result; Enter opens it.
    property int selected: 0
    property bool powerOpen: false

    readonly property bool searching: search.text.trim() !== ""
    // What shows: "pinned", "all" or "search".
    readonly property string shown: searching ? "search" : startPage

    // 32 px either side, as in Windows: six 96 px tiles fill the rest.
    readonly property int gutter: 32
    readonly property int innerWidth: panelWidth - 2 * gutter
    readonly property color secondaryText: Theme.withAlpha(Theme.text, F.fill.secondary)

    // The pinned apps that are installed: an id that names no app is left
    // out. AppInfo.generation looks them up again once the entries load.
    readonly property var pinned: {
        AppInfo.generation;
        return (Prefs.favourites ?? []).map(id => DesktopEntries.byId(id)).filter(e => e);
    }
    // Up to six apps, the most opened first (Apps keeps the counts, shared
    // with the launcher); an app never opened isn't one of them.
    readonly property var mostUsed: Apps.query("").filter(e => (Apps.usage[e.id] ?? 0) > 0).slice(0, 6)
    // Every app from A to Z, each with the letter it is listed under: a
    // letter by its plain form (É under E); digits, signs and scripts
    // without capitals under "#", which comes first.
    readonly property var allApps: {
        const letter = name => {
            const c = String(name ?? "").normalize("NFD").charAt(0).toUpperCase();
            return c.length === 1 && c.toLowerCase() !== c ? c : "#";
        };
        return Apps.all.map(e => ({ entry: e, letter: letter(e.name) }))
            .sort((a, b) => a.letter === b.letter ? a.entry.name.localeCompare(b.entry.name)
                : a.letter === "#" ? -1 : b.letter === "#" ? 1 : a.letter.localeCompare(b.letter));
    }
    // The search's matches, best first: the best match and up to 20 more,
    // each with the heading it shows under.
    readonly property var results: searching ? Apps.query(search.text).slice(0, 21) : []
    readonly property var resultRows: results.map((e, i) => ({ entry: e, group: i === 0 ? "Best match" : "Apps" }))

    name: "start"
    align: "center"
    keyboard: true
    panelWidth: 640
    panelHeight: Math.min(700, modelData.height - 120)

    onOpenChanged: {
        if (open) {
            reset();
            search.forceActiveFocus();
        } else {
            powerOpen = false;
        }
    }
    // Reset once it has slid away too, so nothing changes in front of you as
    // it opens again.
    onVisibleChanged: if (!visible) reset()
    // A new search highlights its best match.
    onResultsChanged: selected = 0

    // An app's icon: from the icon theme, or the file its desktop entry names
    // by path (the theme check doesn't know paths); "" for none, and a
    // generic icon shows instead.
    function iconFor(entry) {
        const icon = entry?.icon ?? "";
        return icon.startsWith("/") ? Quickshell.iconPath(icon) : Quickshell.iconPath(icon, true);
    }

    function launch(entry) {
        if (!entry)
            return;
        Apps.launch(entry);
        Bus.card = "";
    }

    // An app's right-click, wherever it's listed: open it, pin it to Start
    // (the quick apps) or to the taskbar, or take it off either.
    function openAppMenu(entry, item, m) {
        if (!entry)
            return;
        const p = item.mapToItem(appMenu, m.x, m.y);
        appMenu.popup(p.x, p.y, [
            { text: "Open", run: () => root.launch(entry) },
            { separator: true },
            { text: Apps.isFavourite(entry) ? "Unpin from Start" : "Pin to Start", run: () => Apps.setFavourite(entry, !Apps.isFavourite(entry)) },
            { text: Tasks.isPinnedEntry(entry) ? "Unpin from taskbar" : "Pin to taskbar", run: () => Tasks.setPinnedEntry(entry, !Tasks.isPinnedEntry(entry)) }
        ]);
    }

    function move(by) {
        if (results.length > 0)
            selected = (selected + by + results.length) % results.length;
    }

    // Back on the pinned apps, the search empty, each list at its top.
    function reset() {
        search.text = "";
        startPage = "pinned";
        powerOpen = false;
        selected = 0;
        pinnedGrid.positionViewAtBeginning();
        allList.positionViewAtBeginning();
    }

    // ── Search ────────────────────────────────────────────────────────────
    Rectangle {
        x: root.gutter
        y: 24
        width: root.innerWidth
        height: 32
        radius: 16
        color: Theme.withAlpha(Theme.text, F.fill.rest)
        border.width: 1
        border.color: Theme.withAlpha(Theme.text, F.fill.stroke)

        FIcon {
            id: glass

            x: 12
            anchors.verticalCenter: parent.verticalCenter
            name: "search"
            size: 16
            color: root.secondaryText
        }

        // The flyout gives the panel the keyboard and this field takes it
        // from there (focus), so a key pressed anywhere in Start types here.
        TextInput {
            id: search

            anchors.left: glass.right
            anchors.leftMargin: 10
            anchors.right: parent.right
            anchors.rightMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            focus: true
            clip: true
            selectByMouse: true
            color: Theme.text
            selectionColor: Theme.withAlpha(Theme.primary, 0.4)
            selectedTextColor: Theme.text
            font.family: Theme.font
            font.pixelSize: 14
            font.weight: Theme.weight

            onTextChanged: root.powerOpen = false

            // Esc closes the power menu, then empties the search. With
            // nothing left to undo it isn't taken, and goes on to the
            // flyout, which closes.
            Keys.onEscapePressed: event => {
                if (root.powerOpen)
                    root.powerOpen = false;
                else if (search.text !== "")
                    search.text = "";
                else
                    event.accepted = false;
            }

            // arrows and Tab move through results, Enter opens (once); Tab never leaves
            // the field
            Keys.onPressed: event => {
                const back = event.key === Qt.Key_Backtab || (event.key === Qt.Key_Tab && (event.modifiers & Qt.ShiftModifier));
                if (event.key === Qt.Key_Down || (event.key === Qt.Key_Tab && !back)) {
                    root.move(1);
                } else if (event.key === Qt.Key_Up || back) {
                    root.move(-1);
                } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    if (!event.isAutoRepeat)
                        root.launch(root.results[root.selected]);
                } else {
                    return;
                }
                event.accepted = true;
            }

            Label {
                anchors.verticalCenter: parent.verticalCenter
                visible: search.text === ""
                text: "Search apps"
                font.pixelSize: 14
                color: root.secondaryText
            }
        }
    }

    // ── Pinned, then Most used ────────────────────────────────────────────
    Item {
        id: home

        readonly property bool active: root.shown === "pinned"
        // Three rows of pinned apps, as Windows keeps, or fewer on a short
        // screen; more pins than fit scroll.
        readonly property int rows: Math.max(1, Math.min(3, Math.floor((height - pinnedGrid.y - 24 - used.height - 16) / 84)))

        y: 80
        width: parent.width
        height: footer.y - y
        enabled: active
        visible: opacity > 0
        opacity: active ? 1 : 0
        // Out to the left as All apps comes in from the right, and back.
        transform: Translate {
            x: home.active || root.shown !== "all" ? 0 : -40
            Behavior on x {
                NumberAnimation {
                    duration: F.enterMs
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: F.enterCurve
                }
            }
        }
        Behavior on opacity {
            NumberAnimation { duration: Theme.fast }
        }

        Label {
            x: root.gutter
            height: 32
            text: "Pinned"
            font.pixelSize: 14
            font.weight: Font.DemiBold
        }

        // A standard Windows button: its plate shows at rest too (checked).
        FButton {
            anchors.right: parent.right
            anchors.rightMargin: root.gutter
            y: 4
            implicitWidth: allAppsLabel.implicitWidth + 20
            implicitHeight: 24
            checked: true
            onClicked: m => {
                if (m.button === Qt.LeftButton)
                    root.startPage = "all";
            }

            Row {
                id: allAppsLabel

                anchors.centerIn: parent
                spacing: 6

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "All apps"
                    font.pixelSize: 12
                }

                FIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    name: "chevron_right"
                    size: 12
                }
            }
        }

        GridView {
            id: pinnedGrid

            x: root.gutter
            y: 40
            width: root.innerWidth
            height: home.rows * cellHeight
            cellWidth: 96
            cellHeight: 84
            clip: true
            interactive: contentHeight > height
            boundsBehavior: Flickable.StopAtBounds
            model: root.pinned

            delegate: FButton {
                id: tile

                required property var modelData
                readonly property string iconSource: root.iconFor(modelData)

                width: 96
                height: 84
                onClicked: m => {
                    if (m.button === Qt.LeftButton)
                        root.launch(tile.modelData);
                    else if (m.button === Qt.RightButton)
                        root.openAppMenu(tile.modelData, tile, m);
                }

                IconImage {
                    id: tileIcon

                    x: (tile.width - 32) / 2
                    y: 12
                    implicitSize: 32
                    source: tile.iconSource
                    asynchronous: true
                }

                // No icon, or one that won't load: a generic one.
                FIcon {
                    anchors.centerIn: tileIcon
                    visible: tile.iconSource === "" || tileIcon.status === Image.Error
                    name: "apps"
                    size: 32
                }

                // Two lines at most, then an ellipsis.
                Label {
                    x: 4
                    y: 50
                    width: tile.width - 8
                    text: tile.modelData.name
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    font.pixelSize: 12
                }
            }
        }

        Label {
            x: root.gutter
            y: pinnedGrid.y
            width: root.innerWidth
            visible: root.pinned.length === 0
            text: "Nothing pinned yet. Pick the apps to pin in Settings → Services."
            wrapMode: Text.Wrap
            font.pixelSize: 12
            color: root.secondaryText
        }

        Item {
            id: used

            x: root.gutter
            y: pinnedGrid.y + pinnedGrid.height + 24
            width: root.innerWidth
            // Room for three rows, however many there are.
            height: 40 + 3 * 40

            Label {
                height: 32
                text: "Most used"
                font.pixelSize: 14
                font.weight: Font.DemiBold
            }

            Grid {
                y: 40
                columns: 2
                columnSpacing: 8

                Repeater {
                    model: root.mostUsed

                    delegate: FButton {
                        id: usedApp

                        required property var modelData
                        readonly property string iconSource: root.iconFor(modelData)

                        width: (used.width - 8) / 2
                        implicitHeight: 40
                        onClicked: m => {
                            if (m.button === Qt.LeftButton)
                                root.launch(usedApp.modelData);
                            else if (m.button === Qt.RightButton)
                                root.openAppMenu(usedApp.modelData, usedApp, m);
                        }

                        IconImage {
                            id: usedIcon

                            x: 12
                            anchors.verticalCenter: parent.verticalCenter
                            implicitSize: 24
                            source: usedApp.iconSource
                            asynchronous: true
                        }

                        FIcon {
                            anchors.centerIn: usedIcon
                            visible: usedApp.iconSource === "" || usedIcon.status === Image.Error
                            name: "apps"
                            size: 24
                        }

                        Label {
                            anchors.left: usedIcon.right
                            anchors.leftMargin: 12
                            anchors.right: parent.right
                            anchors.rightMargin: 12
                            anchors.verticalCenter: parent.verticalCenter
                            text: usedApp.modelData.name
                            elide: Text.ElideRight
                            font.pixelSize: 13
                        }
                    }
                }
            }

            Label {
                y: 40
                height: 40
                visible: root.mostUsed.length === 0
                text: "The apps you open most will show here."
                font.pixelSize: 12
                color: root.secondaryText
            }
        }
    }

    // ── All apps ──────────────────────────────────────────────────────────
    Item {
        id: everything

        readonly property bool active: root.shown === "all"

        y: 80
        width: parent.width
        height: footer.y - y
        enabled: active
        visible: opacity > 0
        opacity: active ? 1 : 0
        // In from the right, and back out to it.
        transform: Translate {
            x: everything.active || root.shown !== "pinned" ? 0 : 40
            Behavior on x {
                NumberAnimation {
                    duration: F.enterMs
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: F.enterCurve
                }
            }
        }
        Behavior on opacity {
            NumberAnimation { duration: Theme.fast }
        }

        HoverHandler {
            id: listHover
        }

        Label {
            x: root.gutter
            height: 32
            text: "All apps"
            font.pixelSize: 14
            font.weight: Font.DemiBold
        }

        FButton {
            anchors.right: parent.right
            anchors.rightMargin: root.gutter
            y: 4
            implicitWidth: backLabel.implicitWidth + 20
            implicitHeight: 24
            checked: true
            onClicked: m => {
                if (m.button === Qt.LeftButton)
                    root.startPage = "pinned";
            }

            Row {
                id: backLabel

                anchors.centerIn: parent
                spacing: 6

                FIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    name: "chevron_left"
                    size: 12
                }

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Back"
                    font.pixelSize: 12
                }
            }
        }

        ListView {
            id: allList

            x: root.gutter
            y: 40
            width: root.innerWidth
            height: parent.height - y - 8
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: root.allApps
            section.property: "letter"
            section.delegate: Item {
                id: letterHeading

                required property string section

                width: allList.width
                height: 32

                Label {
                    x: 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: letterHeading.section
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    color: Theme.primary
                }
            }

            delegate: FButton {
                id: listed

                required property var modelData
                readonly property string iconSource: root.iconFor(modelData.entry)

                width: allList.width
                implicitHeight: 36
                onClicked: m => {
                    if (m.button === Qt.LeftButton)
                        root.launch(listed.modelData.entry);
                    else if (m.button === Qt.RightButton)
                        root.openAppMenu(listed.modelData.entry, listed, m);
                }

                IconImage {
                    id: listedIcon

                    x: 12
                    anchors.verticalCenter: parent.verticalCenter
                    implicitSize: 24
                    source: listed.iconSource
                    asynchronous: true
                }

                FIcon {
                    anchors.centerIn: listedIcon
                    visible: listed.iconSource === "" || listedIcon.status === Image.Error
                    name: "apps"
                    size: 24
                }

                Label {
                    anchors.left: listedIcon.right
                    anchors.leftMargin: 12
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: listed.modelData.entry.name
                    elide: Text.ElideRight
                    font.pixelSize: 13
                }
            }
        }

        // Where in the list you are: a thin bar by the edge while it scrolls
        // or the pointer is over it.
        Rectangle {
            readonly property real ratio: allList.visibleArea.heightRatio

            x: parent.width - 10
            y: allList.y + allList.visibleArea.yPosition * allList.height
            width: 3
            height: ratio * allList.height
            radius: 1.5
            visible: ratio < 1
            color: Theme.withAlpha(Theme.text, 0.45)
            opacity: allList.moving || listHover.hovered ? 1 : 0
            Behavior on opacity {
                NumberAnimation { duration: Theme.fast }
            }
        }
    }

    // ── Search results ────────────────────────────────────────────────────
    Item {
        id: found

        readonly property bool active: root.shown === "search"

        y: 72
        width: parent.width
        height: footer.y - y
        enabled: active
        visible: opacity > 0
        opacity: active ? 1 : 0
        Behavior on opacity {
            NumberAnimation { duration: Theme.fast }
        }

        ListView {
            id: resultList

            x: root.gutter
            width: root.innerWidth
            height: parent.height - 8
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: root.resultRows
            // Scrolls the highlighted result into view as it moves.
            currentIndex: root.selected
            section.property: "group"
            section.delegate: Item {
                id: groupHeading

                required property string section

                width: resultList.width
                height: 32

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    text: groupHeading.section
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                }
            }

            delegate: FButton {
                id: result

                required property var modelData
                required property int index
                readonly property bool best: index === 0
                readonly property string iconSource: root.iconFor(modelData.entry)

                width: resultList.width
                implicitHeight: best ? 52 : 36
                // The highlight: the control fill.
                checked: index === root.selected
                onClicked: m => {
                    if (m.button === Qt.LeftButton)
                        root.launch(result.modelData.entry);
                    else if (m.button === Qt.RightButton)
                        root.openAppMenu(result.modelData.entry, result, m);
                }

                IconImage {
                    id: resultIcon

                    x: 12
                    anchors.verticalCenter: parent.verticalCenter
                    implicitSize: result.best ? 32 : 24
                    source: result.iconSource
                    asynchronous: true
                }

                FIcon {
                    anchors.centerIn: resultIcon
                    visible: result.iconSource === "" || resultIcon.status === Image.Error
                    name: "apps"
                    size: result.best ? 32 : 24
                }

                Column {
                    anchors.left: resultIcon.right
                    anchors.leftMargin: 12
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter

                    Label {
                        width: parent.width
                        text: result.modelData.entry.name
                        elide: Text.ElideRight
                        font.pixelSize: result.best ? 14 : 13
                    }

                    Label {
                        visible: result.best
                        text: "App"
                        font.pixelSize: 12
                        color: root.secondaryText
                    }
                }
            }
        }

        Label {
            x: root.gutter
            y: 8
            width: root.innerWidth
            // Only while searching: not as the results fade out once the
            // search is emptied.
            visible: root.searching && root.results.length === 0
            text: "No apps match “" + search.text.trim() + "”"
            elide: Text.ElideRight
            font.pixelSize: 14
            color: root.secondaryText
        }
    }

    // ── Footer: you, and the power button ─────────────────────────────────
    Item {
        id: footer

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 60

        Rectangle {
            width: parent.width
            height: 1
            color: Theme.withAlpha(Theme.text, F.fill.stroke)
        }

        // Your picture and name: Settings.
        FButton {
            x: 20
            anchors.verticalCenter: parent.verticalCenter
            implicitWidth: account.implicitWidth + 24
            implicitHeight: 40
            onClicked: m => {
                if (m.button === Qt.LeftButton) {
                    Bus.card = "";
                    Bus.settingsOpen = true;
                }
            }

            Row {
                id: account

                x: 12
                anchors.verticalCenter: parent.verticalCenter
                spacing: 12

                Item {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 32
                    height: 32

                    // No picture (no ~/.face, or one that won't load): a
                    // person in a disc.
                    Rectangle {
                        anchors.fill: parent
                        radius: 16
                        visible: face.status !== Image.Ready
                        color: Theme.surfaceContainerHighest
                        border.width: 1
                        border.color: Theme.withAlpha(Theme.text, F.fill.stroke)

                        FIcon {
                            anchors.centerIn: parent
                            name: "person"
                            size: 16
                        }
                    }

                    Image {
                        id: face

                        anchors.fill: parent
                        source: User.face
                        sourceSize.width: 64
                        sourceSize.height: 64
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        visible: status === Image.Ready
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            maskEnabled: true
                            maskThresholdMin: 0.5
                            maskSpreadAtMin: 1
                            maskSource: faceMask
                        }
                    }

                    // The circle the picture is cut to: drawn into a texture
                    // for the mask, never shown.
                    Rectangle {
                        id: faceMask

                        anchors.fill: parent
                        radius: 16
                        visible: false
                        layer.enabled: true
                    }
                }

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(implicitWidth, 320)
                    text: User.name
                    elide: Text.ElideRight
                    font.pixelSize: 12
                }
            }
        }

        FButton {
            id: powerButton

            anchors.right: parent.right
            anchors.rightMargin: 20
            anchors.verticalCenter: parent.verticalCenter
            implicitWidth: 40
            implicitHeight: 40
            checked: root.powerOpen
            onClicked: m => {
                if (m.button === Qt.LeftButton)
                    root.powerOpen = !root.powerOpen;
            }

            FIcon {
                anchors.centerIn: parent
                name: "power"
                size: 16
            }
        }
    }

    // ── The power menu ────────────────────────────────────────────────────
    // While it is open, a click anywhere else in Start only closes it, as a
    // menu does in Windows (a click on the power button too).
    MouseArea {
        anchors.fill: parent
        visible: root.powerOpen
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onClicked: root.powerOpen = false
    }

    // Inside Start, just above the power button, its right edge on the
    // button's.
    FCard {
        x: footer.x + powerButton.x + powerButton.width - width
        y: footer.y + powerButton.y - height - 4
        width: 200
        height: powerItems.implicitHeight + 8
        color: Theme.surfaceContainerHigh
        enabled: root.powerOpen
        visible: opacity > 0
        opacity: root.powerOpen ? 1 : 0
        transform: Translate {
            y: root.powerOpen ? 0 : 8
            Behavior on y {
                NumberAnimation {
                    duration: F.enterMs
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: F.enterCurve
                }
            }
        }
        Behavior on opacity {
            NumberAnimation { duration: Theme.fast }
        }

        Column {
            id: powerItems

            x: 4
            y: 4
            width: parent.width - 8

            Repeater {
                model: [
                    { icon: "lock_closed", text: "Lock", action: "lock" },
                    { icon: "weather_moon", text: "Sleep", action: "suspend" },
                    { icon: "sign_out", text: "Sign out", action: "logout" },
                    { icon: "arrow_clockwise", text: "Restart", action: "restart" },
                    { icon: "power", text: "Shut down", action: "shutdown" }
                ]

                delegate: FButton {
                    id: powerItem

                    required property var modelData

                    width: powerItems.width
                    implicitHeight: 36
                    onClicked: m => {
                        if (m.button !== Qt.LeftButton)
                            return;
                        root.powerOpen = false;
                        Bus.card = "";
                        Session.run(powerItem.modelData.action);
                    }

                    Row {
                        x: 12
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 12

                        FIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            name: powerItem.modelData.icon
                            size: 16
                        }

                        Label {
                            anchors.verticalCenter: parent.verticalCenter
                            text: powerItem.modelData.text
                            font.pixelSize: 13
                        }
                    }
                }
            }
        }
    }

    // Fluent's context menu: the panel's surface, a light hover, 8 px corners.
    ContextMenu {
        id: appMenu

        fill: Theme.surfaceContainerHigh
        hoverFill: Theme.withAlpha(Theme.text, 0.08)
        hoverInk: Theme.text
        radius: 8
        rowRadius: 4
    }
}
