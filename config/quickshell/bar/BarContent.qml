import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.SystemTray
import qs.capture
import qs.cards
import qs.common
import qs.mixer
import qs.services
import qs.timer
import qs.widgets

// The bar: the launcher button, the workspaces and the app in front on the
// left, the tray on the right, and in the middle a cluster of buttons around
// the clock, each dropping its card:
//
//   [● recording] · tools · [tools put on the bar] · stats · [music, while playing] · [timer, while one runs] · CLOCK · notifications · to do · controls
//
// On a bar at the side (Settings → Appearance, Theme.barVertical) the same runs top
// to bottom, as icons only: the launcher, workspaces and the app in front at
// the top, the cluster in the middle, the tray at the bottom.
//
// Kept apart from the window (Bar.qml) so it can also be drawn in a plain
// window, e.g. to render it offscreen.
Item {
    id: root

    required property string monitorName
    readonly property bool vertical: Theme.barVertical

    // A thin line between the bar's groups, with line-separated groups
    // (Settings → Appearance, Theme.barLines); across the bar at its side.
    component Divider: Rectangle {
        visible: Theme.barLines
        width: Theme.barVertical ? 16 : 1
        height: Theme.barVertical ? 1 : 16
        color: Theme.withAlpha(Theme.text, 0.2)
    }

    // The tool hub's alert count (sec-picker.sh --status). Every 5 minutes:
    // it asks every tool (about 2.5 s of CPU a time). AppArmor's alerts come
    // at once anyway (services/SecurityWatch.qml), and
    // `auch-shell.sh refresh sec` asks now.
    ScriptStatus {
        id: sec
        name: "sec"
        command: [Paths.script("shell/sec-picker.sh"), "--status"]
        interval: 300
        active: !Bus.minimal
    }

    // Where the three groups lie along the bar, from its start (the tabs
    // look hangs a tab under each: Bar.qml, ConvexStrip.qml).
    readonly property real startTo: vertical ? startEnd.y + startEnd.height : startEnd.x + startEnd.width
    readonly property real middleFrom: vertical ? cluster.y : cluster.x
    readonly property real middleTo: vertical ? cluster.y + cluster.height : cluster.x + cluster.width
    readonly property real endFrom: vertical ? rightEnd.y : rightEnd.x

    // the start: left, or the top on a bar at the side
    Grid {
        id: startEnd

        anchors.left: root.vertical ? undefined : parent.left
        anchors.top: root.vertical ? parent.top : undefined
        anchors.horizontalCenter: root.vertical ? parent.horizontalCenter : undefined
        anchors.verticalCenter: root.vertical ? undefined : parent.verticalCenter
        // one column at the side, else one row (only this changes, so a switch
        // never passes through a 1 × 1 grid)
        columns: Theme.rowColumns(startEnd, root.vertical)
        horizontalItemAlignment: Grid.AlignHCenter
        verticalItemAlignment: Grid.AlignVCenter
        spacing: Theme.gap

        // The app launcher (launcher/Launcher.qml; also Super+D).
        CircleButton {
            card: "launcher"
            icon: "\uF303"
            iconColor: Theme.primary
            tooltip: "Apps"
        }

        Divider {}

        Workspaces {
            monitorName: root.monitorName
        }

        Divider {}

        ActiveApp {
            monitorName: root.monitorName
            // At most 3/4 of the room before the centre cluster; a longer
            // title ends in "…".
            maxWidth: 0.75 * (cluster.x - x - Theme.gap)
        }
    }

    // The middle: the pet at the bar's very centre (Settings → Appearance → "A
    // pet on the bar"), the island and the timers on its left, the clock and
    // the rest on its right. Without the pet, or on a bar at the side, the two
    // groups sit together, centred, as one.
    Item {
        id: cluster

        readonly property bool pinned: barPet.visible && !root.vertical
        readonly property real gap: Theme.gap

        anchors.centerIn: parent
        width: root.vertical ? Math.max(clusterLeft.width, clusterRight.width)
            : pinned ? 2 * (Math.max(clusterLeft.width, clusterRight.width) + gap) + barPet.width
            : clusterLeft.width + gap + clusterRight.width
        height: root.vertical ? clusterLeft.height + gap + clusterRight.height
            : Math.max(clusterLeft.height, clusterRight.height, pinned ? barPet.height : 0)

        Grid {
            id: clusterLeft

            x: root.vertical ? (cluster.width - width) / 2 : cluster.pinned ? barPet.x - cluster.gap - width : 0
            y: root.vertical ? 0 : (cluster.height - height) / 2
            // one column at the side, else one row (only this changes, so a
            // switch never passes through a 1 × 1 grid)
            columns: Theme.rowColumns(clusterLeft, root.vertical)
            horizontalItemAlignment: Grid.AlignHCenter
            verticalItemAlignment: Grid.AlignVCenter
            spacing: Theme.gap

            // While the screen is recorded: the time; a click stops it.
            RecordingPill {}

            // Your own items (Settings → Appearance → Your own items; services/BarItems.qml);
            // text doesn't fit a bar on the side, so only along the top or bottom.
            OwnItems {
                visible: !root.vertical && BarItems.items.length > 0
                size: 13
                pillHeight: Theme.barHeight
                fill: Theme.islandFill
            }

            // An app on the microphone, the camera or the screen (services/Privacy.qml).
            PrivacyIndicator {
                implicitHeight: Theme.barHeight
                size: 15
                fill: Theme.islandFill
                border.width: 1
                border.color: Theme.islandBorder
            }

            // Passthrough (Super+Escape): every key goes to the app, the
            // shortcuts are off. A click (or Super+Escape again) turns them back on.
            Rectangle {
                visible: Bus.submap === "passthrough"
                implicitWidth: root.vertical ? Theme.barHeight : passRow.implicitWidth + 24
                implicitHeight: Theme.barHeight
                radius: height / 2
                color: passMouse.containsMouse ? Qt.darker(Theme.tertiary, 1.1) : Theme.tertiary

                Row {
                    id: passRow
                    anchors.centerIn: parent
                    spacing: 8

                    Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "\u{F030C}"
                        font.pixelSize: 14
                        color: Theme.tertiaryContent
                    }

                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: !root.vertical
                        text: passMouse.containsMouse ? "Shortcuts back on" : "Keys to the app · Super+Esc"
                        font.pixelSize: 12
                        font.weight: Font.Bold
                        color: Theme.tertiaryContent
                    }
                }

                MouseArea {
                    id: passMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Hyprland.dispatch('hl.dsp.submap("reset")')
                }
            }

            CircleButton {
                readonly property bool critical: sec.hasClass("critical")
                readonly property bool warning: sec.hasClass("warning")

                visible: !Bus.minimal && Prefs.toolsButton
                card: "hub"
                icon: "\u{F0BC5}"
                iconColor: critical ? Theme.error : warning ? Theme.warning : Theme.text
                badge: critical || warning ? sec.count : ""
                badgeColor: critical ? Theme.error : Theme.warning
                badgeTextColor: critical ? Theme.errorContent : "#3a2f00"
                tooltip: "Tools"
            }

            // the tools put on the bar (Settings → Appearance → Tools)
            Repeater {
                model: Bus.minimal ? [] : Tools.onBar

                CircleButton {
                    required property var modelData
                    card: modelData.card ?? ""
                    icon: modelData.glyph
                    tooltip: modelData.name
                    onClicked: Tools.open(modelData)
                }
            }

            // the music pill, unless the dynamic island shows what plays
            Pills.MediaPill {
                visible: !Notifs.islandShows && (Media.present || active) && !Bus.minimal
            }

            // the dynamic island (Settings → Appearance): the weather, what plays, the
            // volume and brightness, new notifications
            DynamicIsland {}

            Pills.TimerPill {}

            Divider {}

            // the system stats, just left of the middle
            CircleButton {
                visible: !Bus.minimal
                card: "system"
                icon: "\u{F04C5}"
                // red (YouTube's) while anything on the stats card is
                iconColor: SysStats.alarm ? "#FF0000" : Theme.text
                tooltip: SysStats.alarm ? "System · something is running hot or full" : "System"
            }
        }

        // the pet (BarPet.qml), in the very middle of the bar (Settings → Appearance)
        BarPet {
            id: barPet
            visible: Prefs.barPet && !root.vertical && !Bus.minimal
            x: (cluster.width - width) / 2
            y: (cluster.height - height) / 2
        }

        Grid {
            id: clusterRight

            x: root.vertical ? (cluster.width - width) / 2 : cluster.pinned ? barPet.x + barPet.width + cluster.gap : clusterLeft.width + cluster.gap
            y: root.vertical ? clusterLeft.height + cluster.gap : (cluster.height - height) / 2
            // one column at the side, else one row (only this changes, so a
            // switch never passes through a 1 × 1 grid)
            columns: Theme.rowColumns(clusterRight, root.vertical)
            horizontalItemAlignment: Grid.AlignHCenter
            verticalItemAlignment: Grid.AlignVCenter
            spacing: Theme.gap

            // the time, right of the pet
            Pills.ClockPill {}

            Divider {}

            CircleButton {
                // Settings → Appearance → Tools: hidden while there are none, if asked
                visible: !Prefs.bellAutoHide || Notifs.count > 0 || Bus.card === "notifications"
                card: "notifications"
                icon: Notifs.dnd ? "\u{F009B}" : "\u{F009A}"
                iconColor: Notifs.dnd ? Theme.textMuted : Theme.text
                badge: Notifs.count > 0 ? String(Notifs.count) : ""
                badgeDot: !Prefs.notifCount
                tooltip: (Notifs.dnd ? "Notifications (silent)" : "Notifications") + (Notifs.count > 0 && !Prefs.notifCount ? " · " + Notifs.count : "")
                onRightClicked: Notifs.dnd = !Notifs.dnd
            }

            // The clock's card on its To Do tab; right-click to add one. The
            // badge: how many are left.
            CircleButton {
                // Settings → Appearance → Tools → Hide the to-do list on the bar
                visible: !Bus.minimal && Prefs.barTodo
                card: "todo"
                active: Bus.card === "calendar" && (Bus.cardPage === "todo" || Bus.cardPage === "todo-add")
                icon: "\u{F0756}"
                badge: Todo.open.length ? String(Todo.open.length) : ""
                tooltip: "To do · right-click to add one"
                onRightClicked: {
                    Bus.cardPage = "todo-add";
                    Bus.card = "calendar";
                }
            }

            // the controls (settings), beside the notifications
            CircleButton {
                card: "controls"
                icon: "\u{F0493}"
                tooltip: "Controls"
            }
        }
    }

    // The right end, or the bottom on a bar at the side: the tray.
    Grid {
        id: rightEnd

        anchors.right: root.vertical ? undefined : parent.right
        anchors.bottom: root.vertical ? parent.bottom : undefined
        anchors.horizontalCenter: root.vertical ? parent.horizontalCenter : undefined
        anchors.verticalCenter: root.vertical ? undefined : parent.verticalCenter
        columns: Theme.rowColumns(rightEnd, root.vertical)
        horizontalItemAlignment: Grid.AlignHCenter
        verticalItemAlignment: Grid.AlignVCenter
        spacing: Theme.gap

        // the tray (Bluetooth, Wi-Fi and the apps' icons)
        Island {
            visible: tray.count > 0 || phoneTray.visible

            // the rest of the tray, behind a chevron
            Item {
                id: trayMore

                visible: BarItems.trayHidden > 0
                width: Theme.itemHeight
                height: Theme.itemHeight

                Rectangle {
                    anchors.fill: parent
                    radius: height / 2
                    color: Bus.card === "tray" ? Theme.secondaryContainer : trayMoreArea.containsMouse ? Theme.hoverLayer : "transparent"
                }

                Icon {
                    anchors.centerIn: parent
                    text: Theme.flyoutEdge === "bottom" ? "\u{F0143}" : Theme.flyoutEdge === "left" ? "\u{F0142}" : Theme.flyoutEdge === "right" ? "\u{F0141}" : "\u{F0140}"
                    font.pixelSize: 16
                    color: Theme.textMuted
                }

                MouseArea {
                    id: trayMoreArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Bus.toggleCard("tray")
                }

                Tooltip {
                    target: trayMore
                    text: BarItems.trayHidden + " more · Ctrl+click an icon to move it on or off the bar"
                    hovered: trayMoreArea.containsMouse && Bus.card !== "tray"
                }
            }

            // a phone plugged in or paired (Settings → Appearance)
            PhoneTray {
                id: phoneTray
            }

            Repeater {
                id: tray
                model: SystemTray.items
                delegate: TrayIcon {
                    shown: BarItems.trayPinned(modelData.id)
                    tint: Prefs.trayTint ? Theme.text : "transparent"
                    onPinToggled: BarItems.trayToggle(modelData.id)
                }
            }
        }
    }

    // ── The cards ─────────────────────────────────────────────────────────
    // the tray icons kept off the bar (Ctrl+click moves one back)
    DropCard {
        anchorItem: trayMore
        name: "tray"
        cardWidth: 240

        Label {
            width: parent.width
            text: "Ctrl+click an icon to put it on the bar."
            wrapMode: Text.Wrap
            font.pixelSize: Theme.smallSize
            color: Theme.textMuted
        }

        Flow {
            width: parent.width
            spacing: 6

            Repeater {
                model: SystemTray.items
                delegate: TrayIcon {
                    shown: !BarItems.trayPinned(modelData.id)
                    tint: Prefs.trayTint ? Theme.text : "transparent"
                    onPinToggled: BarItems.trayToggle(modelData.id)
                }
            }
        }
    }

    // a window of its own too: the tools' pages have text boxes (a search, a
    // link, an address, a pairing code), and a popup's keys go to the bar
    DropPanel {
        id: hubCard

        anchorItem: cluster
        monitorName: root.monitorName
        name: "hub"
        cardWidth: 520

        Loader {
            width: parent.width
            active: hubCard.live
            sourceComponent: ToolHub {}
        }
    }

    DropCard {
        id: systemCard

        anchorItem: cluster
        name: "system"
        cardWidth: 520

        Loader {
            width: parent.width
            active: systemCard.live
            sourceComponent: SystemStats {}
        }
    }

    DropCard {
        id: mediaCard

        anchorItem: cluster
        name: "media"
        cardWidth: 460

        Loader {
            width: parent.width
            active: mediaCard.live
            sourceComponent: Music {}
        }
    }

    // a window of its own, not a popup, so its to-do list can be typed in
    DropPanel {
        id: calendarCard

        anchorItem: cluster
        monitorName: root.monitorName
        name: "calendar"
        cardWidth: (planner.item?.implicitWidth ?? 600) + 36

        // Calendar, To Do and Timer (end-4's right sidebar, as a card)
        Loader {
            id: planner

            active: calendarCard.live
            sourceComponent: Planner {}
        }
    }

    DropCard {
        id: notificationsCard

        anchorItem: cluster
        name: "notifications"
        cardWidth: 420

        Loader {
            width: parent.width
            active: notificationsCard.live
            sourceComponent: NotificationList {}
        }
    }

    DropCard {
        id: controlsCard

        anchorItem: cluster
        name: "controls"
        // wider with more cells across (Settings → Display → Quick settings),
        // so the tiles keep their size
        cardWidth: 440 + (Math.max(4, Math.min(6, Prefs.quickCols)) - 4) * 74

        Loader {
            width: parent.width
            active: controlsCard.live
            sourceComponent: Controls {}
        }
    }

    // the pet's hub: a window of its own, for its Ask box
    DropPanel {
        id: petCard

        anchorItem: barPet.visible ? barPet : cluster
        monitorName: root.monitorName
        name: "pet"
        cardWidth: 560

        Loader {
            width: parent.width
            active: petCard.live
            sourceComponent: PetPanel {}
        }
    }

    DropCard {
        id: timerCard

        anchorItem: cluster
        name: "timer"
        cardWidth: 420

        Loader {
            width: parent.width
            active: timerCard.live
            sourceComponent: TimerCard {}
        }
    }

    DropCard {
        id: mixerCard

        anchorItem: cluster
        name: "mixer"
        cardWidth: 460

        Loader {
            width: parent.width
            active: mixerCard.live
            sourceComponent: Mixer {}
        }
    }
}
