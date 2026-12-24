pragma Singleton
import QtQuick
import Quickshell
import qs.common as Our

// The names impasto's analogue instruments use (desktop/analogue/, ported
// from andreumassanet/impasto, GPL-3.0), given our theme's.
Singleton {
    readonly property int durationMedium: Our.Theme.normal
    readonly property string fontFamily: Our.Theme.font
    readonly property int fontSizeLabel: 11
    readonly property int fontSizeSmall: 12
    readonly property int fontSizeRegular: 13
    readonly property color indicatorBad: Our.Theme.error
    readonly property color indicatorTimer: Our.Theme.primary
}
