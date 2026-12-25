import QtQuick
import qs.common
import qs.widgets

// "HH:mm" (24 h): Enter, Tab or leaving keeps a valid time, else reverts.
Rectangle {
    id: root

    property string time: "00:00"

    signal edited(string time)

    width: 72
    height: 32
    radius: Theme.r(10)
    color: input.activeFocus ? Theme.tileFillHigh : Theme.tileFill
    border.width: input.activeFocus ? 1 : 0
    border.color: Look.accent

    TextInput {
        id: input

        anchors.centerIn: parent
        text: root.time
        inputMask: "99:99"
        validator: RegularExpressionValidator {
            regularExpression: /^([01]\d|2[0-3]):[0-5]\d$/
        }
        font.family: Theme.monoFont
        font.pixelSize: 14
        font.weight: Font.DemiBold
        color: Theme.text
        selectByMouse: true
        onEditingFinished: {
            if (acceptableInput && text !== root.time)
                root.edited(text);
            else
                text = Qt.binding(() => root.time);
        }
    }
}
