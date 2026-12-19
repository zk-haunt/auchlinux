import QtQuick 2.12
import QtQuick.Controls 2.12
import Qt5Compat.GraphicalEffects
import qs

Item {
    implicitHeight: powerButton.height
    implicitWidth: powerButton.width

    ListModel {
        id: powerModel

        ListElement { name: "Sleep" }
        ListElement { name: "Restart" }
        ListElement { name: "Shut\nDown" }
    }

    Button {
        id: powerButton

        height: inputHeight
        width: inputHeight
        hoverEnabled: true

        icon.source: Qt.resolvedUrl("../icons/power.svg")
        icon.height: height
        icon.width: width
        icon.color: ThemeBridge.config.PowerIconColor

        background: Rectangle {
            id: powerButtonBg
            
            color: ThemeBridge.config.PowerButtonColor
            radius: ThemeBridge.config.CornerRadius
        }

        states: [
            State {
                name: "pressed"
                when: powerButton.down
                PropertyChanges {
                    target: powerButtonBg
                    color: Qt.darker(ThemeBridge.config.PowerButtonColor, 1.2)
                }
            },
            State {
                name: "hovered"
                when: powerButton.hovered
                PropertyChanges {
                    target: powerButtonBg
                    color: Qt.darker(ThemeBridge.config.PowerButtonColor, 1.2)
                }
            },
            State {
                name: "selection"
                when: powerPopup.visible
                PropertyChanges {
                    target: powerButtonBg
                    color: Qt.darker(ThemeBridge.config.PowerButtonColor, 1.2)
                }
            }
        ]

        transitions: Transition {
            PropertyAnimation {
                properties: "color"
                duration: 150
            }
        }

        onClicked: {
            powerPopup.visible ? powerPopup.close() : powerPopup.open()
            powerButton.state = "pressed"
        }
    }

    Popup {
        id: powerPopup

        height: inputHeight * 2.2 + padding * 2
        x: powerButton.width + powerList.spacing
        y: -height + powerButton.height
        padding: 15

        background: Rectangle {
            radius: ThemeBridge.config.CornerRadius * 1.8
            color: ThemeBridge.config.PopupBgColor
        }

        contentItem: ListView {
            id: powerList
            
            implicitWidth: contentWidth
            spacing: 8
            orientation: Qt.Horizontal
            clip: true

            model: powerModel
            delegate: ItemDelegate {
                id: powerEntry

                height: inputHeight * 2.2
                width: inputHeight * 2.2
                display: AbstractButton.TextUnderIcon
               
                contentItem: Item {
                    Image {
                        id: powerIcon
                    
                        anchors.centerIn: parent
                        source: index == 0 ? Qt.resolvedUrl("../icons/sleep.svg") : (index == 1 ? Qt.resolvedUrl("../icons/restart.svg") : Qt.resolvedUrl("../icons/power.svg"))
                        sourceSize: Qt.size(powerEntry.width * 0.5, powerEntry.height * 0.5)
                    }

                    ColorOverlay {
                        id: iconOverlay

                        anchors.fill: powerIcon
                        source: powerIcon
                        color: ThemeBridge.config.PopupBgColor
                    }

                    Text {
                        id: powerText

                        anchors.centerIn: parent
                        renderType: Text.NativeRendering
                        font.family: ThemeBridge.config.Font
                        font.pointSize: ThemeBridge.config.GeneralFontSize
                        font.bold: true
                        horizontalAlignment: Text.AlignHCenter
                        color: ThemeBridge.config.PopupBgColor
                        text: name
                        opacity: 0
                    }
                }
                
                background: Rectangle {
                    id: powerEntryBg

                    color: ThemeBridge.config.PopupHighlightColor
                    radius: ThemeBridge.config.CornerRadius
                }

                states: [
                    State {
                        name: "hovered"
                        when: powerEntry.hovered
                        PropertyChanges {
                            target: powerEntryBg
                            color: Qt.darker(ThemeBridge.config.PopupHighlightColor, 1.2)
                        }
                        PropertyChanges {
                            target: iconOverlay
                            color: Qt.darker(ThemeBridge.config.PopupHighlightColor, 1.2)
                        }
                        PropertyChanges {
                            target: powerText
                            opacity: 1
                        }
                    }
                ]

                transitions: Transition {
                    PropertyAnimation {
                        properties: "color, opacity"
                        duration: 150
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        powerPopup.close()
                        index == 0 ? ThemeBridge.suspend() : (index == 1 ? ThemeBridge.reboot() : ThemeBridge.powerOff())
                    }
                }
            }
        }

        enter: Transition {
            NumberAnimation {
                property: "opacity"
                from: 0
                to: 1
                duration: 200
                easing.type: Easing.InOutQuad
            }
        }

        exit: Transition {
            NumberAnimation {
                property: "opacity"
                from: 1
                to: 0
                duration: 200
                easing.type: Easing.InOutQuad
            }
        }
    }
}
