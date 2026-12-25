import QtQuick
import qs.common
import qs.widgets

// Pick one: a wrapping row of chips. `options`: strings or { label, value, icon }.
Flow {
    id: root

    property var options: []
    property var value

    signal picked(var value)

    // given width, so a long row wraps
    width: parent ? parent.width : implicitWidth
    spacing: 6

    Repeater {
        model: root.options

        delegate: Choice {
            required property var modelData
            readonly property var v: typeof modelData === "object" ? modelData.value : modelData

            text: typeof modelData === "object" ? modelData.label : String(modelData)
            icon: typeof modelData === "object" ? (modelData.icon ?? "") : ""
            selected: String(root.value) === String(v)
            fill: Look.accent
            fillContent: Look.accentInk
            onClicked: root.picked(v)
        }
    }
}
