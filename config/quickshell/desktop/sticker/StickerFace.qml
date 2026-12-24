import QtQuick

// The desktop widgets' Sticker style (WidgetFace.qml loads this for
// style "sticker"; after impasto's sticker widgets, andreumassanet/impasto,
// GPL-3.0): each kind as a die-cut sticker, a lean of its own (by the
// widget's id), pastel fills with deep ink, and a label tag beside it when
// the widget is wide. Clock, weather, calendar, usage gauges, music, timer.
Loader {
    id: root

    property var config
    property bool covered: false

    sourceComponent: ({
            clock: clock,
            weather: weather,
            calendar: calendar,
            stat: stat,
            music: music,
            timer: timer
        })[config?.type] ?? null

    onLoaded: {
        item.config = Qt.binding(() => root.config);
        item.covered = Qt.binding(() => root.covered);
    }

    Component {
        id: clock
        SClock {}
    }
    Component {
        id: weather
        SWeather {}
    }
    Component {
        id: calendar
        SCalendar {}
    }
    Component {
        id: stat
        SStat {}
    }
    Component {
        id: music
        SMusic {}
    }
    Component {
        id: timer
        STimer {}
    }
}
