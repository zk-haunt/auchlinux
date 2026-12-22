import QtQuick
import qs.common

// One Nerd Font icon, centred in its box.
Text {
    color: Theme.text
    font.family: Theme.iconFont
    font.pixelSize: Theme.iconSize
    textFormat: Text.PlainText
    horizontalAlignment: Text.AlignHCenter
    verticalAlignment: Text.AlignVCenter
    renderType: Text.NativeRendering
}
