import QtQuick
import QtQuick.Effects

// Rounds what it's the layer effect of: `layer.effect: RoundMask { radius: 12 }`
// (a Rectangle's clip cuts square corners). `circle` for a round one.
MultiEffect {
    id: root

    property real radius: 12
    property bool circle: false

    maskEnabled: true
    maskThresholdMin: 0.5
    maskSpreadAtMin: 1
    maskSource: shape

    // The shape to keep: hidden, drawn into a texture for the mask.
    Rectangle {
        id: shape

        width: root.width
        height: root.height
        radius: root.circle ? Math.min(width, height) / 2 : root.radius
        antialiasing: true
        visible: false
        layer.enabled: true
    }
}
