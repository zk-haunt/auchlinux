import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.common
import qs.services
import qs.widgets

// Keypress display (services/KeyCast.qml): recent keys as keycaps low in the
// centre, click-through; one pill per combo, repeats count up, fades after.
PanelWindow {
    id: root

    required property ShellScreen modelData
    readonly property bool here: Quickshell.screens.length === 1 || Hyprland.focusedMonitor?.name === modelData.name
    readonly property bool showing: here && KeyCast.shown.length > 0
    readonly property string superGlyph: ({ arch: "\u{F303}", tux: "\u{F31A}", windows: "\u{F05B3}", command: "\u{F0633}" })[Prefs.keySuper] ?? ""
    readonly property var symbols: ({ Shift: "⇧", Ctrl: "⌃", Alt: "⌥", AltGr: "⌥", Enter: "⏎", Space: "␣", Tab: "⇥", Backspace: "⌫", Esc: "⎋", Delete: "⌦", Left: "←", Right: "→", Up: "↑", Down: "↓" })

    function label(k) {
        return Prefs.keySymbols ? (symbols[k] ?? k) : k;
    }

    screen: modelData
    visible: showing || row.opacity > 0.01
    anchors.bottom: true
    margins.bottom: Math.round(modelData.height * 0.12)
    implicitWidth: Math.max(10, row.implicitWidth + 40)
    implicitHeight: 70
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.namespace: "auch-keycast"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: Region {}

    Row {
        id: row

        anchors.centerIn: parent
        spacing: 10
        opacity: root.showing ? 1 : 0

        Behavior on opacity {
            NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
        }

        Repeater {
            model: KeyCast.shown

            Rectangle {
                id: pill

                required property var modelData
                required property int index
                readonly property bool newest: index === KeyCast.shown.length - 1

                height: 48
                width: caps.implicitWidth + 20
                radius: Theme.box(16)
                color: Theme.withAlpha(Theme.surfaceContainerLowest, 0.88)
                border.width: 1
                border.color: newest ? Theme.withAlpha(Theme.primary, 0.6) : Theme.islandBorder
                opacity: newest ? 1 : 0.55
                scale: newest ? 1 : 0.92

                Behavior on opacity {
                    NumberAnimation { duration: Theme.fast }
                }
                Behavior on scale {
                    NumberAnimation { duration: Theme.fast; easing.type: Easing.OutCubic }
                }

                Row {
                    id: caps

                    anchors.centerIn: parent
                    spacing: 6

                    Repeater {
                        model: pill.modelData.mods.concat([pill.modelData.key])

                        Rectangle {
                            required property string modelData
                            readonly property bool logo: modelData === "Super" && root.superGlyph !== ""

                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.max(32, capText.implicitWidth + 18)
                            height: 32
                            radius: Theme.box(8)
                            color: Theme.tileFillHigh
                            border.width: 1
                            border.color: Theme.withAlpha(Theme.text, 0.3)

                            Text {
                                id: capText
                                anchors.centerIn: parent
                                text: parent.logo ? root.superGlyph : root.label(parent.modelData)
                                font.family: parent.logo ? Theme.iconFont : Theme.monoFont
                                font.pixelSize: 15
                                font.weight: Font.DemiBold
                                color: Theme.text
                            }
                        }
                    }

                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: pill.modelData.count > 1
                        text: "×" + pill.modelData.count
                        font.pixelSize: 14
                        font.weight: Font.Bold
                        color: Theme.primary
                    }
                }
            }
        }
    }
}
