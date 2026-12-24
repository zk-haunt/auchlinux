import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Widgets
import qs.common
import qs.services
import qs.widgets

// Shortcut widget: a click opens what the editor picked.
//   "app"     a desktop entry, launched like the launcher does
//   "folder"  path, in the file manager (xdg-open)
//   "file"    path, with its app (xdg-open)
// `label` names it; styles: tile, icon (bare with shadow), pill.
// A tap that doesn't take the press, so the widget still drags.
Item {
    id: root

    property var config
    readonly property string style: config?.style ?? "tile"
    readonly property string kind: config?.kind ?? ""
    readonly property string path: config?.path ?? ""
    // (read again as the apps load: an app installed later turns up)
    readonly property var entry: kind === "app" && DesktopEntries.applications.values.length >= 0 ? (DesktopEntries.byId(config?.app ?? "") ?? null) : null
    readonly property bool set: kind === "app" ? entry !== null : path !== ""
    readonly property string home: Quickshell.env("HOME")

    readonly property string name: {
        if (kind === "")
            return "Pick what it opens";
        if (kind === "app" && !entry)
            return "App not found";
        if ((config?.label ?? "") !== "")
            return config.label;
        if (kind === "app")
            return entry.name;
        if (path === home)
            return "Home";
        return path.split("/").filter(p => p).pop() ?? path;
    }

    // a place's icon: the usual folders their own, files by their kind
    readonly property string iconName: {
        if (kind === "app")
            return entry?.icon ?? "application-x-executable";
        if (kind === "folder") {
            const named = ({ "Downloads": "folder-download", "Documents": "folder-documents", "Pictures": "folder-pictures", "Music": "folder-music", "Videos": "folder-videos", "Desktop": "user-desktop" });
            if (path === home)
                return "user-home";
            const top = path.startsWith(home + "/") ? path.slice(home.length + 1) : "";
            return named[top] ?? "folder";
        }
        const ext = (path.split(".").pop() ?? "").toLowerCase();
        if (["png", "jpg", "jpeg", "webp", "gif", "svg", "avif", "heic"].includes(ext))
            return "image-x-generic";
        if (["mp4", "mkv", "webm", "mov", "avi"].includes(ext))
            return "video-x-generic";
        if (["mp3", "flac", "ogg", "opus", "wav", "m4a"].includes(ext))
            return "audio-x-generic";
        if (ext === "pdf")
            return "application-pdf";
        if (["zip", "tar", "gz", "xz", "zst", "7z", "rar"].includes(ext))
            return "package-x-generic";
        return "text-x-generic";
    }

    function open() {
        if (!root.set)
            return;
        if (root.kind === "app")
            Apps.launch(root.entry);
        else
            Run.app(["xdg-open", root.path]);
    }

    // (a press turned into a drag isn't a click either)
    TapHandler {
        gesturePolicy: TapHandler.DragThreshold
        onTapped: point => {
            if (Math.hypot(point.scenePosition.x - point.scenePressPosition.x, point.scenePosition.y - point.scenePressPosition.y) < 4)
                root.open();
        }
    }

    HoverHandler {
        id: hover
        cursorShape: root.set ? Qt.PointingHandCursor : Qt.ArrowCursor
    }

    // how big the icon is for the box
    readonly property real iconSize: style === "pill" ? Math.min(height * 0.62, 64) : Math.min(width * 0.5, height * 0.5, 128)

    // ── tile ──────────────────────────────────────────────────────────────
    Rectangle {
        anchors.fill: parent
        visible: root.style === "tile"
        radius: Math.min(width, height) * 0.22
        color: hover.hovered ? Theme.tileFillHigh : Theme.withAlpha(Theme.cardFill, 0.9)
        border.width: 1
        border.color: Theme.islandBorder

        Behavior on color {
            ColorAnimation { duration: Theme.fast }
        }
    }

    Column {
        anchors.centerIn: parent
        visible: root.style === "tile" || root.style === "icon"
        width: parent.width - 12
        spacing: Math.max(4, root.height * 0.05)
        layer.enabled: root.style === "icon"
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowBlur: 0.6
            shadowColor: Qt.rgba(0, 0, 0, 0.65)
            shadowVerticalOffset: 2
        }

        Item {
            anchors.horizontalCenter: parent.horizontalCenter
            width: root.iconSize
            height: root.iconSize
            scale: hover.hovered && root.style === "icon" ? 1.06 : 1

            Behavior on scale {
                NumberAnimation { duration: Theme.fast }
            }

            IconImage {
                anchors.fill: parent
                visible: root.kind !== ""
                source: Quickshell.iconPath(root.iconName, "application-x-executable")
                asynchronous: true
                opacity: root.set ? 1 : 0.45
            }

            // nothing picked yet: a plus
            Icon {
                anchors.centerIn: parent
                visible: root.kind === ""
                text: "\u{F0415}"
                font.pixelSize: root.iconSize * 0.7
                color: root.style === "icon" ? "white" : Theme.textMuted
            }
        }

        Label {
            width: parent.width
            text: root.name
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
            font.pixelSize: Math.max(10, Math.min(15, root.height * 0.11))
            font.weight: Font.DemiBold
            color: root.style === "icon" ? "white" : root.set ? Theme.text : Theme.textMuted
        }
    }

    // ── pill ──────────────────────────────────────────────────────────────
    Rectangle {
        anchors.fill: parent
        visible: root.style === "pill"
        radius: height / 2
        color: hover.hovered ? Theme.tileFillHigh : Theme.withAlpha(Theme.cardFill, 0.9)
        border.width: 1
        border.color: Theme.islandBorder

        Row {
            x: (parent.height - root.iconSize) / 2
            anchors.verticalCenter: parent.verticalCenter
            spacing: parent.height * 0.18

            Item {
                anchors.verticalCenter: parent.verticalCenter
                width: root.iconSize
                height: root.iconSize

                IconImage {
                    anchors.fill: parent
                    visible: root.kind !== ""
                    source: Quickshell.iconPath(root.iconName, "application-x-executable")
                    asynchronous: true
                    opacity: root.set ? 1 : 0.45
                }

                Icon {
                    anchors.centerIn: parent
                    visible: root.kind === ""
                    text: "\u{F0415}"
                    font.pixelSize: root.iconSize * 0.7
                    color: Theme.textMuted
                }
            }

            Label {
                anchors.verticalCenter: parent.verticalCenter
                width: root.width - root.height - root.iconSize * 0.4
                text: root.name
                elide: Text.ElideRight
                font.pixelSize: Math.max(11, Math.min(18, root.height * 0.28))
                font.weight: Font.DemiBold
                color: root.set ? Theme.text : Theme.textMuted
            }
        }
    }
}
