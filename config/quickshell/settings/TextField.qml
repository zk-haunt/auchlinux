import QtQuick
import qs.common
import qs.widgets

// A text setting (city, folder, font): Enter or leaving says `edited`.
// `saveButton` adds Save (fires even unchanged, to refetch), then "Saved".
Rectangle {
    id: root

    property string text
    property string placeholder
    property bool mono: false
    // a password or key: dots while typed
    property bool secret: false
    property bool saveButton: false

    signal edited(string text)

    // empty it (a field that adds an item each time)
    function clear() {
        input.text = "";
    }

    width: parent ? parent.width : 300
    height: 38
    radius: Theme.r(12)
    color: input.activeFocus ? Theme.tileFillHigh : Theme.tileFill
    border.width: input.activeFocus ? 1 : 0
    border.color: Theme.primary

    TextInput {
        id: input

        anchors.fill: parent
        anchors.leftMargin: 14
        anchors.rightMargin: root.saveButton ? save.width + 10 : 14
        verticalAlignment: TextInput.AlignVCenter
        text: root.text
        echoMode: root.secret ? TextInput.Password : TextInput.Normal
        font.family: root.mono ? Theme.monoFont : Theme.font
        font.pixelSize: 13
        color: Theme.text
        selectByMouse: true
        clip: true
        onEditingFinished: if (text !== root.text) root.edited(text.trim())
        // a long one shows its start while not being edited
        onActiveFocusChanged: if (!activeFocus) cursorPosition = 0
        onTextChanged: if (!activeFocus) cursorPosition = 0

        Label {
            anchors.verticalCenter: parent.verticalCenter
            visible: !input.text
            text: root.placeholder
            font.weight: Font.Normal
            color: Theme.textMuted
        }

        Keys.onReturnPressed: event => {
            if (root.saveButton) {
                root.edited(input.text.trim());
                saved.restart();
            }
            event.accepted = false;
        }
    }

    Timer {
        id: saved
        interval: 1600
    }

    Rectangle {
        id: save

        visible: root.saveButton
        anchors.right: parent.right
        anchors.rightMargin: 4
        anchors.verticalCenter: parent.verticalCenter
        width: saveLabel.implicitWidth + 24
        height: parent.height - 8
        radius: Theme.r(9)
        color: saved.running ? Theme.withAlpha(Theme.primary, 0.18) : saveArea.containsMouse ? Theme.primary : Theme.withAlpha(Theme.primary, 0.85)

        Label {
            id: saveLabel
            anchors.centerIn: parent
            text: saved.running ? "Saved" : "Save"
            font.pixelSize: 12
            font.weight: Font.DemiBold
            color: saved.running ? Theme.primary : Theme.primaryContent
        }

        MouseArea {
            id: saveArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                root.edited(input.text.trim());
                saved.restart();
                input.focus = false;
            }
        }
    }
}
