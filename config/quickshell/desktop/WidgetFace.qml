import QtQuick
import qs.services
import qs.desktop.sticker
import qs.desktop.analogue

// One widget's face by type, for the desktop and the editor.
// `config`: its saved entry (WidgetStore).
Loader {
    id: root

    property var config
    // monitor on the desktop; "" in the editor (self-starting faces stay idle)
    property string liveOn: ""
    // desktop covered by windows (DesktopCover): ticking faces pause
    readonly property bool covered: liveOn !== "" && DesktopCover.isCovered(liveOn)

    // Sticker look for its kinds
    readonly property bool sticker: config?.style === "sticker" && ["clock", "weather", "calendar", "stat", "music", "timer"].includes(config?.type)
    // Analogue look for its kinds
    readonly property bool analogue: config?.style === "analogue" && ["weather", "stat", "timer"].includes(config?.type)
    sourceComponent: sticker ? stickerFace : analogue ? analogueFace : null
    // resolved here, not beside the user (lock/LockSurface.qml)
    source: sticker || analogue || file === "" ? "" : Qt.resolvedUrl(file)
    readonly property string file: ({
        clock: "ClockFace.qml",
        music: "MusicFace.qml",
        weather: "WeatherFace.qml",
        visualizer: "VisualizerFace.qml",
        stat: "StatFace.qml",
        image: "ImageFace.qml",
        user: "UserFace.qml",
        calendar: "CalendarFace.qml",
        note: "NoteFace.qml",
        quote: "QuoteFace.qml",
        shortcut: "ShortcutFace.qml",
        glance: "GlanceFace.qml",
        resources: "ResourcesFace.qml",
        controls: "ControlsFace.qml",
        terminal: "TerminalFace.qml",
        todo: "TodoFace.qml",
        timer: "TimerFace.qml",
        worldclock: "WorldClockFace.qml",
        folder: "FolderFace.qml",
        bubbles: "BubblesFace.qml",
        lyrics: "LyricsFace.qml",
        poster: "PosterFace.qml",
        moon: "MoonFace.qml",
        air: "AirFace.qml",
        stopwatch: "StopwatchFace.qml",
        habits: "HabitsFace.qml",
        command: "CommandFace.qml",
        github: "GithubFace.qml",
        buds: "BudsFace.qml",
        countdown: "CountdownFace.qml",
        water: "WaterFace.qml",
        wordclock: "WordClockFace.qml",
        plugin: "PluginFace.qml"
    })[config?.type] ?? ""
    opacity: config?.opacity ?? 1

    onLoaded: {
        item.config = Qt.binding(() => root.config);
        if ("liveOn" in item)
            item.liveOn = Qt.binding(() => root.liveOn);
        if ("covered" in item)
            item.covered = Qt.binding(() => root.covered);
    }

    Component {
        id: stickerFace
        StickerFace {}
    }
    Component {
        id: analogueFace
        AnalogueFace {}
    }
}
