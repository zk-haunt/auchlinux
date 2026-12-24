pragma Singleton
import QtQuick
import Quickshell
import qs.common as Our

// impasto's games' theme names (GPL-3.0 port), mapped to our colours, type
// and timings so the games follow the wallpaper.
Singleton {
    // the games' window, and their boards' wells
    readonly property color island: Our.Theme.surfaceContainerLowest
    readonly property color text: Our.Theme.text
    readonly property color textMuted: Our.Theme.textMuted
    readonly property color scrimText: "white"
    readonly property color scrim: Qt.rgba(0, 0, 0, 0.55)
    readonly property color hairline: Our.Theme.withAlpha(Our.Theme.text, 0.12)

    // the tint and the four hues the games pick from
    readonly property color accent: Our.Theme.primary
    readonly property color accentHover: Qt.lighter(Our.Theme.primary, 1.15)
    readonly property color red: Our.Theme.dark ? "#ff6b6b" : "#d93f3f"
    readonly property color green: Our.Theme.dark ? "#5ad685" : "#2f9e5b"
    readonly property color yellow: Our.Theme.dark ? "#ffd35c" : "#c99400"
    readonly property color blue: Our.Theme.dark ? "#5eaaff" : "#2f74d0"
    readonly property color indicator: Our.Theme.text
    readonly property color indicatorWarn: yellow
    readonly property color indicatorTimer: Our.Theme.dark ? "#64d2ff" : "#1f8fc0"

    // impasto's glass; here our tiles
    function surfaceIn(window: var): color {
        return Our.Theme.tileFill;
    }
    function surfaceHoverIn(window: var): color {
        return Our.Theme.tileFillHigh;
    }
    function borderIn(window: var): color {
        return Our.Theme.withAlpha(Our.Theme.text, 0.12);
    }

    readonly property int radiusSmall: 8
    readonly property int radiusMedium: 14
    readonly property int radiusLarge: 20
    readonly property int radiusPill: 999
    readonly property int panelPadding: 18

    readonly property int durationFast: Our.Theme.fast
    readonly property int durationMedium: Our.Theme.normal
    readonly property int easing: Easing.OutCubic

    readonly property string fontFamily: Our.Theme.font
    readonly property string fontMono: Our.Theme.monoFont
    readonly property int fontSizeLabel: 11
    readonly property int fontSizeSmall: 12
    readonly property int fontSizeMedium: 14
    readonly property int fontSizeLarge: 18
}
