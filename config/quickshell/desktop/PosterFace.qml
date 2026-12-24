import QtQuick
import QtQuick.Shapes
import qs.common
import qs.services

// Poster (after an r/unixporn rice, our own code): one huge word across the
// wallpaper (text, or the wallpaper's name), in its accent; behind the
// subject by default.
//   serif, grotesk (Space Grotesk), condensed (Oxanium), outline
Item {
    id: root

    property var config
    readonly property string style: config?.style ?? "serif"
    // the word: the widget's own, else the wallpaper's name's first word
    readonly property string word: {
        const own = (config?.text ?? "").trim();
        if (own !== "")
            return own.toUpperCase();
        const n = Wallpapers.name(Wallpapers.current ?? "").replace(/[-_.]+/g, " ").trim().split(/\s+/)[0] ?? "";
        return (n || "POSTER").toUpperCase();
    }
    readonly property string family: {
        const have = Qt.fontFamilies();
        if (style === "grotesk")
            return have.includes("Space Grotesk") ? "Space Grotesk" : Theme.font;
        if (style === "condensed")
            return have.includes("Oxanium") ? "Oxanium" : Theme.font;
        return have.includes("Noto Serif Display") ? "Noto Serif Display" : have.includes("Noto Serif") ? "Noto Serif" : "serif";
    }

    // the size that fills the box: measured at 100 px, then scaled
    TextMetrics {
        id: metrics
        font.family: root.family
        font.pixelSize: 100
        font.weight: Font.Black
        font.letterSpacing: root.style === "condensed" ? 2 : -3
        text: root.word
    }

    readonly property real size: Math.max(12, Math.min(root.height * (root.style === "condensed" ? 1.05 : 0.92), 100 * root.width * 0.98 / Math.max(1, metrics.advanceWidth)))

    Text {
        id: solid
        anchors.centerIn: parent
        visible: root.style !== "outline"
        text: root.word
        font.family: root.family
        font.weight: Font.Black
        font.letterSpacing: root.style === "condensed" ? 2 : -3
        font.pixelSize: root.size
        color: Theme.primary
        renderType: Text.QtRendering
    }

    // the outline: the letters' edges drawn as a line of their own width
    Shape {
        id: outline

        readonly property real w: root.size / 100 * metrics.advanceWidth

        anchors.fill: parent
        visible: root.style === "outline"
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeColor: Theme.primary
            strokeWidth: Math.max(2, root.size / 60)
            fillColor: "transparent"
            joinStyle: ShapePath.RoundJoin

            PathText {
                x: (outline.width - outline.w) / 2
                y: (outline.height - root.size * 1.18) / 2
                text: root.word
                font.family: root.family
                font.weight: Font.Black
                font.letterSpacing: -3
                font.pixelSize: root.size
            }
        }
    }
}
