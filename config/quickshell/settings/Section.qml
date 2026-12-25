import QtQuick
import qs.common
import qs.widgets

// A group of settings: heading, rows on one tile, optional note. Where rows
// are cards (spyms) there's no tile and rows sit 4 px apart, unless it holds
// something other than rows (the Welcome page's keys).
Column {
    id: root

    property string title
    property string note
    default property alias rows: box.data

    readonly property bool cards: Theme.settings.cards && onlyRows()
    // for the page's jump buttons under its title (SettingsPage.qml)
    readonly property bool settingsSection: true

    // only SettingRows (a Repeater of them counts)
    function onlyRows() {
        for (let i = 0; i < box.children.length; i++) {
            const c = box.children[i];
            if (c.settingRow !== true && c.delegate === undefined)
                return false;
        }
        return true;
    }

    width: parent.width
    spacing: 8

    // heading: accent where the style says so; spaced grey capitals in pacman
    Label {
        leftPadding: 4
        text: Look.pacman ? root.title.toUpperCase() : root.title
        font.pixelSize: Theme.settings.heading.size
        font.weight: Theme.settings.heading.weight
        font.letterSpacing: Look.pacman ? 1.5 : 0
        color: Theme.settings.heading.accent ? Theme.primary : Look.pacman ? Look.muted : Look.text
        visible: text !== ""
    }

    Rectangle {
        width: parent.width
        height: box.implicitHeight + (root.cards ? 0 : Look.dividers ? 0 : 8)
        radius: Look.cardRadius
        color: root.cards ? "transparent" : Look.cardFill
        border.width: root.cards ? 0 : 1
        border.color: Look.cardBorder

        Column {
            id: box

            y: root.cards || Look.dividers ? 0 : 4
            width: parent.width
            spacing: root.cards ? 4 : 0
        }
    }

    Label {
        width: parent.width
        leftPadding: 4
        visible: root.note !== ""
        text: root.note
        wrapMode: Text.WordWrap
        font.pixelSize: Theme.smallSize
        font.weight: Font.Normal
        color: Look.muted
    }
}
