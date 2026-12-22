pragma Singleton
import QtQuick
import Quickshell

// Where the shell's scripts are: hypr/scripts beside its own folder, so a
// test run from the repo uses the repo's scripts. Paths are expanded here
// because commands are argument lists, not shell strings.
Singleton {
    readonly property string home: Quickshell.env("HOME")
    readonly property string scripts: Quickshell.shellDir.replace(/\/$/, "") + "/../hypr/scripts"

    // (an absolute path stays as it is)
    function script(name) {
        return String(name).startsWith("/") ? name : scripts + "/" + name;
    }
}
