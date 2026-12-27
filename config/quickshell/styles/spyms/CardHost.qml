import QtQuick
import Quickshell
import qs.cards
import qs.timer

// The cards spyms shares with onmeds: tools hub, system stats and timer, each
// in its own flyout over the middle of the taskbar (Bus.card "hub", "system",
// "timer"; anything asking for one by name opens it here, e.g. the taskbar's
// weather opens the hub). No text fields, so keyboard only on a click (for Esc).
Scope {
    id: root

    required property ShellScreen modelData
    // The taskbar window on this screen.
    property var taskbar: null
    // Between the panel's edge and the card, as onmeds' cards have it
    // (widgets/DropCard.qml).
    readonly property int padding: 18

    // The tools hub: a tile per tool script with its status, re-read each
    // time it opens. A click opens the tool's menu, or the shell's own card
    // for the timer, draw and capture.
    Flyout {
        id: hubCardPanel
        modelData: root.modelData
        taskbar: root.taskbar
        name: "hub"
        align: "center"
        keyboardOnDemand: true
        panelWidth: hubCard.width + 2 * root.padding
        // From the card's implicitHeight, so the panel follows it.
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

    // The system stats: CPU, GPU, heat, memory, swap and disk, the battery,
    // the power profiles, CPU boost and battery saver. CPU and the battery
    // open pages of their own, and the panel takes the page's height.
    Flyout {
        id: statsCardPanel
        modelData: root.modelData
        taskbar: root.taskbar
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

    // The timer, stopwatch and pomodoro, as tabs; each tab its own height.
    // Closing it stops none of them (TimerState.qml keeps the time).
    Flyout {
        id: timerCardPanel
        modelData: root.modelData
        taskbar: root.taskbar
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
