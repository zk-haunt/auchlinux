pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// The wallpaper subject's cut-out map (wall-fx.py) for widgets "behind the
// subject"; none for videos or unclear pictures.
Singleton {
    id: root

    property string picture: ""
    property string map: ""
    readonly property bool ready: map !== "" && picture === Wallpapers.picture
    property int tries: 0

    function ask() {
        const p = Wallpapers.picture;
        if (!p || Wallpapers.isVideo(Wallpapers.current)) {
            map = "";
            picture = p;
            return;
        }
        reader.exec([Paths.script("wallpaper/wall-fx.py"), "map", p, "--wait", "0"]);
    }

    Connections {
        target: Wallpapers
        function onPictureChanged() {
            root.tries = 0;
            root.map = "";
            root.ask();
        }
    }

    Component.onCompleted: Qt.callLater(ask)

    Process {
        id: reader
        stdout: StdioCollector {
            onStreamFinished: {
                let info = {};
                try {
                    info = JSON.parse(text.trim().split("\n").pop());
                } catch (e) {}
                root.picture = reader.command[2] ?? "";
                root.map = info.kind === "trace" && info.map ? info.map : "";
                // still cutting: ask again (a few times)
                if (!root.map && /still cutting/.test(info.why ?? "") && root.tries < 6) {
                    root.tries++;
                    again.restart();
                }
            }
        }
    }

    Timer {
        id: again
        interval: 20000
        onTriggered: root.ask()
    }
}
