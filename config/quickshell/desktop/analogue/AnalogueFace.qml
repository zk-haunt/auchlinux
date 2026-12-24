import QtQuick

// The desktop widgets' Analogue style (WidgetFace.qml loads this for style
// "analogue"; after impasto's analogue widgets, andreumassanet/impasto,
// GPL-3.0): instruments on the widgets' glass. The weather as a
// thermometer, a usage gauge as a dial with a needle (the battery as a
// cell), the timer as an hourglass.
Loader {
    id: root

    property var config
    property bool covered: false

    sourceComponent: ({
            weather: weather,
            stat: stat,
            timer: timer
        })[config?.type] ?? null

    onLoaded: {
        item.config = Qt.binding(() => root.config);
        item.covered = Qt.binding(() => root.covered);
    }

    Component {
        id: weather
        AWeather {}
    }
    Component {
        id: stat
        AStat {}
    }
    Component {
        id: timer
        ATimer {}
    }
}
