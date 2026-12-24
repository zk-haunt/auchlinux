import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.common as Our
import qs.games.kit

// Games (Super+Y, or the tools card): impasto's eleven games (GPL-3.0) in a
// window. The shelf shows each best; arrows/Enter or a click start one. In a
// game: score and best above, R new round, Esc to shelf, again closes.
// Bests in games.json (GamesService). Frame after impasto's panel.
PanelWindow {
    id: root

    required property ShellScreen modelData

    readonly property bool here: Quickshell.screens.length === 1 || Hyprland.focusedMonitor?.name === modelData.name
    readonly property bool open: Our.Bus.card === "games" && here
    readonly property string playing: GamesService.playing
    readonly property var game: GamesService.entry(playing)
    readonly property int pad: Theme.panelPadding

    // card size: the shelf's, or the board plus strip
    readonly property real cardW: game ? game.width + 2 * pad : 640
    readonly property real cardH: game ? game.height + GamesService.stripHeight + GamesService.stripGap + 2 * pad : 560

    function close() {
        GamesService.leave();
        if (Our.Bus.card === "games")
            Our.Bus.card = "";
    }

    screen: modelData
    visible: open
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.namespace: "auch-games"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    onOpenChanged: if (open) scope.forceActiveFocus()

    // scrim: a click closes
    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.45)

        MouseArea {
            anchors.fill: parent
            onClicked: root.close()
        }
    }

    Rectangle {
        id: card

        anchors.centerIn: parent
        width: root.cardW
        height: root.cardH
        radius: 26
        color: Theme.island
        border.width: 1
        border.color: Theme.hairline

        Behavior on width {
            NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
        }
        Behavior on height {
            NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
        }

        // keep clicks on the card
        MouseArea {
            anchors.fill: parent
        }

        FocusScope {
            id: scope

            anchors.fill: parent
            anchors.margins: root.pad
            focus: true

            Keys.onEscapePressed: {
                if (root.playing !== "")
                    GamesService.leave();
                else
                    root.close();
            }

            Loader {
                anchors.fill: parent
                focus: true
                active: root.open
                sourceComponent: root.playing === "" ? shelf : frame
                onLoaded: item.forceActiveFocus()
            }
        }
    }

    // ── The shelf ─────────────────────────────────────────────────────────
    Component {
        id: shelf

        FocusScope {
            id: page

            property int current: Math.max(0, GamesService.catalogue.findIndex(g => g.id === GamesService.lastOpened))
            readonly property int columns: 3

            function play(i) {
                const g = GamesService.catalogue[i];
                if (g)
                    GamesService.open(g.id);
            }
            function step(d) {
                current = Math.max(0, Math.min(GamesService.catalogue.length - 1, current + d));
            }

            Keys.onLeftPressed: step(-1)
            Keys.onRightPressed: step(1)
            Keys.onUpPressed: step(-columns)
            Keys.onDownPressed: step(columns)
            Keys.onReturnPressed: play(current)
            Keys.onEnterPressed: play(current)
            Keys.onSpacePressed: play(current)

            Text {
                id: heading
                text: "Games"
                font.family: Theme.fontFamily
                font.pixelSize: 22
                font.weight: Font.Bold
                color: Theme.text
            }
            Text {
                anchors.right: parent.right
                anchors.verticalCenter: heading.verticalCenter
                text: "Arrows and Enter  ·  Esc closes"
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.textMuted
            }

            Grid {
                anchors.top: heading.bottom
                anchors.topMargin: 16
                width: parent.width
                columns: page.columns
                spacing: 10

                Repeater {
                    model: GamesService.catalogue

                    Rectangle {
                        id: tile

                        required property var modelData
                        required property int index
                        readonly property color tint: GamesService.tintOf(modelData.id)
                        readonly property bool picked: page.current === index

                        width: (page.width - 2 * 10) / page.columns
                        height: 104
                        radius: Theme.radiusMedium
                        color: tileArea.containsMouse ? Theme.surfaceHoverIn(null) : Theme.surfaceIn(null)
                        border.width: picked ? 2 : 1
                        border.color: picked ? tint : Theme.borderIn(null)

                        Behavior on color {
                            ColorAnimation { duration: Theme.durationFast }
                        }

                        Rectangle {
                            id: badge
                            x: 14
                            y: 14
                            width: 40
                            height: 40
                            radius: 11
                            color: Qt.rgba(tile.tint.r, tile.tint.g, tile.tint.b, 0.2)

                            Text {
                                anchors.centerIn: parent
                                text: tile.modelData.icon
                                font.family: Theme.fontMono
                                font.pixelSize: 21
                                color: tile.tint
                            }
                        }

                        Column {
                            x: 14
                            anchors.top: badge.bottom
                            anchors.topMargin: 8
                            width: parent.width - 28
                            spacing: 1

                            Text {
                                width: parent.width
                                text: tile.modelData.name
                                elide: Text.ElideRight
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeMedium
                                font.weight: Font.DemiBold
                                color: Theme.text
                            }
                            Text {
                                width: parent.width
                                text: GamesService.played(tile.modelData.id) ? "Best " + GamesService.bestOf(tile.modelData.id) + " " + tile.modelData.unit : "Not played yet"
                                elide: Text.ElideRight
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.fontSizeLabel
                                color: Theme.textMuted
                            }
                        }

                        MouseArea {
                            id: tileArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: page.current = tile.index
                            onClicked: page.play(tile.index)
                        }
                    }
                }
            }
        }
    }

    // ── A game ────────────────────────────────────────────────────────────
    Component {
        id: frame

        FocusScope {
            id: round

            property bool beaten: false
            readonly property var played: board.game
            readonly property bool over: played ? played.over : false
            readonly property int score: played ? played.score : 0
            readonly property bool byMoves: root.game ? root.game.lower : false

            function again() {
                beaten = false;
                if (played)
                    played.restart();
                board.forceActiveFocus();
            }

            Keys.onPressed: event => {
                const again = event.key === Qt.Key_R || (round.over && (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space));
                if (!again)
                    return;
                round.again();
                event.accepted = true;
            }

            Connections {
                target: round.played
                function onFinished(score: int): void {
                    round.beaten = GamesService.record(root.playing, score);
                }
            }

            // strip: back, name, score, best
            Item {
                id: strip

                width: parent.width
                height: GamesService.stripHeight

                Rectangle {
                    id: backBtn
                    anchors.verticalCenter: parent.verticalCenter
                    width: backRow.implicitWidth + 16
                    height: parent.height
                    radius: height / 2
                    color: backArea.containsMouse ? Theme.surfaceHoverIn(null) : "transparent"

                    Row {
                        id: backRow
                        anchors.centerIn: parent
                        spacing: 6
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "\u{F0141}"
                            font.family: Theme.fontMono
                            font.pixelSize: 16
                            color: Theme.text
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.game?.name ?? ""
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeMedium
                            font.weight: Font.DemiBold
                            color: Theme.text
                        }
                    }
                    MouseArea {
                        id: backArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: GamesService.leave()
                    }
                }

                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 14

                    Text {
                        id: tally
                        text: (round.byMoves ? "Moves " : "Score ") + round.score
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.fontSizeSmall
                        font.weight: Font.DemiBold
                        color: Theme.text

                        Connections {
                            target: round
                            function onScoreChanged(): void {
                                if (round.score !== 0)
                                    beat.restart();
                            }
                        }
                        NumberAnimation {
                            id: beat
                            target: tally
                            property: "scale"
                            from: 1.22
                            to: 1
                            duration: 220
                            easing.type: Easing.OutBack
                        }
                    }
                    Text {
                        visible: GamesService.played(root.playing)
                        text: "Best " + GamesService.bestOf(root.playing)
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.fontSizeSmall
                        color: Theme.textMuted
                    }
                }
            }

            Item {
                anchors.top: strip.bottom
                anchors.topMargin: GamesService.stripGap
                anchors.bottom: parent.bottom
                width: parent.width

                GameBoard {
                    id: board
                    anchors.fill: parent
                    focus: true
                    gameId: root.playing
                    tint: GamesService.tintOf(root.playing)
                }

                // the round's end
                Rectangle {
                    anchors.fill: parent
                    visible: opacity > 0
                    opacity: round.over ? 1 : 0
                    radius: Theme.radiusMedium
                    color: Theme.scrim

                    Behavior on opacity {
                        NumberAnimation { duration: Theme.durationMedium; easing.type: Theme.easing }
                    }

                    Burst {
                        id: fanfare
                        anchors.centerIn: parent
                        tint: Theme.indicatorWarn
                        spread: 120
                        sparks: 10
                        span: 620
                    }
                    Connections {
                        target: round
                        function onBeatenChanged(): void {
                            if (round.beaten)
                                fanfare.play();
                        }
                    }

                    Rectangle {
                        anchors.centerIn: parent
                        width: ending.implicitWidth + 56
                        height: ending.implicitHeight + 36
                        radius: Theme.radiusLarge
                        color: Theme.island
                        border.width: 1
                        border.color: round.beaten ? Theme.indicatorWarn : Theme.borderIn(null)
                        scale: round.over ? 1 : 0.92

                        Behavior on scale {
                            NumberAnimation { duration: 260; easing.type: Easing.OutBack }
                        }

                        Column {
                            id: ending
                            anchors.centerIn: parent
                            spacing: 10

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: round.byMoves ? "Solved" : "Game over"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeLarge
                                font.weight: Font.DemiBold
                                color: Theme.text
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: round.beaten ? "★ New best · " + round.score : (round.byMoves ? "Moves " : "Score ") + round.score
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.fontSizeMedium
                                color: round.beaten ? Theme.indicatorWarn : Theme.textMuted
                            }
                            Row {
                                anchors.horizontalCenter: parent.horizontalCenter
                                spacing: 8

                                Repeater {
                                    model: [["Again  R", true], ["Games  Esc", false]]

                                    Rectangle {
                                        required property var modelData
                                        width: endText.implicitWidth + 24
                                        height: 30
                                        radius: 15
                                        color: modelData[1] ? (endArea.containsMouse ? Theme.accentHover : Theme.accent) : (endArea.containsMouse ? Theme.surfaceHoverIn(null) : Theme.surfaceIn(null))

                                        Text {
                                            id: endText
                                            anchors.centerIn: parent
                                            text: parent.modelData[0]
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.fontSizeSmall
                                            font.weight: Font.DemiBold
                                            color: parent.modelData[1] ? Our.Theme.primaryContent : Theme.text
                                        }
                                        MouseArea {
                                            id: endArea
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: parent.modelData[1] ? round.again() : GamesService.leave()
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
