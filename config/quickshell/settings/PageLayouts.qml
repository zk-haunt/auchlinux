import QtQuick
import Quickshell
import Quickshell.Io
import qs.common
import qs.widgets

// Settings → Layouts: dwindle (default), master, scrolling (as niri) or
// monocle, with options. Saved by user-config.py to ~/.config/hypr/user/
// layout.lua and applied at once. Super+J and Super+[ / ] work in each.
SettingsPage {
    id: page

    property bool shown: false
    property var saved: ({})
    property string error: ""

    readonly property var defaults: ({
            layout: "dwindle",
            dwindle: { preserve_split: true, smart_split: false, force_split: 0, default_split_ratio: 1.0 },
            master: { new_status: "master", new_on_top: false, orientation: "left", mfact: 0.55 },
            scrolling: { column_width: 0.5, focus_fit_method: 1, fullscreen_on_one_column: true, wrap_focus: true }
        })
    readonly property var cur: ({
            layout: saved.layout ?? defaults.layout,
            dwindle: Object.assign({}, defaults.dwindle, saved.dwindle ?? {}),
            master: Object.assign({}, defaults.master, saved.master ?? {}),
            scrolling: Object.assign({}, defaults.scrolling, saved.scrolling ?? {})
        })

    title: "Layouts"
    subtitle: "How windows tile: pick a layout and set it up. It applies at once and stays after updates."

    onShownChanged: if (shown)
        read.running = true

    function setLayout(name) {
        const next = Object.assign({}, saved);
        next.layout = name;
        saved = next;
        save.restart();
    }

    function set(group, key, value) {
        const next = Object.assign({}, saved);
        next[group] = Object.assign({}, cur[group]);
        next[group][key] = value;
        saved = next;
        save.restart();
    }

    Timer {
        id: save
        interval: 350
        onTriggered: {
            write.command = [Paths.script("shell/user-config.py"), "layout", JSON.stringify(page.saved)];
            write.running = true;
        }
    }

    Process {
        id: read
        command: [Paths.script("shell/user-config.py"), "show", "layout"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    page.saved = JSON.parse(text) ?? {};
                } catch (e) {}
            }
        }
    }

    Process {
        id: write
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const r = JSON.parse(text);
                    page.error = r.ok ? "" : (r.error ?? "");
                } catch (e) {
                    page.error = "";
                }
            }
        }
    }

    // a small drawing of a layout: its windows as boxes
    component Preview: Rectangle {
        id: pv

        property string kind: "dwindle"
        property bool on: false
        property string label: ""
        signal picked

        width: 132
        height: 104
        radius: 14
        color: on ? Theme.primaryContainer : area.containsMouse ? Theme.hoverLayer : Theme.tileFill
        border.width: on ? 2 : 0
        border.color: Theme.primary

        readonly property var boxes: kind === "dwindle" ? [[0, 0, 0.5, 1], [0.5, 0, 0.5, 0.5], [0.5, 0.5, 0.25, 0.5], [0.75, 0.5, 0.25, 0.5]]
            : kind === "master" ? [[0, 0, 0.58, 1], [0.58, 0, 0.42, 0.333], [0.58, 0.333, 0.42, 0.333], [0.58, 0.666, 0.42, 0.334]]
            : kind === "scrolling" ? [[-0.2, 0, 0.42, 1], [0.27, 0, 0.46, 1], [0.78, 0, 0.42, 1]]
            : [[0, 0, 1, 1]]

        Item {
            id: screen
            x: 12
            y: 10
            width: parent.width - 24
            height: 56
            clip: true

            Repeater {
                model: pv.boxes

                Rectangle {
                    required property var modelData
                    required property int index
                    x: modelData[0] * screen.width + 2
                    y: modelData[1] * screen.height + 2
                    width: modelData[2] * screen.width - 4
                    height: modelData[3] * screen.height - 4
                    radius: 4
                    color: pv.on ? (index === (pv.kind === "scrolling" ? 1 : 0) ? Theme.primary : Theme.withAlpha(Theme.primary, 0.45))
                                 : (index === (pv.kind === "scrolling" ? 1 : 0) ? Theme.withAlpha(Theme.text, 0.55) : Theme.withAlpha(Theme.text, 0.25))
                }
            }
        }

        Label {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 76
            text: pv.label
            font.weight: pv.on ? Font.Bold : Font.Normal
            color: pv.on ? Theme.primaryContainerContent : Theme.text
        }

        MouseArea {
            id: area
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: pv.picked()
        }
    }

    Section {
        title: "Layout"
        note: page.error !== "" ? "Hyprland said: " + page.error : ""

        Flow {
            width: parent.width
            spacing: 10

            Repeater {
                model: [
                    { kind: "dwindle", label: "Dwindle" },
                    { kind: "master", label: "Master" },
                    { kind: "scrolling", label: "Scrolling" },
                    { kind: "monocle", label: "Monocle" }
                ]

                Preview {
                    required property var modelData
                    kind: modelData.kind
                    label: modelData.label
                    on: page.cur.layout === modelData.kind
                    onPicked: page.setLayout(modelData.kind)
                }
            }
        }

        SettingRow {
            icon: "\u{F030C}"
            title: "Its keys"
            text: page.cur.layout === "dwindle" ? "Super+J turns the split of the window in focus."
                : page.cur.layout === "master" ? "Super+J swaps the window in focus with the master; Super+[ and Super+] make the master area smaller or bigger."
                : page.cur.layout === "scrolling" ? "Super+J brings the column to the middle; Super+[ and Super+] step its width (a third, a half, two thirds, the whole screen). Super+arrows move between columns."
                : "One window at a time, full size; Super+arrows go to the next one."
        }
    }

    // ── Dwindle ───────────────────────────────────────────────────────────
    Section {
        visible: page.cur.layout === "dwindle"
        title: "Dwindle"

        SettingRow {
            title: "Keep splits"
            text: "A split stays the way it is when windows open, close or resize, instead of following the window's shape."

            Toggle {
                checked: page.cur.dwindle.preserve_split
                onToggled: page.set("dwindle", "preserve_split", !page.cur.dwindle.preserve_split)
            }
        }

        SettingRow {
            title: "Split by the pointer"
            text: "A new window goes on the side of the one in focus where the pointer is."

            Toggle {
                checked: page.cur.dwindle.smart_split
                onToggled: page.set("dwindle", "smart_split", !page.cur.dwindle.smart_split)
            }
        }

        SettingRow {
            title: "New windows go"
            below: Chips {
                options: [{ label: "Where the pointer is", value: 0 }, { label: "Left / top", value: 1 }, { label: "Right / bottom", value: 2 }]
                value: page.cur.dwindle.force_split
                onPicked: v => page.set("dwindle", "force_split", v)
            }
        }

        SettingRow {
            title: "First split"
            text: "How a new window shares the space with the one it splits."
            below: Chips {
                options: [{ label: "40 : 60", value: 0.8 }, { label: "Even", value: 1.0 }, { label: "60 : 40", value: 1.2 }]
                value: page.cur.dwindle.default_split_ratio
                onPicked: v => page.set("dwindle", "default_split_ratio", v)
            }
        }
    }

    // ── Master ────────────────────────────────────────────────────────────
    Section {
        visible: page.cur.layout === "master"
        title: "Master"

        SettingRow {
            title: "Where the master sits"
            below: Chips {
                options: [{ label: "Left", value: "left" }, { label: "Right", value: "right" }, { label: "Top", value: "top" }, { label: "Bottom", value: "bottom" }, { label: "Centre", value: "center" }]
                value: page.cur.master.orientation
                onPicked: v => page.set("master", "orientation", v)
            }
        }

        SettingRow {
            title: "A new window becomes"
            below: Chips {
                options: [{ label: "The master", value: "master" }, { label: "Part of the stack", value: "slave" }, { label: "Like the one in focus", value: "inherit" }]
                value: page.cur.master.new_status
                onPicked: v => page.set("master", "new_status", v)
            }
        }

        SettingRow {
            title: "Master size"
            text: "Its share of the screen (Super+[ and Super+] change it as you go)."
            below: Chips {
                options: [{ label: "Half", value: 0.5 }, { label: "55 %", value: 0.55 }, { label: "Two thirds", value: 0.66 }, { label: "Three quarters", value: 0.75 }]
                value: page.cur.master.mfact
                onPicked: v => page.set("master", "mfact", v)
            }
        }

        SettingRow {
            title: "New windows on top of the stack"
            Toggle {
                checked: page.cur.master.new_on_top
                onToggled: page.set("master", "new_on_top", !page.cur.master.new_on_top)
            }
        }
    }

    // ── Scrolling ─────────────────────────────────────────────────────────
    Section {
        visible: page.cur.layout === "scrolling"
        title: "Scrolling"

        SettingRow {
            title: "Column width"
            text: "A new column's width (Super+[ and Super+] step it as you go)."
            below: Chips {
                options: [{ label: "A third", value: 0.333 }, { label: "Half", value: 0.5 }, { label: "Two thirds", value: 0.667 }, { label: "Whole screen", value: 1.0 }]
                value: page.cur.scrolling.column_width
                onPicked: v => page.set("scrolling", "column_width", v)
            }
        }

        SettingRow {
            title: "The column in focus"
            below: Chips {
                options: [{ label: "Just brought into view", value: 1 }, { label: "Moved to the middle", value: 0 }]
                value: page.cur.scrolling.focus_fit_method
                onPicked: v => page.set("scrolling", "focus_fit_method", v)
            }
        }

        SettingRow {
            title: "A lone column fills the screen"
            Toggle {
                checked: page.cur.scrolling.fullscreen_on_one_column
                onToggled: page.set("scrolling", "fullscreen_on_one_column", !page.cur.scrolling.fullscreen_on_one_column)
            }
        }

        SettingRow {
            title: "Focus wraps round"
            text: "Past the last column, the first."
            Toggle {
                checked: page.cur.scrolling.wrap_focus
                onToggled: page.set("scrolling", "wrap_focus", !page.cur.scrolling.wrap_focus)
            }
        }
    }
}
