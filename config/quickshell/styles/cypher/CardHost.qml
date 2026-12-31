import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import qs.bar
import qs.cards
import qs.common
import qs.mixer
import qs.services
import qs.timer
import "cy.js" as C
import Quickshell.Hyprland
import Quickshell.Wayland

// The cards cypher shares with onmeds, each in a cut-corner panel under the
// bar (CyPanel, below; anything asking for one by name opens it here):
// calendar at the left; messages, controls, mixer, player and tray spares at
// the right; tools hub, stats and timer in the middle. Made only while open.
Scope {
    id: root

    required property ShellScreen modelData
    property var bars: []
    readonly property int padding: 14

    // (an inline component sees none of this file's ids: the screen and the
    // bars are handed to each)
    component Host: CyPanel {
        id: host

        property Component card: null
        property int cardWidth: 400
        readonly property int padding: 14

        keyboardOnDemand: true
        panelWidth: cardWidth + 2 * padding
        panelHeight: (loader.item ? loader.item.implicitHeight : 200) + 2 * padding

        Loader {
            id: loader

            x: host.padding
            y: host.padding
            width: host.cardWidth
            active: host.open || host.visible
            sourceComponent: host.card
        }
    }

    Host {
        modelData: root.modelData
        bars: root.bars
        name: "calendar"
        align: "left"
        cardWidth: 600
        card: Component {
            Planner {}
        }
    }

    Host {
        modelData: root.modelData
        bars: root.bars
        name: "notifications"
        label: "messages"
        align: "right"
        cardWidth: 400
        card: Component {
            NotificationList {}
        }
    }

    Host {
        modelData: root.modelData
        bars: root.bars
        name: "controls"
        align: "right"
        cardWidth: 440
        card: Component {
            Controls {}
        }
    }

    Host {
        modelData: root.modelData
        bars: root.bars
        name: "mixer"
        align: "right"
        cardWidth: 460
        card: Component {
            Mixer {}
        }
    }

    Host {
        modelData: root.modelData
        bars: root.bars
        name: "media"
        label: "now playing"
        align: "right"
        cardWidth: 440
        card: Component {
            Music {}
        }
    }

    Host {
        modelData: root.modelData
        bars: root.bars
        name: "hub"
        label: "tools"
        align: "center"
        cardWidth: 520
        card: Component {
            ToolHub {}
        }
    }

    Host {
        modelData: root.modelData
        bars: root.bars
        name: "system"
        label: "diagnostics"
        align: "center"
        cardWidth: 520
        card: Component {
            SystemStats {}
        }
    }

    Host {
        modelData: root.modelData
        bars: root.bars
        name: "timer"
        align: "center"
        cardWidth: 420
        card: Component {
            TimerCard {}
        }
    }

    CyPanel {
        modelData: root.modelData
        bars: root.bars
        name: "tray"
        align: "right"
        panelWidth: 260
        panelHeight: trayBody.implicitHeight + 2 * root.padding

        Column {
            id: trayBody

            x: root.padding
            y: root.padding
            width: parent.width - 2 * root.padding
            spacing: 10

            Text {
                width: parent.width
                text: "Ctrl+click an icon to put it on the bar."
                wrapMode: Text.Wrap
                font.family: C.font
                font.pixelSize: 13
                color: C.dim
            }

            Flow {
                width: parent.width
                spacing: 6

                Repeater {
                    model: SystemTray.items.values

                    TrayIcon {
                        shown: !BarItems.trayPinned(modelData.id)
                        tint: Prefs.trayTint ? C.text : "transparent"
                        onPinToggled: BarItems.trayToggle(modelData.id)
                    }
                }
            }
        }
    }

    // A cypher panel: a cut-corner frame dropping from the bar, wiped in and out
    // (DecodeReveal), its label decoding, when its card opens on its monitor. A
    // click outside closes it (bar clicks don't, so their button toggles); Esc
    // once it has the keyboard.
    component CyPanel: PanelWindow {
        id: root

        required property ShellScreen modelData
        required property string name
        property var bars: []
        // where along the bar: "left", "center" or "right"
        property string align: "right"
        property bool keyboardOnDemand: false
        property int panelWidth: 380
        property real panelHeight: body.childrenRect.height
        // the small label along its top ("// MESSAGES")
        property string label: ""
        default property alias content: body.data

        readonly property bool onScreen: Quickshell.screens.length === 1 || Bus.cardScreen === modelData.name
        readonly property bool open: Bus.card === name && onScreen
        readonly property int pad: 8

        screen: modelData
        visible: open || reveal.busy
        anchors {
            top: true
            left: align === "left"
            right: align === "right"
        }
        margins {
            top: 6
            left: C.barMargin + 2
            right: C.barMargin + 2
        }
        exclusiveZone: 0
        implicitWidth: panelWidth + 2 * pad
        implicitHeight: panelHeight + 2 * pad + 22
        color: "transparent"
        mask: Region {
            item: frame
        }
        WlrLayershell.namespace: "auch-panel"
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.keyboardFocus: !open ? WlrKeyboardFocus.None : keyboardOnDemand ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

        onOpenChanged: if (open) keys.forceActiveFocus()

        HyprlandFocusGrab {
            active: root.open
            windows: [root].concat(root.bars.filter(b => b))
            onCleared: if (Bus.card === root.name) Bus.card = ""
        }

        DecodeReveal {
            id: reveal

            anchors.fill: parent
            shown: root.open

            Item {
                id: frame

                x: root.pad
                y: root.pad
                width: root.panelWidth
                height: root.panelHeight + 22

                CypherShape {
                    anchors.fill: parent
                    fill: C.a(C.panel, 0.97)
                    stroke: C.a(C.red, 0.8)
                    notch: 70
                }

                CipherText {
                    x: 16
                    y: 5
                    plain: "// " + (root.label || root.name).toUpperCase()
                    font.pixelSize: 9
                    font.letterSpacing: 2
                    color: C.red
                }

                FocusScope {
                    id: keys

                    x: 0
                    y: 22
                    width: parent.width
                    height: root.panelHeight
                    focus: root.open
                    Keys.onEscapePressed: {
                        if (Bus.card === root.name)
                            Bus.card = "";
                    }

                    Item {
                        id: body

                        anchors.fill: parent
                    }
                }
            }
        }
    }
}
