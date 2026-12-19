pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Greetd

// What the login screen needs from the system: the people who can sign in,
// the sessions, signing in through greetd, the power buttons, Caps Lock and
// the machine's name. The looks only draw: LoginScreen.qml (onmeds) reads
// this, the SDDM themes in themes/ read it through ThemeBridge.qml.
Singleton {
    id: root

    // ── People: accounts with a real shell, uid 1000 and up ──
    property var users: []
    property int userIndex: 0
    // a name typed in (the SDDM themes with a user field) instead of one picked
    property string typedUser: ""
    readonly property var user: typedUser !== "" ? (users.find(u => u.name === typedUser) ?? { name: typedUser, shown: typedUser, shell: "" })
        : users.length > 0 ? users[Math.min(userIndex, users.length - 1)] : null

    FileView {
        path: "/etc/passwd"
        onLoaded: {
            const out = [];
            for (const line of text().split("\n")) {
                const f = line.split(":");
                const uid = parseInt(f[2]);
                if (f.length < 7 || !(uid >= 1000 && uid < 60000) || /(nologin|false)$/.test(f[6]))
                    continue;
                out.push({ name: f[0], shown: f[4].split(",")[0] || f[0], shell: f[6] });
            }
            root.users = out;
        }
    }

    // ── Sessions: the Wayland ones installed, plain Hyprland first ──
    property var sessions: []
    property int sessionIndex: 0
    readonly property var session: sessions.length > 0 ? sessions[Math.min(sessionIndex, sessions.length - 1)] : null

    Process {
        running: true
        command: ["sh", "-c", "for f in /usr/share/wayland-sessions/*.desktop; do n=$(grep -m1 '^Name=' \"$f\" | cut -d= -f2-); e=$(grep -m1 '^Exec=' \"$f\" | cut -d= -f2-); [ -n \"$e\" ] && printf '%s\\t%s\\n' \"$n\" \"$e\"; done"]
        stdout: StdioCollector {
            onStreamFinished: {
                const out = [];
                for (const line of text.split("\n")) {
                    const [name, exec] = line.split("\t");
                    if (!exec)
                        continue;
                    // the desktop file's field codes (%f, %U...) aren't arguments
                    const argv = exec.split(/\s+/).filter(a => a && !/^%[a-zA-Z]$/.test(a));
                    out.push({ name: name || argv[0], argv: argv });
                }
                out.sort((a, b) => (b.name === "Hyprland") - (a.name === "Hyprland"));
                root.sessions = out;
            }
        }
    }

    // ── The machine's name and Caps Lock ──
    property string hostName: ""
    FileView {
        path: "/etc/hostname"
        onLoaded: root.hostName = text().trim()
    }

    property bool capsLock: false
    property string capsPath: ""
    Process {
        running: true
        command: ["sh", "-c", "ls -d /sys/class/leds/*::capslock 2>/dev/null | head -n1"]
        stdout: StdioCollector {
            onStreamFinished: root.capsPath = text.trim() ? text.trim() + "/brightness" : ""
        }
    }
    FileView {
        id: caps
        path: root.capsPath
        printErrors: false
        onLoaded: root.capsLock = parseInt(text().trim()) > 0
    }
    Timer {
        interval: 250
        running: root.capsPath !== ""
        repeat: true
        onTriggered: caps.reload()
    }

    // ── Signing in ──
    // Under greetd it asks PAM for the password and then starts the session;
    // anywhere else (the preview) it says so and does nothing.
    readonly property bool preview: !Greetd.available
    property bool busy: false
    property string password: ""
    property bool answered: false

    signal said(string text, bool isError)
    signal failed()

    // what happens goes to the log (/tmp/auch-greeter.log under greetd)
    Component.onCompleted: console.log("greeter: greetd", Greetd.available ? "found" : "NOT found", "(GREETD_SOCK " + (Quickshell.env("GREETD_SOCK") || "unset") + ")")

    function logIn(pw) {
        if (busy || !user || !session) {
            console.log("greeter: can't sign in: user", JSON.stringify(user), "session", JSON.stringify(session));
            return;
        }
        if (preview) {
            said(Quickshell.env("AUCH_GREETER_PREVIEW") === "1" ? "Preview: signing in does nothing here" : "greetd isn't answering: see /tmp/auch-greeter.log", !(Quickshell.env("AUCH_GREETER_PREVIEW") === "1"));
            return;
        }
        console.log("greeter: signing in", user.name, "to", JSON.stringify(session.argv));
        busy = true;
        password = pw;
        answered = false;
        Greetd.createSession(user.name);
    }

    // signing in as someone by name, into the session at sessionIdx (ThemeBridge.login)
    function logInAs(name, pw, sessionIdx) {
        const i = users.findIndex(u => u.name === name);
        if (i >= 0) {
            typedUser = "";
            userIndex = i;
        } else {
            typedUser = name;
        }
        if (sessionIdx >= 0 && sessionIdx < sessions.length)
            sessionIndex = sessionIdx;
        logIn(pw);
    }

    function fail(text) {
        password = "";
        busy = false;
        Greetd.cancelSession();
        said(text, true);
        failed();
    }

    Connections {
        target: Greetd
        function onAuthMessage(message, error, responseRequired, echoResponse) {
            console.log("greeter: auth message:", message, "error", error, "response", responseRequired, "echo", echoResponse);
            if (responseRequired) {
                // the password is asked for once; a second ask is a wrong one
                if (root.answered) {
                    root.fail("Wrong password");
                    return;
                }
                root.answered = true;
                Greetd.respond(root.password);
                root.password = "";
            } else if (message) {
                root.said(message, error);
            }
        }
        function onAuthFailure(message) {
            console.log("greeter: auth failure:", message);
            root.fail("Wrong password");
        }
        function onReadyToLaunch() {
            // through your login shell, as SDDM did: its profile (PATH with
            // ~/.local/bin, the XDG folders, ZDOTDIR's env) reaches Hyprland
            // and everything started from it
            const quoted = root.session.argv.map(a => "'" + a.replace(/'/g, "'\\''") + "'").join(" ");
            const argv = [root.user.shell || "/bin/sh", "-l", "-c", "exec " + quoted];
            console.log("greeter: ready, launching", JSON.stringify(argv));
            root.said("Welcome", false);
            Greetd.launch(argv, ["XDG_SESSION_TYPE=wayland"], true);
        }
        function onError(error) {
            console.log("greeter: greetd error:", error);
            root.fail(error || "Couldn't sign in");
        }
    }

    // ── Power ──
    function power(what) {
        Quickshell.execDetached(["systemctl", what === "sleep" ? "suspend" : what === "reboot" ? "reboot" : "poweroff"]);
    }
}
