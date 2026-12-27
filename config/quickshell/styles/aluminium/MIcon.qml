import QtQuick
import qs.common

// A Material Symbols Rounded icon by its name ("wifi", "battery_5_bar",
// "notifications"): the font turns the name into the glyph. `fill` 1 is the
// solid version (an active toggle, an open panel's button). Font:
// scripts/install/install-fonts.sh aluminium.
Text {
    id: root

    property string name
    property real size: 20
    property real fill: 0

    text: name
    color: Theme.text
    font.family: "Material Symbols Rounded"
    font.pixelSize: size
    font.variableAxes: ({ "FILL": fill, "wght": 400, "GRAD": 0, "opsz": Math.max(20, Math.min(48, size)) })
    horizontalAlignment: Text.AlignHCenter
    verticalAlignment: Text.AlignVCenter
    // Drawn by FreeType: Qt's own renderer speckles this variable font's
    // filled glyphs.
    renderType: Text.NativeRendering
}
