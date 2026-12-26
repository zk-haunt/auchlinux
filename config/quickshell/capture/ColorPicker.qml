import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.common
import qs.services
import qs.widgets

// Colour picker (Super+Shift+C; after lyne-dots', our own code): the screen
// frozen, a magnifier at the pointer, the colour as hex, rgb and hsl. Click
// copies hex (Shift: rgb, Ctrl: hsl); arrows move a pixel (Shift: ten), Enter
// copies, Esc closes. One window per screen; nothing is saved.
PanelWindow {
    id: root

    required property ShellScreen modelData

    readonly property bool open: Bus.card === "colorpicker"
    readonly property real ratio: Hyprland.monitorFor(modelData)?.scale ?? modelData.devicePixelRatio ?? 1
    property point at: Qt.point(width / 2, height / 2)
    property bool pointerHere: Quickshell.screens.length === 1
    property bool ready: false
    property color picked: "black"
    // the magnifier: this many pixels across, this big
    readonly property int span: 15
    readonly property int lens: 150

    readonly property string hex: "#" + [picked.r, picked.g, picked.b].map(v => Math.round(v * 255).toString(16).padStart(2, "0")).join("").toUpperCase()
    readonly property string rgb: "rgb(" + [picked.r, picked.g, picked.b].map(v => Math.round(v * 255)).join(", ") + ")"
    readonly property string hsl: {
        const r = picked.r, g = picked.g, b = picked.b;
        const max = Math.max(r, g, b), min = Math.min(r, g, b), l = (max + min) / 2;
        let h = 0, s = 0;
        if (max !== min) {
            const d = max - min;
            s = l > 0.5 ? d / (2 - max - min) : d / (max + min);
            h = max === r ? (g - b) / d + (g < b ? 6 : 0) : max === g ? (b - r) / d + 2 : (r - g) / d + 4;
            h *= 60;
        }
        return "hsl(" + Math.round(h) + ", " + Math.round(s * 100) + "%, " + Math.round(l * 100) + "%)";
    }

    function sample() {
        if (!ready)
            return;
        const ctx = canvas.getContext("2d");
        const x = Math.max(0, Math.min(canvas.width - 1, Math.floor(at.x * ratio)));
        const y = Math.max(0, Math.min(canvas.height - 1, Math.floor(at.y * ratio)));
        const d = ctx.getImageData(x, y, 1, 1).data;
        picked = Qt.rgba(d[0] / 255, d[1] / 255, d[2] / 255, 1);
    }

    function copy(text) {
        Bus.card = "";
        Quickshell.execDetached(["wl-copy", "--", text]);
        Notifs.osd("color", "\u{F0266}", "Colour copied", text, -1);
    }

    function nudge(dx, dy) {
        at = Qt.point(Math.max(0, Math.min(width - 1, at.x + dx)), Math.max(0, Math.min(height - 1, at.y + dy)));
        sample();
    }

    onAtChanged: sample()
    // each time: from the middle of the screen until the pointer moves
    onOpenChanged: if (open) at = Qt.point(Math.round(width / 2), Math.round(height / 2))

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
    WlrLayershell.namespace: "auch-colorpicker"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: open && pointerHere ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    // the still, at the screen's own pixels, drawn into a canvas to read from
    Canvas {
        id: canvas

        property url still

        width: Math.round(root.width * root.ratio)
        height: Math.round(root.height * root.ratio)
        renderTarget: Canvas.Image
        onImageLoaded: requestPaint()
        onPaint: {
            if (!canvas.isImageLoaded(still))
                return;
            const ctx = getContext("2d");
            ctx.drawImage(still, 0, 0, width, height);
            root.ready = true;
            root.sample();
        }
    }

    // made anew each time it opens, so the still is of now
    Loader {
        id: frameLoader

        anchors.fill: parent
        active: root.open
        onActiveChanged: if (!active) root.ready = false

        sourceComponent: ScreencopyView {
            captureSource: root.modelData
            live: false
            onHasContentChanged: if (hasContent)
                grabToImage(r => {
                    canvas.still = r.url;
                    canvas.loadImage(r.url);
                }, Qt.size(canvas.width, canvas.height))
        }
    }
    readonly property Item frame: frameLoader.item
    readonly property bool showing: frame?.hasContent ?? false

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.CrossCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onEntered: root.pointerHere = true
        onExited: root.pointerHere = Quickshell.screens.length === 1
        onPositionChanged: mouse => root.at = Qt.point(mouse.x, mouse.y)
        onClicked: mouse => {
            if (mouse.button === Qt.RightButton)
                Bus.card = "";
            else
                root.copy(mouse.modifiers & Qt.ShiftModifier ? root.rgb : mouse.modifiers & Qt.ControlModifier ? root.hsl : root.hex);
        }
    }

    // ── the magnifier and the readout, beside the pointer ─────────────────
    Item {
        id: loupe

        visible: root.pointerHere && root.showing
        // below right of the pointer, flipped near the edges
        x: root.at.x + 24 + width > root.width ? root.at.x - 24 - width : root.at.x + 24
        y: root.at.y + 24 + height > root.height ? root.at.y - 24 - height : root.at.y + 24
        width: root.lens
        height: root.lens + readout.height + 8

        Rectangle {
            id: glass

            width: root.lens
            height: root.lens
            radius: root.lens / 2
            color: Theme.surfaceContainerLowest
            border.width: 3
            border.color: root.picked
            clip: true
            layer.enabled: true

            ShaderEffectSource {
                anchors.fill: parent
                anchors.margins: 3
                sourceItem: root.frame
                sourceRect: Qt.rect(root.at.x - root.span / 2, root.at.y - root.span / 2, root.span, root.span)
                textureSize: Qt.size(Math.round(root.span * root.ratio), Math.round(root.span * root.ratio))
                smooth: false
                live: true
            }

            // the pixel being picked
            Rectangle {
                anchors.centerIn: parent
                width: (root.lens - 6) / root.span + 2
                height: width
                color: "transparent"
                border.width: 1
                border.color: root.picked.hslLightness > 0.5 ? "black" : "white"
            }
        }

        Rectangle {
            id: readout

            anchors.top: glass.bottom
            anchors.topMargin: 8
            anchors.horizontalCenter: glass.horizontalCenter
            width: Math.max(root.lens, info.implicitWidth + 24)
            height: info.implicitHeight + 16
            radius: 14
            color: Theme.popupFill
            border.width: 1
            border.color: Theme.islandBorder

            Row {
                id: info

                anchors.centerIn: parent
                spacing: 10

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 26
                    height: 26
                    radius: 8
                    color: root.picked
                    border.width: 1
                    border.color: Theme.islandBorder
                }

                Column {
                    spacing: 1

                    Label {
                        text: root.hex
                        font.family: Theme.monoFont
                        font.pixelSize: 14
                        font.weight: Font.Bold
                    }
                    Label {
                        text: root.rgb
                        font.family: Theme.monoFont
                        font.pixelSize: 11
                        color: Theme.textMuted
                    }
                    Label {
                        text: root.hsl
                        font.family: Theme.monoFont
                        font.pixelSize: 11
                        color: Theme.textMuted
                    }
                }
            }
        }
    }

    // a hint along the bottom
    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 28
        visible: root.pointerHere
        width: hint.implicitWidth + 28
        height: 34
        radius: 17
        color: Theme.popupFill
        border.width: 1
        border.color: Theme.islandBorder

        Label {
            id: hint
            anchors.centerIn: parent
            text: "Click copies the hex  ·  Shift: rgb  ·  Ctrl: hsl  ·  arrows move a pixel  ·  Esc closes"
            font.pixelSize: Theme.smallSize
            color: Theme.textMuted
        }
    }

    Item {
        focus: root.open
        Keys.onPressed: event => {
            const step = event.modifiers & Qt.ShiftModifier ? 10 : 1;
            if (event.key === Qt.Key_Escape)
                Bus.card = "";
            else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                root.copy(root.hex);
            else if (event.key === Qt.Key_Left)
                root.nudge(-step, 0);
            else if (event.key === Qt.Key_Right)
                root.nudge(step, 0);
            else if (event.key === Qt.Key_Up)
                root.nudge(0, -step);
            else if (event.key === Qt.Key_Down)
                root.nudge(0, step);
            else
                return;
            event.accepted = true;
        }
    }
}
