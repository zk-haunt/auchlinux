pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Login and full name. The ~/.face picture is off for now: `face` stays "";
// to bring it back, swap in the commented lines below.
Singleton {
    id: root

    readonly property string login: Quickshell.env("USER") || "you"
    property string fullName: ""
    readonly property string name: fullName || login
    readonly property string face: ""
    // property bool hasFace: false
    // readonly property string face: hasFace ? "file://" + Quickshell.env("HOME") + "/.face" : ""

    // Process {
    //     running: true
    //     command: ["test", "-s", Quickshell.env("HOME") + "/.face"]
    //     onExited: code => root.hasFace = code === 0
    // }

    Process {
        running: true
        command: ["getent", "passwd", root.login]
        stdout: StdioCollector {
            // name:x:uid:gid:Full Name,...
            onStreamFinished: root.fullName = (text.split(":")[4] ?? "").split(",")[0].trim()
        }
    }
}
