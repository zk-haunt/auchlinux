import QtQuick
import qs.common
import "fluent.js" as F

// A Fluent icon by name (fluent.js: "wifi_3", "speaker_2", "chevron_up"…),
// regular or filled, in the text colour unless told otherwise.
Text {
    property string name
    property bool filled: false
    property int size: 16

    text: F.glyph(name, filled)
    textFormat: Text.PlainText
    font.family: filled ? F.filledFont : F.regularFont
    font.pixelSize: size
    color: Theme.text
    horizontalAlignment: Text.AlignHCenter
    verticalAlignment: Text.AlignVCenter
}
