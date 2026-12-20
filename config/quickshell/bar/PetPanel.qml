import QtQuick
import Quickshell
import qs.common
import qs.services
import qs.widgets
import qs.pets

// The pet's hub (Bus.card "pet", opened from BarPet.qml; after
// dhrruvsharma's mochi): who it is and how it's doing, a box to ask it
// things, its tricks, what you used lately, and looking after it. The family
// (services/Pet.qml, after impasto's pets) lists every pet, which is out,
// Bring out, and a name to change, only with two or more in it. Who's in the
// family, their names and whether Care shows: Settings → Appearance → Pets.
//
//   Ask: an app or anything the launcher finds (Enter opens the launcher
//   with it), ">command", "=sum", "?search", or "remind in 10m tea" /
//   "10m tea", which it does itself.
Column {
    id: root

    property bool editing: false
    property bool teaching: false

    spacing: 14

    function ask(text) {
        const t = String(text).trim();
        if (!t)
            return;
        if (/^(remind\b|in\s+\d|\d+\s*(s|m|h|sec|min|hr)\b)/i.test(t)) {
            if (Pet.remind(t)) {
                askInput.text = "";
                return;
            }
        }
        Bus.launcherText = t;
        Bus.show("launcher");
    }

    // ── Who it is ─────────────────────────────────────────────────────────
    Item {
        width: parent.width
        height: 84

        Rectangle {
            id: avatar
            width: 84
            height: 84
            radius: 20
            color: Theme.tileFill

            BarPet {
                anchors.centerIn: parent
                shown: Bus.card === "pet"
                patOnClick: true
                size: 50
                width: 74
                height: 70
            }
        }

        Column {
            x: avatar.width + 16
            width: parent.width - x - 40
            anchors.verticalCenter: parent.verticalCenter
            spacing: 5

            Label {
                text: Pet.name
                font.pixelSize: 20
                font.weight: Font.Bold
            }

            Label {
                text: Pet.egg ? "an egg  ·  it hatches at its first meal or game" : Pet.mood
                font.pixelSize: Theme.smallSize
                color: Theme.primary
            }

            Label {
                text: "“" + Pet.line + "”"
                font.pixelSize: Theme.smallSize
                font.italic: true
                color: Theme.textMuted
            }
        }

        BarButton {
            anchors.right: parent.right
            anchors.top: parent.top
            icon: "\u{F0156}"
            onClicked: Bus.card = ""
        }
    }

    // ── Ask ───────────────────────────────────────────────────────────────
    Rectangle {
        width: parent.width
        height: 44
        radius: 14
        color: Theme.tileFill
        border.width: askInput.activeFocus ? 2 : 1
        border.color: askInput.activeFocus ? Theme.primary : Theme.islandBorder

        Icon {
            x: 14
            anchors.verticalCenter: parent.verticalCenter
            text: "\u{F0349}"
            font.pixelSize: 16
            color: Theme.textMuted
        }

        TextInput {
            id: askInput
            x: 40
            width: parent.width - 54
            anchors.verticalCenter: parent.verticalCenter
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: Theme.textSize + 1
            clip: true
            selectByMouse: true
            focus: Bus.card === "pet"
            onAccepted: root.ask(text)
            Keys.onEscapePressed: Bus.card = ""

            Label {
                anchors.verticalCenter: parent.verticalCenter
                visible: askInput.text === ""
                text: "Ask " + Pet.name + ": an app, >command, =sum, ?search, remind in 10m…"
                color: Theme.textMuted
                font.pixelSize: Theme.textSize
            }
        }
    }

    // ── Tricks ────────────────────────────────────────────────────────────
    Item {
        width: parent.width
        height: 26

        Label {
            anchors.verticalCenter: parent.verticalCenter
            text: "TRICKS"
            font.pixelSize: 10
            font.weight: Font.Bold
            font.letterSpacing: 1.2
            color: Theme.textMuted
        }

        Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6

            BarButton {
                visible: root.editing && Pet.hidden.length > 0
                icon: "\u{F0450}"
                text: "Bring back " + Pet.hidden.length
                onClicked: Pet.bringBack()
            }

            BarButton {
                icon: root.editing ? "\u{F012C}" : "\u{F03EB}"
                text: root.editing ? "Done" : "Edit"
                onClicked: root.editing = !root.editing
            }

            BarButton {
                icon: "\u{F0415}"
                text: "Teach a trick"
                onClicked: {
                    root.teaching = !root.teaching;
                    if (root.teaching)
                        trickName.forceActiveFocus();
                }
            }
        }
    }

    // teaching: a name and what to run
    Row {
        visible: root.teaching
        width: parent.width
        spacing: 8

        Repeater {
            model: [{ id: "name", hint: "Its name", w: 0.32 }, { id: "cmd", hint: "What to run (a command)", w: 0.68 }]

            Rectangle {
                required property var modelData
                width: (root.width - 8 - 70) * modelData.w
                height: 36
                radius: 10
                color: Theme.tileFill
                border.width: 1
                border.color: Theme.islandBorder

                TextInput {
                    id: field
                    objectName: parent.modelData.id
                    x: 10
                    width: parent.width - 20
                    anchors.verticalCenter: parent.verticalCenter
                    color: Theme.text
                    font.family: parent.modelData.id === "cmd" ? Theme.monoFont : Theme.font
                    font.pixelSize: Theme.textSize
                    clip: true
                    onAccepted: teachButton.clicked()
                    Component.onCompleted: {
                        if (parent.modelData.id === "name")
                            root.nameField = field;
                        else
                            root.cmdField = field;
                    }

                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: parent.text === ""
                        text: parent.parent.modelData.hint
                        color: Theme.textMuted
                        font.pixelSize: Theme.smallSize
                    }
                }
            }
        }

        BarButton {
            id: teachButton
            anchors.verticalCenter: parent.verticalCenter
            icon: "\u{F012C}"
            text: "Add"
            onClicked: {
                if (Pet.teach(root.nameField?.text, root.cmdField?.text)) {
                    root.nameField.text = "";
                    root.cmdField.text = "";
                    root.teaching = false;
                }
            }
        }
    }

    property var nameField: null
    property var cmdField: null
    readonly property Item trickName: nameField ?? askInput

    Grid {
        id: grid
        width: parent.width
        columns: 5
        spacing: 8

        Repeater {
            model: Pet.tricks

            Rectangle {
                id: tile

                required property var modelData
                width: (grid.width - 4 * grid.spacing) / 5
                height: 70
                radius: 14
                color: tileArea.containsMouse ? Theme.tileFillHigh : Theme.tileFill

                Column {
                    anchors.centerIn: parent
                    spacing: 6

                    Icon {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: tile.modelData.icon
                        font.pixelSize: 20
                        color: Theme.primary
                    }

                    Label {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: tile.width - 10
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        text: tile.modelData.name
                        font.pixelSize: Theme.smallSize
                    }
                }

                MouseArea {
                    id: tileArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (root.editing)
                            Pet.forget(tile.modelData.name);
                        else
                            Pet.run(tile.modelData);
                    }
                }

                // editing: a cross to take it away
                Rectangle {
                    visible: root.editing
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 5
                    width: 20
                    height: 20
                    radius: 10
                    color: Theme.error

                    Icon {
                        anchors.centerIn: parent
                        text: "\u{F0156}"
                        font.pixelSize: 12
                        color: Theme.surface
                    }
                }
            }
        }
    }

    // ── Lately ────────────────────────────────────────────────────────────
    Label {
        visible: Pet.lately.length > 0
        text: "LATELY"
        font.pixelSize: 10
        font.weight: Font.Bold
        font.letterSpacing: 1.2
        color: Theme.textMuted
    }

    Flow {
        visible: Pet.lately.length > 0
        width: parent.width
        spacing: 6

        Repeater {
            model: Pet.lately

            BarButton {
                required property string modelData
                icon: (Pet.tricks.find(t => t.name === modelData) ?? {}).icon ?? "\u{F0150}"
                text: modelData
                onClicked: {
                    const t = Pet.tricks.find(x => x.name === modelData);
                    if (t)
                        Pet.run(t);
                    else if (modelData === "Remind me")
                        askInput.text = "remind in ";
                }
            }
        }
    }

    // ── Care (shown by Settings → Appearance → Pets) ──────────────────────
    Label {
        visible: Prefs.petCare
        text: "CARE"
        font.pixelSize: 10
        font.weight: Font.Bold
        font.letterSpacing: 1.2
        color: Theme.textMuted
    }

    Flow {
        visible: Prefs.petCare
        width: parent.width
        spacing: 6

        BarButton {
            icon: "\u{F03E9}"
            text: "Pat"
            onClicked: Pet.pat()
        }
        BarButton {
            icon: "\u{F025A}"
            text: "Feed"
            onClicked: Pet.feed()
        }
        BarButton {
            icon: "\u{F0507}"
            text: "Play"
            onClicked: Pet.play()
        }
        BarButton {
            icon: "\u{F04B2}"
            text: Pet.napping ? "Wake up" : "Nap"
            onClicked: Pet.napping ? Pet.wake() : Pet.nap()
        }
        BarButton {
            icon: "\u{F0020}"
            text: "Remind me…"
            onClicked: {
                askInput.text = "remind in ";
                askInput.forceActiveFocus();
                askInput.cursorPosition = askInput.text.length;
            }
        }
    }

    // ── Family: only with two or more in it ──────────────────────────────
    Label {
        visible: Pet.members.length > 1
        text: "FAMILY"
        font.pixelSize: 10
        font.weight: Font.Bold
        font.letterSpacing: 1.2
        color: Theme.textMuted
    }

    Column {
        visible: Pet.members.length > 1
        width: parent.width
        spacing: 6

        Repeater {
            model: Pet.members

            Rectangle {
                id: member

                required property var modelData
                required property int index
                readonly property bool out: index === Pet.active
                readonly property bool isEgg: !modelData.hatchedAt

                width: parent.width
                height: 48
                radius: 14
                color: out ? Theme.withAlpha(Theme.primary, 0.12) : Theme.tileFill
                border.width: out ? 1 : 0
                border.color: Theme.primary

                // its face, resting
                Item {
                    id: face
                    x: 8
                    anchors.verticalCenter: parent.verticalCenter
                    width: 34
                    height: 34

                    Rectangle {
                        visible: member.modelData.kind === "haunt"
                        anchors.centerIn: parent
                        width: 26
                        height: 26
                        radius: 13
                        color: Theme.islandFill
                        border.color: Theme.withAlpha(Theme.textMuted, 0.55)
                        border.width: 1.5

                        // the whites and pupils of the bar's (BarPet.qml), looking ahead
                        Repeater {
                            model: 2
                            Rectangle {
                                id: smallEye
                                required property int index
                                x: parent.width * (index === 0 ? 0.32 : 0.62) - width / 2
                                y: parent.height * 0.33
                                width: 5.8
                                height: 7.6
                                radius: width / 2
                                color: Theme.primary

                                Rectangle {
                                    anchors.centerIn: parent
                                    width: smallEye.width * 0.58
                                    height: width
                                    radius: width / 2
                                    color: Theme.islandFill
                                }
                            }
                        }
                    }

                    Loader {
                        anchors.centerIn: parent
                        width: 34
                        height: 34
                        active: member.modelData.kind !== "haunt"
                        sourceComponent: PetCreature {
                            size: 34
                            kind: Pet.kindOf(member.modelData.kind)
                            coat: Pet.coats[member.modelData.kind] ?? "#cba6f7"
                            mood: "content"
                            egg: member.isEgg
                        }
                    }
                }

                TextInput {
                    id: nameEdit
                    anchors.left: face.right
                    anchors.leftMargin: 10
                    anchors.right: eggLabel.visible ? eggLabel.left : bring.left
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    text: member.modelData.name
                    readOnly: member.isEgg
                    font.family: Theme.font
                    font.pixelSize: Theme.textSize
                    font.weight: Font.DemiBold
                    color: Theme.text
                    clip: true
                    selectByMouse: true
                    onEditingFinished: if (text.trim() !== member.modelData.name) Pet.rename(member.index, text)
                }

                Label {
                    id: eggLabel
                    anchors.right: bring.left
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    visible: member.isEgg
                    text: "an egg"
                    font.pixelSize: Theme.smallSize
                    color: Theme.textMuted
                }

                BarButton {
                    id: bring
                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    text: member.out ? "Out" : "Bring out"
                    active: member.out
                    clickable: !member.out
                    onClicked: Pet.bringOut(member.index)
                }
            }
        }
    }

    Label {
        width: parent.width
        wrapMode: Text.WordWrap
        text: "Type to search apps · >cmd runs it · =2+2 · ?web search · remind in 10m tea · right-click " + Pet.name + " on the bar to pat it"
        font.pixelSize: 10
        color: Theme.textMuted
    }
}
