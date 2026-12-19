import QtQuick 2.12
import QtQuick.Controls 2.12
import Qt5Compat.GraphicalEffects
import qs

TextField {
    id: usernameField

    height: inputHeight
    width: inputWidth
    selectByMouse: true
    echoMode: TextInput.Normal
    selectionColor: ThemeBridge.config.TextFieldTextColor

    renderType: Text.NativeRendering
    font.family: ThemeBridge.config.Font
    font.pointSize: ThemeBridge.config.GeneralFontSize
    font.bold: true
    color: ThemeBridge.config.TextFieldTextColor
    horizontalAlignment: Text.AlignHCenter

    placeholderText: "User"
    text: ThemeBridge.userModel.lastUser

    background: Rectangle {
        id: userFieldBackground

        color: ThemeBridge.config.TextFieldColor
        border.color: ThemeBridge.config.TextFieldTextColor
        border.width: 0
        radius: ThemeBridge.config.CornerRadius
    }

    states: [
        State {
            name: "focused"
            when: usernameField.activeFocus
            PropertyChanges {
                target: userFieldBackground
                color: Qt.darker(ThemeBridge.config.TextFieldColor, 1.2)
                border.width: 3
            }
        },
        State {
            name: "hovered"
            when: usernameField.hovered
            PropertyChanges {
                target: userFieldBackground
                color: Qt.darker(ThemeBridge.config.TextFieldColor, 1.2)
            }
        }
    ]

    transitions: Transition {
        PropertyAnimation {
            properties: "color, border.width"
            duration: 150
        }
    }
}

