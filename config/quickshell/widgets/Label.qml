import QtQuick
import qs.common

// Text in the UI font (Inter), sized and coloured for the bar.
Text {
    color: Theme.text
    font.family: Theme.font
    font.pixelSize: Theme.textSize
    font.weight: Theme.weight
    // Figures of equal width, so a clock or a percentage doesn't jitter.
    font.features: ({ "tnum": 1 })
    textFormat: Text.PlainText
    verticalAlignment: Text.AlignVCenter
    renderType: Text.NativeRendering
}
