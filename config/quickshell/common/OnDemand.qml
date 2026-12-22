import QtQuick
import Quickshell

// A window made only while it's wanted (`when`, usually its card open),
// kept `keepFor` (2 min) after, then destroyed: a shown window costs about
// 15 MB even hidden, so rarely used panels cost nothing until opened. Use it
// in a Variants over Quickshell.screens:
//
//     OnDemand {
//         when: Bus.card === "calc"
//         Calculator {}
//     }
//
// The window gets the screen as modelData. It's made with the card shut and
// the card set again a moment later, so it opens with its usual animation.
Scope {
    id: root

    required property var modelData
    property bool when: false
    property int keepFor: 120000
    // off for a window wanted for something else (a toast): then an open card
    // is left alone
    property bool viaCard: true
    default property Component content

    property QtObject made: null
    readonly property bool wanted: when || hold.running

    // not a child: this Scope's default property takes the window
    property Timer hold: Timer {
        interval: root.keepFor
    }

    property bool making: false

    function sync() {
        if (making)
            return;
        if (wanted && !made && content) {
            making = true;
            const card = Bus.card;
            const viaCard = root.viaCard && when && card !== "";
            if (viaCard) {
                hold.restart();
                Bus.card = "";
            }
            made = content.createObject(root, { modelData: root.modelData });
            if (!made)
                console.warn("OnDemand: couldn't make", content.errorString());
            making = false;
            if (viaCard)
                Qt.callLater(() => {
                    if (Bus.card === "")
                        Bus.card = card;
                });
        } else if (!wanted && made) {
            made.destroy();
            made = null;
        }
    }

    // memory short: dropped as soon as it closes
    onWhenChanged: if (!when) {
        if (Bus.memoryTight)
            hold.stop();
        else
            hold.restart();
    }
    // a moment later: sync() may set Bus.card, which `when` reads
    onWantedChanged: Qt.callLater(root.sync)
    Component.onCompleted: sync()
}
