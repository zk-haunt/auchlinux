import QtQuick
import qs.common
import "phosphor.js" as P

// A Phosphor icon by its name (phosphor.js: "wifi_high", "bell"): outlined,
// or solid with `fill`. The tahoe and pacman styles' icons.
Text {
    property string name
    property real size: 16
    property bool fill: false

    text: P.icons[name] ?? ""
    color: Theme.text
    font.family: fill ? "Phosphor-Fill" : "Phosphor"
    font.pixelSize: size
    horizontalAlignment: Text.AlignHCenter
    verticalAlignment: Text.AlignVCenter
    renderType: Text.NativeRendering
}
