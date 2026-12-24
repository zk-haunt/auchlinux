pragma Singleton
import QtQuick
import Quickshell
import qs.common as Our

// The sticker look's names (desktop/sticker/, after impasto's sticker
// widgets, andreumassanet/impasto, GPL-3.0): a die-cut edge of vinyl white,
// a fill washed towards it, words in the same hue made deep, a small lean.
// The hues are fixed pastels plus the theme's accent.
Singleton {
    readonly property color stickerPaper: "#fbf7ee"
    readonly property real stickerWash: 0.45
    readonly property real stickerDeep: 0.62
    readonly property real stickerEdge: 0.028
    readonly property real stickerLean: 5
    readonly property color island: "#141414"

    readonly property color accent: Our.Theme.primary
    readonly property color blue: "#6f9cff"
    readonly property color green: "#5fcf86"
    readonly property color yellow: "#ffc94d"
    readonly property color red: "#ff7a8a"
    readonly property color pink: "#ff9fc7"

    readonly property string fontFamily: Our.Theme.font
    readonly property string fontMono: Our.Theme.monoFont
    readonly property int fontSizeLabel: 11
    readonly property int fontSizeSmall: 12
    readonly property int fontSizeRegular: 13
    readonly property int fontSizeLarge: 18
}
