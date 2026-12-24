// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   D   O   T                                                              │
// │   a round sticker with a glyph · a button                                │
// │                                                                          │
// │   github.com/andreumassanet/impasto                                      │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

// Ported from impasto (andreumassanet/impasto, GPL-3.0) as it is: only the
// imports changed, to desktop/sticker/kit/Theme.qml.
import QtQuick

import qs.desktop.sticker.kit

// A round sticker with one glyph on it, pressed like a button when something
// listens to `clicked`.
Cut {
    id: root

    property string glyph: ""
    property color hue: Theme.accent
    property bool live: true

    signal clicked()

    Tone { id: tone; hue: root.hue }

    shape: "circle"
    fill: tone.fill
    lean: Theme.stickerLean * 0.6

    Text {
        anchors.centerIn: parent
        text: root.glyph
        font.family: Theme.fontMono
        font.pixelSize: Math.round(root.side * 0.4)
        color: tone.deep
    }

    HoverHandler {
        enabled: root.live
        cursorShape: Qt.PointingHandCursor
    }

    TapHandler {
        enabled: root.live
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: root.clicked()
    }
}
