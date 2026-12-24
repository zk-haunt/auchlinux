import QtQuick
import QtQuick.Effects
import Quickshell
import qs.common
import qs.services
import qs.widgets
import qs.widgets.cookie

// Clock widget styles:
//   digital     time on a card, date under (Prefs.clock*)
//   analog      end-4's cookie clock as a plain circle (square)
//   cookie      end-4's cookie clock
//   minimal     thin time and date on the wallpaper
//   onmeds      time in an accent block, date pill
//   aluminium   Pixel's stacked rounded numerals (square)
//   pacman      dot-matrix digits on black, red dot
//   glass       huge glass digits over the blurred wallpaper (after vitrum-shell)
//   sticker, concentric, split
// 24/12 h follows the bar. Prefs.clockEnd4: digital becomes ClockBare and
// cookie gets a quote pill (ClockQuote). Cookie layout ported from end-4's
// dots-hyprland (GPL-3.0), ii/modules/ii/background/widgets/clock/ClockWidget.qml
Item {
    id: root

    property var config
    // the desktop under windows (services/DesktopCover.qml): paused
    property bool covered: false
    readonly property string style: config?.style ?? "digital"
    readonly property string timeFormat: Prefs.clock24h ? "HH:mm" : "h:mm"
    readonly property bool end4: Prefs.clockEnd4
    readonly property string quoteText: Prefs.clockQuoteOn ? Prefs.clockQuote : ""
    // date and quote align with the clock's third of the screen (end-4)
    readonly property real sideX: config?.x ?? 0.5
    readonly property int sideAlign: !Prefs.clockAdaptive || Prefs.clockVertical ? Text.AlignHCenter
        : sideX < 1 / 3 ? Text.AlignLeft : sideX > 2 / 3 ? Text.AlignRight : Text.AlignHCenter

    SystemClock {
        id: clock
        enabled: !root.covered
        precision: root.style === "analog" || root.style === "cookie" || root.style === "concentric" ? SystemClock.Seconds : SystemClock.Minutes
    }

    // ── digital ───────────────────────────────────────────────────────────
    Item {
        id: digital

        readonly property bool quote: Prefs.clockQuoteOn && Prefs.clockQuote !== ""
        // what the lines under the time take of the height
        readonly property real under: (Prefs.clockWidgetDate ? 0.16 : 0) + (quote ? 0.13 : 0)

        anchors.fill: parent
        visible: root.style === "digital" && !root.end4

        WidgetCard {}

        Column {
            anchors.centerIn: parent
            width: parent.width * 0.88
            spacing: root.height * 0.02

            // as big as fits: by height (two lines if stacked) or by width at 100 px
            Text {
                id: digitalTime

                readonly property real byHeight: root.height * (0.78 - digital.under) / (Prefs.clockVertical ? 1.95 : 1.15)
                readonly property real byWidth: 100 * parent.width / Math.max(1, timeMetrics.advanceWidth)

                anchors.horizontalCenter: parent.horizontalCenter
                horizontalAlignment: Text.AlignHCenter
                text: Qt.formatDateTime(Timeworld.shown(clock.date), Prefs.clockVertical ? root.timeFormat.replace(":", "\n") : root.timeFormat)
                lineHeight: 0.85
                font.family: Prefs.clockFont || Theme.font
                font.pixelSize: Math.max(10, Math.min(byHeight, byWidth))
                font.weight: Prefs.clockWeight
                color: Theme.text

                TextMetrics {
                    id: timeMetrics
                    font.family: Prefs.clockFont || Theme.font
                    font.weight: Prefs.clockWeight
                    font.pixelSize: 100
                    // the widest line; 0 is about the widest digit
                    text: Prefs.clockVertical ? "00" : root.timeFormat.replace(/[Hhm]+/g, "00")
                }

                transform: Translate {
                    id: roll
                }

                // a new minute rolls up into place
                onTextChanged: if (Prefs.clockAnimate && digital.visible) rollIn.restart()

                ParallelAnimation {
                    id: rollIn
                    NumberAnimation {
                        target: roll
                        property: "y"
                        from: digitalTime.height * 0.25
                        to: 0
                        duration: 420
                        easing.type: Easing.OutCubic
                    }
                    NumberAnimation {
                        target: digitalTime
                        property: "opacity"
                        from: 0
                        to: 1
                        duration: 320
                    }
                }
            }

            Label {
                width: parent.width
                visible: Prefs.clockWidgetDate
                horizontalAlignment: Text.AlignHCenter
                text: Qt.formatDateTime(Timeworld.shown(clock.date), "dddd, d MMMM")
                fontSizeMode: Text.HorizontalFit
                minimumPixelSize: 9
                font.pixelSize: Math.max(10, Math.min(root.height * 0.12, digitalTime.font.pixelSize * 0.3))
                font.weight: Font.DemiBold
                color: Theme.primary
                elide: Text.ElideRight
            }

            Label {
                width: parent.width
                visible: digital.quote
                horizontalAlignment: Text.AlignHCenter
                text: Prefs.clockQuote
                fontSizeMode: Text.HorizontalFit
                minimumPixelSize: 9
                font.pixelSize: Math.max(10, Math.min(root.height * 0.09, digitalTime.font.pixelSize * 0.24))
                font.weight: Font.Normal
                font.italic: true
                color: Theme.textMuted
                elide: Text.ElideRight
            }
        }
    }

    // ── digital, end-4's: bare on the wallpaper ──
    // ink light or dark per the picture behind (WallpaperProbe); Theme.dark until known
    WallpaperProbe {
        id: probe

        readonly property var monitor: QsWindow.window?.screen ?? null

        path: root.end4 && root.style === "digital" ? Wallpapers.picture : ""
        screen: monitor ? Qt.size(monitor.width, monitor.height) : Qt.size(1920, 1080)
        patch: Qt.rect(root.sideX * screen.width, (root.config?.y ?? 0) * screen.height, root.width, root.height)
    }

    ClockBare {
        anchors.fill: parent
        visible: root.style === "digital" && root.end4
        overDark: probe.known ? probe.dark : Theme.dark
        date: Timeworld.shown(clock.date)
        quote: root.quoteText
        alignment: root.sideAlign
        showDate: Prefs.clockWidgetDate
        vertical: Prefs.clockVertical
        animate: Prefs.clockAnimate
        family: Prefs.clockBareFont || "Google Sans Flex"
        weight: Prefs.clockBareWeight
    }

    // ── glass ──
    // the wallpaper behind, blurred, brighter, shifted, cut to the digits, with a
    // rim and shadow; position re-read each second (it can be dragged)
    Item {
        id: glass

        readonly property var screenSize: QsWindow.window?.screen ? Qt.size(QsWindow.window.screen.width, QsWindow.window.screen.height) : Qt.size(1920, 1080)
        property point at: Qt.point(0, 0)
        readonly property string time: Qt.formatDateTime(Timeworld.shown(clock.date), Prefs.clockVertical ? root.timeFormat.replace(":", "\n") : root.timeFormat)
        readonly property real size: Math.min(root.height * (Prefs.clockWidgetDate ? 0.7 : 0.86) / (Prefs.clockVertical ? 1.9 : 1.05), root.width / (Prefs.clockVertical ? 1.5 : 3.0))

        function place() {
            at = glass.mapToItem(null, 0, 0);
        }

        anchors.fill: parent
        visible: root.style === "glass"
        Component.onCompleted: place()
        onWidthChanged: place()
        onHeightChanged: place()
        Timer {
            interval: 1000
            repeat: true
            running: glass.visible && !root.covered
            onTriggered: glass.place()
        }

        // the wallpaper under the widget, a little shifted
        Item {
            id: under
            anchors.fill: parent
            visible: false
            clip: true
            Image {
                x: -glass.at.x + 7
                y: -glass.at.y + 5
                width: glass.screenSize.width
                height: glass.screenSize.height
                source: glass.visible ? (Wallpapers.picture ? "file://" + Wallpapers.picture : "") : ""
                sourceSize: Qt.size(glass.screenSize.width, glass.screenSize.height)
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: true
            }
        }

        // the digits: the glass's shape
        Text {
            id: glassDigits
            anchors.centerIn: parent
            anchors.verticalCenterOffset: Prefs.clockWidgetDate ? -root.height * 0.08 : 0
            visible: false
            layer.enabled: true
            text: glass.time
            horizontalAlignment: Text.AlignHCenter
            lineHeight: 0.85
            font.family: Prefs.clockFont || Theme.font
            font.pixelSize: Math.max(12, glass.size)
            font.weight: Font.Black
            color: "white"
        }

        // the soft shadow under the glass
        MultiEffect {
            anchors.fill: glassDigits
            source: glassDigits
            shadowEnabled: true
            shadowColor: Qt.rgba(0, 0, 0, 0.45)
            shadowBlur: 0.8
            shadowVerticalOffset: 6
            shadowHorizontalOffset: 0
            opacity: 0.6
            brightness: -1
        }

        // a child, not an inline `source`: an unparented inline item crashed the
        // shell when the clock was deleted while hidden
        ShaderEffectSource {
            id: underCut

            sourceItem: under
            sourceRect: Qt.rect(glassDigits.x, glassDigits.y, glassDigits.width, glassDigits.height)
            hideSource: true
            visible: false
        }

        // the glass: the wallpaper through the digits
        MultiEffect {
            x: glassDigits.x
            y: glassDigits.y
            width: glassDigits.width
            height: glassDigits.height
            source: underCut
            blurEnabled: true
            blur: 0.5
            blurMax: 32
            brightness: 0.14
            saturation: 0.25
            maskEnabled: true
            maskSource: glassDigits
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1
        }

        // the rim: a thin light edge round each digit
        Text {
            anchors.fill: glassDigits
            text: glass.time
            horizontalAlignment: Text.AlignHCenter
            lineHeight: 0.85
            font: glassDigits.font
            color: Qt.rgba(1, 1, 1, 0.06)
            style: Text.Outline
            styleColor: Qt.rgba(1, 1, 1, 0.55)
        }

        Text {
            visible: Prefs.clockWidgetDate
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: glassDigits.bottom
            anchors.topMargin: 4
            text: Qt.formatDate(Timeworld.shown(clock.date), "dddd d MMMM")
            font.family: Theme.font
            font.pixelSize: Math.max(11, glass.size * 0.16)
            font.weight: Font.DemiBold
            color: "white"
            style: Text.Raised
            styleColor: Qt.rgba(0, 0, 0, 0.35)
        }
    }

    // ── minimal ───────────────────────────────────────────────────────────
    Column {
        anchors.centerIn: parent
        visible: root.style === "minimal"
        spacing: 0
        // sized by the box's height; shrunk where it comes out bigger than the box
        scale: Math.min(1, root.width * 0.96 / Math.max(1, implicitWidth), root.height * 0.96 / Math.max(1, implicitHeight))
        layer.enabled: visible
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowBlur: 0.7
            shadowColor: Qt.rgba(0, 0, 0, 0.6)
            shadowVerticalOffset: 2
        }

        Label {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatDateTime(Timeworld.shown(clock.date), root.timeFormat)
            font.pixelSize: root.height * 0.58
            font.weight: Font.Light
            color: "white"
        }

        Label {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatDateTime(Timeworld.shown(clock.date), "dddd d MMMM").toUpperCase()
            font.pixelSize: Math.max(10, root.height * 0.1)
            font.weight: Font.DemiBold
            font.letterSpacing: 3
            color: Qt.rgba(1, 1, 1, 0.85)
        }
    }

    // ── onmeds ────────────────────────────────────────────────────────────
    Column {
        anchors.centerIn: parent
        visible: root.style === "onmeds"
        spacing: root.height * 0.05
        // sized by the box's height; shrunk where it comes out bigger than the box
        scale: Math.min(1, root.width * 0.96 / Math.max(1, implicitWidth), root.height * 0.96 / Math.max(1, implicitHeight))

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: timeM.implicitWidth + root.height * 0.3
            height: root.height * 0.62
            radius: height * 0.3
            color: Theme.primaryContainer

            Label {
                id: timeM
                anchors.centerIn: parent
                text: Qt.formatDateTime(Timeworld.shown(clock.date), root.timeFormat)
                font.pixelSize: root.height * 0.46
                font.weight: Font.Black
                color: Theme.primaryContainerContent
            }
        }

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: dateM.implicitWidth + 24
            height: Math.max(20, root.height * 0.2)
            radius: height / 2
            color: Theme.secondaryContainer

            Label {
                id: dateM
                anchors.centerIn: parent
                text: Qt.formatDateTime(Timeworld.shown(clock.date), "ddd d MMM")
                font.pixelSize: Math.max(10, root.height * 0.1)
                font.weight: Font.Bold
                color: Theme.secondaryContainerContent
            }
        }
    }

    // ── aluminium ──
    // no card: hours in the accent, minutes a second colour, soft shadow
    Column {
        anchors.centerIn: parent
        visible: root.style === "aluminium"
        spacing: -root.height * 0.07
        // sized by the box's height; shrunk where it comes out bigger than the box
        scale: Math.min(1, root.width * 0.96 / Math.max(1, implicitWidth), root.height * 0.96 / Math.max(1, implicitHeight))
        layer.enabled: visible
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowBlur: 0.5
            shadowColor: Qt.rgba(0, 0, 0, Theme.dark ? 0.45 : 0.2)
            shadowVerticalOffset: 1
        }

        Repeater {
            model: [
                { text: Prefs.clock24h ? "HH" : "hh", color: Theme.primary },
                { text: "mm", color: Theme.tertiary }
            ]

            Label {
                required property var modelData
                anchors.horizontalCenter: parent.horizontalCenter
                text: Qt.formatDateTime(Timeworld.shown(clock.date), modelData.text)
                font.family: "Google Sans Flex"
                font.pixelSize: root.height * 0.4
                font.variableAxes: ({ "ROND": 100, "wght": 430 })
                color: modelData.color
            }
        }

        Label {
            anchors.horizontalCenter: parent.horizontalCenter
            topPadding: root.height * 0.08
            text: Qt.formatDateTime(Timeworld.shown(clock.date), "dddd, MMMM d")
            font.family: "Google Sans Flex"
            font.pixelSize: Math.max(11, root.height * 0.065)
            font.variableAxes: ({ "ROND": 100, "wght": 500 })
            color: Theme.text
        }
    }

    // ── analog: end-4's cookie clock as a plain round face ────────────────
    Loader {
        anchors.centerIn: parent
        width: Math.min(root.width, root.height)
        height: width
        active: root.style === "analog"

        // analog: end-4's cookie as a plain round face, classic hands, no date
        sourceComponent: E4CookieClock {
            date: Timeworld.shown(clock.date)
            sides: 1
            sine: false
            rotate: false
            hourMarks: false
            digits: false
            dial: "full"
            hourHand: "classic"
            minuteHand: "classic"
            secondHand: "classic"
            dateStyle: "none"
        }
    }

    // ── cookie (widgets/cookie/E4CookieClock.qml); end-4's look adds a quote pill ──
    Item {
        id: cookie

        readonly property bool quoted: root.end4 && root.quoteText !== ""
        // margin the cookie leaves for its shadow (8/246)
        readonly property real inset: 8 / 246
        // pill sized from end-4's ratio (230 px cookie, 30 px pill, 10 px gap),
        // shrinking to 0.7 before wrapping
        readonly property real nominal: Math.min(width, quoted ? height / (1 + 40 / 230) : height)
        readonly property real unit: Math.max(0.7, Math.min(nominal / 230, width / (pill.wideAtOne + 2 * pill.shadowReach)))
        // the widget's window cuts off what is beyond it, shadows too
        readonly property real room: quoted ? Math.ceil(pill.shadowReach * unit) : 0
        readonly property real gap: Math.round(10 * unit)
        // what comes under the face: the gap, the pill and its shadow's room
        readonly property real tail: quoted ? gap + pill.implicitHeight + room : 0
        // the pill overlaps the free margin at the bottom of the clock's item
        readonly property real keep: quoted ? 1 - inset : 1
        readonly property real size: Math.max(40, Math.min(width, (height - tail) / keep))
        readonly property real topY: (height - size * keep - tail) / 2

        anchors.fill: parent
        visible: root.style === "cookie"

        E4CookieClock {
            x: (parent.width - width) / 2
            y: cookie.topY
            width: cookie.size
            height: width
            date: Timeworld.shown(clock.date)
        }

        ClockQuote {
            id: pill

            x: (parent.width - width) / 2
            y: cookie.topY + cookie.size * cookie.keep + cookie.gap
            visible: cookie.quoted
            text: root.quoteText
            unit: cookie.unit
            maxWidth: cookie.width - 2 * cookie.room
        }
    }

    // ── pacman ────────────────────────────────────────────────────────────
    Item {
        anchors.fill: parent
        visible: root.style === "pacman"

        WidgetCard.PacmanBox {}

        Rectangle {
            x: parent.width - width - root.height * 0.12
            y: root.height * 0.12
            width: Math.max(6, root.height * 0.06)
            height: width
            radius: width / 2
            color: "#D71921"
        }

        Column {
            anchors.centerIn: parent
            spacing: root.height * 0.03
            // sized by the box's height; shrunk to fit inside the card
            scale: Math.min(1, root.width * 0.84 / Math.max(1, implicitWidth), root.height * 0.84 / Math.max(1, implicitHeight))

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Qt.formatDateTime(Timeworld.shown(clock.date), root.timeFormat)
                font.family: "Doto"
                font.pixelSize: root.height * 0.42
                font.variableAxes: ({ "ROND": 100, "wght": 800 })
                renderType: Text.NativeRendering
                color: Theme.dark ? "white" : "black"
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Qt.formatDateTime(Timeworld.shown(clock.date), "dddd d MMMM").toUpperCase()
                font.family: "Space Grotesk"
                font.pixelSize: Math.max(10, root.height * 0.08)
                font.weight: Font.Medium
                font.letterSpacing: 2
                color: Theme.dark ? "#8C8C8C" : "#6E6E6E"
            }
        }
    }

    // ── concentric (after ii-p3drovfx): hour, minute, second rings ──
    Item {
        anchors.fill: parent
        visible: root.style === "concentric"

        Canvas {
            id: rings

            readonly property var t: clock.date
            anchors.centerIn: parent
            width: Math.min(parent.width, parent.height)
            height: width
            onTChanged: requestPaint()
            onPaint: {
                const g = getContext("2d");
                g.reset();
                const c = width / 2;
                const d = rings.t;
                const parts = [
                    [(d.getHours() % 12 + d.getMinutes() / 60) / 12, Theme.primary, 0.46],
                    [(d.getMinutes() + d.getSeconds() / 60) / 60, Theme.tertiary, 0.37],
                    [d.getSeconds() / 60, Theme.secondary, 0.28]
                ];
                g.lineCap = "round";
                for (const [f, ink, rr] of parts) {
                    const r = width * rr;
                    g.lineWidth = width * 0.055;
                    g.strokeStyle = Theme.withAlpha(Theme.text, 0.1);
                    g.beginPath();
                    g.arc(c, c, r, 0, 2 * Math.PI);
                    g.stroke();
                    g.strokeStyle = ink;
                    g.beginPath();
                    g.arc(c, c, r, -Math.PI / 2, -Math.PI / 2 + 2 * Math.PI * Math.max(0.005, f));
                    g.stroke();
                }
            }
        }

        Text {
            anchors.centerIn: parent
            text: Qt.formatDateTime(Timeworld.shown(clock.date), Prefs.clock24h ? "HH:mm" : "h:mm")
            font.family: Theme.font
            font.pixelSize: Math.min(parent.width, parent.height) * 0.16
            font.weight: Font.Bold
            color: Theme.text
        }
    }

    // ── split: huge thin stacked time, accent minutes, day beside ──
    Item {
        anchors.fill: parent
        visible: root.style === "split"

        Column {
            anchors.centerIn: parent
            spacing: -root.height * 0.08

            Text {
                text: Qt.formatDateTime(Timeworld.shown(clock.date), Prefs.clock24h ? "HH" : "hh")
                font.family: Theme.font
                font.pixelSize: root.height * 0.46
                font.weight: Font.ExtraLight
                font.letterSpacing: -2
                color: Theme.text
            }
            Row {
                spacing: root.height * 0.04

                Text {
                    text: Qt.formatDateTime(Timeworld.shown(clock.date), "mm")
                    font.family: Theme.font
                    font.pixelSize: root.height * 0.46
                    font.weight: Font.Black
                    font.letterSpacing: -2
                    color: Theme.primary
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Qt.formatDateTime(clock.date, "ddd").toUpperCase() + "\n" + Qt.formatDateTime(clock.date, "d MMM")
                    font.family: Theme.font
                    font.pixelSize: Math.max(10, root.height * 0.07)
                    font.weight: Font.DemiBold
                    font.letterSpacing: 1.5
                    lineHeight: 1.1
                    color: Theme.textMuted
                }
            }
        }
    }

    // Ported from end-4's dots-hyprland (GPL-3.0), ii/modules/ii/background/
    // widgets/clock/DigitalClock.qml (+ ClockText.qml, AbstractBackgroundWidget.qml,
    // ClockWidget.qml). Bare digital clock: light Google Sans Flex time, date
    // and quote in Space Grotesk, one accent tint with a pixel shadow; date and
    // quote align per `alignment`. Scales to the box (~320 x 148 = end-4's sizes).
    // Fonts: install-fonts.sh aluminium and pacman; theme font as fallback.
    component ClockBare: Item {
        id: root

        // the time to show (Timeworld.shown(...))
        property var date: new Date()
        // 24 h as "07:11" and "14:05"; 12 h as "7:11" and "2:05" (no am or pm)
        property bool h24: Prefs.clock24h
        property string dateFormat: "ddd, dd/MM"
        property bool showDate: true
        // the hours over the minutes
        property bool vertical: false
        // a new minute slides the old one up and out, the new one in from below
        property bool animate: true
        // "" for none
        property string quote: ""
        property int alignment: Text.AlignHCenter
        // ink light or dark per the picture behind (WallpaperProbe); Theme.dark until known
        property bool overDark: Theme.dark
        property color ink: Qt.hsla(Theme.primary.hslHue, Theme.primary.hslSaturation, overDark ? 0.8 : 0.12, 1)
        // the time's font; the axes only mean something to a variable font
        property string family: "Google Sans Flex"
        property int weight: 350
        property int fontWidth: 100
        property int roundness: 0

        readonly property color shadow: Qt.rgba(0, 0, 0, 0.3)
        readonly property bool hasQuote: quote !== ""
        readonly property string timeFamily: installed(family) ? family : Theme.font
        readonly property string textFamily: installed("Space Grotesk") ? "Space Grotesk" : Theme.font

        readonly property string hoursText: h24 ? Qt.formatDateTime(date, "HH") : String(date.getHours() % 12 || 12)
        readonly property string minutesText: Qt.formatDateTime(date, "mm")
        readonly property string timeText: hoursText + ":" + minutesText
        readonly property string dateText: Qt.formatDateTime(date, dateFormat)

        // measured at end-4's sizes, scaled to the box
        readonly property real fit: Math.max(0.2, Math.min(
            height / (Math.ceil(timeRef.height) + (vertical ? 4 - 40 + Math.ceil(timeRef.height) : 0)
                + (showDate ? 4 - 20 + Math.ceil(dateRef.height) : 0) + (hasQuote ? 4 + Math.ceil(quoteRef.height) : 0)),
            width / Math.max(1, timeRef.advanceWidth, showDate ? dateRef.advanceWidth : 0)))
        readonly property int timePx: Math.max(10, Math.round(90 * fit))
        readonly property int datePx: Math.max(9, Math.round(20 * fit))
        readonly property int quotePx: Math.max(9, Math.round(16 * fit))
        readonly property int gap: Math.round(4 * fit)

        // whether a font family is there; Qt itself takes its names in any case
        function installed(name) {
            const wanted = name.toLowerCase();
            return Qt.fontFamilies().some(f => f.toLowerCase() === wanted);
        }

        Behavior on ink {
            ColorAnimation { duration: Theme.normal }
        }

        TextMetrics {
            id: timeRef
            text: root.vertical ? "00" : "00:00"
            font.family: root.timeFamily
            font.weight: root.weight
            font.pixelSize: 90
            font.variableAxes: ({ "wdth": root.fontWidth, "ROND": root.roundness })
        }

        TextMetrics {
            id: dateRef
            text: root.dateText
            font.family: root.textFamily
            font.weight: 350
            font.pixelSize: 20
        }

        TextMetrics {
            id: quoteRef
            text: root.quote
            font.family: root.textFamily
            font.weight: 350
            font.pixelSize: 16
        }

        Item {
            id: block

            // widest line wide; long quotes shrink
            readonly property real quoteWidth: Math.min(quoteRef.advanceWidth * root.quotePx / 16, root.width)
            readonly property real minutesY: timeTop.height + root.gap - Math.round(40 * root.fit)
            readonly property real timeBottom: root.vertical ? minutesY + timeMinutes.height : timeTop.height
            readonly property real dateY: timeBottom + root.gap - Math.round(20 * root.fit)
            readonly property real dateBottom: root.showDate ? dateY + dateLine.height : timeBottom
            readonly property real quoteY: dateBottom + root.gap

            anchors.centerIn: parent
            width: Math.max(timeTop.implicitWidth, root.showDate ? dateLine.implicitWidth : 0, root.hasQuote ? quoteWidth : 0)
            height: root.hasQuote ? quoteY + quoteLine.height : dateBottom

            ClockText {
                id: timeTop

                width: block.width
                horizontalAlignment: Text.AlignHCenter
                swap: true
                text: root.vertical ? root.hoursText.padStart(2, "0") : root.timeText
                font.family: root.timeFamily
                font.weight: root.weight
                font.pixelSize: root.timePx
                font.variableAxes: ({ "wdth": root.fontWidth, "ROND": root.roundness })
            }

            ClockText {
                id: timeMinutes

                y: block.minutesY
                width: block.width
                visible: root.vertical
                horizontalAlignment: root.alignment
                swap: true
                text: root.minutesText
                font.family: timeTop.font.family
                font.weight: timeTop.font.weight
                font.pixelSize: timeTop.font.pixelSize
                font.variableAxes: timeTop.font.variableAxes
            }

            ClockText {
                id: dateLine

                y: block.dateY
                width: block.width
                visible: root.showDate
                horizontalAlignment: root.alignment
                swap: true
                text: root.dateText
            }

            ClockText {
                id: quoteLine

                y: block.quoteY
                width: block.width
                visible: root.hasQuote
                horizontalAlignment: root.alignment
                text: root.quote
                fontSizeMode: Text.HorizontalFit
                minimumPixelSize: 9
                elide: Text.ElideRight
                font.pixelSize: root.quotePx
            }
        }
    }

    // one line: end-4's ClockText
    component ClockText: Text {
        id: line

        // slides out and in when the text changes (end-4's animateChange)
        property bool swap: false

        renderType: Text.NativeRendering
        verticalAlignment: Text.AlignVCenter
        textFormat: Text.PlainText
        color: root.ink
        font.family: root.textFamily
        font.weight: 350
        font.pixelSize: root.datePx
        style: Text.Raised
        styleColor: root.shadow

        transform: Translate {
            id: lift
        }

        Behavior on text {
            enabled: line.swap && root.animate && root.visible

            SequentialAnimation {
                alwaysRunToEnd: true

                ParallelAnimation {
                    NumberAnimation { target: lift; property: "y"; to: -6; duration: 150; easing.type: Easing.InSine }
                    NumberAnimation { target: line; property: "opacity"; to: 0; duration: 150; easing.type: Easing.InSine }
                }
                // the text changes here, while it can't be seen
                PropertyAction {}
                PropertyAction { target: lift; property: "y"; value: 6 }
                ParallelAnimation {
                    NumberAnimation { target: lift; property: "y"; to: 0; duration: 150; easing.type: Easing.OutSine }
                    NumberAnimation { target: line; property: "opacity"; to: 1; duration: 150; easing.type: Easing.OutSine }
                }
            }
        }
    }

    // Ported from end-4's dots-hyprland (GPL-3.0), ii/modules/ii/background/
    // widgets/clock/CookieQuote.qml. Quote pill under the cookie clock (and the
    // quote widget): Readex Pro between quotation marks, soft shadow. `unit`
    // scales (1 = end-4's); `maxWidth` (ours, 0 none) wraps, then elides.
    // Font: install-fonts.sh aluminium, else the theme's.
    component ClockQuote: Item {
        id: root

        property string text
        property real unit: 1
        property real maxWidth: 0
        property int maxLines: 3
        property bool shadow: true
        property color fill: Theme.secondaryContainer
        property color ink: Theme.secondaryContainerContent

        readonly property int padX: Math.round(8 * unit)
        readonly property int padY: Math.round(4 * unit)
        // what the line may take: the pill's width less its padding
        readonly property real room: maxWidth > 0 ? maxWidth - 2 * padX : 100000
        // quotation marks, slightly fainter (instead of end-4's big quote icon)
        readonly property string open: "\u201C"
        readonly property string close: "\u201D"
        readonly property string marked: "<font color=\"" + Theme.withAlpha(ink, 0.6) + "\">" + open + "</font>" + Markup.esc(text) + "<font color=\"" + Theme.withAlpha(ink, 0.6) + "\">" + close + "</font>"
        // Readex Pro, the reading font: the UI font when it isn't installed
        readonly property string reading: Qt.fontFamilies().includes("Readex Pro") ? "Readex Pro" : Theme.font
        // pill width at unit 1 on one line (+3 %): callers hold `unit` to box / this
        readonly property real wideAtOne: 1.03 * (2 * 8 + oneLine.advanceWidth)
        // shadow spill at unit 1, to leave room at window edges
        readonly property real shadowReach: 9.5

        implicitWidth: box.width
        implicitHeight: box.height

        TextMetrics {
            id: oneLine

            text: root.open + root.text + root.close
            font.family: root.reading
            font.pixelSize: 17
            font.variableAxes: ({ "wght": 450 })
        }

        RectangularShadow {
            anchors.fill: box
            visible: root.shadow
            radius: box.radius
            // end-4's DropShadow (radius 12, 2 px down, 30 % black)
            blur: 9 * root.unit
            spread: root.unit
            offset: Qt.vector2d(0, 2 * root.unit)
            color: Qt.rgba(0, 0, 0, 0.3)
            cached: true
        }

        Rectangle {
            id: box

            width: line.width + 2 * root.padX
            height: line.implicitHeight + 2 * root.padY
            radius: Theme.r(Math.round(12 * root.unit))
            color: root.fill

            Text {
                id: line

                anchors.centerIn: parent
                // line width, capped by maxWidth
                width: Math.min(implicitWidth, root.room)
                text: root.marked
                textFormat: Text.StyledText
                horizontalAlignment: Text.AlignLeft
                verticalAlignment: Text.AlignVCenter
                wrapMode: Text.Wrap
                maximumLineCount: root.maxLines
                elide: Text.ElideRight
                color: root.ink
                renderType: Text.NativeRendering
                font.family: root.reading
                font.pixelSize: Math.round(17 * root.unit)
                font.weight: Font.Normal
                // Readex Pro's weight axis, as end-4's StyledText sets it
                font.variableAxes: ({ "wght": 450 })
            }
        }
    }
}
