import QtQuick
import QtQuick.Effects
import qs.common
import qs.services
import qs.widgets

// Weather widget (services/Weather.qml, wttr.in every 15 min):
//   card       icon, temperature, sky, place
//   minimal    icon and temperature on the wallpaper
//   aluminium  Pixel Weather's tonal card
//   pacman     dot-matrix temperature on black
//   pill       end-4's diagonal pill (square); ported from end-4's dots-hyprland
//              (GPL-3.0), background/widgets/weather/WeatherWidget.qml, Icons.qml
Item {
    id: root

    property var config
    readonly property string style: config?.style ?? "card"

    WidgetCard {
        visible: root.style === "card"
    }

    // card/minimal scale with height; a too-wide line shrinks
    readonly property real pad: Math.max(14, height * 0.14)
    // (the air quality's pill beside what it's like: about five letters wide)
    readonly property real pillNatural: Weather.airReady ? Math.max(10, height * 0.09) * 5.6 : 0
    readonly property real natural: iconWidth.advanceWidth + height * 0.12 + Math.max(tempWidth.advanceWidth, (root.style === "card" ? conditionWidth.advanceWidth + 8 : 0) + pillNatural, placeWidth.advanceWidth)
    readonly property real fit: Math.min(1, (width - 2 * pad) / Math.max(1, natural))

    TextMetrics {
        id: iconWidth
        font.family: Theme.iconFont
        font.pixelSize: root.height * 0.42
        text: Weather.ready ? Weather.icon : "\u{F0595}"
    }

    TextMetrics {
        id: tempWidth
        font.family: Theme.font
        font.pixelSize: root.height * 0.34
        font.weight: Font.Bold
        text: Weather.ready ? Weather.temp + "°" : "…"
    }

    TextMetrics {
        id: conditionWidth
        font.family: Theme.font
        font.pixelSize: Math.max(10, root.height * 0.1)
        font.weight: Font.DemiBold
        text: Weather.ready ? Weather.condition : ""
    }

    TextMetrics {
        id: placeWidth
        font.family: Theme.font
        font.pixelSize: Math.max(10, root.height * 0.09)
        text: Weather.ready ? Weather.place + (root.style === "card" ? " · feels " + Weather.feelsLike + "°" : "") : ""
    }

    Row {
        anchors.centerIn: parent
        visible: root.style === "card" || root.style === "minimal"
        spacing: root.height * 0.12 * root.fit
        layer.enabled: root.style === "minimal"
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowBlur: 0.7
            shadowColor: Qt.rgba(0, 0, 0, 0.6)
            shadowVerticalOffset: 2
        }

        Icon {
            anchors.verticalCenter: parent.verticalCenter
            text: Weather.ready ? Weather.icon : "\u{F0595}"
            font.pixelSize: root.height * 0.42 * root.fit
            color: root.style === "minimal" ? "white" : Theme.primary
        }

        Column {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2

            Label {
                text: Weather.ready ? Weather.temp + "°" : "…"
                font.pixelSize: root.height * 0.34 * root.fit
                font.weight: Font.Bold
                color: root.style === "minimal" ? "white" : Theme.text
            }

            // what it's like, and the air quality beside it
            Row {
                visible: Weather.ready && (root.style === "card" || Weather.airReady)
                spacing: 8 * root.fit

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.style === "card"
                    text: Weather.condition
                    font.pixelSize: Math.max(10, root.height * 0.1) * root.fit
                    font.weight: Font.DemiBold
                    color: Theme.text
                }

                AqiPill {
                    anchors.verticalCenter: parent.verticalCenter
                    size: Math.max(9, root.height * 0.075) * root.fit
                }
            }

            Label {
                visible: Weather.ready
                text: Weather.place + (root.style === "card" ? " · feels " + Weather.feelsLike + "°" : "")
                font.pixelSize: Math.max(10, root.height * 0.09) * root.fit
                font.weight: Font.Normal
                color: root.style === "minimal" ? Qt.rgba(1, 1, 1, 0.85) : Theme.textMuted
            }
        }
    }

    // ── aluminium ────────────────────────────────────────────────────────
    Rectangle {
        anchors.fill: parent
        visible: root.style === "aluminium"
        radius: Math.min(height / 2, 40)
        color: Theme.primaryContainer

        Column {
            x: root.height * 0.2
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - x - sky.width - root.height * 0.2
            spacing: root.height * 0.01

            Label {
                text: Weather.ready ? Weather.temp + "°" : "…"
                font.family: "Google Sans Flex"
                font.pixelSize: root.height * 0.36
                font.variableAxes: ({ "ROND": 100, "wght": 450 })
                color: Theme.primaryContainerContent
            }

            // From the weather service: plain text (Label).
            Label {
                visible: Weather.ready
                width: parent.width
                text: Weather.condition
                elide: Text.ElideRight
                font.family: "Google Sans Flex"
                font.pixelSize: Math.max(10, root.height * 0.11)
                font.weight: Font.Medium
                color: Theme.primaryContainerContent
            }

            Label {
                visible: Weather.ready
                width: parent.width
                text: "H " + Weather.high + "° · L " + Weather.low + "°" + (Weather.place ? " · " + Weather.place : "")
                elide: Text.ElideRight
                font.family: "Google Sans Flex"
                font.pixelSize: Math.max(10, root.height * 0.095)
                color: Theme.withAlpha(Theme.primaryContainerContent, 0.75)
            }
        }

        Symbol {
            id: sky

            anchors.right: parent.right
            anchors.rightMargin: root.height * 0.14
            anchors.verticalCenter: parent.verticalCenter
            name: Weather.ready ? Weather.symbol : "cloud"
            size: root.height * 0.52
            color: Theme.primary
        }
    }

    // ── pacman ────────────────────────────────────────────────────────────
    Item {
        anchors.fill: parent
        visible: root.style === "pacman"

        WidgetCard.PacmanBox {}

        Column {
            x: root.height * 0.18
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - 2 * x
            spacing: root.height * 0.02

            Text {
                text: Weather.ready ? Weather.temp + "°" : "--°"
                font.family: "Doto"
                font.pixelSize: root.height * 0.42
                font.variableAxes: ({ "ROND": 100, "wght": 800 })
                renderType: Text.NativeRendering
                color: Theme.dark ? "white" : "black"
            }

            // From the weather service: plain text.
            Text {
                visible: Weather.ready
                width: parent.width
                text: (Weather.condition + " · H " + Weather.high + "° L " + Weather.low + "°").toUpperCase()
                textFormat: Text.PlainText
                elide: Text.ElideRight
                font.family: "Space Grotesk"
                font.pixelSize: Math.max(9, root.height * 0.09)
                font.weight: Font.Medium
                font.letterSpacing: 1.5
                color: Theme.dark ? "#8C8C8C" : "#6E6E6E"
            }
        }
    }

    // ── pill ──────────────────────────────────────────────────────────────
    Item {
        id: pill

        // end-4's sizes, 6 % inset for the shadow
        readonly property real u: Math.min(width, height) / 200 * 0.94
        readonly property string sky: Weather.ready ? skyFor(Number(Weather.now.weatherCode)) : "cloud"

        anchors.fill: parent
        visible: root.style === "pill"

        // softer in dark mode (30 % toward the panel grey), as the cookie clock
        function soft(c) {
            return Theme.dark ? Qt.rgba(0.7 * c.r + 0.3 * Theme.surfaceContainer.r, 0.7 * c.g + 0.3 * Theme.surfaceContainer.g, 0.7 * c.b + 0.3 * Theme.surfaceContainer.b, c.a) : c;
        }

        // end-4's icons for rain, snow, hail, thunder, fog; clear/partly cloudy keep
        // Weather.symbol (moon after sunset); smog/haze are fog
        function skyFor(code) {
            if (code === 113 || code === 116)
                return Weather.symbol;
            if (Weather.hazy(code, Weather.condition))
                return "foggy";
            if ([200, 386, 389, 392].includes(code))
                return "thunderstorm";
            if ([143, 248, 260].includes(code))
                return "foggy";
            if ([302, 308, 359].includes(code))
                return "weather_hail";
            if ([227, 320, 323, 326, 368].includes(code))
                return "cloudy_snowing";
            if ([230, 329, 332, 338].includes(code))
                return "snowing_heavy";
            if ([335, 371, 395].includes(code))
                return "snowing";
            if ([176, 179, 182, 185, 263, 266, 281, 284, 293, 296, 299, 305, 311, 314, 317, 350, 353, 356, 362, 365, 374, 377].includes(code))
                return "rainy";
            return "cloud";
        }

        Item {
            anchors.centerIn: parent
            width: 200 * pill.u
            height: width
            // end-4's DropShadow: 8 px of blur, no offset, 30 % black
            layer.enabled: pill.visible
            layer.effect: MultiEffect {
                shadowEnabled: true
                shadowBlur: Math.min(1, 0.25 * pill.u)
                shadowColor: Qt.rgba(0, 0, 0, 0.3)
            }

            // M3 pill: a stadium turned 45°
            Rectangle {
                anchors.centerIn: parent
                width: parent.width * 1.05
                height: parent.width * 0.84
                radius: height / 2
                rotation: -45
                antialiasing: true
                color: pill.soft(Theme.primaryContainer)
            }

            Text {
                // four characters shrink to fit
                readonly property bool wide: text.length > 3

                anchors.right: parent.right
                anchors.rightMargin: 16 * pill.u
                anchors.top: parent.top
                anchors.topMargin: (wide ? 29 : 20) * pill.u
                text: Weather.ready ? Weather.temp + "°" : "--°"
                textFormat: Text.PlainText
                font.family: "Space Grotesk"
                font.pixelSize: Math.round((wide ? 58 : 80) * pill.u)
                font.variableAxes: ({ "wght": 450 })
                renderType: Text.NativeRendering
                color: pill.soft(Theme.primary)
            }

            Symbol {
                anchors.left: parent.left
                anchors.leftMargin: 16 * pill.u
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 20 * pill.u
                name: pill.sky
                size: Math.round(80 * pill.u)
                fill: 0
                color: pill.soft(Theme.primaryContainerContent)
            }
        }
    }
}
