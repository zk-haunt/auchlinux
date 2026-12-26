import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs.common
import qs.magicpen
import QtQuick.Shapes
import qs.widgets

// The screen picker (Bus.card "region"; `auch-shell.sh region lens|search|
// text|qr|copy|edit|record|recordsound`: Super+Shift+A Lens, Super+Ctrl+S
// Search, Super+Shift+S Copy, Super+Shift+R Record, Super+Ctrl+Shift+P Edit).
// A window per screen showing a frozen frame; the keys go where the pointer
// is. The pick is cut from that frame (what you saw), written to
// $XDG_RUNTIME_DIR/auch-region and handed to `screenshot.sh from`; Search keeps
// it for the magic pen and its card (MagicCard.qml or the style's PenCard);
// recordings get the area (`screenrecord.sh --geometry`). Only Lens (after a
// yes) and a search you pick send anything out.
PanelWindow {
    id: root

    required property ShellScreen modelData

    readonly property bool open: Bus.card === "region"
    readonly property var monitor: Hyprland.monitorFor(modelData)
    readonly property real ratio: monitor?.scale ?? modelData.devicePixelRatio ?? 1
    readonly property string dir: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/auch-region"
    // what screenshot.sh is asked to do with each action's picture
    readonly property var modes: ({ lens: "lens", text: "sc", qr: "sq", copy: "copy", edit: "s" })
    // this screen's picker has the keys
    readonly property bool keys: Quickshell.screens.length === 1 || Bus.regionKeys === modelData.name
    // the magic pen's card in the desktop style's look
    // (cypher has none of its own: the shared card in its colours)
    readonly property url cardUrl: Style.onmeds || Style.current === "cypher" ? Qt.resolvedUrl("../magicpen/MagicCard.qml")
        : Qt.resolvedUrl("../styles/" + Style.current + "/PenCard.qml")

    // The windows showing on this screen, topmost first: floating ones, then
    // the one used most lately.
    readonly property var windowList: {
        const mon = root.monitor;
        if (!root.open || !mon)
            return [];
        const wsId = mon.activeWorkspace?.id ?? -1;
        const special = mon.lastIpcObject?.specialWorkspace?.id ?? 0;
        return Hyprland.toplevels.values.map(t => ({ t: t, o: t.lastIpcObject ?? {} })).filter(e => {
            const ws = e.o.workspace?.id;
            return e.o.mapped !== false && !e.o.hidden && e.o.at && e.o.size && e.o.monitor === mon.id && (ws === wsId || (special !== 0 && ws === special));
        }).sort((a, b) => (b.o.floating ? 1 : 0) - (a.o.floating ? 1 : 0) || (a.o.focusHistoryID ?? 999) - (b.o.focusHistoryID ?? 999)).map(e => ({
                    x: e.o.at[0] - mon.x,
                    y: e.o.at[1] - mon.y,
                    w: e.o.size[0],
                    h: e.o.size[1],
                    cls: e.t.wayland?.appId || e.o.class || "",
                    title: e.t.title || e.o.title || ""
                }));
    }

    screen: modelData
    visible: open
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    anchors {
        left: true
        right: true
        top: true
        bottom: true
    }
    WlrLayershell.namespace: "auch-region"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: open && keys ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    // the folder the pictures are cut into, made as it opens
    Process {
        id: folder
        command: ["mkdir", "-p", "-m", "700", root.dir]
    }

    onOpenChanged: if (open) {
        folder.running = true;
        Recorder.check();
        // the keys start on the focused screen; only one window sets them
        if (Quickshell.screens[0]?.name === modelData.name) {
            Bus.regionKeys = Hyprland.focusedMonitor?.name ?? modelData.name;
            Bus.regionCard = "";
        }
    }

    // a moment for the shutter flash before it closes
    Timer {
        id: closer
        interval: 220
        onTriggered: Bus.card = ""
    }

    // made anew at every opening: a fresh still, nothing left of the last pick
    Loader {
        anchors.fill: parent
        active: root.open

        sourceComponent: Item {
            id: stage

            // Search's picture, waiting on the magic pen's card, and its pick
            property string searchPicture: ""
            property rect searchBox: Qt.rect(0, 0, 0, 0)
            // the screen translator: the pen translates as soon as it's read
            property string penAsk: ""

            // a moment late: the card's "copy the picture" may still be reading it
            function dropSearch() {
                if (searchPicture !== "")
                    Quickshell.execDetached(["sh", "-c", "sleep 3; rm -f -- \"$1\"", "sh", searchPicture]);
                searchPicture = "";
            }

            Component.onDestruction: dropSearch()

            // the pointer on this screen: the keys come here
            HoverHandler {
                onHoveredChanged: if (hovered) Bus.regionKeys = root.modelData.name
            }

            // a card opened on another screen: this one's goes
            Connections {
                target: Bus
                function onRegionCardChanged() {
                    if (Bus.regionCard !== root.modelData.name && stage.searchPicture !== "")
                        stage.dropSearch();
                }
            }

            // cut the pick out of the still and hand it on
            function take(area, action) {
                if (action === "record" || action === "recordsound") {
                    // the recorder wants the area on the layout, in even pixels; no cut
                    const mon = root.monitor;
                    const geom = Math.round((mon?.x ?? 0) + area.x) + "," + Math.round((mon?.y ?? 0) + area.y)
                        + " " + Math.max(2, Math.floor(area.width / 2) * 2) + "x" + Math.max(2, Math.floor(area.height / 2) * 2);
                    Quickshell.execDetached([Paths.script("capture/screenrecord.sh"), "--geometry", geom].concat(action === "recordsound" ? ["--audio-sys"] : []));
                    closer.restart();
                    return;
                }
                const path = root.dir + "/" + Date.now() + "-" + root.modelData.name + ".png";
                crop.sourceRect = area;
                crop.width = area.width;
                crop.height = area.height;
                // one frame on, when the crop has its rectangle; at the screen's real pixels
                Qt.callLater(() => crop.grabToImage(result => {
                        if (!result.saveToFile(path)) {
                            Quickshell.execDetached(["notify-send", "-a", "Screenshot", "-u", "critical", "Couldn't take the picture"]);
                            closer.restart();
                            return;
                        }
                        if (action === "search" || action === "translate") {
                            // closed while it was saved: nothing waits for it
                            if (!root.open) {
                                Quickshell.execDetached(["rm", "-f", "--", path]);
                                return;
                            }
                            // the card reads it; the picker stays open under it
                            stage.dropSearch();
                            stage.penAsk = action === "translate" ? "translate" : "";
                            stage.searchBox = area;
                            stage.searchPicture = path;
                            Bus.regionKeys = root.modelData.name;
                            Bus.regionCard = root.modelData.name;
                            return;
                        }
                        Quickshell.execDetached([Paths.script("capture/screenshot.sh"), "from", path, root.modes[action] ?? "lens"]);
                        closer.restart();
                    }, Qt.size(Math.max(1, Math.round(area.width * root.ratio)), Math.max(1, Math.round(area.height * root.ratio)))));
            }

            ScreencopyView {
                id: frame

                anchors.fill: parent
                captureSource: root.modelData
                live: false
            }

            // only here to cut the pick out of the still: never shown
            ShaderEffectSource {
                id: crop

                sourceItem: frame
                live: false
                visible: false
            }

            RegionView {
                anchors.fill: parent
                ready: frame.hasContent
                windows: root.windowList
                action: Bus.regionAction
                circle: Prefs.regionCircle
                guides: Prefs.regionGuides
                stroke: Prefs.regionStroke
                padding: Prefs.regionPadding
                hints: Prefs.regionHints
                recording: Recorder.recording
                held: stage.searchPicture !== ""
                // the pen reading the pick, or the model here thinking
                busy: (pen.item?.reading ?? false) || (pen.item?.answering ?? false)
                focus: true
                onPicked: (area, action) => stage.take(area, action)
                onCancelled: Bus.card = ""
                onActionChosen: id => Bus.regionAction = id
                onCircleChosen: on => Prefs.regionCircle = on
                // the card had the keys; they come back here
                onRepicked: {
                    stage.dropSearch();
                    forceActiveFocus();
                }
                Component.onCompleted: forceActiveFocus()
            }

            // Search's pen and card, made anew each pick; the loader is unsized
            // (a sized one stretches the card)
            Loader {
                id: pen

                active: stage.searchPicture !== ""

                sourceComponent: Pen {
                    picture: stage.searchPicture
                    autoAsk: stage.penAsk
                    backdrop: frame
                    box: stage.searchBox
                    roomWidth: stage.width
                    roomHeight: stage.height
                    onDone: Bus.card = ""
                }

                onItemChanged: {
                    if (item)
                        card.setSource(root.cardUrl, { pen: item });
                    else
                        card.source = "";
                }
            }

            // the words read, over the pick: a tap picks one (again: lets it
            // go); the picked ones, in reading order, are the card's words
            Item {
                id: wordLayer

                readonly property var penItem: pen.item
                readonly property real ratio: (penItem?.pictureSize.width ?? 0) > 0 && stage.searchBox.width > 0 ? penItem.pictureSize.width / stage.searchBox.width : 1
                x: stage.searchBox.x
                y: stage.searchBox.y
                width: stage.searchBox.width
                height: stage.searchBox.height
                visible: !!penItem && !penItem.reading && (penItem.wordBoxes ?? []).length > 0

                Repeater {
                    model: wordLayer.penItem?.wordBoxes ?? []

                    Rectangle {
                        id: chip

                        required property var modelData
                        required property int index
                        readonly property bool on: (wordLayer.penItem?.tapped ?? []).includes(index)

                        x: modelData.x / wordLayer.ratio - 2
                        y: modelData.y / wordLayer.ratio - 2
                        width: modelData.w / wordLayer.ratio + 4
                        height: modelData.h / wordLayer.ratio + 4
                        radius: 4
                        color: on ? Theme.withAlpha(Theme.primary, 0.35) : chipArea.containsMouse ? Theme.withAlpha(Theme.primary, 0.15) : "transparent"
                        border.width: 1
                        border.color: Theme.withAlpha(Theme.primary, on ? 0.9 : 0.35)

                        MouseArea {
                            id: chipArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: wordLayer.penItem.tapWord(chip.index)
                        }
                    }
                }
            }

            Loader {
                id: card
            }
        }
    }

    // The picker's face and pointer, over the frozen screen (after end-4's region
    // selector and Android's circle to search): a window under the pointer is
    // outlined, a click takes it, a drag a box (Shift square, Space moves), loop
    // mode a drawn shape. Only says what was picked (`picked`); a Lens pick asks
    // first (`asking`). The loop and boxes take the desktop style's ink and
    // corners; a pick the magic pen holds shimmers while it works (`busy`).
    //   Esc, right click  cancel        1-8, Tab  what the pick becomes
    //   C                 box or loop   Shift     square      Space  move the box
    //   asked about Lens: Enter searches, Esc picks again
    // Extras (Settings → Services → Screen picker): `guides`, `stroke`,
    // `padding`, `hints`. Pointer handling is plain functions (pointerPressed,
    // pointerMoved, pointerReleased), so it can be driven without a mouse.
    component RegionView: Item {
        id: root

        // the frozen screen is under this item; shown once it has arrived
        property bool ready: false
        // { x, y, w, h, cls, title } in this item's coordinates, topmost first
        property var windows: []
        property string action: "lens"
        property bool circle: false
        // a recording is running: the picker offers no second one (the recorder's
        // own key stops it)
        property bool recording: false
        // the pick stays shown while the overlay shows something for it (the
        // magic pen's card); a press elsewhere lets it go and picks anew
        property bool held: false
        // the held pick is being read, or thought about
        property bool busy: false
        // the extras: guide lines everywhere (off: only over the bare desktop),
        // the box's edge in pixels, room round the pick, every window outlined
        property bool guides: true
        property int stroke: 2
        property int padding: 0
        property bool hints: false

        // ── The ink ───────────────────────────────────────────────────────────
        readonly property string look: Style.current
        readonly property bool gemini: look === "aluminium"
        readonly property bool cypher: look === "cypher"
        readonly property color cypherRed: "#ff2d3d"
        readonly property var geminiStops: ["#4796E3", "#9177C7", "#CA6673"]
        readonly property color inkGlow: cypher ? Theme.withAlpha(cypherRed, 0.26) : look === "tahoe" ? Qt.rgba(1, 1, 1, 0.2) : look === "pacman" ? "transparent" : Theme.withAlpha(Theme.primary, look === "spyms" ? 0.28 : 0.22)
        readonly property color inkMid: cypher ? "transparent" : look === "tahoe" ? Qt.rgba(1, 1, 1, 0.32) : look === "pacman" || look === "spyms" ? "transparent" : Theme.withAlpha(Theme.primary, 0.5)
        readonly property color inkCore: look === "spyms" || cypher ? Theme.primary : "white"
        readonly property real inkWidth: look === "pacman" ? 5 : look === "spyms" || cypher ? 3.5 : 4
        // the loop's ends and bends: square for cypher's HUD, round elsewhere
        readonly property int inkCap: cypher ? ShapePath.SquareCap : ShapePath.RoundCap
        readonly property int inkJoin: cypher ? ShapePath.MiterJoin : ShapePath.RoundJoin
        // the settled box's edge, and the light that sweeps it
        readonly property color inkEdge: look === "pacman" || look === "tahoe" ? "white" : Theme.primary
        // the viewfinder corners on a dragged box
        readonly property color cornerInk: cypher ? Theme.primary : "white"
        readonly property color sweep: gemini ? Qt.rgba(0.57, 0.47, 0.78, 0.38) : look === "onmeds" || look === "spyms" ? Theme.withAlpha(Theme.primary, 0.32) : Qt.rgba(1, 1, 1, 0.24)
        // held by the pen: the loop gives way to a rounded box
        readonly property bool settled: done && held

        signal picked(rect area, string action)
        signal cancelled
        signal actionChosen(string action)
        signal circleChosen(bool on)
        // the last pick was let go, to pick again
        signal repicked

        readonly property var pictureActions: [
            { id: "lens", label: "Lens", icon: "\u{F0977}", hint: "Search with Google Lens" },
            { id: "search", label: "Search", icon: "\u{F0349}", hint: "Read it, then search the words or the picture" },
            { id: "text", label: "Text", icon: "\u{F113D}", hint: "Copy the words" },
            { id: "qr", label: "QR", icon: "\u{F0432}", hint: "Read a QR code" },
            { id: "copy", label: "Copy", icon: "\u{F018F}", hint: "Copy the picture" },
            { id: "edit", label: "Edit", icon: "\u{F03EB}", hint: "Mark it up, then save" },
            { id: "translate", label: "Translate", icon: "\u{F05CA}", hint: "Read it and put it in your language" }
        ]
        readonly property var videoActions: [
            { id: "record", label: "Record", icon: "\u{F0567}", hint: "Record this area" },
            { id: "recordsound", label: "Record + sound", icon: "\u{F057E}", hint: "Record this area with the sound" }
        ]
        readonly property var actions: recording ? pictureActions : pictureActions.concat(videoActions)
        readonly property var current: actions.find(a => a.id === action) ?? actions[0]

        // ── The pointer ───────────────────────────────────────────────────────
        property real px: -1
        property real py: -1
        property bool pressed: false
        // where the drag began
        property real ax: 0
        property real ay: 0
        // Shift (a square) and Space (move the box)
        property bool square: false
        property bool sliding: false
        // a loop's points
        property list<point> trail
        // the loop as it was when picked, still drawn for the flash
        property list<point> kept
        // picked: nothing more to do but wait for the overlay to close
        property bool done: false
        property rect picks: Qt.rect(0, 0, 0, 0)
        // a Lens pick, waiting for a yes before it goes to Google
        property bool asking: false

        readonly property int hovered: (pressed || px < 0 || done) ? -1 : windowAt(px, py)
        readonly property var windowUnder: hovered >= 0 ? windows[hovered] : null

        function windowAt(x, y) {
            return windows.findIndex(w => x >= w.x && x < w.x + w.w && y >= w.y && y < w.y + w.h);
        }

        // the box being dragged, kept on the screen
        function dragRect() {
            let dx = px - ax, dy = py - ay;
            if (square) {
                const s = Math.max(Math.abs(dx), Math.abs(dy));
                dx = dx < 0 ? -s : s;
                dy = dy < 0 ? -s : s;
            }
            const x2 = Math.max(0, Math.min(width, ax + dx)), y2 = Math.max(0, Math.min(height, ay + dy));
            return Qt.rect(Math.min(ax, x2), Math.min(ay, y2), Math.abs(x2 - ax), Math.abs(y2 - ay));
        }

        // a loop's box: round all of its points, with room to breathe
        function loopRect() {
            if (trail.length < 2)
                return Qt.rect(px, py, 0, 0);
            let x1 = width, y1 = height, x2 = 0, y2 = 0;
            for (const p of trail) {
                x1 = Math.min(x1, p.x);
                y1 = Math.min(y1, p.y);
                x2 = Math.max(x2, p.x);
                y2 = Math.max(y2, p.y);
            }
            const pad = 22;
            x1 = Math.max(0, x1 - pad);
            y1 = Math.max(0, y1 - pad);
            x2 = Math.min(width, x2 + pad);
            y2 = Math.min(height, y2 + pad);
            return Qt.rect(x1, y1, x2 - x1, y2 - y1);
        }

        function pointerPressed(x, y) {
            pressed = true;
            ax = x;
            ay = y;
            px = x;
            py = y;
            trail = [{ x: x, y: y }];
        }

        function pointerMoved(x, y, mods) {
            square = !!(mods & Qt.ShiftModifier);
            if (pressed && !circle && sliding) {
                ax += x - px;
                ay += y - py;
            }
            px = x;
            py = y;
            if (pressed && circle) {
                const last = trail[trail.length - 1];
                if (!last || Math.hypot(x - last.x, y - last.y) > 4)
                    trail = trail.concat([{ x: x, y: y }]);
            }
        }

        // A click takes the window it's on, a drag its box, a loop its box.
        function pointerReleased(x, y, mods) {
            if (!pressed)
                return;
            pointerMoved(x, y, mods);
            let r = null;
            if (circle) {
                const box = loopRect();
                if (trail.length > 4 && box.width > 40 && box.height > 40)
                    r = box;
            } else {
                const box = dragRect();
                if (box.width < 6 && box.height < 6) {
                    const i = windowAt(ax, ay);
                    if (i >= 0)
                        r = Qt.rect(windows[i].x, windows[i].y, windows[i].w, windows[i].h);
                } else {
                    r = box;
                }
            }
            pressed = false;
            kept = circle && r ? trail : [];
            trail = [];
            if (r)
                pick(r);
        }

        // the box with `padding` round it, kept on the screen
        function grow(r) {
            if (padding <= 0)
                return r;
            const x1 = Math.max(0, r.x - padding), y1 = Math.max(0, r.y - padding);
            const x2 = Math.min(width, r.x + r.width + padding), y2 = Math.min(height, r.y + r.height + padding);
            return Qt.rect(x1, y1, Math.max(0, x2 - x1), Math.max(0, y2 - y1));
        }

        // whole pixels, inside the screen, with the room asked for round it
        function pick(r) {
            r = grow(r);
            const x = Math.max(0, Math.round(r.x)), y = Math.max(0, Math.round(r.y));
            const w = Math.min(width - x, Math.round(r.width)), h = Math.min(height - y, Math.round(r.height));
            if (w < 4 || h < 4)
                return;
            picks = Qt.rect(x, y, w, h);
            done = true;
            if (action === "lens") {
                asking = true;
                return;
            }
            flash.restart();
            picked(picks, action);
        }

        // Lens's yes: now it goes
        function confirm() {
            if (!asking)
                return;
            asking = false;
            flash.restart();
            picked(picks, action);
        }

        // back to picking, the last pick let go
        function retry() {
            asking = false;
            done = false;
            kept = [];
            repicked();
        }

        function step(dir) {
            const i = actions.findIndex(a => a.id === action);
            actionChosen(actions[(i + dir + actions.length) % actions.length].id);
        }

        focus: true
        Keys.onPressed: event => {
            if (asking) {
                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space)
                    confirm();
                else if (event.key === Qt.Key_Escape)
                    retry();
                event.accepted = true;
                return;
            }
            // the card has the keys; here only Esc, which closes
            if (held) {
                if (event.key === Qt.Key_Escape)
                    cancelled();
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_Escape)
                cancelled();
            else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab)
                step(event.key === Qt.Key_Backtab || (event.modifiers & Qt.ShiftModifier) ? -1 : 1);
            else if (event.key >= Qt.Key_1 && event.key < Qt.Key_1 + actions.length)
                actionChosen(actions[event.key - Qt.Key_1].id);
            else if (event.key === Qt.Key_C)
                circleChosen(!circle);
            // F: the whole screen, as it is
            else if (event.key === Qt.Key_F)
                pick(Qt.rect(0, 0, width, height));
            else if (event.key === Qt.Key_Space && !event.isAutoRepeat)
                sliding = true;
            else if (event.key === Qt.Key_Shift)
                square = true;
            else
                return;
            event.accepted = true;
        }
        Keys.onReleased: event => {
            if (event.key === Qt.Key_Space && !event.isAutoRepeat)
                sliding = false;
            else if (event.key === Qt.Key_Shift)
                square = false;
        }

        // ── What is shown: the box dragged or looped, or the window under the pointer ──
        readonly property rect target: {
            if (done)
                return picks;
            if (pressed)
                return circle ? loopRect() : dragRect();
            if (windowUnder)
                return Qt.rect(windowUnder.x, windowUnder.y, windowUnder.w, windowUnder.h);
            return Qt.rect(px < 0 ? width / 2 : px, py < 0 ? height / 2 : py, 0, 0);
        }
        readonly property bool boxShown: done || (pressed ? (circle ? trail.length > 3 : (target.width > 2 || target.height > 2)) : windowUnder !== null)
        // it glides from window to window, and follows the pointer exactly while dragging
        property real bx: target.x
        property real by: target.y
        property real bw: target.width
        property real bh: target.height

        Behavior on bx {
            enabled: !root.pressed
            NumberAnimation { duration: 130; easing.type: Easing.OutCubic }
        }
        Behavior on by {
            enabled: !root.pressed
            NumberAnimation { duration: 130; easing.type: Easing.OutCubic }
        }
        Behavior on bw {
            enabled: !root.pressed
            NumberAnimation { duration: 130; easing.type: Easing.OutCubic }
        }
        Behavior on bh {
            enabled: !root.pressed
            NumberAnimation { duration: 130; easing.type: Easing.OutCubic }
        }

        // what a pick would take: the box with its room round it (once picked,
        // the box has it already)
        readonly property rect hole: done || padding <= 0 || !boxShown ? Qt.rect(bx, by, bw, bh) : grow(Qt.rect(bx, by, bw, bh))

        // ── The dim: four pieces round the box, so the box shows the screen as it is ──
        Item {
            id: scrim

            readonly property color shade: Qt.rgba(0, 0, 0, 0.55)

            anchors.fill: parent
            opacity: root.ready ? 1 : 0

            Behavior on opacity {
                NumberAnimation { duration: 150 }
            }

            Rectangle {
                x: 0
                y: 0
                width: root.width
                height: Math.max(0, Math.round(root.hole.y))
                color: scrim.shade
            }

            Rectangle {
                x: 0
                y: Math.round(root.hole.y + root.hole.height)
                width: root.width
                height: Math.max(0, root.height - y)
                color: scrim.shade
            }

            Rectangle {
                x: 0
                y: Math.round(root.hole.y)
                width: Math.max(0, Math.round(root.hole.x))
                height: Math.round(root.hole.height)
                color: scrim.shade
            }

            Rectangle {
                x: Math.round(root.hole.x + root.hole.width)
                y: Math.round(root.hole.y)
                width: Math.max(0, root.width - x)
                height: Math.round(root.hole.height)
                color: scrim.shade
            }
        }

        // every window on the screen, faintly outlined while picking (`hints`)
        Repeater {
            model: root.ready && root.hints && !root.done ? root.windows : []

            Rectangle {
                required property var modelData

                x: modelData.x
                y: modelData.y
                width: modelData.w
                height: modelData.h
                radius: Theme.r(10)
                color: "transparent"
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, 0.32)
            }
        }

        // a thin cross through the pointer: with `guides` everywhere and while
        // dragging; without, only before there is a box
        readonly property bool crossShown: ready && px >= 0 && !done && (guides || (!boxShown && !pressed))

        Rectangle {
            visible: root.crossShown
            x: Math.round(root.px)
            width: 1
            height: root.height
            color: Qt.rgba(1, 1, 1, root.guides ? 0.3 : 0.22)
        }

        Rectangle {
            visible: root.crossShown
            y: Math.round(root.py)
            width: root.width
            height: 1
            color: Qt.rgba(1, 1, 1, root.guides ? 0.3 : 0.22)
        }

        // the room a pick gets round it (`padding`): a faint edge round the box
        Rectangle {
            visible: root.ready && root.boxShown && !root.done && root.padding > 0
            x: root.hole.x
            y: root.hole.y
            width: root.hole.width
            height: root.hole.height
            radius: Theme.r(6)
            color: "transparent"
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.45)
        }

        // the window under the pointer, or the box
        Rectangle {
            id: outline

            readonly property bool window: !root.pressed && !root.done

            x: root.bx
            y: root.by
            width: root.bw
            height: root.bh
            radius: Theme.r(window ? 10 : root.settled ? 18 : 4)
            color: window ? Theme.withAlpha(Theme.primary, 0.14) : "transparent"
            border.width: window || root.settled ? root.stroke + 1 : root.stroke
            border.color: window ? Theme.primary : root.settled ? root.inkEdge : "white"
            // aluminium's settled edge is the gradient (geminiEdge)
            opacity: root.ready && root.boxShown && !(root.settled && root.gemini) ? 1 : 0

            Behavior on opacity {
                NumberAnimation { duration: 110 }
            }
            Behavior on radius {
                NumberAnimation { duration: 320; easing.type: Easing.OutCubic }
            }
            Behavior on border.color {
                ColorAnimation { duration: 320 }
            }
        }

        // aluminium's settled box: a rounded ring in the Gemini gradient
        Shape {
            id: geminiEdge

            x: root.bx
            y: root.by
            width: root.bw
            height: root.bh
            visible: root.ready && root.settled && root.gemini
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeColor: "transparent"
                fillRule: ShapePath.OddEvenFill
                fillGradient: LinearGradient {
                    x1: 0
                    y1: 0
                    x2: geminiEdge.width
                    y2: geminiEdge.height
                    GradientStop { position: 0; color: root.geminiStops[0] }
                    GradientStop { position: 0.5; color: root.geminiStops[1] }
                    GradientStop { position: 1; color: root.geminiStops[2] }
                }

                PathRectangle {
                    width: geminiEdge.width
                    height: geminiEdge.height
                    radius: 18
                }

                PathRectangle {
                    readonly property real t: root.stroke + 1

                    x: t
                    y: t
                    width: geminiEdge.width - 2 * t
                    height: geminiEdge.height - 2 * t
                    radius: Math.max(0, 18 - t)
                }
            }
        }

        // a light sweeping across the held pick while it's read or thought about
        Item {
            id: shimmer

            x: root.bx
            y: root.by
            width: root.bw
            height: root.bh
            visible: root.ready && root.settled && root.busy
            clip: true

            Rectangle {
                id: band

                width: Math.max(90, shimmer.width * 0.4)
                height: shimmer.height * 2 + width
                y: -shimmer.height / 2 - width / 2
                rotation: 18
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: "transparent" }
                    GradientStop { position: 0.5; color: root.sweep }
                    GradientStop { position: 1; color: "transparent" }
                }

                NumberAnimation on x {
                    from: -band.width * 1.4
                    to: shimmer.width + band.width * 0.4
                    duration: 1400
                    easing.type: Easing.InOutSine
                    loops: Animation.Infinite
                    running: shimmer.visible
                }
            }
        }

        // viewfinder corners on a dragged box
        Repeater {
            model: [{ sx: 0, sy: 0 }, { sx: 1, sy: 0 }, { sx: 0, sy: 1 }, { sx: 1, sy: 1 }]

            delegate: Item {
                id: corner

                required property var modelData
                readonly property real arm: 18
                readonly property real t: 3

                visible: root.ready && !root.circle && (root.pressed || root.done) && root.boxShown
                x: root.bx + modelData.sx * root.bw
                y: root.by + modelData.sy * root.bh

                Rectangle {
                    x: corner.modelData.sx ? -corner.arm + corner.t / 2 : -corner.t / 2
                    y: -corner.t / 2
                    width: corner.arm
                    height: corner.t
                    radius: root.cypher ? 0 : corner.t / 2
                    color: root.cornerInk
                }

                Rectangle {
                    x: -corner.t / 2
                    y: corner.modelData.sy ? -corner.arm + corner.t / 2 : -corner.t / 2
                    width: corner.t
                    height: corner.arm
                    radius: root.cypher ? 0 : corner.t / 2
                    color: root.cornerInk
                }
            }
        }

        // ── A loop: a soft glow, then the line, in the style's ink ────────────
        Shape {
            id: loopShape

            anchors.fill: parent
            readonly property list<point> line: root.done ? root.kept : root.trail
            readonly property bool shown: root.circle && root.ready && (root.pressed || root.done) && line.length > 1

            visible: shown && !root.gemini
            // held, it gives way to the rounded box
            opacity: root.settled ? 0 : 1
            preferredRendererType: Shape.CurveRenderer

            Behavior on opacity {
                NumberAnimation { duration: 360; easing.type: Easing.OutCubic }
            }

            ShapePath {
                strokeWidth: 18
                strokeColor: root.inkGlow
                fillColor: "transparent"
                capStyle: root.inkCap
                joinStyle: root.inkJoin

                PathPolyline {
                    path: loopShape.line
                }
            }

            ShapePath {
                strokeWidth: 10
                strokeColor: root.inkMid
                fillColor: "transparent"
                capStyle: root.inkCap
                joinStyle: root.inkJoin

                PathPolyline {
                    path: loopShape.line
                }
            }

            // pacman's: dots, as its dot-matrix type
            ShapePath {
                strokeWidth: root.inkWidth
                strokeColor: root.inkCore
                fillColor: "transparent"
                capStyle: root.look === "pacman" ? ShapePath.RoundCap : root.inkCap
                joinStyle: root.look === "pacman" ? ShapePath.RoundJoin : root.inkJoin
                strokeStyle: root.look === "pacman" ? ShapePath.DashLine : ShapePath.SolidLine
                dashPattern: [0.01, 2.2]

                PathPolyline {
                    path: loopShape.line
                }
            }
        }

        // aluminium's loop: the Gemini gradient across it, glowing
        Canvas {
            id: geminiInk

            anchors.fill: parent
            visible: loopShape.shown && root.gemini
            opacity: loopShape.opacity

            Connections {
                target: loopShape
                function onLineChanged() {
                    if (root.gemini)
                        geminiInk.requestPaint();
                }
            }

            onPaint: {
                const ctx = getContext("2d");
                ctx.reset();
                const pts = loopShape.line;
                if (pts.length < 2)
                    return;
                let x1 = width, x2 = 0;
                for (const p of pts) {
                    x1 = Math.min(x1, p.x);
                    x2 = Math.max(x2, p.x);
                }
                const g = ctx.createLinearGradient(x1, 0, Math.max(x1 + 1, x2), 0);
                root.geminiStops.forEach((c, i) => g.addColorStop(i / (root.geminiStops.length - 1), c));
                ctx.strokeStyle = g;
                ctx.lineCap = "round";
                ctx.lineJoin = "round";
                ctx.beginPath();
                ctx.moveTo(pts[0].x, pts[0].y);
                for (let i = 1; i < pts.length; i++)
                    ctx.lineTo(pts[i].x, pts[i].y);
                for (const [w, a] of [[18, 0.22], [10, 0.45], [4.5, 1]]) {
                    ctx.globalAlpha = a;
                    ctx.lineWidth = w;
                    ctx.stroke();
                }
            }
        }

        // pacman's red dot: at the pen's tip as it draws, then on the held box
        Rectangle {
            readonly property point tip: loopShape.line.length ? loopShape.line[loopShape.line.length - 1] : Qt.point(0, 0)

            visible: root.look === "pacman" && root.ready && (root.pressed && root.circle && loopShape.line.length > 1 || root.settled)
            x: root.settled ? root.bx + 14 : tip.x - width / 2
            y: root.settled ? root.by + 14 : tip.y - height / 2
            width: 10
            height: 10
            radius: 5
            color: "#D71921"
        }

        // ── Labels ────────────────────────────────────────────────────────────
        // the window under the pointer: its app and title
        Rectangle {
            id: windowLabel

            readonly property string app: root.windowUnder ? AppInfo.name(root.windowUnder.cls) : ""
            readonly property string name: root.windowUnder ? AppInfo.title(root.windowUnder.title, app) : ""

            visible: root.ready && root.windowUnder !== null && !root.pressed && !root.done
            x: Math.round(root.bx) + 12
            y: Math.round(root.by) + 12
            width: Math.min(18 + 8 + labelText.implicitWidth + 20, Math.max(120, root.bw - 24))
            height: 32
            radius: Theme.pill(height)
            color: Qt.rgba(0.06, 0.06, 0.08, 0.88)
            border.width: 1
            border.color: Theme.tileEdge ? Theme.tileEdgeColor : Theme.islandBorder

            Row {
                id: labelRow

                anchors.verticalCenter: parent.verticalCenter
                x: 10
                spacing: 8

                Image {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 18
                    height: 18
                    sourceSize.width: 36
                    sourceSize.height: 36
                    source: root.windowUnder ? AppInfo.icon(root.windowUnder.cls) : ""
                }

                Label {
                    id: labelText

                    anchors.verticalCenter: parent.verticalCenter
                    width: windowLabel.width - 46
                    text: windowLabel.name !== "" ? windowLabel.app + "  ·  " + windowLabel.name : windowLabel.app
                    elide: Text.ElideRight
                    font.pixelSize: 13
                    color: "white"
                }
            }
        }

        // the box's size
        Rectangle {
            id: sizeLabel

            visible: root.ready && root.boxShown && root.bw > 1 && !root.asking && !root.held
            x: Math.max(8, Math.min(root.width - width - 8, Math.round(root.hole.x + root.hole.width) - width))
            y: Math.round(root.hole.y + root.hole.height) + 10 + height > root.height - 90 ? Math.max(8, Math.round(root.hole.y) - height - 10) : Math.round(root.hole.y + root.hole.height) + 10
            width: sizeText.implicitWidth + 20
            height: 28
            radius: Theme.pill(height)
            color: Qt.rgba(0.06, 0.06, 0.08, 0.88)
            border.width: 1
            border.color: Theme.tileEdge ? Theme.tileEdgeColor : Theme.islandBorder

            Label {
                id: sizeText

                anchors.centerIn: parent
                text: Math.round(root.hole.width) + " × " + Math.round(root.hole.height)
                font.family: Theme.monoFont
                font.pixelSize: 12
                color: "white"
            }
        }

        // ── The pointer's badge: what a pick does, in words for a moment ──────
        property bool showHint: true

        onActionChanged: {
            showHint = true;
            hintTimer.restart();
        }

        Timer {
            id: hintTimer
            interval: 1800
            running: true
            onTriggered: root.showHint = false
        }

        Rectangle {
            id: badge

            visible: root.ready && root.px >= 0 && !root.done && !root.pressed
            x: Math.max(8, Math.min(root.width - width - 8, root.px + 20))
            y: Math.max(8, Math.min(root.height - height - 8, root.py + 22))
            width: badgeRow.implicitWidth + 22
            height: 36
            radius: Theme.pill(height)
            color: Theme.primary

            Behavior on width {
                NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
            }

            Row {
                id: badgeRow

                anchors.centerIn: parent
                spacing: 8

                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.current.icon
                    font.pixelSize: 18
                    color: Theme.primaryContent
                }

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.showHint
                    text: root.circle ? "Draw a loop round it" : root.current.hint
                    font.pixelSize: 13
                    font.weight: Font.Medium
                    color: Theme.primaryContent
                }
            }
        }

        // ── The bar, and a line saying what to do ─────────────────────────────
        property real rise: ready ? 0 : 16

        Behavior on rise {
            NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
        }

        Label {
            anchors.horizontalCenter: parent.horizontalCenter
            y: bar.y - height - 12
            visible: root.ready && !root.pressed && (!root.done || root.asking)
            opacity: root.ready ? 0.8 : 0
            text: root.asking ? "Enter sends it to Google Lens, Esc picks again" : (root.circle ? "Draw a loop round something" : "Drag a box, or click a window") + "  ·  F: the whole screen"
            font.pixelSize: 13
            color: "white"
            style: Text.Outline
            styleColor: Qt.rgba(0, 0, 0, 0.55)
        }

        RegionToolbar {
            id: bar

            x: Math.round((root.width - width) / 2)
            y: root.height - height - 30 + root.rise
            opacity: root.ready && !root.done ? 1 : 0
            // faded out, it takes no clicks (Lens's question may wait a while)
            enabled: !root.done
            actions: root.actions
            action: root.action
            circle: root.circle
            onActionClicked: id => root.actionChosen(id)
            onCircleClicked: on => root.circleChosen(on)
            onCloseClicked: root.cancelled()
            onEntered: root.px = -1

            Behavior on opacity {
                NumberAnimation { duration: 160 }
            }
        }

        // ── Lens asks first: the picture is about to go to Google ─────────────
        Rectangle {
            id: ask

            readonly property real below: Math.round(root.by + root.bh) + 14

            visible: root.asking
            x: Math.max(8, Math.min(root.width - width - 8, Math.round(root.bx + root.bw / 2 - width / 2)))
            y: below + height < root.height - 8 ? below : Math.max(8, Math.round(root.by) - height - 14)
            width: askRow.implicitWidth + 16
            height: 52
            radius: Theme.pill(height)
            color: Theme.withAlpha(Theme.surfaceContainerHigh, 0.97)
            border.width: 1
            border.color: Theme.tileEdge ? Theme.tileEdgeColor : Theme.islandBorder

            // swallows presses, so the screen under it doesn't start a new pick
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
            }

            Row {
                id: askRow

                anchors.centerIn: parent
                spacing: 6

                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    leftPadding: 8
                    text: "\u{F0977}"
                    font.pixelSize: 18
                    color: Theme.primary
                }

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    rightPadding: 8
                    text: "Search this with Google Lens?"
                    font.pixelSize: 13
                    font.weight: Font.Medium
                }

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: searchText.implicitWidth + 30
                    height: 36
                    radius: Theme.pill(height)
                    color: Theme.primary

                    // Material's state layer
                    Rectangle {
                        anchors.fill: parent
                        radius: parent.radius
                        color: Theme.withAlpha(Theme.primaryContent, 0.1)
                        visible: searchMouse.containsMouse
                    }

                    Label {
                        id: searchText

                        anchors.centerIn: parent
                        text: "Search"
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        color: Theme.primaryContent
                    }

                    MouseArea {
                        id: searchMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.confirm()
                    }
                }

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: cancelText.implicitWidth + 30
                    height: 36
                    radius: Theme.pill(height)
                    color: cancelMouse.containsMouse ? Theme.hoverLayer : "transparent"

                    Label {
                        id: cancelText

                        anchors.centerIn: parent
                        text: "Cancel"
                        font.pixelSize: 13
                        font.weight: Font.Medium
                    }

                    MouseArea {
                        id: cancelMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.retry()
                    }
                }
            }
        }

        // the pick: a quick white flash, like a shutter
        Rectangle {
            id: shutter

            anchors.fill: parent
            color: "white"
            opacity: 0

            SequentialAnimation on opacity {
                id: flash
                running: false
                NumberAnimation { to: 0.3; duration: 40 }
                NumberAnimation { to: 0; duration: 220; easing.type: Easing.OutQuad }
            }
        }

        // ── The pointer ───────────────────────────────────────────────────────
        MouseArea {
            anchors.fill: parent
            z: -1
            // while Lens asks, or the magic pen's card is up, a press elsewhere
            // lets that pick go and starts anew
            enabled: root.ready && (!root.done || root.asking || root.held)
            hoverEnabled: true
            cursorShape: Qt.CrossCursor
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onPositionChanged: m => root.pointerMoved(m.x, m.y, m.modifiers)
            onPressed: m => {
                if (m.button === Qt.RightButton) {
                    root.cancelled();
                    return;
                }
                if (root.asking || root.held)
                    root.retry();
                root.pointerPressed(m.x, m.y);
            }
            onReleased: m => {
                if (m.button === Qt.LeftButton)
                    root.pointerReleased(m.x, m.y, m.modifiers);
            }
        }
    }

    // The picker's bar (in RegionView, above): what the pick becomes (Lens,
    // Search, Text, QR, Copy, Edit, Record), box or loop, and a way out. Above
    // the pointer area, so a press on it never starts a drag; the desktop
    // style's corners.
    component RegionToolbar: Rectangle {
        id: root

        // { id, label, icon }
        property var actions: []
        property string action
        property bool circle: false

        signal actionClicked(string id)
        signal circleClicked(bool on)
        signal closeClicked
        // the pointer came onto the bar: the picker's own outline steps aside
        signal entered

        implicitWidth: row.implicitWidth + 20
        implicitHeight: 52
        radius: Theme.pill(height)
        color: Theme.withAlpha(Theme.surfaceContainerHigh, 0.95)
        border.width: 1
        border.color: Theme.tileEdge ? Theme.tileEdgeColor : Theme.islandBorder

        // swallows presses, so the pointer area underneath doesn't start a drag
        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onEntered: root.entered()
        }

        Row {
            id: row

            anchors.centerIn: parent
            spacing: 4

            Repeater {
                model: root.actions

                delegate: Rectangle {
                    id: button

                    required property var modelData
                    required property int index
                    readonly property bool picked: modelData.id === root.action

                    width: buttonRow.implicitWidth + 26
                    height: 38
                    radius: Theme.pill(height)
                    color: picked ? Theme.primaryContainer : buttonArea.containsMouse ? Theme.hoverLayer : "transparent"

                    Behavior on color {
                        ColorAnimation { duration: Theme.fast }
                    }

                    Row {
                        id: buttonRow

                        anchors.centerIn: parent
                        spacing: 7

                        Icon {
                            anchors.verticalCenter: parent.verticalCenter
                            text: button.modelData.icon
                            font.pixelSize: 17
                            color: button.picked ? Theme.primaryContainerContent : Theme.text
                        }

                        Label {
                            anchors.verticalCenter: parent.verticalCenter
                            text: button.modelData.label
                            font.pixelSize: 13
                            font.weight: button.picked ? Font.DemiBold : Font.Medium
                            color: button.picked ? Theme.primaryContainerContent : Theme.text
                        }
                    }

                    MouseArea {
                        id: buttonArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.actionClicked(button.modelData.id)
                    }
                }
            }

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 1
                height: 24
                color: Theme.islandBorder
            }

            // box or loop, as a pair
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: shapes.implicitWidth + 6
                height: 38
                radius: Theme.pill(height)
                color: Theme.tileFill

                Row {
                    id: shapes

                    anchors.centerIn: parent
                    spacing: 2

                    Repeater {
                        model: [
                            { loop: false, icon: "\u{F0489}", tip: "Drag a box" },
                            { loop: true, icon: "\u{F0F03}", tip: "Draw a loop (C)" }
                        ]

                        delegate: Rectangle {
                            id: shape

                            required property var modelData
                            readonly property bool picked: modelData.loop === root.circle

                            width: 40
                            height: 32
                            radius: Theme.pill(height)
                            color: picked ? Theme.primaryContainer : shapeArea.containsMouse ? Theme.hoverLayer : "transparent"

                            Behavior on color {
                                ColorAnimation { duration: Theme.fast }
                            }

                            Icon {
                                anchors.centerIn: parent
                                text: shape.modelData.icon
                                font.pixelSize: 17
                                color: shape.picked ? Theme.primaryContainerContent : Theme.text
                            }

                            MouseArea {
                                id: shapeArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.circleClicked(shape.modelData.loop)
                            }

                            Tooltip {
                                target: shape
                                text: shape.modelData.tip
                                hovered: shapeArea.containsMouse
                            }
                        }
                    }
                }
            }

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 38
                height: 38
                radius: Theme.pill(height)
                color: closeArea.containsMouse ? Theme.hoverLayer : "transparent"

                Icon {
                    anchors.centerIn: parent
                    text: "\u{F0156}"
                    font.pixelSize: 17
                }

                MouseArea {
                    id: closeArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.closeClicked()
                }

                Tooltip {
                    target: parent
                    text: "Close (Esc)"
                    hovered: closeArea.containsMouse
                }
            }
        }
    }
}
