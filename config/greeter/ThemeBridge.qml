pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// What SDDM gave its themes, for the ones in themes/ (corners, candy,
// winter), so they run nearly as they were written: `sddm` (sign in, power,
// the machine's name), `userModel`, `sessionModel`, `keyboard`, `config` (the
// theme's theme.conf) and `textConstants`. Where a theme said sddm.login,
// userModel, config.X or textConstants.X, its files here say
// ThemeBridge.login, ThemeBridge.userModel, ThemeBridge.config.X and
// ThemeBridge.text.X. Signing in is Login.qml's.
Singleton {
    id: root

    // ── sddm ──
    readonly property string hostName: Login.hostName
    readonly property bool canPowerOff: true
    readonly property bool canReboot: true
    readonly property bool canSuspend: true
    readonly property bool canHibernate: false
    readonly property bool canHybridSleep: false

    signal loginFailed()
    signal loginSucceeded()
    signal informationMessage(string message)

    function login(user, password, sessionIndex) {
        Login.logInAs(String(user), String(password), Number(sessionIndex));
    }
    function powerOff() { Login.power("poweroff"); }
    function reboot() { Login.power("reboot"); }
    function suspend() { Login.power("sleep"); }
    function hibernate() { Login.power("sleep"); }
    function hybridSleep() { Login.power("sleep"); }

    Connections {
        target: Login
        function onFailed() {
            root.loginFailed();
        }
        function onSaid(text, isError) {
            if (text === "Welcome")
                root.loginSucceeded();
            else if (!isError)
                root.informationMessage(text);
        }
    }

    // ── userModel, sessionModel ──
    // SDDM's userModel: a row per person (name, realName, icon, homeDir,
    // needsPassword) and the one to show first
    component UserList: ListModel {
        property int lastIndex: 0
        property string lastUser: ""
        property bool containsAllUsers: true
    }
    // SDDM's sessionModel: a row per session (name, file, type, comment,
    // exec) and the one to show first
    component SessionList: ListModel {
        property int lastIndex: 0
    }
    property UserList userModel: UserList {}
    property SessionList sessionModel: SessionList {}

    function fillUsers() {
        userModel.clear();
        for (const u of Login.users)
            userModel.append({ name: u.name, realName: u.shown, icon: "", homeDir: "/home/" + u.name, needsPassword: true });
        userModel.lastIndex = 0;
        userModel.lastUser = Login.users.length > 0 ? Login.users[0].name : "";
    }
    function fillSessions() {
        sessionModel.clear();
        for (const s of Login.sessions)
            sessionModel.append({ name: s.name, file: s.name, type: "wayland", comment: "", exec: s.argv.join(" ") });
        sessionModel.lastIndex = 0;
    }
    Connections {
        target: Login
        function onUsersChanged() { root.fillUsers(); }
        function onSessionsChanged() { root.fillSessions(); }
    }
    Component.onCompleted: {
        fillUsers();
        fillSessions();
    }

    // ── keyboard ──
    property QtObject keyboard: QtObject {
        readonly property bool capsLock: Login.capsLock
        property bool numLock: false
        property var layouts: []
        property int currentLayout: 0
    }

    // ── config: the theme's theme.conf, its [General] keys ──
    // Numbers come as numbers; everything else as SDDM gave it, a string
    // ("true" too, which themes compare as a string).
    property string theme: ""
    property var config: ({})
    // the theme waits for this (shell.qml), so its bindings see its settings
    // from the start
    property bool ready: false
    onThemeChanged: ready = false
    FileView {
        path: root.theme !== "" ? Quickshell.shellDir + "/themes/" + root.theme + "/theme.conf" : ""
        printErrors: false
        onLoaded: {
            const out = {};
            let section = "";
            for (const raw of text().split("\n")) {
                const line = raw.trim();
                if (line === "" || line.startsWith("#") || line.startsWith(";"))
                    continue;
                const sec = line.match(/^\[(.+)\]$/);
                if (sec) {
                    section = sec[1];
                    continue;
                }
                const eq = line.indexOf("=");
                if (eq < 0 || (section !== "General" && section !== ""))
                    continue;
                let v = line.slice(eq + 1).trim();
                if (v.length >= 2 && v.startsWith("\"") && v.endsWith("\""))
                    v = v.slice(1, -1);
                out[line.slice(0, eq).trim()] = /^-?\d+(\.\d+)?$/.test(v) ? Number(v) : v;
            }
            // SDDM's keys didn't mind case (corners says font=, reads Font)
            for (const k of Object.keys(out)) {
                const cap = k.charAt(0).toUpperCase() + k.slice(1);
                if (!(cap in out))
                    out[cap] = out[k];
            }
            root.config = out;
            root.ready = true;
        }
        onLoadFailed: {
            root.config = {};
            root.ready = true;
        }
    }

    // ── textConstants, SDDM's English ──
    readonly property var text: ({
        welcomeText: "Welcome to " + Login.hostName,
        userName: "User name",
        password: "Password",
        prompt: "Enter your user name and password",
        login: "Log in",
        loginFailed: "Login failed",
        loginSucceeded: "Login succeeded",
        capslockWarning: "Caps Lock is on",
        layout: "Layout",
        session: "Session",
        shutdown: "Shut down",
        reboot: "Reboot",
        suspend: "Suspend",
        hibernate: "Hibernate",
        hybridSleep: "Hybrid sleep"
    })
}
