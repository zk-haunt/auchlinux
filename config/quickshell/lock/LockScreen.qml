import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.common
import qs.services

// The lock (ext-session-lock: Hyprland keeps screens covered even if the
// shell dies; with allow_session_lock_restore it relocks after a restart).
// system/lock.sh is the way in (Super+L, hypridle, power menu).
//
//   qs ipc call lock lock    lock; answers "locked" or "refused"
//   qs ipc call lock test    lock that releases after 5 s (ignored if locked)
//
// Look (LockSurface.qml) from ~/.local/state/auch/lock-style (Super+Shift+L),
// "auto" follows the desktop style; fixed when the lock starts.
// No way to unlock from outside: only the password.
Scope {
    id: root

    property bool locked: false
    // > 0: test lock, seconds left
    property int testLeft: 0

    onLockedChanged: Bus.locked = locked

    readonly property string statePath: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/auch-lock.state"
    // lock-style's value
    property string chosen: "auto"
    // look that would be used now; `style`: the one in use
    readonly property var looks: ["onmeds", "spyms", "aluminium", "tahoe", "pacman", "eclipse", "cypher", "terminal", "tvroom"]
    readonly property string wanted: {
        const w = chosen === "auto" ? (Style.info?.lock ?? "onmeds") : chosen;
        return looks.includes(w) ? w : "onmeds";
    }
    property string style: "onmeds"

    // Prefs.lockSnapshot: small screenshots taken just before locking (into
    // $XDG_RUNTIME_DIR, max 1.5 s wait), shown blurred, deleted on unlock.
    readonly property string snapPath: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/auch-lock-snapshot.png"
    property string snapshot: ""
    property bool waitingSnap: false
    property bool snapTest: false

    Process {
        id: snapper
        command: ["timeout", "1.5", "grim", "-s", "0.25", "-l", "0", root.snapPath]
        onExited: code => {
            root.snapshot = code === 0 ? root.snapPath : "";
            if (root.waitingSnap)
                root.reallyLock(root.snapTest);
        }
    }

    Timer {
        id: snapLimit
        interval: 1600
        onTriggered: if (root.waitingSnap)
            root.reallyLock(root.snapTest)
    }

    function lock(test) {
        Bus.card = "";
        if (!test) {
            testLeft = 0;   // a real lock during a test one stays locked
            stateFile.setText("locked\n");
        }
        if (locked || waitingSnap)
            return;
        if (Prefs.lockSnapshot) {
            waitingSnap = true;
            snapTest = !!test;
            snapshot = "";
            snapper.running = true;
            snapLimit.restart();
            return;
        }
        snapshot = "";
        reallyLock(test);
    }

    function reallyLock(test) {
        waitingSnap = false;
        snapLimit.stop();
        if (locked)
            return;
        style = wanted;
        ctx.reset();
        locked = true;
        // DND while locked (Prefs.lockDnd)
        if (!test && Prefs.lockDnd && !Notifs.dnd) {
            Notifs.dnd = true;
            Notifs.dndByLock = true;
        }
        if (!test)
            Hooks.fire("session_locked");
    }

    function unlock() {
        locked = false;
        if (snapshot !== "") {
            snapshot = "";
            Quickshell.execDetached(["rm", "-f", "--", root.snapPath]);
        }
        testLeft = 0;
        ctx.reset();
        stateFile.setText("");
        if (Notifs.dndByLock) {
            Notifs.dnd = false;
            Notifs.dndByLock = false;
        }
        Hooks.fire("session_unlocked");
    }

    LockContext {
        id: ctx
        onUnlocked: root.unlock()
    }

    WlSessionLock {
        id: sessionLock

        locked: root.locked

        // lock refused or lost: clear our flag too, or later locks do nothing
        onLockStateChanged: if (!locked && root.locked) {
            console.warn("lock: the compositor refused or dropped the session lock");
            root.locked = false;
            root.testLeft = 0;
        }

        WlSessionLockSurface {
            id: lockSurf

            color: "black"

            LockSurface {
                anchors.fill: parent
                context: ctx
                testLeft: root.testLeft
                style: root.style
                snapshot: root.snapshot
                snapScreen: lockSurf.screen
            }
        }
    }

    FileView {
        id: styleFile
        path: (Quickshell.env("XDG_STATE_HOME") || Paths.home + "/.local/state") + "/auch/lock-style"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const t = text().trim();
            root.chosen = root.looks.includes(t) ? t : "auto";
        }
        onLoadFailed: root.chosen = "auto"
    }

    // locked when the shell last stopped: relock (runtime dir, gone on logout)
    FileView {
        id: stateFile
        path: root.statePath
        printErrors: false
        // read at once: see Component.onCompleted
        blockLoading: true
        onLoaded: {
            if (text().trim() === "locked" && !root.locked)
                root.lock(false);
        }
    }

    // on a live reload the new lock must be locked before the old one lets go
    Component.onCompleted: if (stateFile.text().trim() === "locked") {
        style = wanted;
        locked = true;
    }

    Timer {
        interval: 1000
        repeat: true
        running: root.testLeft > 0
        onTriggered: {
            root.testLeft -= 1;
            if (root.testLeft <= 0 && root.locked)
                root.unlock();
        }
    }

    IpcHandler {
        target: "lock"

        // "locked" only if it really started; else lock.sh restarts the shell
        function lock(): string {
            root.lock(false);
            return sessionLock.locked ? "locked" : "refused";
        }

        // for scripts that must not stop the shell while locked
        function status(): string {
            return root.locked ? "locked" : "unlocked";
        }

        function test(): string {
            if (root.locked)
                return "already locked";
            root.testLeft = 5;
            root.lock(true);
            return "test lock: lets go by itself in 5 s";
        }
    }
}
