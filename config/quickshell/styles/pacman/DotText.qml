import QtQuick

// Dot-matrix type, as Nothing sets its clocks and headings: Doto (OFL; the
// open stand-in for Nothing's own Ndot), its dots fully round. Font:
// scripts/install/install-fonts.sh pacman.
Text {
    property real size: 24
    property int weight: 700

    font.family: "Doto"
    font.pixelSize: size
    font.variableAxes: ({ "ROND": 100, "wght": weight })
    renderType: Text.NativeRendering
}
