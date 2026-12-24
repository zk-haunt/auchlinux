import QtQuick
import QtMultimedia

// The player behind VideoWallpaper.qml: the file filling the screen (cropped,
// as awww crops the still), no sound, looping; it fades in on its first frame,
// so the still shows until then instead of a black screen.
Item {
    id: root

    property string path: ""
    property bool playing: true

    // each part escaped, so a # or ? in a file name is still part of the name
    readonly property url source: path === "" ? "" : "file://" + path.split("/").map(encodeURIComponent).join("/")

    function sync() {
        if (root.source == "")
            player.stop();
        else if (root.playing)
            player.play();
        else
            player.pause();
    }

    onPlayingChanged: sync()
    onSourceChanged: sync()
    Component.onCompleted: sync()

    MediaPlayer {
        id: player

        source: root.source
        loops: MediaPlayer.Infinite
        videoOutput: out
        // no audioOutput: nothing is heard
        onErrorOccurred: (error, message) => console.warn("video wallpaper:", message)
    }

    VideoOutput {
        id: out

        anchors.fill: parent
        fillMode: VideoOutput.PreserveAspectCrop
        opacity: player.mediaStatus === MediaPlayer.BufferedMedia || player.mediaStatus === MediaPlayer.EndOfMedia || player.playbackState === MediaPlayer.PausedState ? 1 : 0

        Behavior on opacity {
            NumberAnimation { duration: 300 }
        }
    }
}
