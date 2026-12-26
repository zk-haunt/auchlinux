import QtQuick
import qs.common
import qs.widgets

// A one-line text box for the Phone page (address, pairing code, search, a
// file name): grey hint while empty, Enter fires `accepted`. Optional: a
// leading icon, a clear cross, Escape firing `cancelled` (`cancellable`).
Rectangle {
    id: root

    property alias text: input.text
    property string hint: ""
    property alias inputFocus: input.activeFocus
    // TextInput.Password for a key
    property alias echoMode: input.echoMode
    property string leadIcon: ""
    property bool clearable: false
    property bool cancellable: false

    signal accepted
    signal cancelled

    function forceInput() {
        input.forceActiveFocus();
    }

    // the cursor in it, everything selected (or the first `upTo` characters)
    function focusIn(upTo) {
        input.forceActiveFocus();
        if (upTo !== undefined && upTo >= 0)
            input.select(0, upTo);
        else
            input.selectAll();
    }

    implicitHeight: 32
    radius: height / 2
    color: Theme.tileFill
    border.width: 1
    border.color: input.activeFocus ? Theme.primary : "transparent"

    Icon {
        id: lead

        visible: root.leadIcon !== ""
        x: 10
        anchors.verticalCenter: parent.verticalCenter
        text: root.leadIcon
        font.pixelSize: 14
        color: Theme.textMuted
    }

    TextInput {
        id: input

        anchors.left: root.leadIcon !== "" ? lead.right : parent.left
        anchors.leftMargin: root.leadIcon !== "" ? 6 : 14
        anchors.right: clear.visible ? clear.left : parent.right
        anchors.rightMargin: clear.visible ? 2 : 14
        anchors.verticalCenter: parent.verticalCenter
        font.family: Theme.font
        font.pixelSize: 12
        color: Theme.text
        selectByMouse: true
        selectionColor: Theme.primary
        selectedTextColor: Theme.primaryContent
        clip: true
        Keys.onEscapePressed: event => {
            // not cancellable: Escape goes on to the page (it closes it)
            event.accepted = root.cancellable;
            if (root.cancellable)
                root.cancelled();
        }
        onAccepted: root.accepted()
    }

    Label {
        anchors.left: input.left
        anchors.right: input.right
        anchors.verticalCenter: parent.verticalCenter
        visible: input.text === ""
        text: root.hint
        elide: Text.ElideRight
        font.pixelSize: 12
        font.weight: Font.Normal
        color: Theme.textMuted
    }

    Item {
        id: clear

        visible: root.clearable && input.text !== ""
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        width: 26
        height: parent.height

        Icon {
            anchors.centerIn: parent
            text: "\u{F0156}"
            font.pixelSize: 13
            color: clearMouse.containsMouse ? Theme.text : Theme.textMuted
        }

        MouseArea {
            id: clearMouse

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                input.text = "";
                input.forceActiveFocus();
            }
        }
    }
}
