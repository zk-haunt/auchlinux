import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pam
import qs.common

// Shared by every lock screen: the typed password, the PAM check, the message.
// PAM service "login" (pam_unix + faillock); /etc/pam.d untouched.
Scope {
    id: root

    property string text: ""
    readonly property bool busy: pam.active
    // message under the field
    property string message: ""
    property bool messageIsError: false
    property bool capsLock: false
    // what the right password does: "unlock", "poweroff" or "reboot"
    property string action: "unlock"
    // tests only: another PAM service/folder
    property string pamService: "login"
    property string pamDirectory: "/etc/pam.d"

    signal unlocked
    signal failed

    function tryUnlock() {
        if (pam.active || text === "")
            return;
        message = "Checking…";
        messageIsError = false;
        if (!pam.start()) {
            message = "Couldn't start the password check";
            messageIsError = true;
        }
    }

    // sleep needs no password, but two presses within 4 s
    property bool sleepArmed: false

    function suspend() {
        if (!sleepArmed) {
            action = "unlock";
            sleepArmed = true;
            message = "Press Sleep again to sleep";
            messageIsError = false;
            disarmSleep.restart();
            return;
        }
        disarmSleep.stop();
        sleepArmed = false;
        message = "";
        Quickshell.execDetached(["systemctl", "suspend"]);
    }

    Timer {
        id: disarmSleep
        interval: 4000
        onTriggered: {
            root.sleepArmed = false;
            if (root.message === "Press Sleep again to sleep")
                root.message = "";
        }
    }

    // press again to go back to unlocking
    function choose(what) {
        disarmSleep.stop();
        sleepArmed = false;
        action = action === what ? "unlock" : what;
        message = action === "poweroff" ? "Enter your password to shut down" : action === "reboot" ? "Enter your password to restart" : "";
        messageIsError = false;
        if (action !== "unlock")
            disarmAction.restart();
    }

    // a chosen restart/power off reverts after 30 s idle, so a later unlock
    // doesn't shut down
    Timer {
        id: disarmAction
        interval: 30000
        onTriggered: {
            if (root.action === "unlock" || pam.active)
                return;
            root.action = "unlock";
            root.message = "";
            root.messageIsError = false;
        }
    }

    function reset() {
        disarmSleep.stop();
        disarmAction.stop();
        sleepArmed = false;
        action = "unlock";
        if (pam.active)
            pam.abort();
        text = "";
        message = "";
        messageIsError = false;
    }

    // typed then left: forget it
    onTextChanged: {
        if (text !== "")
            forget.restart();
        // typing keeps a chosen action
        if (action !== "unlock")
            disarmAction.restart();
        if (!pam.active && messageIsError && text !== "") {
            message = "";
            messageIsError = false;
        }
    }

    Timer {
        id: forget
        interval: 15000
        onTriggered: if (!pam.active) root.text = ""
    }

    // "Unlock the keyring too": the password goes to keyring-unlock.py on
    // stdin (never argv), then is dropped
    property string keyringPassword: ""

    Process {
        id: keyring

        command: ["python3", "-I", Paths.script("system/keyring-unlock.py")]
        stdinEnabled: true
        onStarted: {
            write(root.keyringPassword);
            root.keyringPassword = "";
            // closing stdin ends the password
            stdinEnabled = false;
        }
        onExited: {
            root.keyringPassword = "";
            stdinEnabled = true;
        }
    }

    PamContext {
        id: pam

        config: root.pamService
        configDirectory: root.pamDirectory

        onResponseRequiredChanged: {
            if (responseRequired)
                respond(root.text);
        }

        // PAM messages other than the prompt (errors, faillock notes), joined
        onPamMessage: {
            if (message && !responseRequired) {
                root.message = root.messageIsError && root.message !== "Checking…" ? root.message + " " + message : message;
                root.messageIsError = true;
            }
        }

        onCompleted: result => {
            const typed = root.text;
            root.text = "";
            if (result === PamResult.Success) {
                root.messageIsError = false;
                if (root.action === "unlock") {
                    root.message = "";
                    if (Prefs.lockKeyring && typed !== "" && !keyring.running) {
                        root.keyringPassword = typed;
                        keyring.running = true;
                    }
                    root.unlocked();
                } else {
                    // stays locked while shutting down
                    root.message = root.action === "poweroff" ? "Shutting down…" : "Restarting…";
                    Quickshell.execDetached(["systemctl", root.action]);
                }
                return;
            }
            if (!root.messageIsError || root.message === "Checking…")
                root.message = result === PamResult.MaxTries ? "Too many tries. Wait a moment" : "Wrong password";
            root.messageIsError = true;
            root.failed();
        }

        onError: error => {
            root.text = "";
            root.message = "Password check failed (" + PamError.toString(error) + ")";
            root.messageIsError = true;
            root.failed();
        }
    }
}
