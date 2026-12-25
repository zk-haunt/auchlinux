import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.common
import qs.services
import qs.widgets

// Left sidebar (Super+A; after end-4): tabs Intelligence (AiPage) and Anime
// (BooruPage), sliding in from the left; Esc or a click outside closes.
// Ctrl+P pins (windows make room), Ctrl+O widens, Ctrl+D detaches the chat
// (AiWindow).
PanelWindow {
    id: root

    required property ShellScreen modelData

    readonly property bool here: Quickshell.screens.length === 1 || Hyprland.focusedMonitor?.name === modelData.name
    readonly property bool pinnedHere: AiChat.pinned && (Quickshell.screens.length === 1 || AiChat.pinnedScreen === modelData.name)
    readonly property bool open: Bus.card === "ai" && here || pinnedHere
    // tabs allowed by Settings > General > Policies, and the one showing
    readonly property var allowed: [Prefs.aiPolicy !== "no" ? "ai" : "", Prefs.animePolicy !== "no" ? "anime" : ""].filter(t => t)
    // tab bar: a closeted Anime tab is hidden, still reachable by Ctrl+Tab or /anime
    readonly property var shown: allowed.filter(t => t !== "anime" || Prefs.animePolicy === "yes")
    property string chosen: "ai"
    readonly property string tab: allowed.includes(chosen) ? chosen : (allowed[0] ?? "")

    function focusTab() {
        if (tab === "ai")
            aiPage.focusInput();
        else
            booruPage.focusInput();
    }

    // Ctrl+Tab: cycle
    function nextTab() {
        if (allowed.length < 2)
            return;
        chosen = allowed[(allowed.indexOf(tab) + 1) % allowed.length];
        focusTab();
    }

    // swipe or Ctrl+PgDn/PgUp: the page beside, stopping at the ends
    function stepTab(by) {
        const i = allowed.indexOf(tab) + by;
        if (i < 0 || i >= allowed.length)
            return;
        chosen = allowed[i];
        focusTab();
    }

    // page x in the strip, following a drag
    function pageX(id) {
        return 14 + (allowed.indexOf(id) - allowed.indexOf(tab)) * panel.width + (swipe.active ? swipe.activeTranslation.x : 0);
    }

    screen: modelData
    anchors {
        top: true
        bottom: true
        left: true
    }
    // frame look: joined to the frame by fillets (SidePanelSurface)
    readonly property bool framed: Theme.barFrame && Theme.barEdge === "top"
    readonly property int fillet: 18

    margins {
        top: Theme.inset("top") + (framed ? 0 : Theme.gap)
        bottom: Theme.inset("bottom") + (framed ? 0 : Theme.gap)
        left: framed ? Theme.frameWidth : Theme.inset("left") + Theme.gap
    }
    exclusionMode: pinnedHere ? ExclusionMode.Normal : ExclusionMode.Ignore
    implicitWidth: (AiChat.wide ? 760 : 470) + (framed ? fillet : 0)
    color: "transparent"
    // mapped while open or still sliding out
    visible: open || panel.x > panel.outX
    WlrLayershell.namespace: "auch-sidebar"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    onOpenChanged: if (open) focusTab()

    HyprlandFocusGrab {
        active: root.open && !root.pinnedHere
        windows: [root]
        onCleared: if (Bus.card === "ai") Bus.card = ""
    }

    Shortcut {
        sequence: "Ctrl+Tab"
        onActivated: root.nextTab()
    }

    Shortcut {
        sequence: "Ctrl+PgDown"
        onActivated: root.stepTab(1)
    }

    Shortcut {
        sequence: "Ctrl+PgUp"
        onActivated: root.stepTab(-1)
    }

    // /anime opens a closeted Anime tab
    Connections {
        target: AiChat
        function onAnimeAsked() {
            root.chosen = "anime";
            booruPage.focusInput();
        }
    }

    Shortcut {
        sequence: "Ctrl+P"
        onActivated: AiChat.togglePin(root.modelData.name)
    }

    Shortcut {
        sequence: "Ctrl+O"
        onActivated: AiChat.wide = !AiChat.wide
    }

    Shortcut {
        sequence: "Ctrl+D"
        onActivated: AiChat.toggleDetach()
    }

    SidePanelSurface {
        anchors.fill: parent
        visible: root.framed
        depth: panel.x + panel.width
        fillet: root.fillet
    }

    Rectangle {
        id: panel

        // fully off screen when closed, framed too, so the window unmaps
        readonly property real outX: -width - 20

        x: root.open ? 0 : outX
        width: parent.width - (root.framed ? root.fillet : 0)
        // the page beside the one showing is never drawn outside the panel
        clip: true
        height: parent.height
        radius: root.framed ? 0 : 28
        color: root.framed ? "transparent" : Theme.cardFill
        border.color: Theme.islandBorder
        border.width: root.framed ? 0 : 1

        // M3 emphasized curves
        Behavior on x {
            NumberAnimation {
                duration: root.open ? Theme.normal + 100 : Theme.normal
                easing.type: Easing.BezierSpline
                easing.bezierCurve: root.open ? Theme.emphasizedIn : Theme.emphasizedOut
            }
        }

        Keys.onEscapePressed: Bus.card = ""

        // detach, top left
        SideButton {
            id: detachButton

            anchors.left: parent.left
            anchors.leftMargin: 12
            y: 20
            glyph: "\u{F03CC}"
            tip: AiChat.detached ? "Back in the sidebar (Ctrl+D)" : "As a window (Ctrl+D)"
            lit: AiChat.detached
            onClicked: AiChat.toggleDetach()
        }

        // wider and pin, top right
        Row {
            id: sideButtons

            anchors.right: parent.right
            anchors.rightMargin: 12
            y: 20
            spacing: 2

            SideButton {
                glyph: AiChat.wide ? "\u{F084C}" : "\u{F084E}"
                tip: AiChat.wide ? "Narrower (Ctrl+O)" : "Wider (Ctrl+O)"
                lit: AiChat.wide
                onClicked: AiChat.wide = !AiChat.wide
            }

            SideButton {
                glyph: AiChat.pinned ? "\u{F0403}" : "\u{F0404}"
                tip: AiChat.pinned ? "Unpin (Ctrl+P)" : "Pin: stays open, windows make room (Ctrl+P)"
                lit: AiChat.pinned
                onClicked: AiChat.togglePin(root.modelData.name)
            }
        }

        // ── Intelligence | Anime ──────────────────────────────────────────
        Rectangle {
            id: tabs

            readonly property var pages: [
                { id: "ai", icon: "\u{F09D1}", label: "Intelligence" },
                { id: "anime", icon: "\u{F02F9}", label: "Anime" }
            ].filter(p => root.shown.includes(p.id))
            // room between the side buttons (centred: the wider side counts twice)
            readonly property real room: panel.width - 2 * (12 + Math.max(sideButtons.width, detachButton.width) + 8)
            // too tight: only the current tab keeps its label
            readonly property bool compact: pages.length * 130 > room
            readonly property int tabWidth: Math.min(150, Math.floor(room / Math.max(1, pages.length)))
            readonly property int iconWidth: 52
            readonly property int current: Math.max(0, pages.findIndex(p => p.id === root.tab))

            function widthOf(i) {
                if (!compact)
                    return tabWidth;
                return i === current ? Math.floor(room - (pages.length - 1) * iconWidth) : iconWidth;
            }

            function xOf(i) {
                let x = 0;
                for (let k = 0; k < i; k++)
                    x += widthOf(k);
                return x;
            }

            anchors.horizontalCenter: parent.horizontalCenter
            y: 14
            visible: pages.length > 0
            width: compact ? Math.floor(room) : pages.length * tabWidth
            height: 44
            radius: height / 2
            color: Theme.tileFill

            Rectangle {
                // none lit while a closeted Anime tab shows
                visible: tabs.pages.some(p => p.id === root.tab)
                x: tabs.xOf(tabs.current) + 4
                y: 4
                width: tabs.widthOf(tabs.current) - 8
                height: parent.height - 8
                radius: height / 2
                color: Theme.secondaryContainer
                Behavior on x {
                    NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
                }
            }

            Row {
                anchors.fill: parent

                Repeater {
                    model: tabs.pages

                    Item {
                        id: tab

                        required property var modelData
                        required property int index
                        readonly property bool current: root.tab === modelData.id

                        width: tabs.widthOf(index)
                        height: tabs.height
                        clip: true

                        Behavior on width {
                            NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
                        }

                        Row {
                            anchors.centerIn: parent
                            spacing: 8

                            Icon {
                                anchors.verticalCenter: parent.verticalCenter
                                text: tab.modelData.icon
                                font.pixelSize: 17
                                color: tab.current ? Theme.secondaryContainerContent : Theme.textMuted
                            }

                            Label {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: !tabs.compact || tab.current
                                text: tab.modelData.label
                                color: tab.current ? Theme.secondaryContainerContent : Theme.textMuted
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.chosen = tab.modelData.id;
                                root.focusTab();
                            }
                        }
                    }
                }
            }
        }

        // pages side by side (after end-4), both kept alive; a closeted Anime page
        // sits to the right
        AiPage {
            id: aiPage

            anchors.top: tabs.bottom
            anchors.topMargin: 12
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 14
            x: root.pageX("ai")
            width: parent.width - 28
            visible: root.allowed.includes("ai")
            active: root.open && root.tab === "ai"

            Behavior on x {
                enabled: !swipe.active
                NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
            }
        }

        // both tabs turned off
        Label {
            anchors.centerIn: parent
            visible: root.allowed.length === 0
            width: parent.width - 60
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            text: "The sidebar's tabs are all off: Settings → General → Policies."
            color: Theme.textMuted
        }

        BooruPage {
            id: booruPage

            anchors.top: tabs.bottom
            anchors.topMargin: 12
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 14
            x: root.pageX("anime")
            width: parent.width - 28
            visible: root.allowed.includes("anime")
            active: root.open && root.tab === "anime"

            Behavior on x {
                enabled: !swipe.active
                NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
            }
        }

        // drag sideways for the page beside (after end-4); on the pages' parent so
        // buttons keep their clicks; text selection still works
        DragHandler {
            id: swipe

            // kept while dragging (the translation resets before the drag ends)
            property real moved: 0

            target: null
            yAxis.enabled: false
            onActiveTranslationChanged: if (active) moved = activeTranslation.x
            onActiveChanged: {
                if (active)
                    return;
                if (moved < -60)
                    root.stepTab(1);
                else if (moved > 60)
                    root.stepTab(-1);
                moved = 0;
            }
        }

        // or a two-finger touchpad swipe, on a layer above the pages (not the input)
        Item {
            anchors.top: tabs.bottom
            anchors.topMargin: 12
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 150
            width: parent.width
            z: 2

            WheelHandler {
                property real sum: 0

                acceptedDevices: PointerDevice.TouchPad
                orientation: Qt.Horizontal
                onWheel: event => {
                    if (event.pixelDelta.x === 0) {
                        event.accepted = false;
                        return;
                    }
                    sum += event.pixelDelta.x;
                    if (Math.abs(sum) > 90 && !swipeRest.running) {
                        root.stepTab(sum < 0 ? 1 : -1);
                        sum = 0;
                        swipeRest.start();
                    }
                }
            }

            // one page per swipe
            Timer {
                id: swipeRest
                interval: 450
            }
        }
    }

    // small round button in the top corners: detach, wider, pin
    component SideButton: Rectangle {
        id: sideButton

        property string glyph
        property string tip
        property bool lit: false
        signal clicked

        width: 32
        height: 32
        radius: 16
        color: lit ? Theme.secondaryContainer : sideArea.containsMouse ? Theme.tileFillHigh : "transparent"

        Icon {
            anchors.centerIn: parent
            text: sideButton.glyph
            font.pixelSize: 15
            color: sideButton.lit ? Theme.secondaryContainerContent : Theme.textMuted
        }

        MouseArea {
            id: sideArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: sideButton.clicked()
        }

        Tooltip {
            target: sideButton
            text: sideButton.tip
            hovered: sideArea.containsMouse
        }
    }
}
