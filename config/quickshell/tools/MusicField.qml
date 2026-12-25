import QtQuick
import qs.common
import qs.widgets

// A one-line text field of the Music page with a button at its end: Enter or
// the button says `accepted`, Escape says `cancelled`.
Rectangle {
    id: root

    property alias text: input.text
    property string placeholder: ""
    property string buttonIcon: ""
    property string buttonText: ""
    property string leadIcon: ""
    property bool busy: false

    signal accepted(string text)
    signal cancelled

    function focusIn() {
        input.forceActiveFocus();
        input.selectAll();
    }

    width: parent ? parent.width : 0
    height: 38
    radius: 16
    color: Theme.tileFillHigh
    border.width: input.activeFocus ? 1 : 0
    border.color: Theme.primary

    Icon {
        id: lead

        visible: root.leadIcon !== ""
        x: 14
        anchors.verticalCenter: parent.verticalCenter
        text: root.leadIcon
        font.pixelSize: 16
        color: Theme.textMuted
    }

    TextInput {
        id: input

        anchors.left: root.leadIcon !== "" ? lead.right : parent.left
        anchors.leftMargin: root.leadIcon !== "" ? 10 : 14
        anchors.right: go.left
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        font.family: Theme.font
        font.pixelSize: 13
        color: Theme.text
        clip: true
        selectByMouse: true
        Keys.onReturnPressed: root.accepted(text)
        Keys.onEnterPressed: root.accepted(text)
        Keys.onEscapePressed: root.cancelled()
    }

    Label {
        anchors.left: input.left
        anchors.right: input.right
        anchors.verticalCenter: parent.verticalCenter
        visible: input.text === ""
        text: root.placeholder
        elide: Text.ElideRight
        font.weight: Font.Normal
        color: Theme.textMuted
    }

    BarButton {
        id: go

        anchors.right: parent.right
        anchors.rightMargin: 5
        anchors.verticalCenter: parent.verticalCenter
        implicitHeight: 28
        icon: root.buttonIcon
        text: root.busy ? "Working…" : root.buttonText
        onClicked: root.accepted(input.text)
    }
}
