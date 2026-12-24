import QtQuick
import Quickshell
import qs.common
import qs.services
import qs.widgets

// The lyrics widget: the song playing in any player (services/Lyrics.qml),
// the line before, the one being sung word by word (karaoke), and the next.
//   card     on the widget card
//   plain    straight on the wallpaper, with a soft shadow
Item {
    id: root

    property var config
    // the desktop under windows (services/DesktopCover.qml): paused
    property bool covered: false
    readonly property string style: config?.style ?? "card"
    readonly property bool plain: style === "plain"
    readonly property real pad: Math.min(18, height * 0.1)
    readonly property int cur: Lyrics.cur
    readonly property real big: Math.max(14, Math.min(26, height * 0.13))
    // plain: the ink follows the wallpaper under it (WallpaperProbe.qml)
    readonly property color ink: plain && probe.known && !probe.dark ? "#16161a" : Theme.text
    readonly property color dim: plain && probe.known && !probe.dark ? "#4a4a50" : Theme.textMuted

    WallpaperProbe {
        id: probe

        readonly property var monitor: QsWindow.window?.screen ?? null

        path: root.plain ? Wallpapers.picture : ""
        screen: monitor ? Qt.size(monitor.width, monitor.height) : Qt.size(1920, 1080)
        patch: Qt.rect((root.config?.x ?? 0) * screen.width, (root.config?.y ?? 0) * screen.height, root.width, root.height)
    }

    // counted as showing lyrics only while the desktop isn't covered
    readonly property bool reading: !covered
    // counted once, whatever the order
    property bool lyricsCounted: false
    function countLyrics(on) {
        if (on !== lyricsCounted) {
            Lyrics.users += on ? 1 : -1;
            lyricsCounted = on;
        }
    }
    onReadingChanged: countLyrics(reading)
    Component.onCompleted: countLyrics(reading)
    Component.onDestruction: countLyrics(false)

    WidgetCard {
        visible: !root.plain
    }

    Column {
        id: col

        anchors.centerIn: parent
        width: parent.width - 2 * root.pad
        spacing: root.big * 0.45

        Label {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            text: Lyrics.player ? (Lyrics.player.trackTitle || "") + (Lyrics.player.trackArtist ? "  ·  " + Lyrics.player.trackArtist : "") : ""
            font.pixelSize: Math.max(10, root.big * 0.5)
            color: Theme.textMuted
            style: root.plain ? Text.Raised : Text.Normal
            styleColor: Theme.withAlpha("black", 0.4)
        }

        // the line before
        Label {
            width: parent.width
            visible: Lyrics.synced && root.cur > 0
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
            text: visible ? Lyrics.lines[root.cur - 1].text : ""
            font.pixelSize: root.big * 0.65
            color: Theme.withAlpha(root.ink, 0.45)
        }

        // the line being sung, word by word
        Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            textFormat: Text.StyledText
            font.family: Theme.font
            font.pixelSize: root.big
            font.weight: Font.Bold
            style: root.plain ? Text.Raised : Text.Normal
            styleColor: Theme.withAlpha("black", 0.45)
            text: {
                if (Lyrics.phase !== "ok")
                    return '<font color="' + Theme.textMuted + '">' + (!Lyrics.player ? "Nothing playing"
                        : Lyrics.phase === "loading" ? "Looking for lyrics…"
                        : Lyrics.phase === "offline" ? "Couldn't reach lrclib.net" : "No lyrics for this one") + "</font>";
                if (!Lyrics.synced)
                    return '<font color="' + Theme.text + '">' + (Lyrics.lines[0]?.text ?? "") + "</font>";
                if (root.cur < 0)
                    return '<font color="' + Theme.textMuted + '">♪</font>';
                const ln = Lyrics.lines[root.cur];
                if (!ln || ln.text === "")
                    return '<font color="' + Theme.primary + '">♪</font>';
                return Lyrics.karaoke(Lyrics.lines, root.cur, Lyrics.pos + 0.2, Theme.primary, root.dim);
            }
        }

        // the next line
        Label {
            width: parent.width
            visible: Lyrics.synced && root.cur + 1 < Lyrics.lines.length
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
            text: visible ? Lyrics.lines[root.cur + 1].text : ""
            font.pixelSize: root.big * 0.65
            color: Theme.withAlpha(root.ink, 0.6)
        }
    }
}
