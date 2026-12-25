import QtQuick
import qs.common
import qs.widgets

// Settings → Welcome: what this desktop is, and the keys worth knowing.
SettingsPage {
    id: page

    readonly property var keys: [
        { keys: "Super + /", what: "Every keybind: search one, Enter runs it" },
        { keys: "Super + D", what: "Search apps" },
        { keys: "Super + R", what: "Quick apps" },
        { keys: "Super + Return", what: "A terminal" },
        { keys: "Super + T", what: "The drop-down terminal" },
        { keys: "Super + Tab", what: "Every workspace at once" },
        { keys: "Super + B", what: "The bottom hub" },
        { keys: "Super + Z", what: "Notifications" },
        { keys: "Super + Shift + Z", what: "Quick controls" },
        { keys: "Super + V", what: "Clipboard history" },
        { keys: "Super + C", what: "Calculator" },
        { keys: "Super + .", what: "Emoji picker: the one you pick is copied" },
        { keys: "Super + Shift + W", what: "Pick a wallpaper" },
        { keys: "Super + N", what: "Night light" },
        { keys: "Super + L", what: "Lock" },
        { keys: "Super + Backspace", what: "Power: lock, suspend, shut down" },
        { keys: "Super + Shift + Q", what: "Close a window" },
        { keys: "Ctrl + Escape", what: "Hide or show the bar" },
        { keys: "Super + Shift + D", what: "Desktop widgets" },
        { keys: "Super + I", what: "Snippets: saved texts and links" },
        { keys: "Super + S", what: "These settings" }
    ]

    title: "Welcome"
    subtitle: "auchlinux: Hyprland with a Quickshell desktop, coloured by your wallpaper. These are the keys worth knowing; the bar's buttons do most of the rest."

    Section {
        title: "Keys"

        Grid {
            x: 16
            width: parent.width - 32
            columns: 2
            columnSpacing: 12
            rowSpacing: 0

            Repeater {
                model: page.keys

                delegate: Item {
                    required property var modelData

                    width: (parent.width - 12) / 2
                    height: 44

                    Rectangle {
                        id: chip
                        anchors.verticalCenter: parent.verticalCenter
                        width: keyLabel.implicitWidth + 18
                        height: 26
                        radius: Theme.r(8)
                        color: Theme.tileFillHigh

                        Label {
                            id: keyLabel
                            anchors.centerIn: parent
                            text: modelData.keys
                            font.family: Theme.monoFont
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            color: Theme.primary
                        }
                    }

                    Label {
                        anchors.left: chip.right
                        anchors.leftMargin: 10
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        text: modelData.what
                        elide: Text.ElideRight
                        font.weight: Font.Normal
                    }
                }
            }
        }
    }
}
