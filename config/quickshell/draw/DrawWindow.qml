import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.common
import qs.widgets

// Drawing canvas (Draw tile; Bus.card "draw"). A window, not a card popup,
// so the text tool gets the keyboard. Esc closes (or drops a text being
// typed); a click outside closes. The drawing stays while the shell runs.
// A DropWindow: placed as the bar's corners say, with Back when opened from a card.
DropWindow {
    id: root

    readonly property int padding: 18

    open: Bus.card === "draw" && onScreen
    cardView: view

    WlrLayershell.namespace: "auch-draw"

    onOpenChanged: if (open) keys.forceActiveFocus()

    HyprlandFocusGrab {
        active: root.open
        windows: [root]
        onCleared: if (Bus.card === "draw") Bus.card = ""
    }

    Rectangle {
        id: view

        property bool open: root.open
        // hanging from the strip: the frame draws the surface
        property bool bare: false

        width: Math.min(root.modelData.width - 80, 780)
        height: body.implicitHeight + root.padding * 2
        radius: Theme.box(28)
        color: bare ? "transparent" : Theme.cardFill
        border.color: bare ? "transparent" : Theme.islandBorder
        border.width: 1
        opacity: bare || open ? 1 : 0
        transform: Translate {
            y: view.bare || view.open ? 0 : -10
            Behavior on y {
                NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
            }
        }
        Behavior on opacity {
            NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
        }

        Item {
            id: keys

            anchors.fill: parent
            focus: root.open
            Keys.onEscapePressed: Bus.card = ""

            // focus back after the text tool
            Connections {
                target: draw
                function onTypingChanged() {
                    if (!draw.typing && root.open)
                        keys.forceActiveFocus();
                }
            }

            Column {
                id: body

                x: root.padding
                y: root.padding
                width: parent.width - root.padding * 2
                spacing: 8

                BackRow {
                    allowed: root.open
                }

                DrawCard {
                    id: draw
                    width: parent.width
                    canvasHeight: 460
                }
            }
        }
    }

    // the canvas: pen, highlighter, eraser, text; zoom, undo/redo, save, copy.
    // Strokes are point lists, redrawn; the eraser cuts (destination-out).
    component DrawCard: Column {
        id: root

        readonly property bool open: Bus.card === "draw"

        // { tool, color, width, points: [x0, y0, ...] } in canvas units;
        // text: { tool: "text", color, text, size, x, y }
        property var strokes: []
        property var undoStack: []
        property var redoStack: []
        property var current: null
        property int canvasHeight: 430
        readonly property int historyLength: 7
        readonly property bool typing: editing !== null

        property string tool: "pen"            // "pen", "brush", "eraser", "text"
        // text size and its spot ({ x, y } or null)
        property int textSize: 22
        readonly property var textSizes: [16, 22, 32, 48]
        property var editing: null
        readonly property string fontFamily: fontProbe.font.family
        property color ink: Theme.primary
        property color ink2: Theme.tertiary
        property real zoom: 1
        readonly property var widths: ({ pen: 3, brush: 16, eraser: 24 })
        readonly property var palette: [Theme.primary, Theme.tertiary, Theme.error, Theme.success, Theme.warning, "#ffffff"]

        // snapshot before each change, for undo
        function commit(next) {
            undoStack = undoStack.concat([strokes]).slice(-historyLength);
            redoStack = [];
            strokes = next;
            board.requestPaint();
        }

        function undo() {
            if (!undoStack.length)
                return;
            redoStack = redoStack.concat([strokes]).slice(-historyLength);
            strokes = undoStack[undoStack.length - 1];
            undoStack = undoStack.slice(0, -1);
            board.requestPaint();
        }

        function redo() {
            if (!redoStack.length)
                return;
            undoStack = undoStack.concat([strokes]).slice(-historyLength);
            strokes = redoStack[redoStack.length - 1];
            redoStack = redoStack.slice(0, -1);
            board.requestPaint();
        }

        // text: start, place, drop
        function placeText(x, y) {
            finishText();
            editing = { x: x, y: y };
            editor.text = "";
            editor.forceActiveFocus();
        }

        function finishText() {
            if (!editing)
                return;
            const t = editor.text;
            const at = editing;
            editing = null;
            editor.text = "";
            if (t.trim() !== "")
                commit(strokes.concat([{ tool: "text", color: String(ink), text: t, size: textSize, x: at.x, y: at.y }]));
        }

        function cancelText() {
            editing = null;
            editor.text = "";
        }

        onToolChanged: if (tool !== "text") finishText()
        onOpenChanged: if (!open) finishText()

        function setZoom(z) {
            zoom = Math.max(0.5, Math.min(3, Math.round(z * 4) / 4));
        }

        function stamp() {
            return Qt.formatDateTime(new Date(), "yyyy-MM-dd_HH-mm-ss");
        }

        // as a picture, without the dots
        function exportTo(path, then) {
            dots.visible = false;
            paper.grabToImage(result => {
                dots.visible = true;
                then(result.saveToFile(path));
            });
        }

        readonly property string saveDir: Prefs.drawingDir || Paths.home + "/Pictures"

        // drawn to the cache, then moved (makes missing folders)
        function save() {
            const path = saveDir + "/drawing_" + stamp() + ".png";
            const temp = Quickshell.cachePath("drawing-save.png");
            exportTo(temp, ok => {
                if (!ok) {
                    Quickshell.execDetached(["notify-send", "-a", "Draw", "Draw", "Couldn't save the drawing"]);
                    return;
                }
                Quickshell.execDetached(["sh", "-c", 'mkdir -p "${1%/*}" && mv "$2" "$1" && notify-send -a Draw Draw "Saved $3" || notify-send -a Draw Draw "Couldn\'t save the drawing"',
                    "sh", path, temp, path.replace(Paths.home, "~")]);
            });
        }

        function copy() {
            const path = Quickshell.cachePath("drawing.png");
            exportTo(path, ok => {
                if (ok)
                    Quickshell.execDetached(["sh", "-c", "wl-copy --type image/png < \"$1\"", "sh", path]);
                Quickshell.execDetached(["notify-send", "-a", "Draw", "Draw", ok ? "Copied to the clipboard" : "Couldn't copy the drawing"]);
            });
        }

        function paintStroke(ctx, s) {
            if (s.tool === "text") {
                ctx.save();
                ctx.globalCompositeOperation = "source-over";
                ctx.fillStyle = s.color;
                ctx.font = s.size + "px \"" + fontFamily + "\"";
                ctx.textBaseline = "top";
                ctx.fillText(s.text, s.x, s.y);
                ctx.restore();
                return;
            }
            const p = s.points;
            ctx.save();
            ctx.globalCompositeOperation = s.tool === "eraser" ? "destination-out" : "source-over";
            ctx.globalAlpha = s.tool === "brush" ? 0.35 : 1;
            ctx.strokeStyle = s.tool === "eraser" ? "#000000" : s.color;
            ctx.lineWidth = s.width;
            ctx.lineCap = "round";
            ctx.lineJoin = "round";
            ctx.beginPath();
            ctx.moveTo(p[0], p[1]);
            if (p.length === 2)
                ctx.lineTo(p[0] + 0.1, p[1]);      // a click: a dot
            // curve through sample midpoints
            for (let i = 2; i < p.length - 2; i += 2)
                ctx.quadraticCurveTo(p[i], p[i + 1], (p[i] + p[i + 2]) / 2, (p[i + 1] + p[i + 3]) / 2);
            if (p.length >= 4)
                ctx.lineTo(p[p.length - 2], p[p.length - 1]);
            ctx.stroke();
            ctx.restore();
        }

        spacing: 10

        // ── Top: zoom, save, copy ──
        Item {
            width: parent.width
            height: 28

            Label {
                anchors.left: parent.left
                anchors.leftMargin: 4
                anchors.verticalCenter: parent.verticalCenter
                text: "Draw"
                font.pixelSize: 14
                font.weight: Font.Bold
            }

            Row {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4

                ToolButton { glyph: "\u{F0374}"; tip: "Zoom out"; onClicked: root.setZoom(root.zoom - 0.25) }

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 46
                    horizontalAlignment: Text.AlignHCenter
                    text: Math.round(root.zoom * 100) + "%"
                    font.pixelSize: 12
                    font.weight: Font.DemiBold

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.setZoom(1)
                    }
                }

                ToolButton { glyph: "\u{F0415}"; tip: "Zoom in"; onClicked: root.setZoom(root.zoom + 0.25) }

                Item { width: 10; height: 1 }

                ToolButton { glyph: "\u{F01DA}"; tip: "Save to " + root.saveDir.replace(Paths.home, "~"); enabled: root.strokes.length > 0; onClicked: root.save() }
                ToolButton { glyph: "\u{F018F}"; tip: "Copy to the clipboard"; enabled: root.strokes.length > 0; onClicked: root.copy() }
            }
        }

        // ── Canvas ──
        Rectangle {
            id: viewport

            width: parent.width
            height: root.canvasHeight
            radius: 18
            clip: true
            color: Theme.surfaceContainerLowest
            border.width: 1
            border.color: Theme.islandBorder

            Rectangle {
                id: paper

                anchors.centerIn: parent
                width: viewport.width
                height: viewport.height
                color: Theme.surfaceContainerLowest
                scale: root.zoom

                Behavior on scale {
                    NumberAnimation { duration: Theme.fast; easing.type: Easing.OutCubic }
                }

                Canvas {
                    id: dots
                    anchors.fill: parent
                    onPaint: {
                        const ctx = getContext("2d");
                        ctx.reset();
                        ctx.fillStyle = Theme.withAlpha(Theme.text, 0.13);
                        for (let x = 12; x < width; x += 18)
                            for (let y = 12; y < height; y += 18)
                                ctx.fillRect(x, y, 1.6, 1.6);
                    }
                    onWidthChanged: requestPaint()
                    onHeightChanged: requestPaint()
                }

                Canvas {
                    id: board
                    anchors.fill: parent
                    onPaint: {
                        const ctx = getContext("2d");
                        ctx.reset();
                        for (const s of root.strokes)
                            root.paintStroke(ctx, s);
                        if (root.current)
                            root.paintStroke(ctx, root.current);
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: root.tool === "text" ? Qt.IBeamCursor : Qt.CrossCursor
                    onPressed: m => {
                        if (root.tool === "text") {
                            root.placeText(m.x, m.y);
                            return;
                        }
                        root.current = {
                            tool: root.tool,
                            color: String(m.button === Qt.RightButton ? root.ink2 : root.ink),
                            width: root.widths[root.tool],
                            points: [m.x, m.y]
                        };
                        board.requestPaint();
                    }
                    onPositionChanged: m => {
                        const p = root.current?.points;
                        if (!p)
                            return;
                        const dx = m.x - p[p.length - 2], dy = m.y - p[p.length - 1];
                        if (dx * dx + dy * dy < 2)
                            return;
                        p.push(m.x, m.y);
                        board.requestPaint();
                    }
                    onReleased: {
                        if (root.current)
                            root.commit(root.strokes.concat([root.current]));
                        root.current = null;
                    }
                    onWheel: w => {
                        if (w.modifiers & Qt.ControlModifier)
                            root.setZoom(root.zoom + (w.angleDelta.y > 0 ? 0.25 : -0.25));
                    }
                }

                // text being typed
                TextInput {
                    id: editor

                    visible: root.editing !== null
                    x: root.editing?.x ?? 0
                    y: root.editing?.y ?? 0
                    width: Math.max(implicitWidth, 40)
                    color: root.ink
                    font.family: root.fontFamily
                    font.pixelSize: root.textSize
                    selectByMouse: true
                    Keys.onReturnPressed: root.finishText()
                    Keys.onEnterPressed: root.finishText()
                    Keys.onEscapePressed: root.cancelText()   // the text, not the card

                    Rectangle {
                        z: -1
                        anchors.fill: parent
                        anchors.margins: -4
                        radius: 4
                        color: "transparent"
                        border.width: 1
                        border.color: Theme.withAlpha(root.ink, 0.6)
                    }
                }
            }

            // font only
            Label {
                id: fontProbe
                visible: false
            }

            Label {
                anchors.centerIn: parent
                visible: root.strokes.length === 0 && !root.current
                text: "Draw here. Right-drag for the second colour, or pick the text tool"
                font.pixelSize: 12
                color: Theme.withAlpha(Theme.textMuted, 0.7)
            }
        }

        // ── Bottom: history, tools, colours, clear ──
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: toolbar.implicitWidth + 12
            height: 38
            radius: 13
            color: Theme.tileFill

            Row {
                id: toolbar

                anchors.centerIn: parent
                spacing: 4

                ToolButton { glyph: "\u{F054C}"; tip: "Undo"; enabled: root.undoStack.length > 0; onClicked: root.undo() }
                ToolButton { glyph: "\u{F044E}"; tip: "Redo"; enabled: root.redoStack.length > 0; onClicked: root.redo() }

                Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 1; height: 16; color: Theme.islandBorder }

                ToolButton { glyph: "\u{F03EB}"; tip: "Pen"; on: root.tool === "pen"; onClicked: root.tool = "pen" }
                ToolButton { glyph: "\u{F0652}"; tip: "Highlighter"; on: root.tool === "brush"; onClicked: root.tool = "brush" }
                ToolButton { glyph: "\u{F01FE}"; tip: "Eraser"; on: root.tool === "eraser"; onClicked: root.tool = "eraser" }
                ToolButton { glyph: "\u{F0284}"; tip: "Text (click, type, Enter)"; on: root.tool === "text"; onClicked: root.tool = "text" }

                // text size (text tool): click for the next
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.tool === "text"
                    width: sizeLabel.implicitWidth + 14
                    height: 22
                    radius: 8
                    color: sizeArea.containsMouse ? Theme.tileFillHigh : Theme.withAlpha(Theme.text, 0.06)

                    Label {
                        id: sizeLabel
                        anchors.centerIn: parent
                        text: root.textSize + " px"
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                    }

                    MouseArea {
                        id: sizeArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            const i = root.textSizes.indexOf(root.textSize);
                            root.textSize = root.textSizes[(i + 1) % root.textSizes.length];
                        }
                    }
                }

                Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 1; height: 16; color: Theme.islandBorder }

                // first colour, swap, second colour
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 20
                    height: 20
                    radius: 10
                    color: root.ink
                    border.width: 2
                    border.color: Theme.text
                }

                ToolButton {
                    glyph: "\u{F04E1}"
                    tip: "Swap the colours"
                    onClicked: {
                        const c = root.ink;
                        root.ink = root.ink2;
                        root.ink2 = c;
                    }
                }

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 16
                    height: 16
                    radius: 8
                    color: root.ink2
                    border.width: 1
                    border.color: Theme.islandBorder
                }

                Item { width: 6; height: 1 }

                // click: first colour; right-click: second
                Repeater {
                    model: root.palette

                    Rectangle {
                        required property var modelData
                        anchors.verticalCenter: parent.verticalCenter
                        width: 13
                        height: 13
                        radius: 6.5
                        color: modelData
                        border.width: Qt.colorEqual(modelData, root.ink) ? 2 : 0
                        border.color: Theme.text

                        MouseArea {
                            anchors.fill: parent
                            anchors.margins: -3
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            cursorShape: Qt.PointingHandCursor
                            onClicked: m => {
                                if (m.button === Qt.RightButton)
                                    root.ink2 = parent.modelData;
                                else
                                    root.ink = parent.modelData;
                                if (root.tool === "eraser")
                                    root.tool = "pen";
                                // also recolours the text being typed
                            }
                        }
                    }
                }

                Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 1; height: 16; color: Theme.islandBorder }

                ToolButton { glyph: "\u{F09E7}"; tip: "Clear (undo brings it back)"; enabled: root.strokes.length > 0; onClicked: root.commit([]) }
            }
        }
    }

    component ToolButton: Rectangle {
        id: btn

        property string glyph
        property bool on: false
        property string tip: ""
        signal clicked

        width: 28
        height: 28
        radius: 9
        color: on ? Theme.primary : area.containsMouse ? Theme.tileFillHigh : "transparent"
        opacity: enabled ? 1 : 0.35

        Icon {
            anchors.centerIn: parent
            text: btn.glyph
            font.pixelSize: 14
            color: btn.on ? Theme.primaryContent : Theme.text
        }

        MouseArea {
            id: area
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: btn.clicked()
        }

        Tooltip {
            target: btn
            text: btn.tip
            hovered: area.containsMouse && btn.tip !== ""
        }
    }
}
