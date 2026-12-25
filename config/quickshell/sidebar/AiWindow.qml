import QtQuick
import Quickshell
import qs.common
import qs.services

// The AI chat as its own window (Ctrl+D; again or closing puts it back).
// Same chat (services/AiChat.qml), nothing lost.
FloatingWindow {
    id: root

    title: "Intelligence"
    visible: AiChat.detached
    implicitWidth: 620
    implicitHeight: 820
    minimumSize: Qt.size(420, 480)
    color: Theme.cardFill

    onClosed: AiChat.detached = false
    onVisibleChanged: if (visible) page.focusInput()

    AiPage {
        id: page

        anchors.fill: parent
        anchors.margins: 16
        active: root.visible
    }

    Shortcut {
        sequence: "Ctrl+D"
        onActivated: AiChat.toggleDetach()
    }
}
