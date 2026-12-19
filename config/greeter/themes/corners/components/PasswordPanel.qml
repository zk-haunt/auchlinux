import QtQuick 2.12
import QtQuick.Controls 2.12
import qs

TextField {
    id: passwordField

    focus: true
    selectByMouse: true
    placeholderText: "Password"
    echoMode: TextInput.Password
    passwordCharacter: "•"
    passwordMaskDelay: 1000
    selectionColor: ThemeBridge.config.TextFieldTextColor
    
    renderType: Text.NativeRendering
    font.family: ThemeBridge.config.Font
    font.pointSize: ThemeBridge.config.GeneralFontSize
    font.bold: true
    color: ThemeBridge.config.TextFieldTextColor
    horizontalAlignment: TextInput.AlignHCenter
    
    background: Rectangle {
        id: passFieldBg

        color: ThemeBridge.config.TextFieldColor
        border.color: ThemeBridge.config.TextFieldTextColor
        border.width: 0
        radius: ThemeBridge.config.CornerRadius
    }

    states: [
        State {
            name: "focused"
            when: passwordField.activeFocus
            PropertyChanges {
                target: passFieldBg
                color: Qt.darker(ThemeBridge.config.TextFieldColor, 1.2)
                border.width: 3
            }
        },
        State {
            name: "hovered"
            when: passwordField.hovered
            PropertyChanges {
                target: passFieldBg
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
