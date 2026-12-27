pragma Singleton
import QtQuick
import Quickshell

// One step back after a removal (after iNiR's undo toasts, our own code):
// offer() shows a toast with Undo for a few seconds; a newer one replaces
// it. Removing stays one click.
Singleton {
    id: root

    property string text: ""
    property var restore: null
    // bumped on each offer, so the toast shows again for the same text
    property int serial: 0
    // the pointer is on the toast: it waits
    property bool held: false
    readonly property bool showing: restore !== null && wait.running

    function offer(text, restoreFn) {
        root.text = text;
        root.restore = restoreFn;
        root.serial++;
        wait.restart();
    }

    function undo() {
        const fn = restore;
        restore = null;
        wait.stop();
        if (fn)
            fn();
    }

    function dismiss() {
        restore = null;
        wait.stop();
    }

    Timer {
        id: wait
        interval: 6000
        onTriggered: {
            if (root.held)
                restart();
            else
                root.restore = null;
        }
    }
}
