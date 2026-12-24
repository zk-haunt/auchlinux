import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.common
import qs.services

// Video wallpaper (.mp4 .webm .mkv .mov): played silent and looping over
// awww's still, under widgets; paused over fullscreen, locked, in transitions.
// Qt's player (qt6-multimedia + ffmpeg), not mpvpaper. The player lives in
// VideoWallpaperView.qml so a missing qt6-multimedia only breaks that file.
Scope {
    id: root

    required property ShellScreen modelData

    LazyLoader {
        // put away while memory is short (MemoryGuard): awww's still stays
        active: Wallpapers.canPlay && Wallpapers.isVideo(Wallpapers.currentFor(root.modelData.name)) && Prefs.liveWallpaper === "" && !Bus.memoryTight

        PanelWindow {
            id: win

            screen: root.modelData
            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            mask: Region {}
            WlrLayershell.namespace: "video-wallpaper"
            WlrLayershell.layer: WlrLayer.Background
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            Loader {
                anchors.fill: parent
                // hidden while a transition draws, so it never plays over it
                opacity: Bus.wallFxRunning ? 0 : 1
                source: "VideoWallpaperView.qml"
                onLoaded: {
                    item.path = Qt.binding(() => Wallpapers.currentFor(root.modelData.name));
                    item.playing = Qt.binding(() => !Notifs.fullscreen && !Bus.locked && !Bus.wallFxRunning);
                }

                Behavior on opacity {
                    NumberAnimation { duration: 250 }
                }
            }
        }
    }
}
