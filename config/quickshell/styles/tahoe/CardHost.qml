import QtQuick
import Quickshell
import qs.cards
import qs.common
import qs.timer

// The cards tahoe shares with onmeds, in glass panels under the menu bar
// (anything asking for one by name opens it here): the player at the right;
// tools hub, stats and timer in the middle. Calendar and notifications are the
// Notification Centre's.
Scope {
    id: root

    required property ShellScreen modelData
    property var bars: []
    readonly property int padding: 18

    MPanel {
        id: playerPanel
        modelData: root.modelData
        bars: root.bars
        name: "media"
        align: "right"
        keyboardOnDemand: true
        panelWidth: 440
        panelHeight: player.implicitHeight + 2 * root.padding

        // made while the panel is open, and two minutes after (playerPanel.live)
        Loader {
            id: player
            x: root.padding
            y: root.padding
            width: parent.width - 2 * root.padding
            active: playerPanel.live

            sourceComponent: Music {}
        }
    }

    MPanel {
        id: hubCardPanel
        modelData: root.modelData
        bars: root.bars
        name: "hub"
        align: "center"
        keyboardOnDemand: true
        panelWidth: hubCard.width + 2 * root.padding
        panelHeight: hubCard.implicitHeight + 2 * root.padding

        // made while the panel is open, and two minutes after (hubCardPanel.live)
        Loader {
            id: hubCard
            x: root.padding
            y: root.padding
            width: 520
            active: hubCardPanel.live

            sourceComponent: ToolHub {}
        }
    }

    MPanel {
        id: statsCardPanel
        modelData: root.modelData
        bars: root.bars
        name: "system"
        align: "center"
        keyboardOnDemand: true
        panelWidth: statsCard.width + 2 * root.padding
        panelHeight: statsCard.implicitHeight + 2 * root.padding

        // made while the panel is open, and two minutes after (statsCardPanel.live)
        Loader {
            id: statsCard
            x: root.padding
            y: root.padding
            width: 520
            active: statsCardPanel.live

            sourceComponent: SystemStats {}
        }
    }

    MPanel {
        id: timerCardPanel
        modelData: root.modelData
        bars: root.bars
        name: "timer"
        align: "center"
        keyboardOnDemand: true
        panelWidth: timerCard.width + 2 * root.padding
        panelHeight: timerCard.implicitHeight + 2 * root.padding

        // made while the panel is open, and two minutes after (timerCardPanel.live)
        Loader {
            id: timerCard
            x: root.padding
            y: root.padding
            width: 420
            active: timerCardPanel.live

            sourceComponent: TimerCard {}
        }
    }
}
