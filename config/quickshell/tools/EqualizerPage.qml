import QtQuick
import Quickshell
import qs.common
import qs.services
import qs.widgets

// The Equalizer tool (services/Equalizer.qml, eq.sh): ten bands 31 Hz-16 kHz (drag, wheel nudges 1 dB), presets, and Auto (a preset per song genre).
// On, it is a virtual speaker in front of yours; off, nothing of it runs.
Column {
    id: root

    // the gains while a band is dragged, before they're sent
    property var draft: null
    readonly property var gains: draft ?? (Equalizer.state.gains ?? [])

    signal back

    function send(g) {
        draft = null;
        Equalizer.run(["set"].concat(g.map(x => String(Math.round(x)))));
    }

    spacing: 14

    Component.onCompleted: Equalizer.refresh()

    // ── Header ────────────────────────────────────────────────────────────
    Item {
        width: parent.width
        height: 30

        BarButton {
            anchors.verticalCenter: parent.verticalCenter
            icon: "\u{F0141}"
            text: "Equalizer"
            onClicked: root.back()
        }

        // reset to default (every band 0 = Flat); shown while any band isn't
        BarButton {
            anchors.right: power.left
            anchors.rightMargin: 4
            anchors.verticalCenter: parent.verticalCenter
            visible: (Equalizer.state.gains ?? []).some(g => Number(g) !== 0)
            icon: "\u{F0450}"
            text: "Reset"
            tooltip: "Every band back to 0 (Flat)"
            onClicked: Equalizer.run(["preset", "flat"])
        }

        BarButton {
            id: power
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            icon: Equalizer.state.on ? "\u{F0BBA}" : "\u{F0BB9}"
            text: Equalizer.state.on ? "On" : "Off"
            active: Equalizer.state.on
            onClicked: Equalizer.run([Equalizer.state.on ? "off" : "on"])
        }
    }

    Label {
        width: parent.width
        wrapMode: Text.WordWrap
        text: Equalizer.state.on ? "Everything that plays goes through it. Off puts your speaker back as it was."
            : "Off. On, it becomes the speaker everything plays into, in front of yours (PipeWire's own filter, nothing to install)."
        font.pixelSize: 11
        font.weight: Font.Normal
        color: Theme.textMuted
    }

    // ── The bands ─────────────────────────────────────────────────────────
    Rectangle {
        width: parent.width
        height: 210
        radius: 18
        color: Theme.tileFill
        opacity: Equalizer.state.on ? 1 : 0.6

        Row {
            id: bands

            anchors.centerIn: parent
            spacing: (parent.width - 32 - 10 * 24) / 9

            Repeater {
                model: 10

                Column {
                    id: band

                    required property int index
                    readonly property real gain: Number(root.gains[index] ?? 0)

                    spacing: 6

                    Label {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: (band.gain > 0 ? "+" : "") + Math.round(band.gain)
                        font.pixelSize: 10
                        font.weight: Font.Bold
                        color: band.gain === 0 ? Theme.textMuted : Theme.primary
                    }

                    Item {
                        id: track
                        width: 24
                        height: 140

                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: 6
                            height: parent.height
                            radius: 3
                            color: Theme.withAlpha(Theme.text, 0.1)
                        }

                        // the middle, 0 dB
                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: parent.height / 2
                            width: 14
                            height: 1
                            color: Theme.withAlpha(Theme.text, 0.3)
                        }

                        // from 0 dB to the gain
                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: 6
                            radius: 3
                            y: band.gain >= 0 ? knob.y + knob.height / 2 : parent.height / 2
                            height: Math.abs(parent.height / 2 - (knob.y + knob.height / 2))
                            color: Theme.primary
                        }

                        Rectangle {
                            id: knob
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: 20
                            height: 20
                            radius: 10
                            y: (1 - (band.gain + 12) / 24) * (track.height - height)
                            color: Theme.primary
                            border.width: 3
                            border.color: Theme.surfaceContainerHigh
                        }

                        MouseArea {
                            anchors.fill: parent
                            anchors.margins: -6
                            cursorShape: Qt.SizeVerCursor
                            function to(y) {
                                const v = Math.round((1 - Math.max(0, Math.min(1, (y - 10) / (track.height - 20)))) * 24 - 12);
                                const g = root.gains.slice();
                                g[band.index] = v;
                                root.draft = g;
                            }
                            onPressed: m => to(m.y - 6)
                            onPositionChanged: m => { if (pressed) to(m.y - 6); }
                            onReleased: root.send(root.draft ?? root.gains)
                            onWheel: w => {
                                const g = root.gains.slice();
                                g[band.index] = Math.max(-12, Math.min(12, Math.round(g[band.index]) + (w.angleDelta.y > 0 ? 1 : -1)));
                                root.send(g);
                            }
                        }
                    }

                    Label {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: Equalizer.freqs[band.index]
                        font.pixelSize: 10
                        color: Theme.textMuted
                    }
                }
            }
        }
    }

    // ── Presets ───────────────────────────────────────────────────────────
    Flow {
        width: parent.width
        spacing: 6

        Repeater {
            model: Equalizer.state.presets ?? []

            Choice {
                required property string modelData
                text: modelData.charAt(0).toUpperCase() + modelData.slice(1)
                selected: Equalizer.state.preset === modelData
                onClicked: Equalizer.run(["preset", modelData])
            }
        }

        Choice {
            visible: Equalizer.state.preset === "custom"
            text: "Your own"
            selected: true
        }
    }

    Rectangle {
        width: parent.width
        height: autoRow.implicitHeight + 20
        radius: 16
        color: Equalizer.state.auto ? Theme.withAlpha(Theme.primary, 0.14) : Theme.tileFill

        Row {
            id: autoRow
            x: 14
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - 28
            spacing: 10

            Icon {
                anchors.verticalCenter: parent.verticalCenter
                text: "\u{F0068}"
                font.pixelSize: 18
                color: Equalizer.state.auto ? Theme.primary : Theme.textMuted
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 40
                spacing: 1

                Label {
                    text: "Auto: " + (Equalizer.state.auto ? "on" : "off")
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                }

                Label {
                    width: parent.width
                    wrapMode: Text.WordWrap
                    text: "A preset for each song from its genre, as the player gives it, or words in its title: a podcast gets Voice, a lofi mix Loudness."
                    font.pixelSize: 11
                    font.weight: Font.Normal
                    color: Theme.textMuted
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: Equalizer.run(["auto", Equalizer.state.auto ? "off" : "on"])
        }
    }
}
