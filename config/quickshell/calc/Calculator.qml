import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.common
import qs.widgets
import qs.services

// Calculator window (Super+C), under the bar; view in CalcView, maths in
// services/Calc.qml. Esc or a click outside closes.
DropWindow {
    id: root

    open: Bus.card === "calc" && onScreen
    cardView: view

    WlrLayershell.namespace: "auch-calc"

    HyprlandFocusGrab {
        active: root.open
        windows: [root]
        onCleared: if (Bus.card === "calc") Bus.card = ""
    }

    CalcView {
        id: view
        open: root.open
    }

    // Calculator view.
    //   Enter        copy the answer and close (on a history row: that one)
    //   Shift+Enter  continue from the answer
    //   Up/Down      history; Tab puts that sum back
    //   Delete       forget a history row
    //   Esc          close
    component CalcView: Rectangle {
        id: view

        property bool open: false
        // hanging from the strip: the frame draws the surface
        property bool bare: false
        // -1: the field's answer; 0+: a history row
        property int current: -1
        // Enter before the answer arrived: "copy" or "go", done when it does
        property string pending: ""
        readonly property int rowHeight: 40
        readonly property int visibleRows: 6
        readonly property var history: Calc.history

        function close() {
            Bus.card = "";
        }

        function move(by) {
            current = Math.max(-1, Math.min(history.length - 1, current + by));
            if (current >= 0)
                list.positionViewAtIndex(current, ListView.Contain);
        }

        function copyRow(i) {
            const h = history[i];
            if (!h)
                return;
            Calc.copy(h.result);
            close();
        }

        function accept(keepGoing) {
            if (current >= 0) {
                const h = history[current];
                if (!h)
                    return;
                if (keepGoing) {
                    field.text = Calc.plain(h.result);   // resets current to -1
                    field.cursorPosition = field.text.length;
                } else {
                    copyRow(current);
                }
                return;
            }
            // wait for this text's answer
            Calc.settle();
            if (!Calc.ready) {
                pending = keepGoing ? "go" : "copy";
                return;
            }
            pending = "";
            if (!Calc.result || Calc.error)
                return;
            Calc.remember();
            if (keepGoing) {
                field.text = Calc.plain(Calc.result);
                field.cursorPosition = field.text.length;
            } else {
                Calc.copy(Calc.result);
                close();
            }
        }

        Connections {
            target: Calc
            function onAnswered() {
                if (view.pending && Calc.ready)
                    view.accept(view.pending === "go");
            }
        }

        onOpenChanged: {
            if (open) {
                Calc.checkEngine();
                field.text = "";
                current = -1;
                pending = "";
                field.forceActiveFocus();
            }
        }

        width: 560
        height: column.implicitHeight + 28
        radius: 30
        color: bare ? "transparent" : Theme.cardFill
        border.color: Theme.islandBorder
        border.width: bare ? 0 : 1
        opacity: view.open || view.bare ? 1 : 0
        transform: Translate {
            y: view.open || view.bare ? 0 : -12
            Behavior on y {
                NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
            }
        }
        Behavior on opacity {
            NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
        }

        Column {
            id: column

            x: 14
            y: 14
            width: parent.width - 28
            spacing: 10

            // ── The sum ───────────────────────────────────────────────────
            Search.Box {
                width: parent.width
                height: 52
                radius: height / 2
                focused: field.activeFocus && view.current < 0

                Icon {
                    id: sign
                    x: 18
                    anchors.verticalCenter: parent.verticalCenter
                    text: "\u{F00EC}"
                    font.pixelSize: 19
                    color: Theme.primary
                }

                TextInput {
                    id: field

                    anchors.left: sign.right
                    anchors.leftMargin: 14
                    anchors.right: engine.left
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    color: Theme.text
                    selectionColor: Theme.withAlpha(Theme.primary, 0.4)
                    selectedTextColor: Theme.text
                    font.family: Theme.font
                    font.pixelSize: 17
                    font.weight: Font.Medium
                    font.features: ({ "tnum": 1 })
                    clip: true
                    focus: view.open

                    onTextChanged: {
                        view.current = -1;
                        view.pending = "";
                        Calc.evaluate(text);
                    }

                    Keys.onPressed: event => {
                        const shift = event.modifiers & Qt.ShiftModifier;
                        if (event.key === Qt.Key_Escape) {
                            view.close();
                        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                            view.accept(shift);
                        } else if (event.key === Qt.Key_Down) {
                            view.move(1);
                        } else if (event.key === Qt.Key_Up) {
                            view.move(-1);
                        } else if (event.key === Qt.Key_Tab && view.current >= 0) {
                            field.text = view.history[view.current].expr;
                            field.cursorPosition = field.text.length;
                        } else if (event.key === Qt.Key_Delete && view.current >= 0) {
                            Calc.forget(view.current);
                            view.current = Math.min(view.current, view.history.length - 1);
                        } else {
                            return;
                        }
                        event.accepted = true;
                    }

                    Search.Hint {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: field.text === ""
                        pixelSize: 17
                        parts: ["Type a sum"]
                    }
                }

                // engine: qalc or built-in
                Rectangle {
                    id: engine
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    width: engineText.implicitWidth + 16
                    height: 22
                    radius: 11
                    color: Theme.tileFillHigh

                    Label {
                        id: engineText
                        anchors.centerIn: parent
                        text: Calc.hasQalc ? "qalc" : "basic"
                        font.pixelSize: 10
                        font.weight: Font.Bold
                        color: Theme.textMuted
                    }
                }
            }

            // ── The answer ────────────────────────────────────────────────
            Item {
                width: parent.width
                height: 58

                Label {
                    id: answer

                    anchors.left: parent.left
                    anchors.leftMargin: 18
                    anchors.right: copyHint.left
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    elide: Text.ElideRight
                    text: Calc.error ? Calc.error : Calc.result ? (Calc.approximate ? "≈ " : "= ") + Calc.result : field.text === "" ? (Calc.hasQalc ? "2^10 · 15% of 80 · 10 km to mi · 50 USD to EUR" : "2^10 · 15% of 80 · sqrt 2 · sin 30°") : ""
                    font.pixelSize: Calc.result && !Calc.error ? 30 : 13
                    font.weight: Calc.result && !Calc.error ? Font.DemiBold : Font.Normal
                    color: Calc.error ? Theme.error : Calc.result ? (view.current < 0 ? Theme.primary : Theme.text) : Theme.withAlpha(Theme.textMuted, 0.7)
                }

                Label {
                    id: copyHint
                    anchors.right: parent.right
                    anchors.rightMargin: 18
                    anchors.verticalCenter: parent.verticalCenter
                    visible: Calc.result !== "" && !Calc.error && view.current < 0
                    text: "↵ copy"
                    font.pixelSize: Theme.smallSize
                    color: Theme.textMuted
                }

                MouseArea {
                    anchors.fill: parent
                    enabled: Calc.result !== "" && !Calc.error
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        view.current = -1;
                        view.accept(false);
                    }
                }
            }

            // ── History ───────────────────────────────────────────────────
            Item {
                width: parent.width
                height: 20
                visible: view.history.length > 0

                Label {
                    x: 18
                    anchors.verticalCenter: parent.verticalCenter
                    text: "History"
                    font.pixelSize: Theme.smallSize
                    font.weight: Font.DemiBold
                    color: Theme.textMuted
                }

                Label {
                    anchors.right: parent.right
                    anchors.rightMargin: 18
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Clear"
                    font.pixelSize: Theme.smallSize
                    color: clearArea.containsMouse ? Theme.error : Theme.textMuted

                    MouseArea {
                        id: clearArea
                        anchors.fill: parent
                        anchors.margins: -6
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            Calc.clearHistory();
                            view.current = -1;
                            field.forceActiveFocus();
                        }
                    }
                }
            }

            ListView {
                id: list

                width: parent.width
                height: Math.min(view.history.length, view.visibleRows) * view.rowHeight
                visible: view.history.length > 0
                clip: true
                model: view.history
                currentIndex: view.current
                // a new model resets the list index: rebind
                onModelChanged: currentIndex = Qt.binding(() => view.current)
                highlightMoveDuration: 120
                boundsBehavior: Flickable.StopAtBounds

                highlight: Rectangle {
                    radius: 14
                    color: Theme.withAlpha(Theme.primary, 0.14)
                    visible: view.current >= 0
                }

                delegate: Item {
                    id: row

                    required property var modelData
                    required property int index
                    readonly property bool selected: index === view.current

                    width: ListView.view.width
                    height: view.rowHeight

                    Label {
                        anchors.left: parent.left
                        anchors.leftMargin: 18
                        anchors.right: result.left
                        anchors.rightMargin: 16
                        anchors.verticalCenter: parent.verticalCenter
                        text: row.modelData.expr
                        elide: Text.ElideRight
                        font.pixelSize: 13
                        font.weight: Font.Normal
                        color: Theme.textMuted
                    }

                    Label {
                        id: result
                        anchors.right: forget.left
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(implicitWidth, row.width * 0.5)
                        horizontalAlignment: Text.AlignRight
                        text: "= " + row.modelData.result
                        elide: Text.ElideLeft
                        font.pixelSize: 14
                        font.weight: Font.DemiBold
                        color: row.selected ? Theme.primary : Theme.text
                    }

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: view.current = row.index
                        onClicked: view.copyRow(row.index)
                    }

                    Icon {
                        id: forget
                        anchors.right: parent.right
                        anchors.rightMargin: 14
                        anchors.verticalCenter: parent.verticalCenter
                        width: 18
                        text: "\u{F0156}"
                        font.pixelSize: 13
                        color: forgetArea.containsMouse ? Theme.error : Theme.textMuted
                        opacity: row.selected ? 1 : 0

                        MouseArea {
                            id: forgetArea
                            anchors.fill: parent
                            anchors.margins: -6
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                Calc.forget(row.index);
                                view.current = Math.min(view.current, view.history.length - 1);
                            }
                        }
                    }
                }
            }

            // ── Keys ──────────────────────────────────────────────────────
            Row {
                anchors.right: parent.right
                rightPadding: 6
                spacing: 14

                Repeater {
                    model: [["↵", "copy"], ["⇧↵", "go on from it"], ["↑ ↓", "history"], ["esc", "close"]]

                    Row {
                        required property var modelData
                        spacing: 5

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: key.implicitWidth + 10
                            height: 18
                            radius: 6
                            color: Theme.tileFillHigh

                            Label {
                                id: key
                                anchors.centerIn: parent
                                text: modelData[0]
                                font.pixelSize: 10
                                font.weight: Font.Bold
                                color: Theme.textMuted
                            }
                        }

                        Label {
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData[1]
                            font.pixelSize: 10
                            font.weight: Font.Normal
                            color: Theme.textMuted
                        }
                    }
                }
            }
        }
    }
}
