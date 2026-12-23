import QtQuick
import qs.common
import qs.widgets

// The Music page's import: a .m3u/.m3u8 file or a YouTube playlist link, and
// a name (empty: its own). A name in use offers Merge (adds what's missing).
Column {
    id: root

    // offer first: a clipboard link, else the newest file in Downloads
    property string source: ""
    property string message: ""
    property bool conflict: false
    property bool busy: false

    signal submit(string source, string name, string mode)
    signal cancel

    function open() {
        sourceField.text = source;
        nameField.text = "";
        sourceField.focusIn();
    }

    spacing: 5

    Label {
        width: parent.width
        text: root.message !== "" ? root.message : "A .m3u or .m3u8 file from another player, or a YouTube or YouTube Music playlist link"
        wrapMode: Text.Wrap
        maximumLineCount: 2
        elide: Text.ElideRight
        font.pixelSize: 11
        font.weight: root.message !== "" ? Font.Medium : Font.Normal
        color: root.conflict ? Theme.warning : root.message !== "" ? Theme.text : Theme.textMuted
    }

    MusicField {
        id: sourceField

        height: 32
        leadIcon: "\u{F0214}"
        placeholder: "Path of a .m3u / .m3u8 file, or a playlist link"
        onAccepted: root.submit(sourceField.text, nameField.text, "new")
        onCancelled: root.cancel()
    }

    MusicField {
        id: nameField

        height: 32
        leadIcon: "\u{F0CB8}"
        placeholder: "Name here (empty: its own name)"
        onAccepted: root.submit(sourceField.text, nameField.text, "new")
        onCancelled: root.cancel()
    }

    Row {
        spacing: 6

        BarButton {
            implicitHeight: 30
            icon: "\u{F02FA}"
            text: root.busy ? "Importing…" : "Import"
            active: true
            onClicked: root.submit(sourceField.text, nameField.text, "new")
        }

        BarButton {
            visible: root.conflict
            implicitHeight: 30
            icon: "\u{F0415}"
            text: "Merge into it"
            onClicked: root.submit(sourceField.text, nameField.text, "merge")
        }

        BarButton {
            implicitHeight: 30
            icon: "\u{F0156}"
            text: "Close"
            onClicked: root.cancel()
        }
    }
}
