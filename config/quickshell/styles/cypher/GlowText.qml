import QtQuick
import QtQuick.Effects
import "cy.js" as C

// Text with a soft neon glow in its own colour (the HUD's big numbers and
// headings): crisp text over a blurred copy. `glow` 0: none.
Text {
    id: t

    property real glow: 0.75

    font.family: C.font
    font.weight: Font.Bold

    // the copy the glow is made from (drawn only through the effect)
    Text {
        id: copy

        width: t.width
        height: t.height
        visible: false
        text: t.text
        font: t.font
        color: t.color
        lineHeight: t.lineHeight
        lineHeightMode: t.lineHeightMode
        horizontalAlignment: t.horizontalAlignment
        verticalAlignment: t.verticalAlignment
        elide: t.elide
    }

    MultiEffect {
        z: -1
        width: copy.width
        height: copy.height
        visible: t.glow > 0
        source: copy
        blurEnabled: true
        blur: 0.7
        blurMax: 16
        brightness: 0.15
        opacity: t.glow
    }
}
