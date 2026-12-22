import QtQuick
import qs.common
import "E4CookieShape.js" as Shape

// end-4's cookie clock: a scalloped face with a soft shadow, a dial, hands,
// the time and the date. Ported from end-4's dots-hyprland (GPL-3.0),
// modules/ii/background/widgets/clock/CookieClock.qml (parts in
// E4CookieParts.qml), faces from rounded-polygon-qmljs (Apache-2.0,
// E4CookieShape.js). Shown by the desktop clock, the lock screen and the
// Settings preview. Options (Prefs.cookie*, Settings → Display):
//   sides       scallops; 4, 6, 7, 9, 12 are Material's cookies, 0 or 1 a circle
//   sine        end-4's older sine-wave face
//   rotate      the face turns slowly, the second hand glides
//   hourMarks   a disc with a bar per hour (dots or full dial only)
//   digits      hours over minutes in the middle (not with the numbers dial)
//   dial        none, dots, full, numbers
//   hourHand    none, classic, hollow, fill
//   minuteHand  none, classic, thin, medium, bold
//   secondHand  none, classic, line, dot
//   dateStyle   none, bubble, border, rect
// Drawn at 230 px and scaled to fit, with room for the shadow.
Item {
    id: root

    property var date: new Date()
    property bool seconds: true

    property int sides: Prefs.cookieSides
    property bool sine: Prefs.cookieSine
    property bool rotate: Prefs.cookieRotate
    property bool hourMarks: Prefs.cookieHourMarks
    property bool digits: Prefs.cookieDigits
    property string dial: Prefs.cookieDial
    property string hourHand: Prefs.cookieHourHand
    property string minuteHand: Prefs.cookieMinuteHand
    property string secondHand: Prefs.cookieSecondHand
    property string dateStyle: Prefs.cookieDate

    // their colBackground, colOnBackground, colBackgroundInfo and hand colours
    function mix(a, b, p) {
        return Qt.rgba(p * a.r + (1 - p) * b.r, p * a.g + (1 - p) * b.g, p * a.b + (1 - p) * b.b, p * a.a + (1 - p) * b.a);
    }
    // softer than end-4's in the dark: 30 % toward the panels' grey
    function soft(c) {
        return Theme.dark ? mix(c, Theme.surfaceContainer, 0.7) : c;
    }
    property color face: soft(Theme.primaryContainer)
    property color ink: soft(mix(Theme.secondary, Theme.primaryContainer, 0.15))
    property color info: soft(mix(Theme.primary, Theme.primaryContainer, 0.55))
    property color hourColour: soft(Theme.primary)
    property color minuteColour: soft(Theme.tertiary)
    property color secondColour: soft(Theme.primary)

    readonly property real r: Math.min(width, height) / 2
    // one of their pixels: 230 across, plus 8 each side for the shadow
    readonly property real k: Math.min(width, height) / 246
    // the shadow's empty border, for layouts that count it out
    readonly property real margin: 8 * root.k

    // their fonts: Space Grotesk, Google Sans Flex, Readex Pro
    // (install-fonts.sh); the shell's font where one is missing
    readonly property var installed: Qt.fontFamilies()
    function pick(names) {
        const have = names.filter(n => root.installed.indexOf(n) >= 0);
        return have.length > 0 ? have[0] : Theme.font;
    }
    readonly property string expressiveFont: pick(["Space Grotesk"])
    readonly property string titleFont: pick(["Google Sans Flex"])
    readonly property string readingFont: pick(["Readex Pro", "Google Sans Flex"])

    readonly property int clockHour: root.date.getHours() % 12
    readonly property int clockMinute: root.date.getMinutes()
    readonly property int clockSecond: root.date.getSeconds()
    // hours over minutes, and am/pm in 12 h
    readonly property string hoursText: {
        const h = Prefs.clock24h ? root.date.getHours() : (root.date.getHours() % 12 === 0 ? 12 : root.date.getHours() % 12);
        return (h < 10 ? "0" : "") + h;
    }
    readonly property string minutesText: (root.clockMinute < 10 ? "0" : "") + root.clockMinute
    readonly property string ampmText: Prefs.clock24h ? "" : Qt.formatDateTime(root.date, Prefs.ampm)
    // end-4's settings turn these off where they'd crowd the dial
    readonly property bool showMarks: root.hourMarks && (root.dial === "dots" || root.dial === "full")
    readonly property bool showDigits: root.digits && root.dial !== "numbers"

    Item {

        anchors.centerIn: parent
        width: 230 * root.k
        height: width

        // the face and its shadow (black, 30 %)
        E4CookieParts.Outline {
            id: cookie

            anchors.centerIn: parent
            width: 246 * root.k
            height: width
            inset: root.margin
            outline: root.sine ? Shape.sine(root.sides) : Shape.cookie(root.sides)
            morph: true
            color: root.face
            shadowColor: Qt.rgba(0, 0, 0, 0.3)
            shadowSigma: 2.7 * root.k

            RotationAnimation on rotation {
                running: root.rotate && root.visible
                from: 360
                to: 0
                duration: 30000
                loops: Animation.Infinite
            }

            Connections {
                target: root

                function onRotateChanged() {
                    if (!root.rotate)
                        cookie.rotation = 0;
                }
            }
        }

        E4CookieParts.Dial {
            anchors.fill: parent
            style: root.dial
            color: root.ink
            k: root.k
            fontFamily: root.readingFont
        }

        E4CookieParts.Fade {
            id: marksLoader

            anchors.centerIn: parent
            shown: root.showMarks

            sourceComponent: E4CookieParts.HourMarks {
                k: root.k
                discSize: 135 * (1.75 - 0.75 * marksLoader.opacity)
                color: root.ink
                markColor: root.mix(root.info, root.ink, 0.5)
            }
        }

        E4CookieParts.Fade {
            id: timeLoader

            anchors.centerIn: parent
            shown: root.showDigits
            scale: 1.4 - 0.4 * timeLoader.shown

            Behavior on scale {
                E4CookieParts.Move {}
            }

            sourceComponent: E4CookieParts.TimeColumn {
                k: root.k
                hours: root.hoursText
                minutes: root.minutesText
                ampm: root.ampmText
                onDisc: root.showMarks
                color: root.info
                fontFamily: root.expressiveFont
            }
        }

        E4CookieParts.Fade {
            anchors.fill: parent
            z: 1
            shown: root.minuteHand !== "none"

            sourceComponent: E4CookieParts.MinuteHand {
                k: root.k
                clockMinute: root.clockMinute
                style: root.minuteHand
                color: root.minuteColour
            }
        }

        E4CookieParts.Fade {
            anchors.fill: parent
            z: root.hourHand === "hollow" ? 0 : 2
            shown: root.hourHand !== "none"

            sourceComponent: E4CookieParts.HourHand {
                k: root.k
                clockHour: root.clockHour
                clockMinute: root.clockMinute
                style: root.hourHand
                color: root.hourColour
            }
        }

        E4CookieParts.Fade {
            anchors.fill: parent
            z: root.secondHand === "line" ? 2 : 3
            shown: root.seconds && root.secondHand !== "none"

            sourceComponent: E4CookieParts.SecondHand {
                k: root.k
                clockSecond: root.clockSecond
                style: root.secondHand
                color: root.secondColour
                glide: root.rotate
            }
        }

        // the pin
        E4CookieParts.Fade {
            anchors.centerIn: parent
            z: 4
            shown: root.minuteHand !== "bold"

            sourceComponent: Rectangle {
                implicitWidth: 6 * root.k
                implicitHeight: implicitWidth
                radius: width / 2
                color: root.minuteHand === "medium" ? root.face : root.minuteColour
            }
        }

        E4CookieParts.Fade {
            anchors.fill: parent
            shown: root.dateStyle !== "none"

            sourceComponent: E4CookieParts.DateIndicator {
                k: root.k
                date: root.date
                style: root.dateStyle
                seconds: root.seconds
                expressive: root.expressiveFont
                title: root.titleFont
                info: root.info
                dayFill: root.soft(Theme.tertiaryContainer)
                dayInk: root.soft(Theme.tertiaryContainerContent)
                monthFill: root.soft(Theme.secondaryContainer)
                monthInk: root.soft(Theme.secondaryContainerContent)
                // their colSecondaryContainerHover mixed 50:50 with the info colour
                labelFill: root.mix(root.info, root.soft(root.mix(Theme.secondaryContainer, Theme.secondaryContainerContent, 0.9)), 0.5)
                labelInk: Theme.withAlpha(root.soft(root.mix(Theme.secondary, Theme.outline, 0.85)), 0.85)
            }
        }
    }
}

