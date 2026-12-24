import QtQuick
import QtQuick.Effects
import qs.common

// Quote widget: your own line (`text`, set in the editor).
//   pill   end-4's pill (ClockQuote), sized to the box
//   plain  on the wallpaper, white with a shadow
//   card   on a card, accent quotation marks
Item {
    id: root

    property var config
    readonly property string style: config?.style ?? "pill"
    readonly property string quote: (config?.text ?? "").trim()
    // an empty one says how to fill it, dimmed
    readonly property string shown: quote !== "" ? quote : "Write one: Super+Shift+D, then Text"
    readonly property real dim: quote !== "" ? 1 : 0.55
    // Readex Pro, end-4's reading font, when it is installed
    readonly property string reading: Qt.fontFamilies().includes("Readex Pro") ? "Readex Pro" : Theme.font

    // ── pill ──────────────────────────────────────────────────────────────
    ClockFace.ClockQuote {
        id: pill

        // as big as fits: by height for one line, by width for the quote; long
        // ones wrap up to three lines
        readonly property real fit: Math.min(root.height * 0.8 / 32, root.width * 0.92 / Math.max(1, pill.wideAtOne))

        anchors.centerIn: parent
        visible: root.style === "pill"
        opacity: root.dim
        text: root.shown
        unit: Math.max(0.7, Math.min(3, fit))
        maxWidth: root.width * 0.92
    }

    // ── plain and card ────────────────────────────────────────────────────
    WidgetCard {
        visible: root.style === "card"
    }

    Row {
        id: plain

        readonly property real size: Math.max(12, Math.min(root.height * 0.3, 40))

        anchors.centerIn: parent
        width: root.width - 2 * Math.round(root.height * 0.18)
        visible: root.style === "plain" || root.style === "card"
        spacing: Math.round(size * 0.35)
        opacity: root.dim
        layer.enabled: root.style === "plain"
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowBlur: 0.7
            shadowColor: Qt.rgba(0, 0, 0, 0.6)
            shadowVerticalOffset: 2
        }

        Text {
            width: plain.width
            anchors.verticalCenter: parent.verticalCenter
            // own-size quotation marks, fainter (accent on the card)
            text: "<font color=\"" + (root.style === "plain" ? Qt.rgba(1, 1, 1, 0.65) : Theme.primary) + "\">\u201C</font>" + Markup.esc(root.shown) + "<font color=\"" + (root.style === "plain" ? Qt.rgba(1, 1, 1, 0.65) : Theme.primary) + "\">\u201D</font>"
            textFormat: Text.StyledText
            wrapMode: Text.Wrap
            maximumLineCount: Math.max(1, Math.floor(root.height * 0.9 / (plain.size * 1.3)))
            elide: Text.ElideRight
            font.family: root.reading
            font.pixelSize: Math.round(plain.size)
            font.variableAxes: ({ "wght": 450 })
            color: root.style === "plain" ? "white" : Theme.text
        }
    }
}
