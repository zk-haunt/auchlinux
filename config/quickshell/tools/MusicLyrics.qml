import QtQuick
import qs.common
import qs.services
import qs.widgets

// The Music page's Lyrics tab: synced lines follow the song (not while
// hovered); a click seeks. Plain lyrics just scroll.
Item {
    id: root

    required property var page

    readonly property var lyr: page.lyr
    readonly property var lines: lyr.lines ?? []
    readonly property bool synced: lyr.synced === true

    // the line begun (a touch early)
    readonly property int cur: {
        if (!synced)
            return -1;
        const at = page.pos + 0.25;
        let lo = 0, hi = lines.length - 1, found = -1;
        while (lo <= hi) {
            const mid = (lo + hi) >> 1;
            if (lines[mid].t <= at) {
                found = mid;
                lo = mid + 1;
            } else {
                hi = mid - 1;
            }
        }
        return found;
    }

    // keep the sung line centred: jump on new lines, glide after
    property bool landing: true

    function follow() {
        if (!synced || cur < 0 || hover.hovered || !flick.visible)
            return;
        const it = rep.itemAt(cur);
        if (!it || (cur > 0 && it.y <= 0))
            return;
        const y = it.y + it.height / 2 - flick.height / 2;
        if (landing) {
            landing = false;
            wheel.glide.stop();
            flick.contentY = wheel.clamp(y);
        } else {
            wheel.scrollTo(y);
        }
    }

    onCurChanged: follow()
    onLinesChanged: {
        landing = true;
        flick.contentY = 0;
        Qt.callLater(follow);
    }
    onVisibleChanged: if (visible) {
        landing = true;
        Qt.callLater(follow);
    }

    HoverHandler {
        id: hover

        onHoveredChanged: if (!hovered) root.follow()
    }

    Label {
        id: head

        visible: root.lyr.state === "ok"
        width: parent.width
        height: 18
        text: (root.lyr.name || "") + (root.synced ? "  ·  synced" : "  ·  no timings")
        elide: Text.ElideRight
        font.pixelSize: 10
        font.weight: Font.Normal
        color: Theme.textMuted
    }

    Flickable {
        id: flick

        visible: root.lyr.state === "ok"
        y: head.height + 4
        width: parent.width - (bar.visible ? 14 : 0)
        height: parent.height - y
        contentHeight: col.height
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        SmoothWheel {
            id: wheel

            flickable: flick
        }

        Column {
            id: col

            width: flick.width
            spacing: 8
            onHeightChanged: if (root.landing) root.follow()

            Item {
                width: 1
                height: root.synced ? flick.height / 2 - 20 : 0
            }

            Repeater {
                id: rep

                model: root.lines

                Item {
                    id: line

                    required property var modelData
                    required property int index

                    width: col.width
                    height: txt.implicitHeight + 4

                    Label {
                        id: txt

                        width: parent.width - 16
                        x: 8
                        y: 2
                        // word by word
                        readonly property bool singing: line.index === root.cur && root.synced && line.modelData.text !== ""
                        textFormat: singing ? Text.StyledText : Text.PlainText
                        text: singing ? Lyrics.karaoke(root.lines, root.cur, root.page.pos + 0.25, Theme.primary, Theme.textMuted)
                            : line.modelData.text === "" ? "♪" : line.modelData.text
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.Wrap
                        font.pixelSize: line.index === root.cur ? 16 : 13
                        font.weight: line.index === root.cur ? Font.Bold : Font.Normal
                        color: line.index === root.cur ? Theme.primary : Theme.withAlpha(Theme.text, root.synced && line.index > root.cur ? 0.75 : 0.5)
                    }

                    MouseArea {
                        anchors.fill: parent
                        enabled: root.synced
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.page.seekTo(line.modelData.t)
                    }
                }
            }

            Item {
                width: 1
                height: root.synced ? flick.height / 2 - 20 : 0
            }
        }
    }

    MusicScrollbar {
        id: bar

        visible: root.lyr.state === "ok" && flickable.contentHeight > flickable.height + 1
        flickable: flick
        y: flick.y
        height: flick.height
        anchors.right: parent.right
    }

    Column {
        visible: root.lyr.state !== "ok"
        anchors.centerIn: parent
        width: parent.width - 32
        spacing: 10

        Icon {
            anchors.horizontalCenter: parent.horizontalCenter
            text: "\u{F0388}"
            font.pixelSize: 30
            color: Theme.withAlpha(Theme.textMuted, 0.45)
        }

        Label {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            font.weight: Font.Normal
            color: Theme.textMuted
            text: !root.page.playing ? "Play a song to see its lyrics" : root.lyr.state === "loading" ? "Looking for lyrics…" : root.lyr.state === "offline" ? "Couldn't reach lrclib.net" : "No lyrics found"
        }

        BarButton {
            visible: root.page.playing && root.lyr.state === "offline"
            anchors.horizontalCenter: parent.horizontalCenter
            implicitHeight: 28
            icon: "\u{F0450}"
            text: "Try again"
            onClicked: root.page.fetchLyrics(true)
        }
    }
}
