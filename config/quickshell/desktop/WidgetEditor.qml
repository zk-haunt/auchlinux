import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import qs.common
import qs.services
import qs.widgets

// Widget editor (Super+Shift+D): the desktop's widgets full screen to move,
// resize, restyle, add, delete. Toolbar (Add, Grid, Clear, Done) and an
// inspector for the picked one.
//   drag        move (20 px grid with Grid on)
//   corner dot  resize; Shift keeps the shape
//   arrows      nudge 1 px (Shift: a grid step)
//   Delete      delete       Esc  close list, unpick, then Done
// Every change saves at once (WidgetStore.qml).
PanelWindow {
    id: root

    required property ShellScreen modelData

    readonly property string monitor: modelData.name
    readonly property bool open: WidgetStore.editing === monitor
    readonly property var widgets: WidgetStore.list(monitor)
    property string selectedId: ""
    readonly property var selected: widgets.find(w => w.id === selectedId) ?? null
    readonly property var selectedType: selected ? WidgetStore.types[selected.type] : null
    property bool adding: false
    property bool picking: false
    // Clear was clicked once: a second click (within a few seconds) clears
    property bool clearArmed: false
    // shortcut list: "app" (searched) or "place" (browsed)
    property string pickTab: "app"
    property string browseDir: ""

    function done() {
        WidgetStore.editing = "";
    }

    // A widget moved by hand stops keeping to its spot.
    function moved(w, x, y) {
        const patch = { x: x / width, y: y / height };
        if ((w?.place ?? "free") !== "free")
            patch.place = "free";
        WidgetStore.update(monitor, w.id, patch);
    }

    function nudge(dx, dy) {
        const w = selected;
        if (!w)
            return;
        const x = Math.max(0, Math.min(width - w.w, w.x * width + dx));
        const y = Math.max(0, Math.min(height - w.h, w.y * height + dy));
        moved(w, x, y);
    }

    screen: modelData
    visible: open
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.namespace: "auch-widget-editor"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    // picked: quote text gets focus; keys return to the editor after
    onSelectedIdChanged: {
        quoteInput.text = selected?.text ?? "";
        shortcutName.text = selected?.label ?? "";
        keys.forceActiveFocus();
    }

    onOpenChanged: {
        clearArmed = false;
        selectedId = "";
        adding = false;
        picking = false;
        presetsOpen = false;
        if (open)
            keys.forceActiveFocus();
    }

    // ── Backdrop and grid ──
    // the wallpaper as the desktop crops it, slightly darker
    Rectangle {
        anchors.fill: parent
        color: Theme.surfaceContainerLowest

        Image {
            anchors.fill: parent
            source: Wallpapers.thumb(Wallpapers.current)
            sourceSize.width: root.width
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
        }

        Rectangle {
            anchors.fill: parent
            color: Qt.rgba(0, 0, 0, 0.25)
        }

        MouseArea {
            anchors.fill: parent
            onClicked: {
                root.selectedId = "";
                root.adding = false;
                root.picking = false;
                root.presetsOpen = false;
            }
        }
    }

    Canvas {
        anchors.fill: parent
        visible: WidgetStore.grid
        opacity: 0.12
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onPaint: {
            const ctx = getContext("2d");
            const g = WidgetStore.gridSize * 2;
            ctx.reset();
            ctx.strokeStyle = "white";
            ctx.lineWidth = 1;
            ctx.beginPath();
            for (let x = 0.5; x < width; x += g) {
                ctx.moveTo(x, 0);
                ctx.lineTo(x, height);
            }
            for (let y = 0.5; y < height; y += g) {
                ctx.moveTo(0, y);
                ctx.lineTo(width, y);
            }
            ctx.stroke();
        }
    }

    // ── Widgets ──
    // ListModel of ids kept in step, so one change updates in place
    ListModel {
        id: boxes
    }

    function sync() {
        const ids = widgets.map(w => w.id);
        for (let i = boxes.count - 1; i >= 0; i--)
            if (!ids.includes(boxes.get(i).wid))
                boxes.remove(i);
        const have = [];
        for (let i = 0; i < boxes.count; i++)
            have.push(boxes.get(i).wid);
        for (const id of ids)
            if (!have.includes(id))
                boxes.append({ wid: id });
    }

    onWidgetsChanged: sync()
    // made already open (shell.qml makes it on demand): focus it then too
    Component.onCompleted: {
        sync();
        if (open)
            keys.forceActiveFocus();
    }

    Repeater {
        model: boxes

        delegate: Item {
            id: box

            required property string wid
            readonly property var modelData: root.widgets.find(w => w.id === wid) ?? null
            readonly property bool isSelected: wid === root.selectedId
            readonly property bool square: WidgetStore.isSquare(modelData)
            readonly property var type: WidgetStore.types[modelData?.type] ?? { minW: 80, minH: 60 }
            // How far a drag or a resize has gone; 0 again once it's saved.
            property real dx: 0
            property real dy: 0
            property real dw: 0
            property real dh: 0

            visible: modelData !== null
            x: (modelData?.x ?? 0) * root.width + dx
            y: (modelData?.y ?? 0) * root.height + dy
            width: (modelData?.w ?? 100) + dw
            height: (modelData?.h ?? 100) + dh
            z: isSelected ? 2 : 1

            WidgetFace {
                anchors.fill: parent
                config: box.modelData
                // one shown only on the lock screen, dimmed here
                opacity: (box.modelData?.show ?? "desktop") === "lock" ? 0.55 * (box.modelData?.opacity ?? 1) : (box.modelData?.opacity ?? 1)
            }

            // on the lock screen too (or only there): a lock in its corner
            Rectangle {
                visible: (box.modelData?.show ?? "desktop") !== "desktop"
                z: 3
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: -12
                width: 26
                height: 26
                radius: 13
                color: Theme.primary

                Icon {
                    anchors.centerIn: parent
                    text: "\u{F033E}"
                    font.pixelSize: 13
                    color: Theme.primaryContent
                }
            }

            Rectangle {
                anchors.fill: parent
                anchors.margins: -6
                radius: 16
                color: "transparent"
                border.width: box.isSelected ? 2 : 1
                border.color: box.isSelected ? Theme.primary : Qt.rgba(1, 1, 1, move.containsMouse ? 0.6 : 0.25)
            }

            MouseArea {
                id: move

                property point from

                anchors.fill: parent
                hoverEnabled: true
                cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                onPressed: mouse => {
                    root.selectedId = box.wid;
                    root.adding = false;
                    from = mapToItem(null, mouse.x, mouse.y);
                }
                onPositionChanged: mouse => {
                    if (!pressed)
                        return;
                    const p = mapToItem(null, mouse.x, mouse.y);
                    const bx = box.modelData.x * root.width, by = box.modelData.y * root.height;
                    box.dx = Math.max(0, Math.min(root.width - box.width, bx + p.x - from.x)) - bx;
                    box.dy = Math.max(0, Math.min(root.height - box.height, by + p.y - from.y)) - by;
                }
                onReleased: {
                    if (box.dx === 0 && box.dy === 0)
                        return;
                    const x = Math.max(0, Math.min(root.width - box.width, WidgetStore.snap(box.x)));
                    const y = Math.max(0, Math.min(root.height - box.height, WidgetStore.snap(box.y)));
                    root.moved(box.modelData, x, y);
                    box.dx = 0;
                    box.dy = 0;
                }
            }

            // The corner dot: resize.
            Rectangle {
                x: parent.width - width / 2 + 4
                y: parent.height - height / 2 + 4
                width: 18
                height: 18
                radius: 9
                visible: box.isSelected
                color: Theme.primary
                border.width: 3
                border.color: Theme.primaryContent

                MouseArea {
                    property point from

                    anchors.fill: parent
                    anchors.margins: -6
                    cursorShape: Qt.SizeFDiagCursor
                    onPressed: mouse => from = mapToItem(null, mouse.x, mouse.y)
                    onPositionChanged: mouse => {
                        if (!pressed)
                            return;
                        const p = mapToItem(null, mouse.x, mouse.y);
                        const w0 = box.modelData.w, h0 = box.modelData.h;
                        let w = Math.max(box.type.minW, w0 + p.x - from.x);
                        let h = Math.max(box.type.minH, h0 + p.y - from.y);
                        if (box.square)
                            w = h = Math.max(w, h);
                        else if (mouse.modifiers & Qt.ShiftModifier)
                            h = Math.max(box.type.minH, w * h0 / w0);
                        box.dw = Math.min(w, root.width - box.x) - w0;
                        box.dh = Math.min(h, root.height - box.y) - h0;
                    }
                    onReleased: {
                        if (box.dw === 0 && box.dh === 0)
                            return;
                        let w = Math.max(box.type.minW, WidgetStore.snap(box.width));
                        let h = Math.max(box.type.minH, WidgetStore.snap(box.height));
                        if (box.square)
                            h = w;
                        WidgetStore.update(root.monitor, box.wid, { w: w, h: h });
                        box.dw = 0;
                        box.dh = 0;
                    }
                }
            }
        }
    }

    // ── Toolbar ───────────────────────────────────────────────────────────
    Rectangle {
        id: toolbar

        anchors.horizontalCenter: parent.horizontalCenter
        y: 24
        z: 10
        width: tools.implicitWidth + 16
        height: 48
        radius: 24
        color: Theme.cardFill
        border.width: 1
        border.color: Theme.islandBorder

        MouseArea {
            anchors.fill: parent
        }

        Row {
            id: tools

            anchors.centerIn: parent
            spacing: 6

            BarButton {
                implicitHeight: 36
                icon: "\u{F0415}"
                text: "Add"
                active: root.adding
                onClicked: {
                    root.adding = !root.adding;
                    root.picking = false;
                    root.presetsOpen = false;
                }
            }

            BarButton {
                implicitHeight: 36
                icon: "\u{F02C1}"
                text: "Grid"
                active: WidgetStore.grid
                tooltip: "Snap to a 20 px grid"
                onClicked: WidgetStore.grid = !WidgetStore.grid
            }

            // asks first: a second click within a few seconds clears
            BarButton {
                implicitHeight: 36
                icon: "\u{F01B4}"
                text: root.clearArmed ? "Clear all " + root.widgets.length + "?" : "Clear"
                dim: root.widgets.length === 0
                iconColor: root.clearArmed ? Theme.error : Theme.text
                textColor: root.clearArmed ? Theme.error : Theme.text
                tooltip: root.clearArmed ? "Click again to remove every widget from this screen" : "Remove every widget from this screen"
                onClicked: {
                    if (root.widgets.length === 0)
                        return;
                    if (!root.clearArmed) {
                        root.clearArmed = true;
                        disarmClear.restart();
                        return;
                    }
                    root.clearArmed = false;
                    WidgetStore.clear(root.monitor);
                    root.selectedId = "";
                }

                Timer {
                    id: disarmClear
                    interval: 4000
                    onTriggered: root.clearArmed = false
                }
            }

            // whole layouts kept under a name (WidgetStore presets)
            BarButton {
                implicitHeight: 36
                icon: "\u{F0843}"
                text: "Presets"
                active: root.presetsOpen
                onClicked: {
                    root.presetsOpen = !root.presetsOpen;
                    root.adding = false;
                }
            }

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 1
                height: 22
                color: Theme.islandBorder
            }

            BarButton {
                implicitHeight: 36
                icon: "\u{F012C}"
                text: "Done"
                active: true
                activeFill: Theme.primary
                activeContent: Theme.primaryContent
                onClicked: root.done()
            }
        }
    }

    // presets as chips (click switches, x deletes), plus save-as
    property bool presetsOpen: false

    Rectangle {
        id: presetsPanel

        visible: root.presetsOpen
        anchors.horizontalCenter: parent.horizontalCenter
        y: toolbar.y + toolbar.height + 10
        z: 10
        width: Math.min(560, parent.width - 40)
        height: presetCol.implicitHeight + 28
        radius: 22
        color: Theme.cardFill
        border.width: 1
        border.color: Theme.islandBorder

        MouseArea {
            anchors.fill: parent
        }

        Column {
            id: presetCol

            x: 16
            y: 14
            width: parent.width - 32
            spacing: 10

            Label {
                width: parent.width
                wrapMode: Text.Wrap
                text: Object.keys(WidgetStore.presets).length ? "Switch the whole desktop to one (Undo brings this one back), or save what's here as a new one."
                    : "No presets yet: save what's here under a name, then make another layout and save that too."
                font.pixelSize: Theme.smallSize
                color: Theme.textMuted
            }

            Flow {
                width: parent.width
                spacing: 6

                Repeater {
                    model: Object.keys(WidgetStore.presets).sort()

                    Row {
                        id: chip

                        required property string modelData
                        spacing: 0

                        BarButton {
                            implicitHeight: 32
                            icon: "\u{F0843}"
                            text: chip.modelData
                            tooltip: "Switch to this layout"
                            onClicked: WidgetStore.applyPreset(chip.modelData)
                        }
                        BarButton {
                            implicitHeight: 32
                            icon: "\u{F0156}"
                            tooltip: "Delete this preset"
                            onClicked: WidgetStore.removePreset(chip.modelData)
                        }
                    }
                }
            }

            Row {
                spacing: 8

                Rectangle {
                    width: 220
                    height: 34
                    radius: 17
                    color: Theme.tileFill
                    border.width: 1
                    border.color: presetName.activeFocus ? Theme.primary : Theme.islandBorder

                    TextInput {
                        id: presetName

                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        verticalAlignment: TextInput.AlignVCenter
                        clip: true
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: Theme.textSize
                        onAccepted: saveBtn.clicked(Qt.LeftButton)
                        Keys.onEscapePressed: {
                            root.presetsOpen = false;
                            keys.forceActiveFocus();
                        }

                        Label {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: presetName.text === ""
                            text: "A name: work, clean…"
                            color: Theme.textMuted
                        }
                    }
                }

                BarButton {
                    id: saveBtn
                    implicitHeight: 34
                    icon: "\u{F0193}"
                    text: "Save as a preset"
                    active: presetName.text.trim() !== ""
                    onClicked: {
                        if (presetName.text.trim() === "")
                            return;
                        WidgetStore.savePreset(presetName.text);
                        presetName.text = "";
                    }
                }
            }
        }
    }

    // The Add menu: every kind of widget.
    Rectangle {
        anchors.horizontalCenter: toolbar.horizontalCenter
        anchors.top: toolbar.bottom
        anchors.topMargin: 10
        z: 10
        visible: root.adding
        width: catalogue.implicitWidth + 24
        height: catalogue.implicitHeight + 24
        radius: 22
        color: Theme.cardFill
        border.width: 1
        border.color: Theme.islandBorder

        MouseArea {
            anchors.fill: parent
        }

        Grid {
            id: catalogue

            anchors.centerIn: parent
            columns: 4
            spacing: 8

            Repeater {
                model: WidgetStore.catalogue

                delegate: Rectangle {
                    required property var modelData

                    width: 112
                    height: 76
                    radius: 16
                    color: addMouse.containsMouse ? Theme.tileFillHigh : Theme.tileFill

                    Column {
                        anchors.centerIn: parent
                        spacing: 6

                        Icon {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: modelData.icon
                            font.pixelSize: 20
                            color: Theme.primary
                        }

                        Label {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: modelData.label
                            font.weight: Font.DemiBold
                        }
                    }

                    MouseArea {
                        id: addMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.selectedId = WidgetStore.add(root.monitor, modelData, root.width, root.height);
                            root.adding = false;
                            // a new shortcut asks what it opens straight away
                            if (modelData.type === "shortcut") {
                                root.picking = true;
                                root.pickShortcut();
                            }
                        }
                    }
                }
            }
        }
    }

    // A hint while there's nothing to edit.
    Label {
        anchors.centerIn: parent
        visible: root.widgets.length === 0 && !root.adding && !root.presetsOpen
        text: "No widgets on this screen yet: Add puts one in the wallpaper's quietest spot."
        font.pixelSize: 15
        font.weight: Font.DemiBold
        color: "white"
    }

    // ── Inspector ─────────────────────────────────────────────────────────
    Rectangle {
        id: inspector

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 28
        z: 10
        visible: root.selected !== null
        width: Math.min(root.width - 80, inspectorColumn.implicitWidth + 36)
        height: inspectorColumn.implicitHeight + 32
        radius: 26
        color: Theme.cardFill
        border.width: 1
        border.color: Theme.islandBorder

        MouseArea {
            anchors.fill: parent
        }

        Column {
            id: inspectorColumn

            anchors.centerIn: parent
            spacing: 12

            // Kind, size, shape, and the buttons.
            Row {
                spacing: 14

                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.selected?.type === "stat" ? (WidgetStore.metrics.find(m => m.value === root.selected?.metric)?.icon ?? "") : (root.selectedType?.icon ?? "")
                    font.pixelSize: 20
                    color: Theme.primary
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter

                    Label {
                        text: root.selected?.type === "stat" ? (WidgetStore.metrics.find(m => m.value === root.selected?.metric)?.label ?? "Usage") : (root.selectedType?.label ?? "")
                        font.pixelSize: 14
                        font.weight: Font.Bold
                    }

                    Label {
                        text: root.selected ? Math.round(root.selected.w) + " × " + Math.round(root.selected.h) + "  ·  " + (root.selected.w / root.selected.h).toFixed(2) + ":1" : ""
                        font.family: Theme.monoFont
                        font.pixelSize: Theme.smallSize
                        font.weight: Font.Normal
                        color: Theme.textMuted
                    }
                }

                Item {
                    width: 20
                    height: 1
                }

                BarButton {
                    anchors.verticalCenter: parent.verticalCenter
                    implicitHeight: 32
                    visible: ["image", "note", "shortcut"].includes(root.selected?.type)
                    icon: ({ note: "\u{F039E}", shortcut: "\u{F0337}" })[root.selected?.type] ?? "\u{F024F}"
                    text: ({ note: "Note…", shortcut: "Opens…" })[root.selected?.type] ?? "Picture…"
                    active: root.picking
                    onClicked: {
                        root.picking = !root.picking;
                        if (!root.picking)
                            return;
                        if (root.selected.type === "shortcut")
                            root.pickShortcut();
                        else
                            (root.selected.type === "note" ? noteList : pictures).running = true;
                    }
                }

                BarButton {
                    anchors.verticalCenter: parent.verticalCenter
                    implicitHeight: 32
                    icon: "\u{F099B}"
                    text: "Reset size"
                    onClicked: WidgetStore.resetSize(root.monitor, root.selectedId)
                }

                BarButton {
                    anchors.verticalCenter: parent.verticalCenter
                    implicitHeight: 32
                    icon: "\u{F01B4}"
                    text: "Delete"
                    onClicked: {
                        WidgetStore.remove(root.monitor, root.selectedId);
                        root.selectedId = "";
                    }
                }
            }

            // Styles; a gauge also picks what it shows.
            Row {
                spacing: 10

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 64
                    // Bubbles' styles are its colours
                    text: root.selected?.type === "bubbles" ? "Colour" : "Style"
                    color: Theme.textMuted
                }

                Repeater {
                    model: root.selectedType?.styles ?? []

                    delegate: Choice {
                        required property string modelData
                        text: modelData.charAt(0).toUpperCase() + modelData.slice(1)
                        selected: root.selected?.style === modelData
                        onClicked: {
                            const patch = { style: modelData };
                            // A round style squares it up.
                            if ((root.selectedType.square ?? []).includes(modelData))
                                patch.h = patch.w = Math.max(root.selected.w, root.selected.h);
                            WidgetStore.update(root.monitor, root.selectedId, patch);
                        }
                    }
                }
            }

            Row {
                spacing: 10
                visible: root.selected?.type === "stat"

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 64
                    text: "Shows"
                    color: Theme.textMuted
                }

                Repeater {
                    model: WidgetStore.metrics

                    delegate: Choice {
                        required property var modelData
                        text: modelData.label
                        selected: root.selected?.metric === modelData.value
                        onClicked: WidgetStore.update(root.monitor, root.selectedId, { metric: modelData.value })
                    }
                }
            }

            // Bubbles: dancing to music or not (a double-click on it too)
            Row {
                spacing: 10
                visible: root.selected?.type === "bubbles"

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 64
                    text: "Music"
                    color: Theme.textMuted
                }

                Repeater {
                    model: [["Dances", true], ["Stays still", false]]

                    delegate: Choice {
                        required property var modelData
                        text: modelData[0]
                        selected: (root.selected?.dance ?? true) === modelData[1]
                        onClicked: WidgetStore.update(root.monitor, root.selectedId, { dance: modelData[1] })
                    }
                }
            }

            // quote text: live; Enter or Esc returns the keys
            Row {
                spacing: 10
                visible: ["quote", "terminal", "folder", "poster", "habits", "command", "github", "countdown", "water"].includes(root.selected?.type)

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 64
                    text: ({ terminal: "Command", command: "Command", folder: "Name", poster: "Word", habits: "Habits", github: "User", countdown: "Dates", water: "A day" })[root.selected?.type] ?? "Text"
                    color: Theme.textMuted
                }

                Rectangle {
                    width: 360
                    height: 34
                    radius: 17
                    color: quoteInput.activeFocus ? Theme.tileFillHigh : Theme.tileFill
                    border.width: quoteInput.activeFocus ? 1 : 0
                    border.color: Theme.primary

                    TextInput {
                        id: quoteInput

                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        verticalAlignment: TextInput.AlignVCenter
                        font.family: Theme.font
                        font.pixelSize: 13
                        color: Theme.text
                        selectByMouse: true
                        clip: true
                        onTextEdited: WidgetStore.update(root.monitor, root.selectedId, { text: text })
                        onAccepted: keys.forceActiveFocus()
                        Keys.onEscapePressed: keys.forceActiveFocus()
                    }

                    Label {
                        x: 14
                        anchors.verticalCenter: parent.verticalCenter
                        visible: quoteInput.text === ""
                        text: ({
                            terminal: "btop, cava, tty-clock -c, journalctl -f…",
                            command: "uptime -p, df -h /, checkupdates | wc -l… (every 30 s)",
                            folder: "The folder's name (its apps: click it on the desktop, then type to add)",
                            poster: "Empty: the wallpaper's name",
                            habits: "Water, Walk, Read (commas between)",
                            github: "A GitHub user name",
                            countdown: "Trip 2026-12-20, Mum 03-14 (no year: every year)",
                            water: "Glasses a day (8 if empty)"
                        })[root.selected?.type] ?? "Something to read each time you look"
                        color: Theme.textMuted
                    }
                }
            }

            // what a shortcut opens, and the name under it (its own if empty)
            Row {
                spacing: 10
                visible: root.selected?.type === "shortcut"

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 64
                    text: "Opens"
                    color: Theme.textMuted
                }

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 360
                    text: root.targetText(root.selected)
                    elide: Text.ElideMiddle
                    font.weight: Font.DemiBold
                    color: root.selected?.kind ? Theme.text : Theme.textMuted
                }
            }

            Row {
                spacing: 10
                visible: root.selected?.type === "shortcut"

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 64
                    text: "Name"
                    color: Theme.textMuted
                }

                Rectangle {
                    width: 360
                    height: 34
                    radius: 17
                    color: shortcutName.activeFocus ? Theme.tileFillHigh : Theme.tileFill
                    border.width: shortcutName.activeFocus ? 1 : 0
                    border.color: Theme.primary

                    TextInput {
                        id: shortcutName

                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        verticalAlignment: TextInput.AlignVCenter
                        font.family: Theme.font
                        font.pixelSize: 13
                        color: Theme.text
                        selectByMouse: true
                        clip: true
                        onTextEdited: WidgetStore.update(root.monitor, root.selectedId, { label: text })
                        onAccepted: keys.forceActiveFocus()
                        Keys.onEscapePressed: keys.forceActiveFocus()
                    }

                    Label {
                        x: 14
                        anchors.verticalCenter: parent.verticalCenter
                        visible: shortcutName.text === ""
                        text: "Its own name (the app's, the folder's)"
                        color: Theme.textMuted
                    }
                }
            }

            Row {
                spacing: 10

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 64
                    text: "Opacity"
                    color: Theme.textMuted
                }

                Slider {
                    width: 300
                    icon: "\u{F05CC}"
                    value: ((root.selected?.opacity ?? 1) - 0.2) / 0.8
                    valueText: Math.round((0.2 + value * 0.8) * 100) + "%"
                    // no `value = v`: the store's update moves it, binding kept
                    onMoved: v => {
                        WidgetStore.update(root.monitor, root.selectedId, { opacity: Math.round((0.2 + v * 0.8) * 100) / 100 });
                    }
                }
            }

            // free, or the wallpaper's calmest/busiest spot (end-4)
            Row {
                spacing: 10

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 64
                    text: "Place"
                    color: Theme.textMuted
                }

                Repeater {
                    model: [["Free", "free"], ["Quiet spot", "quiet"], ["Busy spot", "busy"]]

                    delegate: Choice {
                        required property var modelData
                        text: modelData[0]
                        selected: (root.selected?.place ?? "free") === modelData[1]
                        onClicked: WidgetStore.update(root.monitor, root.selectedId, { place: modelData[1] })
                    }
                }
            }

            // behind the wallpaper's subject, or in front (SubjectLayer)
            Row {
                spacing: 10

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 64
                    text: "Depth"
                    color: Theme.textMuted
                }

                Repeater {
                    model: [["In front", false], ["Behind the subject", true]]

                    delegate: Choice {
                        required property var modelData
                        text: modelData[0]
                        selected: (root.selected?.depth ?? false) === modelData[1]
                        onClicked: WidgetStore.update(root.monitor, root.selectedId, { depth: modelData[1] })
                    }
                }

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.selected?.depth ?? false
                    text: WallSubject.ready ? "shows when you close the editor" : "this wallpaper has no subject cut out (yet)"
                    font.pixelSize: Theme.smallSize
                    color: Theme.textMuted
                }
            }

            // desktop, lock screen (after end-4) or both; not for usable kinds
            Row {
                spacing: 10
                visible: root.selected !== null && !["terminal", "shortcut", "folder", "controls"].includes(root.selected?.type)

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 64
                    text: "Shows"
                    color: Theme.textMuted
                }

                Repeater {
                    model: [["On the desktop", "desktop"], ["On the lock screen", "lock"], ["Both", "both"]]

                    delegate: Choice {
                        required property var modelData
                        text: modelData[0]
                        selected: (root.selected?.show ?? "desktop") === modelData[1]
                        onClicked: WidgetStore.update(root.monitor, root.selectedId, { show: modelData[1] })
                    }
                }

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: (root.selected?.show ?? "desktop") !== "desktop"
                    text: "anyone at the screen sees it there; nothing on it can be used"
                    font.pixelSize: Theme.smallSize
                    color: Theme.textMuted
                }
            }

            // draggable on the desktop (never for spot-keeping ones)
            Row {
                spacing: 10
                visible: (root.selected?.place ?? "free") === "free"

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 64
                    text: "Desktop"
                    color: Theme.textMuted
                }

                Repeater {
                    model: [["Draggable", true], ["Locked", false]]

                    delegate: Choice {
                        required property var modelData
                        text: modelData[0]
                        selected: (root.selected?.drag ?? true) === modelData[1]
                        onClicked: WidgetStore.update(root.monitor, root.selectedId, { drag: modelData[1] })
                    }
                }
            }
        }
    }

    // ── Picture list (image widgets) ──────────────────────────────────────
    property var pictureFiles: []

    Process {
        id: pictures
        command: ["sh", "-c", "find \"$HOME/Pictures\" -maxdepth 3 -type f \\( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' -o -iname '*.gif' \\) -printf '%T@ %p\\n' 2>/dev/null | sort -rn | head -n 120 | cut -d' ' -f2-"]
        stdout: StdioCollector {
            onStreamFinished: root.pictureFiles = text.split("\n").filter(l => l)
        }
    }

    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: inspector.top
        anchors.bottomMargin: 12
        z: 10
        visible: root.picking && root.selected?.type === "image"
        width: Math.min(root.width - 120, 860)
        height: 300
        radius: 24
        color: Theme.cardFill
        border.width: 1
        border.color: Theme.islandBorder

        MouseArea {
            anchors.fill: parent
        }

        Label {
            anchors.centerIn: parent
            visible: root.pictureFiles.length === 0
            text: "No pictures in ~/Pictures"
            color: Theme.textMuted
        }

        GridView {
            anchors.fill: parent
            anchors.margins: 14
            clip: true
            cellWidth: Math.max(100, width / Math.max(1, Math.floor(width / 140)))
            cellHeight: 96
            // cells only while shown, never 0 wide
            model: parent.visible && width > 100 ? root.pictureFiles : []
            boundsBehavior: Flickable.StopAtBounds

            delegate: Item {
                required property string modelData

                width: GridView.view.cellWidth
                height: GridView.view.cellHeight

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 4
                    radius: 12
                    color: Theme.surfaceContainer
                    clip: true
                    border.width: root.selected?.path === modelData ? 2 : 0
                    border.color: Theme.primary

                    Image {
                        anchors.fill: parent
                        anchors.margins: parent.border.width
                        source: Wallpapers.thumb(modelData)
                        sourceSize.width: 240
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        WidgetStore.update(root.monitor, root.selectedId, { path: modelData });
                        root.picking = false;
                    }
                }
            }
        }
    }

    // ── Note list ──
    // newest first { path, title, time }; "Newest" follows the latest
    property var noteFiles: []

    Process {
        id: noteList
        command: ["sh", "-c", "ls -1t -- \"$1\"/*.md 2>/dev/null | head -n 200 | while IFS= read -r f; do printf '%s\\t%s\\t%s\\n' \"$f\" \"$(stat -c %Y -- \"$f\")\" \"$(grep -m1 -v '^[[:space:]]*$' -- \"$f\" | cut -c1-90)\"; done",
            "sh", Quickshell.env("AUCH_NOTES_DIR") || Quickshell.env("HOME") + "/Documents/sticky-notes"]
        stdout: StdioCollector {
            onStreamFinished: root.noteFiles = [{ path: "", title: "Newest note", time: 0 }].concat(text.split("\n").filter(l => l).map(l => {
                const [path, time, title] = l.split("\t");
                return { path: path, time: Number(time), title: (title ?? "").replace(/^\s*#+\s*/, "") || "Untitled" };
            }))
        }
    }

    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: inspector.top
        anchors.bottomMargin: 12
        z: 10
        visible: root.picking && root.selected?.type === "note"
        width: Math.min(root.width - 120, 520)
        height: Math.min(360, notesView.contentHeight + 28)
        radius: 24
        color: Theme.cardFill
        border.width: 1
        border.color: Theme.islandBorder

        MouseArea {
            anchors.fill: parent
        }

        ListView {
            id: notesView

            anchors.fill: parent
            anchors.margins: 14
            clip: true
            model: root.noteFiles
            boundsBehavior: Flickable.StopAtBounds

            delegate: Rectangle {
                id: noteRow

                required property var modelData
                readonly property bool current: (root.selected?.path ?? "") === modelData.path

                width: ListView.view.width
                height: 40
                radius: 12
                color: noteMouse.containsMouse ? Theme.hoverLayer : "transparent"
                border.width: current ? 2 : 0
                border.color: Theme.primary

                Icon {
                    id: rowIcon
                    anchors.left: parent.left
                    anchors.leftMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: noteRow.modelData.path ? "\u{F039E}" : "\u{F0450}"
                    font.pixelSize: 16
                    color: noteRow.current ? Theme.primary : Theme.textMuted
                }

                Label {
                    anchors.left: rowIcon.right
                    anchors.leftMargin: 10
                    anchors.right: rowTime.left
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    text: noteRow.modelData.title
                    elide: Text.ElideRight
                    font.weight: noteRow.current ? Font.Bold : Font.Medium
                }

                Label {
                    id: rowTime
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: noteRow.modelData.time ? Qt.formatDate(new Date(noteRow.modelData.time * 1000), "d MMM") : "follows the newest"
                    font.pixelSize: Theme.smallSize
                    font.weight: Font.Normal
                    color: Theme.textMuted
                }

                MouseArea {
                    id: noteMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        WidgetStore.update(root.monitor, root.selectedId, { path: noteRow.modelData.path });
                        root.picking = false;
                    }
                }
            }
        }
    }

    // ── Shortcut list ──
    // apps (searched; Enter takes the first or selected) or places (browse;
    // "Use this folder"; typed path + Enter)
    readonly property string home: Quickshell.env("HOME")

    function tilde(path) {
        return path === home ? "~" : path.startsWith(home + "/") ? "~" + path.slice(home.length) : path;
    }

    function targetText(w) {
        if (!w?.kind)
            return "Nothing yet: Opens… picks an app, a folder or a file";
        if (w.kind === "app")
            return (DesktopEntries.byId(w.app ?? "")?.name ?? w.app) + "  (app)";
        return tilde(w.path ?? "") + (w.kind === "folder" ? "  (folder)" : "");
    }

    function pickShortcut() {
        const w = selected;
        const place = w?.kind === "folder" || w?.kind === "file";
        pickTab = place ? "place" : "app";
        appSearch.text = "";
        browse(w?.kind === "folder" ? w.path : w?.kind === "file" ? (w.path.replace(/\/[^\/]*$/, "") || "/") : home);
        (place ? pathInput : appSearch).forceActiveFocus();
    }

    function pickApp(entry) {
        if (!entry)
            return;
        WidgetStore.update(monitor, selectedId, { kind: "app", app: entry.id, path: "" });
        picking = false;
        keys.forceActiveFocus();
    }

    function pickPlace(path, kind) {
        WidgetStore.update(monitor, selectedId, { kind: kind, path: path, app: "" });
        picking = false;
        keys.forceActiveFocus();
    }

    // ~ and a trailing / are the same folder as without
    function expand(path) {
        let p = path.trim();
        if (p === "~" || p.startsWith("~/"))
            p = home + p.slice(1);
        return p.length > 1 ? p.replace(/\/+$/, "") : p;
    }

    function browse(dir) {
        browseDir = dir;
        pathInput.text = tilde(dir);
        pathMissing = false;
        if (browseJob.running)
            browseAgain = true;
        else
            browseJob.running = true;
    }

    // a folder's contents: [{ dir, name }], folders first, hidden ones left out
    property var browseEntries: []
    property bool browseAgain: false
    property bool pathMissing: false

    Process {
        id: browseJob
        command: ["sh", "-c", "find \"$1\" -mindepth 1 -maxdepth 1 ! -name '.*' -printf '%Y\\t%f\\n' 2>/dev/null | LC_ALL=C sort -t \"$(printf '\\t')\" -k1,1 -k2,2f | head -n 400", "sh", root.browseDir]
        stdout: StdioCollector {
            onStreamFinished: {
                if (root.browseAgain)
                    return;
                root.browseEntries = text.split("\n").filter(l => l).map(l => {
                    const tab = l.indexOf("\t");
                    return { dir: l.slice(0, tab) === "d", name: l.slice(tab + 1) };
                });
                placesView.positionViewAtBeginning();
            }
        }
        onRunningChanged: {
            if (!running && root.browseAgain) {
                root.browseAgain = false;
                running = true;
            }
        }
    }

    // a path typed in: a folder to go to, a file to take, or not there
    Process {
        id: checkJob
        property string path: ""
        command: ["sh", "-c", "if [ -d \"$1\" ]; then echo d; elif [ -e \"$1\" ]; then echo f; fi", "sh", path]
        stdout: StdioCollector {
            onStreamFinished: {
                const t = text.trim();
                if (t === "d")
                    root.browse(checkJob.path);
                else if (t === "f")
                    root.pickPlace(checkJob.path, "file");
                else
                    root.pathMissing = true;
            }
        }
    }

    Rectangle {
        id: shortcutPicker

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: inspector.top
        anchors.bottomMargin: 12
        z: 10
        visible: root.picking && root.selected?.type === "shortcut"
        width: Math.min(root.width - 120, 580)
        height: Math.min(root.height - inspector.height - 160, 440)
        radius: 24
        color: Theme.cardFill
        border.width: 1
        border.color: Theme.islandBorder

        MouseArea {
            anchors.fill: parent
        }

        Column {
            id: pickerTop

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 14
            spacing: 10

            Row {
                spacing: 8

                Repeater {
                    model: [["\u{F003B}", "App", "app"], ["\u{F024B}", "Folder or file", "place"]]

                    delegate: Choice {
                        required property var modelData
                        icon: modelData[0]
                        text: modelData[1]
                        selected: root.pickTab === modelData[2]
                        onClicked: {
                            root.pickTab = modelData[2];
                            (root.pickTab === "app" ? appSearch : pathInput).forceActiveFocus();
                        }
                    }
                }
            }

            // the search (apps) or the path (places)
            Rectangle {
                width: parent.width
                height: 36
                radius: 18
                color: Theme.tileFill
                border.width: 1
                border.color: root.pathMissing && root.pickTab === "place" ? Theme.error : Theme.primary

                Icon {
                    id: fieldIcon
                    x: 13
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.pickTab === "app" ? "\u{F0349}" : "\u{F024B}"
                    font.pixelSize: 15
                    color: Theme.textMuted
                }

                TextInput {
                    id: appSearch

                    anchors.fill: parent
                    anchors.leftMargin: 38
                    anchors.rightMargin: 14
                    visible: root.pickTab === "app"
                    verticalAlignment: TextInput.AlignVCenter
                    font.family: Theme.font
                    font.pixelSize: 13
                    color: Theme.text
                    selectByMouse: true
                    clip: true
                    onTextChanged: appsView.currentIndex = 0
                    onAccepted: root.pickApp(appsView.model[appsView.currentIndex] ?? null)
                    Keys.onEscapePressed: {
                        root.picking = false;
                        keys.forceActiveFocus();
                    }
                    Keys.onDownPressed: appsView.incrementCurrentIndex()
                    Keys.onUpPressed: appsView.decrementCurrentIndex()
                }

                TextInput {
                    id: pathInput

                    anchors.fill: parent
                    anchors.leftMargin: 38
                    anchors.rightMargin: 14
                    visible: root.pickTab === "place"
                    verticalAlignment: TextInput.AlignVCenter
                    font.family: Theme.monoFont
                    font.pixelSize: 13
                    color: Theme.text
                    selectByMouse: true
                    clip: true
                    onTextEdited: root.pathMissing = false
                    onAccepted: {
                        checkJob.path = root.expand(text);
                        if (checkJob.path !== "")
                            checkJob.running = true;
                    }
                    Keys.onEscapePressed: {
                        root.picking = false;
                        keys.forceActiveFocus();
                    }
                }

                Label {
                    anchors.left: parent.left
                    anchors.leftMargin: 38
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.pickTab === "app" && appSearch.text === ""
                    text: "Search apps"
                    color: Theme.textMuted
                }

                Label {
                    anchors.right: parent.right
                    anchors.rightMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.pathMissing && root.pickTab === "place"
                    text: "not found"
                    font.pixelSize: Theme.smallSize
                    color: Theme.error
                }
            }

            // the usual places
            Flow {
                width: parent.width
                spacing: 6
                visible: root.pickTab === "place"

                Repeater {
                    model: [["\u{F02DC}", "Home", ""], ["\u{F01C4}", "Desktop", "Desktop"], ["\u{F0219}", "Documents", "Documents"], ["\u{F01DA}", "Downloads", "Downloads"], ["\u{F075A}", "Music", "Music"], ["\u{F02E9}", "Pictures", "Pictures"], ["\u{F0567}", "Videos", "Videos"]]

                    delegate: Choice {
                        required property var modelData
                        readonly property string path: modelData[2] ? root.home + "/" + modelData[2] : root.home
                        icon: modelData[0]
                        text: modelData[1]
                        selected: root.browseDir === path
                        onClicked: root.browse(path)
                    }
                }
            }

            // where the list is: up a folder, and take this one
            Row {
                spacing: 8
                visible: root.pickTab === "place"

                BarButton {
                    implicitHeight: 30
                    icon: "\u{F005D}"
                    text: "Up"
                    dim: root.browseDir === "/"
                    onClicked: root.browse(root.browseDir.replace(/\/[^\/]*$/, "") || "/")
                }

                BarButton {
                    implicitHeight: 30
                    icon: "\u{F012C}"
                    text: "Use this folder"
                    active: true
                    activeFill: Theme.primary
                    activeContent: Theme.primaryContent
                    onClicked: root.pickPlace(root.browseDir, "folder")
                }
            }
        }

        ListView {
            id: appsView

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: pickerTop.bottom
            anchors.bottom: parent.bottom
            anchors.margins: 14
            anchors.topMargin: 10
            visible: root.pickTab === "app"
            clip: true
            model: root.picking && root.pickTab === "app" ? Apps.query(appSearch.text) : []
            boundsBehavior: Flickable.StopAtBounds
            highlightMoveDuration: 0

            delegate: Rectangle {
                id: appRow

                required property var modelData
                required property int index
                readonly property bool current: root.selected?.kind === "app" && root.selected?.app === modelData.id

                width: ListView.view.width
                height: 42
                radius: 12
                color: appMouse.containsMouse || ListView.isCurrentItem ? Theme.hoverLayer : "transparent"
                border.width: current ? 2 : 0
                border.color: Theme.primary

                IconImage {
                    id: appIcon
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    implicitSize: 26
                    source: Quickshell.iconPath(appRow.modelData.icon, "application-x-executable")
                    asynchronous: true
                }

                Label {
                    anchors.left: appIcon.right
                    anchors.leftMargin: 12
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: appRow.modelData.name + (appRow.modelData.genericName ? "  <font color=\"" + Theme.textMuted + "\">" + Markup.esc(appRow.modelData.genericName) + "</font>" : "")
                    textFormat: Text.StyledText
                    elide: Text.ElideRight
                    font.weight: appRow.current ? Font.Bold : Font.Medium
                }

                MouseArea {
                    id: appMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.pickApp(appRow.modelData)
                }
            }
        }

        ListView {
            id: placesView

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: pickerTop.bottom
            anchors.bottom: parent.bottom
            anchors.margins: 14
            anchors.topMargin: 10
            visible: root.pickTab === "place"
            clip: true
            model: root.browseEntries
            boundsBehavior: Flickable.StopAtBounds

            delegate: Rectangle {
                id: placeRow

                required property var modelData
                readonly property string path: (root.browseDir === "/" ? "" : root.browseDir) + "/" + modelData.name
                readonly property bool current: (root.selected?.path ?? "") === path

                width: ListView.view.width
                height: 38
                radius: 12
                color: placeMouse.containsMouse ? Theme.hoverLayer : "transparent"
                border.width: current ? 2 : 0
                border.color: Theme.primary

                Icon {
                    id: placeIcon
                    anchors.left: parent.left
                    anchors.leftMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: placeRow.modelData.dir ? "\u{F024B}" : "\u{F0214}"
                    font.pixelSize: 16
                    color: placeRow.modelData.dir ? Theme.primary : Theme.textMuted
                }

                Label {
                    anchors.left: placeIcon.right
                    anchors.leftMargin: 10
                    anchors.right: placeHint.left
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    text: placeRow.modelData.name
                    elide: Text.ElideMiddle
                    font.weight: placeRow.current ? Font.Bold : Font.Medium
                }

                Label {
                    id: placeHint
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    visible: placeMouse.containsMouse
                    text: placeRow.modelData.dir ? "open" : "use this file"
                    font.pixelSize: Theme.smallSize
                    font.weight: Font.Normal
                    color: Theme.textMuted
                }

                MouseArea {
                    id: placeMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (placeRow.modelData.dir)
                            root.browse(placeRow.path);
                        else
                            root.pickPlace(placeRow.path, "file");
                    }
                }
            }
        }

        Label {
            anchors.centerIn: placesView
            visible: root.pickTab === "place" && root.browseEntries.length === 0
            text: "Nothing in here"
            color: Theme.textMuted
        }
    }

    // ── Keys ──────────────────────────────────────────────────────────────
    Item {
        id: keys

        focus: root.open

        Keys.onPressed: event => {
            const step = event.modifiers & Qt.ShiftModifier ? WidgetStore.gridSize : 1;
            if (event.key === Qt.Key_Escape) {
                if (root.picking)
                    root.picking = false;
                else if (root.adding)
                    root.adding = false;
                else if (root.presetsOpen)
                    root.presetsOpen = false;
                else if (root.selectedId)
                    root.selectedId = "";
                else
                    root.done();
            } else if ((event.key === Qt.Key_Delete || event.key === Qt.Key_Backspace) && root.selectedId) {
                WidgetStore.remove(root.monitor, root.selectedId);
                root.selectedId = "";
            } else if (event.key === Qt.Key_Left) {
                root.nudge(-step, 0);
            } else if (event.key === Qt.Key_Right) {
                root.nudge(step, 0);
            } else if (event.key === Qt.Key_Up) {
                root.nudge(0, -step);
            } else if (event.key === Qt.Key_Down) {
                root.nudge(0, step);
            } else if (event.key === Qt.Key_G) {
                WidgetStore.grid = !WidgetStore.grid;
            } else {
                return;
            }
            event.accepted = true;
        }
    }
}
