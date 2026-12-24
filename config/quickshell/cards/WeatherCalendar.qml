import QtQuick
import Quickshell
import qs.common
import qs.services
import qs.widgets
import qs.desktop

// Clock card body: weather (now and two days) left, month right. With
// Weather > Details on, WeatherDetails replaces the weather; a tap flips.
Row {
    id: root

    readonly property bool details: Prefs.weatherDetails

    readonly property bool open: Bus.card === "calendar"

    spacing: 22

    onOpenChanged: if (open) {
        calendar.offset = 0;
        Weather.refresh();
    }
    // created already open (on demand): run the opening work
    Component.onCompleted: if (open) Weather.refresh()

    // ── Weather ───────────────────────────────────────────────────────────
    Column {
        id: weather

        visible: !root.details
        width: 210
        spacing: 12

        TapHandler {
            onTapped: Prefs.weatherDetails = true
        }

        HoverHandler {
            cursorShape: Qt.PointingHandCursor
        }

        Row {
            spacing: 16

            Icon {
                anchors.verticalCenter: parent.verticalCenter
                text: Weather.ready ? Weather.icon : "\u{F0590}"
                font.pixelSize: 38
                color: Theme.primary
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter

                Label {
                    text: Weather.ready ? Weather.temp + "°" : "\u2014"
                    font.pixelSize: 38
                    font.weight: Font.Bold
                }

                // what it's like, and the air quality beside it
                Row {
                    spacing: 6

                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(implicitWidth, weather.width - 54 - (aqiPill.visible ? aqiPill.width + 6 : 0))
                        text: Weather.ready ? Weather.condition : "No weather yet"
                        elide: Text.ElideRight
                        font.weight: Font.Normal
                        color: Theme.textMuted
                    }

                    AqiPill {
                        id: aqiPill
                        anchors.verticalCenter: parent.verticalCenter
                        size: 10
                    }
                }
            }
        }

        Item {
            width: parent.width
            height: 18

            Label {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - humidity.width - 8
                text: Weather.place
                elide: Text.ElideRight
                font.pixelSize: Theme.smallSize
                font.weight: Font.Bold
                font.letterSpacing: 1.5
                font.capitalization: Font.AllUppercase
                color: Theme.textMuted
            }

            Row {
                id: humidity
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 3
                visible: Weather.ready

                Icon {
                    text: "\u{F058C}"
                    font.pixelSize: 11
                    color: Theme.textMuted
                }

                Label {
                    text: Weather.humidity + "%"
                    font.pixelSize: Theme.smallSize
                    color: Theme.textMuted
                }
            }
        }

        Rectangle {
            width: parent.width
            height: 1
            color: Theme.islandBorder
        }

        Row {
            leftPadding: 6
            spacing: 34

            Repeater {
                model: Weather.days

                Column {
                    required property var modelData
                    spacing: 6

                    Label {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: modelData.day
                        font.pixelSize: 10
                        font.weight: Font.Bold
                        font.letterSpacing: 1
                        color: Theme.textMuted
                    }

                    Icon {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: modelData.icon
                        font.pixelSize: 18
                        color: Theme.primary
                    }

                    Label {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: modelData.max + "°"
                        font.pixelSize: 13
                        font.weight: Font.Bold
                    }

                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: 2

                        Icon {
                            text: "\u{F058C}"
                            font.pixelSize: 9
                            color: Theme.textMuted
                        }

                        Label {
                            text: modelData.rain + "%"
                            font.pixelSize: 10
                            color: Theme.textMuted
                        }
                    }
                }
            }
        }
    }

    // ── Details ──
    // end-4's weather popup; the slot keeps one width
    Item {
        id: detail

        visible: root.details
        width: 260
        height: detailLoader.height

        TapHandler {
            onTapped: Prefs.weatherDetails = false
        }

        HoverHandler {
            cursorShape: Qt.PointingHandCursor
        }

        Loader {
            id: detailLoader

            active: root.details
            anchors.horizontalCenter: parent.horizontalCenter
            sourceComponent: Component {
                WeatherDetails {
                    framed: false
                    maxWidth: detail.width
                }
            }
        }
    }

    Rectangle {
        width: 1
        height: root.details ? Math.max(detail.height, calendar.height) : calendar.height
        color: Theme.islandBorder
    }

    // ── Month ─────────────────────────────────────────────────────────────
    MonthGrid {
        id: calendar

        // level with the middle of the details when they are taller
        y: root.details ? Math.round((root.height - height) / 2) : 0
    }

    // Detailed weather: place, feels-like, eight tiles (UV, wind, rain,
    // humidity, visibility, pressure, sunrise, sunset), fetch time. In the clock
    // card (Prefs.weatherDetails); `framed` = standalone panel. Material Symbols.
    // Ported from end-4's dots-hyprland (GPL-3.0): WeatherPopup.qml, WeatherCard.qml.
    component WeatherDetails: Item {
        id: root

        // own surface when standalone; on the card otherwise
        property bool framed: true
        // max width (0 = natural); in a slot, tiles tighten padding first
        property real maxWidth: 0
        // Google Sans Flex in onmeds, as end-4; other styles keep their font
        property string family: Style.onmeds && Qt.fontFamilies().includes("Google Sans Flex") ? "Google Sans Flex" : Theme.font

        readonly property bool ready: Weather.ready
        // Without the icon font the icons would print their names.
        readonly property bool symbols: Qt.fontFamilies().includes("Material Symbols Rounded")
        // between the header, the tiles and the footer, and between the tiles
        readonly property int gap: 5
        readonly property int pad: framed ? 10 : 0
        // what the header and the tiles have to share
        readonly property real room: maxWidth > 0 ? maxWidth - 2 * pad : Infinity
        // Google Sans Flex is a variable font: its weight is an axis
        readonly property var axes: family === "Google Sans Flex" ? ({ "wght": 450, "wdth": 100 }) : ({})
        readonly property var tiles: [
            { icon: "wb_sunny", title: "UV Index", value: ready ? String(Weather.uv) : "--" },
            { icon: "air", title: "Wind", value: ready ? (Weather.windDir ? "(" + Weather.windDir + ") " : "") + Weather.windText : "--" },
            { icon: "rainy_light", title: "Precipitation", value: ready ? Weather.precipText : "--" },
            { icon: "humidity_low", title: "Humidity", value: ready ? Weather.humidity + "%" : "--" },
            { icon: "visibility", title: "Visibility", value: ready ? Weather.visibilityText : "--" },
            { icon: "readiness_score", title: "Pressure", value: ready ? Weather.pressureText : "--" },
            { icon: "wb_twilight", title: "Sunrise", value: Weather.timeText(Weather.sunrise) },
            { icon: "bedtime", title: "Sunset", value: Weather.timeText(Weather.sunset) }
        ]

        implicitWidth: Math.max(header.implicitWidth, grid.implicitWidth) + 2 * pad
        implicitHeight: header.implicitHeight + grid.implicitHeight + footer.implicitHeight + 2 * gap + 2 * pad

        Rectangle {
            anchors.fill: parent
            visible: root.framed
            radius: Theme.r(12)
            color: Theme.surfaceContainer
            border.width: 1
            border.color: Qt.tint(Theme.surface, Theme.withAlpha(Theme.outlineVariant, 0.4))
        }

        // The sizes are end-4's, measured off its popup.
        Column {
            anchors.centerIn: parent
            spacing: root.gap

            // ── The place and what it feels like ──────────────────────────────
            Item {
                id: header

                anchors.horizontalCenter: parent.horizontalCenter
                implicitWidth: Math.max(place.width, feels.implicitWidth)
                implicitHeight: 42

                Row {
                    id: place

                    x: Math.round((header.width - width) / 2)
                    spacing: 6

                    Symbol {
                        id: pin

                        y: Math.round(12 - height / 2)
                        visible: root.ready && root.symbols
                        name: "location_on"
                        size: 18
                        fill: 0
                        // end-4 sets this one a weight heavier than the rest
                        font.variableAxes: ({ "FILL": 0, "wght": 500, "GRAD": 0, "opsz": 20 })
                        color: Theme.textMuted
                    }

                    Line {
                        id: city

                        y: Math.round(16.5 - baselineOffset)
                        width: Math.min(implicitWidth, 240, root.room - (pin.visible ? pin.width + place.spacing : 0))
                        text: root.ready ? Weather.place : "No weather yet"
                        elide: Text.ElideRight
                        font.pixelSize: 17
                        font.weight: Font.Medium
                    }
                }

                Line {
                    id: feels

                    x: Math.round((header.width - width) / 2)
                    y: Math.round(37.5 - baselineOffset)
                    visible: root.ready
                    text: Weather.temp + Weather.unit + " • Feels like " + Weather.feelsLike + Weather.unit
                    font.pixelSize: 13
                }
            }

            // ── The tiles ─────────────────────────────────────────────────────
            Grid {
                id: grid

                // every tile as wide as the widest asks, within the room
                readonly property real cell: {
                    let w = 0;
                    for (let i = 0; i < rep.count; i++)
                        w = Math.max(w, rep.itemAt(i)?.need ?? 0);
                    return Math.min(w, (root.room - root.gap) / 2);
                }

                anchors.horizontalCenter: parent.horizontalCenter
                columns: 2
                spacing: root.gap

                Repeater {
                    id: rep

                    model: root.tiles

                    Rectangle {
                        id: tile

                        required property var modelData
                        // the icon's width and the gap after it
                        readonly property real lead: root.symbols ? 22 : 0
                        // end-4's 14 px padding, less 2.5 from the grid
                        readonly property real need: Math.max(lead + title.implicitWidth, value.implicitWidth) + 25.5

                        width: grid.cell
                        height: 62
                        radius: Theme.r(12)
                        color: Theme.surfaceContainerHigh

                        Item {
                            x: Math.round((tile.width - (tile.lead + title.implicitWidth)) / 2)

                            Symbol {
                                y: Math.round(17.5 - height / 2)
                                visible: root.symbols
                                name: tile.modelData.icon
                                size: 17
                                fill: 0
                                color: Theme.textMuted
                            }

                            Line {
                                id: title

                                x: tile.lead
                                y: Math.round(23 - baselineOffset)
                                text: tile.modelData.title
                                font.pixelSize: 13
                            }
                        }

                        Line {
                            id: value

                            x: Math.round((tile.width - width) / 2)
                            y: Math.round(48 - baselineOffset)
                            width: Math.min(implicitWidth, tile.width - 8)
                            text: tile.modelData.value
                            elide: Text.ElideRight
                            font.pixelSize: 16
                        }
                    }
                }
            }

            // ── When ──────────────────────────────────────────────────────────
            Item {
                id: footer

                anchors.horizontalCenter: parent.horizontalCenter
                implicitWidth: refreshed.implicitWidth
                implicitHeight: 16

                Line {
                    id: refreshed

                    x: Math.round((footer.width - width) / 2)
                    y: Math.round(11.5 - baselineOffset)
                    visible: root.ready && Weather.fetched !== null
                    text: Weather.fetched ? "Last refresh: " + Weather.timeText(Weather.fetched) + " • " + Qt.formatDate(Weather.fetched, "dd/MM/yyyy") : ""
                    font.pixelSize: 13
                    font.weight: Font.Medium
                }
            }
        }
    }

    // A line of the card's text: its font, muted.
    component Line: Label {
        font.family: root.family
        font.weight: Font.Normal
        font.variableAxes: root.axes
        font.features: ({})
        color: Theme.textMuted
    }
}
