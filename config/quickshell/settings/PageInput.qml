import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.common
import qs.services
import qs.widgets

// Settings → Keyboard & mouse: layouts and keys, pointer, touchpad, window
// rules. Saved by user-config.py to ~/.config/hypr/user/ (input.lua,
// rules.lua), applied at once; deploys never undo them.
SettingsPage {
    id: page

    property bool shown: false
    // what's saved (user-config.py show input), over Hyprland's and the repo's defaults
    property var input: ({})
    property var rules: []
    property string error: ""

    readonly property var defaults: ({
            kb_layout: "us", kb_variant: "", kb_options: "", repeat_rate: 25, repeat_delay: 600,
            numlock_by_default: false, sensitivity: 0, accel_profile: "adaptive", left_handed: false, natural_scroll: false,
            touchpad: { natural_scroll: true, tap_to_click: true, disable_while_typing: true, scroll_factor: 1.0, clickfinger_behavior: false, tap_and_drag: true, middle_button_emulation: false }
        })
    readonly property var cur: Object.assign({}, defaults, input, { touchpad: Object.assign({}, defaults.touchpad, input.touchpad ?? {}) })
    readonly property var options: (cur.kb_options || "").split(",").filter(o => o)
    readonly property var layouts: (cur.kb_layout || "us").split(",").filter(l => l)
    readonly property string switchKey: ["grp:alt_shift_toggle", "grp:win_space_toggle", "grp:caps_toggle", "grp:ctrl_shift_toggle"].find(o => options.includes(o)) ?? ""
    readonly property string caps: ["ctrl:nocaps", "caps:escape", "caps:swapescape"].find(o => options.includes(o)) ?? ""

    title: "Keyboard & mouse"
    subtitle: "Layouts and keys, the pointer and the touchpad, and your own window rules. They apply at once and stay after updates."

    onShownChanged: if (shown) {
        readInput.running = true;
        readRules.running = true;
    }

    function set(key, value) {
        const next = Object.assign({}, input);
        next[key] = value;
        input = next;
        save.restart();
    }

    function setPad(key, value) {
        const next = Object.assign({}, input);
        next.touchpad = Object.assign({}, input.touchpad ?? {});
        next.touchpad[key] = value;
        input = next;
        save.restart();
    }

    // kb_options with `group` (one of `all`) swapped for `pick`
    function option(all, pick) {
        set("kb_options", options.filter(o => !all.includes(o)).concat(pick ? [pick] : []).join(","));
    }

    function saveRules(list) {
        rules = list;
        writeRules.command = [Paths.script("shell/user-config.py"), "rules", JSON.stringify(list)];
        writeRules.running = true;
    }

    function changeRule(i, key, value) {
        const list = rules.map(r => Object.assign({}, r));
        list[i][key] = value;
        saveRules(list);
    }

    Timer {
        id: save
        interval: 450
        onTriggered: {
            writeInput.command = [Paths.script("shell/user-config.py"), "input", JSON.stringify(page.input)];
            writeInput.running = true;
        }
    }

    Process {
        id: readInput
        command: [Paths.script("shell/user-config.py"), "show", "input"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    page.input = JSON.parse(text) ?? {};
                } catch (e) {}
            }
        }
    }

    Process {
        id: readRules
        command: [Paths.script("shell/user-config.py"), "show", "rules"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const r = JSON.parse(text);
                    page.rules = Array.isArray(r) ? r : [];
                } catch (e) {}
            }
        }
    }

    Process {
        id: writeInput
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(text);
                    page.error = d.ok ? "" : (d.error ?? "Couldn't apply it.");
                } catch (e) {}
            }
        }
    }

    Process {
        id: writeRules
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(text);
                    page.error = d.ok ? "" : (d.error ?? "Couldn't apply the rules.");
                    if (d.ok)
                        page.rules = d.saved;
                } catch (e) {}
            }
        }
    }

    // ── Keyboard ──────────────────────────────────────────────────────────
    Section {
        title: "Keyboard"
        note: page.error !== "" ? "Hyprland said: " + page.error : ""

        SettingRow {
            icon: "\u{F030C}"
            title: "Layouts"
            text: page.layouts.length > 1 ? "The first one at start; the switch below goes through them." : "Add another to type in more than one."

            below: Column {
                width: parent.width
                spacing: 8

                Flow {
                    width: parent.width
                    spacing: 6

                    Repeater {
                        model: page.layouts

                        Choice {
                            required property string modelData
                            required property int index
                            text: modelData + (page.layouts.length > 1 ? "  ×" : "")
                            selected: index === 0
                            onClicked: if (page.layouts.length > 1) page.set("kb_layout", page.layouts.filter((_, i) => i !== index).join(","))
                        }
                    }
                }

                Flow {
                    width: parent.width
                    spacing: 6

                    Repeater {
                        model: [["us", "English (US)"], ["gb", "English (UK)"], ["in", "Hindi"], ["de", "German"], ["fr", "French"], ["es", "Spanish"], ["it", "Italian"], ["ru", "Russian"], ["jp", "Japanese"], ["ara", "Arabic"]].filter(l => !page.layouts.includes(l[0]))

                        Choice {
                            required property var modelData
                            text: "+ " + modelData[1]
                            onClicked: page.set("kb_layout", page.layouts.concat([modelData[0]]).join(","))
                        }
                    }
                }

                TextField {
                    placeholder: "Or any layout's xkb name (e.g. us, in, bd), then Enter"
                    mono: true
                    onEdited: t => {
                        if (/^[a-z]{2,8}$/.test(t) && !page.layouts.includes(t))
                            page.set("kb_layout", page.layouts.concat([t]).join(","));
                        clear();
                    }
                }
            }
        }

        SettingRow {
            visible: page.layouts.length > 1
            title: "Switch layouts with"

            below: Chips {
                options: [{ label: "Alt+Shift", value: "grp:alt_shift_toggle" }, { label: "Super+Space", value: "grp:win_space_toggle" }, { label: "Caps Lock", value: "grp:caps_toggle" }, { label: "Ctrl+Shift", value: "grp:ctrl_shift_toggle" }, { label: "Nothing", value: "" }]
                value: page.switchKey
                onPicked: v => page.option(["grp:alt_shift_toggle", "grp:win_space_toggle", "grp:caps_toggle", "grp:ctrl_shift_toggle"], v)
            }
        }


        SettingRow {
            visible: page.layouts.length > 1
            icon: "\u{F030C}"
            title: "A layout for each window"
            text: "Each window keeps the layout you last typed in there, switched to as you go to it; a new window starts on the first."

            Toggle {
                checked: Prefs.layoutPerWindow
                onToggled: Prefs.layoutPerWindow = !Prefs.layoutPerWindow
            }
        }

        SettingRow {
            icon: "\u{F0632}"
            title: "Caps Lock"

            below: Chips {
                options: [{ label: "Caps Lock", value: "" }, { label: "Another Ctrl", value: "ctrl:nocaps" }, { label: "Escape", value: "caps:escape" }, { label: "Swap with Escape", value: "caps:swapescape" }]
                value: page.caps
                onPicked: v => page.option(["ctrl:nocaps", "caps:escape", "caps:swapescape"], v)
            }
        }

        SettingRow {
            icon: "\u{F1097}"
            title: "Key repeat"
            text: "How long a key is held before it repeats, and how fast it repeats then."

            below: Row {
                spacing: 10

                Stepper {
                    value: page.cur.repeat_delay
                    from: 150
                    to: 1000
                    step: 50
                    suffix: " ms wait"
                    onStepped: v => page.set("repeat_delay", v)
                }

                Stepper {
                    value: page.cur.repeat_rate
                    from: 10
                    to: 80
                    step: 5
                    suffix: " a second"
                    onStepped: v => page.set("repeat_rate", v)
                }
            }
        }

        SettingRow {
            title: "Num Lock on at start"

            Toggle {
                checked: page.cur.numlock_by_default
                onToggled: page.set("numlock_by_default", !page.cur.numlock_by_default)
            }
        }
    }

    // ── Pointer ───────────────────────────────────────────────────────────
    Section {
        title: "Mouse and pointer"

        SettingRow {
            icon: "\u{F037D}"
            title: "Shake to enlarge the pointer"
            text: "Off: the pointer keeps its size. On: a quick shake of the mouse back and forth makes the pointer three times bigger for a moment, to find it (hypr/scripts/shell/shake-find.py, after impasto's). Not while a window is fullscreen."

            Toggle {
                checked: Prefs.shakeFind
                onToggled: Prefs.shakeFind = !Prefs.shakeFind
            }
        }

        SettingRow {
            icon: "\u{F037D}"
            title: "Pointer speed"
            text: "0 is as the device reports it."

            Stepper {
                value: Math.round(page.cur.sensitivity * 10)
                from: -10
                to: 10
                text: (value > 0 ? "+" : "") + value
                onStepped: v => page.set("sensitivity", v / 10)
            }
        }

        SettingRow {
            title: "Acceleration"
            text: page.cur.accel_profile === "flat" ? "Off: the pointer moves as far as the hand, at any speed (games, drawing)." : "Faster moves go further."

            below: Chips {
                options: [{ label: "On", value: "adaptive" }, { label: "Off (flat)", value: "flat" }]
                value: page.cur.accel_profile || "adaptive"
                onPicked: v => page.set("accel_profile", v)
            }
        }

        SettingRow {
            title: "Left-handed"
            text: "The buttons swapped."

            Toggle {
                checked: page.cur.left_handed
                onToggled: page.set("left_handed", !page.cur.left_handed)
            }
        }

        SettingRow {
            title: "Natural scrolling for a mouse"

            Toggle {
                checked: page.cur.natural_scroll
                onToggled: page.set("natural_scroll", !page.cur.natural_scroll)
            }
        }
    }

    // ── Touchpad ──────────────────────────────────────────────────────────
    Section {
        title: "Touchpad"

        SettingRow {
            icon: "\u{F0CDD}"
            title: "Natural scrolling"
            text: "The content follows the fingers, as on a phone."

            Toggle {
                checked: page.cur.touchpad.natural_scroll
                onToggled: page.setPad("natural_scroll", !page.cur.touchpad.natural_scroll)
            }
        }

        SettingRow {
            title: "Tap to click"

            Toggle {
                checked: page.cur.touchpad.tap_to_click
                onToggled: page.setPad("tap_to_click", !page.cur.touchpad.tap_to_click)
            }
        }

        SettingRow {
            title: "Tap and drag"
            text: "Tap, then keep the finger down to drag."

            Toggle {
                checked: page.cur.touchpad.tap_and_drag
                onToggled: page.setPad("tap_and_drag", !page.cur.touchpad.tap_and_drag)
            }
        }

        SettingRow {
            title: "Off while typing"

            Toggle {
                checked: page.cur.touchpad.disable_while_typing
                onToggled: page.setPad("disable_while_typing", !page.cur.touchpad.disable_while_typing)
            }
        }

        SettingRow {
            title: "Right click"

            below: Chips {
                options: [{ label: "Two fingers press", value: true }, { label: "The bottom right corner", value: false }]
                value: page.cur.touchpad.clickfinger_behavior
                onPicked: v => page.setPad("clickfinger_behavior", v)
            }
        }

        SettingRow {
            title: "Scroll speed"

            Stepper {
                value: Math.round(page.cur.touchpad.scroll_factor * 10)
                from: 1
                to: 30
                text: (value / 10).toFixed(1) + "×"
                onStepped: v => page.setPad("scroll_factor", v / 10)
            }
        }

        SettingRow {
            title: "Middle click: press left and right together"

            Toggle {
                checked: page.cur.touchpad.middle_button_emulation
                onToggled: page.setPad("middle_button_emulation", !page.cur.touchpad.middle_button_emulation)
            }
        }
    }

    // ── Window rules ──────────────────────────────────────────────────────
    Section {
        id: rulesSection

        readonly property var openApps: {
            const seen = [];
            for (const t of ToplevelManager.toplevels.values)
                if (t.appId && !seen.includes(t.appId))
                    seen.push(t.appId);
            return seen.sort();
        }

        title: "Window rules"
        note: "How an app's windows open, matched by their class (Super+Ctrl+I shows a window's). Removing one reloads Hyprland's settings once."

        Repeater {
            model: page.rules

            SettingRow {
                id: ruleRow

                required property var modelData
                required property int index

                icon: "\u{F030C}"
                title: modelData.class || modelData.title
                text: [modelData.float ? "floats" : "", modelData.center ? "centred" : "", modelData.size ? modelData.size[0] + "×" + modelData.size[1] : "",
                    modelData.workspace ? "on workspace " + modelData.workspace : "", modelData.pin ? "on every workspace" : "",
                    modelData.opacity ? Math.round(modelData.opacity * 100) + "% opaque" : "", modelData.no_blur ? "no blur" : "",
                    modelData.fullscreen ? "fullscreen" : ""].filter(x => x).join(", ") || "Does nothing yet: pick below"

                Row {
                    spacing: 6

                    Toggle {
                        anchors.verticalCenter: parent.verticalCenter
                        checked: ruleRow.modelData.on !== false
                        onToggled: page.changeRule(ruleRow.index, "on", !(ruleRow.modelData.on !== false))
                    }

                    ActionButton {
                        icon: "\u{F01B4}"
                        text: "Remove"
                        onClicked: page.saveRules(page.rules.filter((_, i) => i !== ruleRow.index))
                    }
                }

                below: Column {
                    width: parent.width
                    spacing: 8

                    Flow {
                        width: parent.width
                        spacing: 6

                        Repeater {
                            model: [["float", "Floating"], ["center", "Centred"], ["pin", "On every workspace"], ["no_blur", "No blur"], ["fullscreen", "Fullscreen"]]

                            Choice {
                                required property var modelData
                                text: modelData[1]
                                selected: ruleRow.modelData[modelData[0]] === true
                                onClicked: page.changeRule(ruleRow.index, modelData[0], !selected)
                            }
                        }
                    }

                    Row {
                        spacing: 10

                        Stepper {
                            value: ruleRow.modelData.workspace ?? 0
                            from: 0
                            to: 10
                            text: value > 0 ? "workspace " + value : "any workspace"
                            onStepped: v => page.changeRule(ruleRow.index, "workspace", v > 0 ? v : null)
                        }

                        Stepper {
                            value: Math.round((ruleRow.modelData.opacity ?? 1) * 100)
                            from: 30
                            to: 100
                            step: 5
                            suffix: "% opaque"
                            onStepped: v => page.changeRule(ruleRow.index, "opacity", v >= 100 ? null : v / 100)
                        }
                    }

                    TextField {
                        text: ruleRow.modelData.size ? ruleRow.modelData.size.join("x") : ""
                        placeholder: "Its size, e.g. 900x600 (empty: the app's own)"
                        mono: true
                        onEdited: t => {
                            const m = /^(\d{2,5})\s*[x×]\s*(\d{2,5})$/.exec(t);
                            page.changeRule(ruleRow.index, "size", m ? [Number(m[1]), Number(m[2])] : null);
                        }
                    }
                }
            }
        }

        SettingRow {
            icon: "\u{F0415}"
            title: "Add a rule"
            text: "For an app open now, or type its class."

            below: Column {
                width: parent.width
                spacing: 8

                Flow {
                    width: parent.width
                    spacing: 6

                    Repeater {
                        model: rulesSection.openApps.filter(a => !page.rules.some(r => r.class === "^(" + a.replace(/[.^$*+?()[\]{}|\\]/g, "\\$&") + ")$"))

                        Choice {
                            required property string modelData
                            text: "+ " + modelData
                            onClicked: page.saveRules(page.rules.concat([{ name: modelData, class: "^(" + modelData.replace(/[.^$*+?()[\]{}|\\]/g, "\\$&") + ")$", float: true, center: true, on: true }]))
                        }
                    }
                }

                TextField {
                    placeholder: "A class (a regular expression), then Enter"
                    mono: true
                    onEdited: t => {
                        if (t !== "")
                            page.saveRules(page.rules.concat([{ name: t, class: t, float: true, on: true }]));
                        clear();
                    }
                }
            }
        }
    }
}
