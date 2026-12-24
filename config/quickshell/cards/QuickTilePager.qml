import QtQuick
import qs.common
import qs.services
import qs.widgets

// Controls tiles in Android-style pages: QuickTiles packs them into
// cols x rows cells; this draws pages side by side and turns them (drag,
// wheel, touchpad, dots). Slots ride a sliding strip and glide on changes.
// Grid: 4x4 cells of 64 px, 10 px gaps; the card fits its fullest page.
// Round buttons (Settings): every tile one cell, no resize handle.
// Editing: badge and handle show; hold a tile to lift it, drop on a tile to
// take its place, on empty room to go last on that page, at an edge to turn
// pages; drop on nothing to cancel.
Item {
    id: pager

    readonly property string style: "onmeds"
    property int cols: 4
    property int rows: 4
    property bool round: false
    property real cellH: round ? Math.min(cellW, 60) : 64
    property real gap: 10
    property bool editing: false
    // ids with no tile now (VPN without a profile)
    property var hidden: []
    // tile Components by id, plus the tools' shared one
    property var faces: ({})
    property Component toolFace: null

    // The pages (QuickTiles.pages), and for each id where it is.
    readonly property var layout: hidden.length === 0 && !round ? QuickTiles.pages(style, cols, rows)
        : pack(QuickTiles.entries(style).map((e, i) => ({ id: e.id, size: round ? "small" : e.size, index: i })).filter(e => !hidden.includes(e.id)))
    readonly property var spots: {
        const out = {};
        layout.forEach((tiles, page) => tiles.forEach(t => {
            out[t.id] = { page: page, x: t.x, y: t.y, w: t.w, h: t.h, size: t.size, index: t.index };
        }));
        return out;
    }
    readonly property int pageCount: layout.length
    // rows of the fullest page (none when empty)
    readonly property int rowsUsed: {
        let n = 0;
        for (const id in spots)
            n = Math.max(n, spots[id].y + spots[id].h);
        return n;
    }

    readonly property real cellW: Math.max(0, (width - (cols - 1) * gap) / cols)
    // from one page to the next
    readonly property real stride: width + gap
    // the page in view as a number: 0 the first, 1.5 half way to the third
    readonly property real position: stride > 0 ? flick.contentX / stride : 0
    readonly property int page: Math.max(0, Math.min(pageCount - 1, Math.round(position)))

    // carrying: id (kept for the fade-out), pointer pos, grab offset, drop target
    property string dragId: ""
    property string ghostId: ""
    property string ghostSize: "wide"
    property point pointer: Qt.point(0, 0)
    property point grab: Qt.point(0, 0)
    property real ghostW: 0
    property real ghostH: 0
    property string dropId: ""
    property int dropAt: -1
    readonly property bool dragging: dragId !== ""
    // lift spot and whether moved since: an edge-zone lift counts only once moved
    property point liftedAt: Qt.point(0, 0)
    property bool carried: false
    // -1 and 1 while the pointer is at the left or right edge
    readonly property real edgeZone: 36
    readonly property int edge: dragging && carried ? (pointer.x < edgeZone ? -1 : pointer.x > width - edgeZone ? 1 : 0) : 0

    // swipe start and last speed (px/ms, +next)
    property real dragFrom: 0
    property real dragSpeed: 0
    property real sampleX: 0
    property double sampleT: 0

    // a tile is taken out, so the card can close what it opened
    signal removed(string id)

    height: rowsUsed > 0 ? rowsUsed * cellH + (rowsUsed - 1) * gap : 0

    // pages without hidden tiles (same first fit), or all one cell (round)
    function pack(list) {
        const out = [];
        let page = [], used = [];
        const fresh = () => {
            page = [];
            used = Array.from({ length: rows }, () => Array(cols).fill(false));
        };
        const fits = (x, y, w, h) => {
            if (x + w > cols || y + h > rows)
                return false;
            for (let r = y; r < y + h; r++)
                for (let c = x; c < x + w; c++)
                    if (used[r][c])
                        return false;
            return true;
        };
        const spot = (w, h) => {
            for (let y = 0; y < rows; y++)
                for (let x = 0; x < cols; x++)
                    if (fits(x, y, w, h))
                        return { x: x, y: y };
            return null;
        };
        fresh();
        list.forEach(e => {
            const s = QuickTiles.sizes[e.size];
            const w = Math.min(s.w, cols), h = Math.min(s.h, rows);
            let at = spot(w, h);
            if (!at) {
                out.push(page);
                fresh();
                at = spot(w, h);
            }
            for (let r = at.y; r < at.y + h; r++)
                for (let c = at.x; c < at.x + w; c++)
                    used[r][c] = true;
            page.push({ id: e.id, size: e.size, index: e.index, x: at.x, y: at.y, w: w, h: h });
        });
        if (page.length > 0 || out.length === 0)
            out.push(page);
        return out;
    }

    // ── Turning pages ─────────────────────────────────────────────────────
    function clampPage(i) {
        return Math.max(0, Math.min(pageCount - 1, i));
    }

    // To page i, gliding.
    function goto(i) {
        slide.stop();
        slide.from = flick.contentX;
        slide.to = clampPage(i) * stride;
        slide.restart();
    }

    // turn one page from where it's heading, so quick turns add up
    function flip(dir) {
        goto((slide.running ? Math.round(slide.to / stride) : page) + dir);
    }

    // To page 0 at once: the card was opened.
    function reset() {
        dragEnd(false);
        slide.stop();
        lifted.stop();
        wheelHeld = false;
        flick.contentX = 0;
    }

    // Show the page a tile is on.
    function reveal(id) {
        if (spots[id])
            goto(spots[id].page);
    }

    // scroll: touchpad sideways drags and settles on lift; vertical steps add up
    // to a page; a wheel notch turns one (max every 160 ms). Up/left back,
    // down/right on. Only the stronger axis acts, so one scroll moves once.
    property real wheelSum: 0
    property double wheelLast: 0
    property double wheelTurned: 0
    property bool wheelHeld: false

    function turn(event, direction) {
        if (pageCount < 2) {
            event.accepted = false;
            return;
        }
        const smooth = event.pixelDelta.x !== 0 || event.pixelDelta.y !== 0;
        const dx = smooth ? event.pixelDelta.x : event.angleDelta.x / 120 * 80;
        const dy = smooth ? event.pixelDelta.y : event.angleDelta.y / 120 * 80;
        const sideways = Math.abs(dx) > Math.abs(dy);
        if (direction !== undefined && sideways !== (direction === Qt.Horizontal))
            return;
        const d = sideways ? dx : dy;
        if (d === 0) {
            event.accepted = false;
            return;
        }
        event.accepted = true;
        const now = Date.now();
        if (smooth && sideways) {
            if (!wheelHeld) {
                slide.stop();
                wheelHeld = true;
                dragFrom = flick.contentX;
                dragSpeed = 0;
                sampleX = flick.contentX;
                sampleT = now;
            }
            const x = Math.max(0, Math.min((pageCount - 1) * stride, flick.contentX - dx));
            if (now > sampleT)
                dragSpeed = dragSpeed * 0.5 + (x - sampleX) / (now - sampleT) * 0.5;
            sampleX = x;
            sampleT = now;
            flick.contentX = x;
            lifted.restart();
            return;
        }
        // a pause: a new swipe
        if (now - wheelLast > 220) {
            wheelSum = 0;
            wheelTurned = 0;
        }
        wheelLast = now;
        wheelSum += d;
        if (Math.abs(wheelSum) >= 60 && (smooth ? wheelTurned === 0 : now - wheelTurned > 160)) {
            flip(wheelSum > 0 ? -1 : 1);
            wheelTurned = now;
            wheelSum = 0;
        }
    }

    // after a swipe: next page if dragged 15 % or flicked, nearest if further,
    // else back
    function settle(speed) {
        const from = Math.round(dragFrom / stride);
        const moved = flick.contentX - dragFrom;
        let to = Math.round(flick.contentX / stride);
        if (to === from && moved !== 0 && (Math.abs(moved) > stride * 0.15 || (Math.abs(speed) > 0.5 && Math.abs(moved) > 8)))
            to = from + (moved > 0 ? 1 : -1);
        flick.cancelFlick();
        goto(to);
    }

    // badge: remove (slot too)
    function take(id) {
        removed(id);
        QuickTiles.remove(style, id);
    }

    // The handle: the next size, and show where the tile ended up.
    function resize(id) {
        QuickTiles.cycleSize(style, id);
        Qt.callLater(() => reveal(id));
    }

    // ── Carrying ──
    // tile under this strip point (cell plus half gap), or ""
    function tileAt(sx, sy) {
        const half = gap / 2;
        for (const id in spots) {
            const s = spots[id];
            const x0 = s.page * stride + s.x * (cellW + gap), y0 = s.y * (cellH + gap);
            const x1 = x0 + s.w * cellW + (s.w - 1) * gap, y1 = y0 + s.h * cellH + (s.h - 1) * gap;
            if (sx >= x0 - half && sx <= x1 + half && sy >= y0 - half && sy <= y1 + half)
                return id;
        }
        return "";
    }

    // drop target: the tile under the pointer, or end of page on empty room;
    // dropAt = order index, -1 for none/same
    function aim() {
        let over = "", at = -1;
        const sx = pointer.x + flick.contentX, sy = pointer.y;
        if (dragging && pointer.x >= 0 && pointer.x <= width && pointer.y >= -gap && pointer.y <= height + gap) {
            const mine = spots[dragId]?.index ?? -1;
            over = tileAt(sx, sy);
            if (over === dragId) {
                // over its own place: let go and nothing changes
                over = "";
            } else if (over !== "") {
                at = spots[over].index;
            } else {
                const pg = clampPage(Math.floor(sx / stride));
                let last = -1;
                for (const id in spots)
                    if (id !== dragId && spots[id].page === pg)
                        last = Math.max(last, spots[id].index);
                if (last >= 0)
                    at = mine < last ? last : last + 1;
            }
            if (at === mine)
                at = -1;
        }
        dropId = over;
        dropAt = at;
    }

    function dragStart(slot, x, y) {
        slide.stop();
        ghostId = slot.tileId;
        ghostSize = slot.size;
        ghostW = slot.width;
        ghostH = slot.height;
        grab = Qt.point(x, y);
        pointer = slot.mapToItem(pager, x, y);
        liftedAt = pointer;
        carried = false;
        dragId = slot.tileId;
        aim();
    }

    function dragMove(slot, x, y) {
        if (!dragging)
            return;
        pointer = slot.mapToItem(pager, x, y);
        if (!carried && Math.abs(pointer.x - liftedAt.x) + Math.abs(pointer.y - liftedAt.y) > 12)
            carried = true;
        aim();
    }

    // Let go: move it (when it is over somewhere) and show its page.
    function dragEnd(drop) {
        if (!dragging)
            return;
        const id = dragId, at = dropAt;
        dragId = "";
        dropId = "";
        dropAt = -1;
        if (drop && at >= 0) {
            QuickTiles.move(style, id, at);
            Qt.callLater(() => reveal(id));
        }
    }

    onEditingChanged: if (!editing)
        dragEnd(false)

    Connections {
        target: flick

        // the strip moves under a carried tile: what is under it changes
        function onContentXChanged() {
            if (pager.dragging)
                pager.aim();
            if (flick.dragging) {
                const now = Date.now(), dt = now - pager.sampleT;
                if (pager.sampleT > 0 && dt > 0)
                    pager.dragSpeed = pager.dragSpeed * 0.5 + (flick.contentX - pager.sampleX) / dt * 0.5;
                pager.sampleX = flick.contentX;
                pager.sampleT = now;
            }
        }
    }

    // pages shrank: stay on the last
    onPageCountChanged: {
        const last = Math.max(0, (pageCount - 1) * stride);
        if (slide.running && slide.to > last)
            goto(pageCount - 1);
        else if (!slide.running && flick.contentX > last)
            flick.contentX = last;
    }

    // ids with a slot, so slots persist and move
    ListModel {
        id: shown
    }

    // true once the first layout is in: from then on tiles glide to their places
    property bool glide: false

    function sync() {
        const have = new Set();
        for (let i = shown.count - 1; i >= 0; i--) {
            const id = shown.get(i).tid;
            if (id in spots)
                have.add(id);
            else
                shown.remove(i);
        }
        for (const id in spots)
            if (!have.has(id))
                shown.append({ tid: id });
    }

    onSpotsChanged: sync()
    Component.onCompleted: {
        sync();
        Qt.callLater(() => pager.glide = true);
    }

    // ── The strip ─────────────────────────────────────────────────────────
    Flickable {
        id: flick

        width: parent.width
        height: parent.height
        contentWidth: Math.max(width, pager.pageCount * pager.stride - pager.gap)
        contentHeight: height
        clip: true
        flickableDirection: Flickable.HorizontalFlick
        boundsBehavior: Flickable.StopAtBounds
        interactive: pager.pageCount > 1 && !pager.dragging

        onDragStarted: {
            slide.stop();
            pager.dragFrom = contentX;
            pager.dragSpeed = 0;
            pager.sampleX = contentX;
            pager.sampleT = Date.now();
        }
        onDragEnded: pager.settle(Date.now() - pager.sampleT < 80 ? pager.dragSpeed : 0)
        // a movement that ended between two pages without a swipe to settle it
        onMovementEnded: {
            const near = Math.round(contentX / pager.stride);
            if (!slide.running && !pager.dragging && Math.abs(contentX - near * pager.stride) > 0.5)
                pager.goto(near);
        }

        NumberAnimation {
            id: slide

            target: flick
            property: "contentX"
            duration: Theme.slow
            easing.type: Easing.OutCubic
        }

        // no sideways scroll for a moment: settle (unless already turning)
        Timer {
            id: lifted

            interval: 130
            onTriggered: {
                pager.wheelHeld = false;
                if (!slide.running)
                    pager.settle(pager.dragSpeed);
            }
        }

        // wheel and touchpad, either axis (one handler each)
        WheelHandler {
            target: null
            orientation: Qt.Vertical
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: event => pager.turn(event, Qt.Vertical)
        }

        WheelHandler {
            target: null
            orientation: Qt.Horizontal
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: event => pager.turn(event, Qt.Horizontal)
        }

        Repeater {
            model: shown

            QuickTileSlot {
                id: slot

                required property string tid

                tileId: tid
                spot: pager.spots[tid] ?? null
                face: pager.faces[tid] ?? pager.toolFace
                editing: pager.editing
                cellW: pager.cellW
                cellH: pager.cellH
                gap: pager.gap
                stride: pager.stride
                round: pager.round
                glide: pager.glide
                lifted: pager.dragId === tid
                onRemoved: pager.take(tid)
                onResized: pager.resize(tid)
                onHeld: (x, y) => pager.dragStart(slot, x, y)
                onMoved: (x, y) => pager.dragMove(slot, x, y)
                onDropped: pager.dragEnd(true)
                onCanceled: pager.dragEnd(false)
            }
        }
    }

    // A tint at the edge the pages will turn from, while a tile is held there.
    Rectangle {
        width: pager.edgeZone
        height: parent.height
        visible: pager.edge === -1 && pager.page > 0
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: Theme.withAlpha(Theme.primary, 0.3) }
            GradientStop { position: 1; color: Theme.withAlpha(Theme.primary, 0) }
        }
    }

    Rectangle {
        x: parent.width - width
        width: pager.edgeZone
        height: parent.height
        visible: pager.edge === 1 && pager.page < pager.pageCount - 1
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: Theme.withAlpha(Theme.primary, 0) }
            GradientStop { position: 1; color: Theme.withAlpha(Theme.primary, 0.3) }
        }
    }

    // After a moment at an edge the pages turn, and again each moment after.
    Timer {
        interval: 650
        repeat: true
        running: pager.edge !== 0 && (pager.edge < 0 ? pager.page > 0 : pager.page < pager.pageCount - 1)
        onTriggered: pager.flip(pager.edge)
    }

    // ring round the drop target, above the carried copy
    Rectangle {
        readonly property var at: pager.spots[pager.dropId] ?? null
        readonly property real x0: at ? Math.round(at.page * pager.stride + at.x * (pager.cellW + pager.gap) - flick.contentX) : 0
        readonly property real y0: at ? Math.round(at.y * (pager.cellH + pager.gap)) : 0

        visible: pager.dragging && at !== null
        x: x0
        y: y0
        width: at ? Math.round(x0 + at.w * pager.cellW + (at.w - 1) * pager.gap) - x0 : 0
        height: at ? Math.round(y0 + at.h * pager.cellH + (at.h - 1) * pager.gap) - y0 : 0
        z: 11
        radius: pager.round ? Math.min(width, height) / 2 : Theme.cr(at?.size === "large" ? 24 : 20)
        color: Theme.withAlpha(Theme.primary, 0.1)
        border.width: 2
        border.color: Theme.primary
    }

    // carried copy under the pointer; the tile stays dimmed until dropped
    Item {
        id: ghost

        x: pager.pointer.x - pager.grab.x
        y: pager.pointer.y - pager.grab.y
        width: pager.ghostW
        height: pager.ghostH
        z: 10
        scale: pager.dragging ? 1.05 : 1
        opacity: pager.dragging ? 0.96 : 0
        visible: opacity > 0.01

        Behavior on scale {
            NumberAnimation { duration: Theme.fast }
        }
        Behavior on opacity {
            NumberAnimation { duration: Theme.fast }
        }

        // a base, so the tile it is over doesn't show through the glass of its own
        Rectangle {
            x: -1
            y: 3
            width: parent.width + 2
            height: parent.height
            radius: pager.round ? height / 2 : Theme.cr(pager.ghostSize === "large" ? 24 : 20)
            color: Theme.withAlpha("#000000", 0.35)
        }

        Rectangle {
            anchors.fill: parent
            radius: pager.round ? height / 2 : Theme.cr(pager.ghostSize === "large" ? 24 : 20)
            color: Theme.surfaceContainerHigh
        }

        QuickTileFace {
            anchors.fill: parent
            active: pager.ghostId !== ""
            tile: pager.faces[pager.ghostId] ?? pager.toolFace
            tileId: pager.ghostId
            size: pager.ghostSize
            live: false
        }
    }

    // A tile's place in the pager: positioned and sized by the layout, draws
    // the tile. While editing it takes the clicks: badge removes, handle resizes
    // (small, wide, large), holding lets the pager carry it.
    component QuickTileSlot: Item {
        id: slot

        required property string tileId
        // where the layout put it: { page, x, y, w, h, size }, in cells
        property var spot: null
        property Component face: null
        property bool editing: false
        // grid in px: cell, gap, page offset
        property real cellW: 0
        property real cellH: 64
        property real gap: 10
        property real stride: 0
        // follow the layout with a slide (not while the first one is going in)
        property bool glide: false
        // being carried: the place stays, dimmed
        property bool lifted: false
        // round mode: a centred circle
        property bool round: false

        readonly property string size: spot?.size ?? "wide"
        readonly property real corner: round ? height / 2 : size === "large" ? 24 : 20
        readonly property real inset: round ? Math.max(0, (cellW - cellH) / 2) : 0
        // edges rounded to whole px so rows line up
        readonly property real x0: spot ? Math.round(spot.page * stride + spot.x * (cellW + gap) + inset) : 0
        readonly property real x1: spot ? Math.round(spot.page * stride + spot.x * (cellW + gap) + spot.w * cellW + (spot.w - 1) * gap - inset) : 0
        readonly property real y0: spot ? Math.round(spot.y * (cellH + gap)) : 0
        readonly property real y1: spot ? Math.round(spot.y * (cellH + gap) + spot.h * cellH + (spot.h - 1) * gap) : 0

        // removed: faded out after the badge; resized: handle clicked
        signal removed
        signal resized
        signal held(real x, real y)
        signal moved(real x, real y)
        signal dropped
        signal canceled

        x: x0
        y: y0
        width: x1 - x0
        height: y1 - y0

        Behavior on x {
            enabled: slot.glide
            NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
        }
        Behavior on y {
            enabled: slot.glide
            NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
        }
        Behavior on width {
            enabled: slot.glide
            NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
        }
        Behavior on height {
            enabled: slot.glide
            NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
        }

        // new tiles grow in; removed ones shrink and fade first
        ParallelAnimation {
            id: enter

            NumberAnimation { target: slot; property: "scale"; from: 0.86; to: 1; duration: Theme.normal; easing.type: Easing.OutCubic }
            NumberAnimation { target: slot; property: "opacity"; from: 0; to: 1; duration: Theme.normal }
        }

        ParallelAnimation {
            id: leave

            NumberAnimation { target: slot; property: "scale"; to: 0.86; duration: Theme.fast; easing.type: Easing.InCubic }
            NumberAnimation { target: slot; property: "opacity"; to: 0; duration: Theme.fast }
            onFinished: slot.removed()
        }

        Component.onCompleted: if (glide)
            enter.start()

        QuickTileFace {
            anchors.fill: parent
            tile: slot.face
            tileId: slot.tileId
            size: slot.size
            live: !slot.editing
            opacity: slot.lifted ? 0.3 : 1
            Behavior on opacity {
                NumberAnimation { duration: Theme.fast }
            }
        }

        // While editing: an outline that says the tile can be handled.
        Rectangle {
            anchors.fill: parent
            visible: slot.editing
            radius: slot.round ? slot.corner : Theme.cr(slot.corner)
            color: "transparent"
            border.width: 1.5
            border.color: Theme.withAlpha(Theme.text, 0.16)
        }

        // press and drag carries it (no hold needed while editing); pages swipe
        // from the gaps
        MouseArea {
            property point from

            anchors.fill: parent
            enabled: slot.editing
            pressAndHoldInterval: 350
            preventStealing: slot.editing
            cursorShape: slot.lifted ? Qt.ClosedHandCursor : Qt.OpenHandCursor
            onPressed: m => from = Qt.point(m.x, m.y)
            onPressAndHold: m => {
                if (!slot.lifted)
                    slot.held(m.x, m.y);
            }
            onPositionChanged: m => {
                if (!slot.lifted && pressed && Math.abs(m.x - from.x) + Math.abs(m.y - from.y) > 6)
                    slot.held(from.x, from.y);
                if (slot.lifted)
                    slot.moved(m.x, m.y);
            }
            onReleased: {
                if (slot.lifted)
                    slot.dropped();
            }
            onCanceled: {
                if (slot.lifted)
                    slot.canceled();
            }
        }

        QuickTileKnob {
            visible: slot.editing && !slot.lifted && !leave.running
            x: 2
            y: 2
            icon: "\u{F0374}"
            fill: Theme.dark ? Theme.errorContainer : Theme.error
            ink: Theme.dark ? Theme.errorContainerContent : Theme.errorContent
            onClicked: leave.start()
        }

        // handle: bigger, large back to small (none in round mode)
        QuickTileKnob {
            visible: slot.editing && !slot.lifted && !leave.running && !slot.round
            x: slot.width - width - 2
            y: slot.height - height - 2
            icon: slot.size === "large" ? "\u{F0615}" : "\u{F0616}"
            onClicked: slot.resized()
        }
    }

    // Corner button while editing: remove badge or resize handle, ringed in
    // the card colour.
    component QuickTileKnob: Rectangle {
        id: knob

        property string icon: ""
        // light on a dark card and dark on a light one, like Android's handle
        property color fill: Theme.withAlpha(Theme.text, 0.8)
        property color ink: Theme.surfaceContainerLowest

        signal clicked

        width: 22
        height: 22
        radius: Theme.cr(width / 2)
        color: fill
        border.color: Theme.surfaceContainerLowest
        border.width: 2
        scale: hit.pressed ? 0.92 : hit.containsMouse ? 1.08 : 1
        Behavior on scale {
            NumberAnimation { duration: Theme.fast }
        }

        Icon {
            anchors.centerIn: parent
            text: knob.icon
            font.pixelSize: 12
            color: knob.ink
        }

        // a little more to hit than the disc
        MouseArea {
            id: hit
            anchors.fill: parent
            anchors.margins: -4
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: knob.clicked()
        }
    }

    // Draws a tile from Controls.qml's Component for an id, passing id, size and
    // clickable (a Component can't get these when made). Used by slots, the
    // carried copy and the add list; `icon`/`title` read back what it shows.
    component QuickTileFace: Loader {
        id: root

        // the tile to draw: a Component from Controls.qml
        property alias tile: root.sourceComponent
        property string tileId: ""
        property string size: "wide"
        property bool live: true

        readonly property string icon: item?.icon ?? ""
        readonly property string title: item?.title ?? ""

        onLoaded: {
            item.tileId = Qt.binding(() => root.tileId);
            item.size = Qt.binding(() => root.size);
            item.live = Qt.binding(() => root.live);
        }
    }

    // Page dots: the current one longer and accented, following swipes
    // (`position`: 1.4 = just past page 2). Click to pick a page. Aluminium uses it.
    component QuickTileDots: Row {
        id: dots

        property int count: 1
        property real position: 0
        // the dots away from the page in view (aluminium: its outline colour)
        property color restColor: Theme.withAlpha(Theme.text, 0.3)

        signal picked(int index)

        function mix(a, b, t) {
            return Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, a.a + (b.a - a.a) * t);
        }

        height: 16

        Repeater {
            model: dots.count

            Item {
                id: dot

                required property int index
                // 1 on its own page, falling to 0 a page away
                readonly property real near: Math.max(0, 1 - Math.abs(dots.position - index))

                width: 20 + 10 * near
                height: dots.height

                Rectangle {
                    anchors.centerIn: parent
                    width: 6 + 10 * dot.near
                    height: 6
                    radius: Theme.cr(3)
                    color: dots.mix(dots.restColor, Theme.primary, dot.near)
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: dots.picked(dot.index)
                }
            }
        }
    }
}
