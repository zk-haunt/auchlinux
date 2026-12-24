import QtQuick
import qs.common

// Material Symbols Rounded icon by name; `fill` 1 = solid.
// Font: install-fonts.sh aluminium.
Text {
    property string name
    property real size: 24
    property real fill: 1

    text: name
    color: Theme.text
    font.family: "Material Symbols Rounded"
    font.pixelSize: size
    font.variableAxes: ({ "FILL": fill, "wght": 400, "GRAD": 0, "opsz": Math.max(20, Math.min(48, size)) })
    horizontalAlignment: Text.AlignHCenter
    verticalAlignment: Text.AlignVCenter
    // FreeType: Qt's renderer speckles this font's filled glyphs
    renderType: Text.NativeRendering
}
