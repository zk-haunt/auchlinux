pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Polkit

// The polkit agent (replaced hyprpolkitagent): admin password requests come
// here, AuthPrompt.qml draws them. One agent per session: if another got
// there first, a notification says so and that one asks.
Singleton {
    id: root

    readonly property PolkitAgent agent: polkit
    readonly property var flow: polkit.flow
    readonly property bool active: polkit.isActive && polkit.flow !== null

    PolkitAgent {
        id: polkit
        onIsRegisteredChanged: console.info("polkit agent " + (isRegistered ? "registered" : "not registered"))
    }

    // registered on start; checked a few seconds later
    Timer {
        interval: 4000
        running: true
        onTriggered: if (!polkit.isRegistered) {
            console.warn("polkit: the shell couldn't register as the agent (another one runs)");
            Quickshell.execDetached(["notify-send", "-a", "Password prompts", "-i", "dialog-password", "Another password prompt is in charge",
                "Apps asking for admin rights get another program's password window, not the shell's (another polkit agent was running first)."]);
        }
    }
}
