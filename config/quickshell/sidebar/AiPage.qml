import QtQuick
import Quickshell
import qs.common
import qs.services
import qs.widgets

// Intelligence tab (after end-4): model and temperature on top, the chat as
// cards (header buttons: regenerate, copy, edit, raw Markdown, delete;
// Allow/Deny for commands the model asks to run). Box: Enter sends,
// Shift+Enter newline, "/" commands. Under it: model chip, Functions,
// What I'm on (context with the next message only), "/", "/clear".
// The talking is services/AiChat.qml's.
Item {
    id: root

    property bool active: false

    // after "/": commands, then a command's choices
    readonly property var suggestions: {
        const t = input.text;
        if (!t.startsWith("/") || t.includes("\n"))
            return [];
        const sp = t.indexOf(" ");
        if (sp < 0)
            return AiChat.commands.filter(c => c.name.startsWith(t));
        const cmd = t.slice(0, sp), rest = t.slice(sp + 1).toLowerCase();
        if (cmd === "/model")
            return AiChat.usable.filter(m => m.model.toLowerCase().includes(rest)).slice(0, 30).map(m => ({
                name: "/model " + m.model,
                label: (m.provider === AiChat.provider && m.model === AiChat.model ? "\u2713 " : "") + m.model,
                count: !m.ready ? "needs a key" : m.provider === "ollama" ? "local" : m.provider === "pollinations" ? "free, no key" : m.provider === "gemini" ? "Gemini" : "server",
                desc: (m.provider === "ollama" ? "On this machine" : m.provider === "gemini" ? "Gemini" : m.provider === "pollinations" ? "Free, no key (Pollinations)" : "OpenAI-compatible server") + (m.ready ? "" : " · needs a key first"),
                args: false
            }));
        if (cmd === "/key" && !rest.includes(" "))
            return [
                { name: "/key gemini", label: "gemini", desc: "A Gemini key, from aistudio.google.com", args: true },
                { name: "/key openai", label: "openai", desc: "The OpenAI-compatible server's key", args: true }
            ].filter(i => i.label.startsWith(rest));
        if (cmd === "/tool")
            return [
                { name: "/tool on", label: "on", desc: "The model may ask to run commands; you allow each one", args: false },
                { name: "/tool off", label: "off", desc: "Just talking", args: false }
            ].filter(i => i.label.startsWith(rest));
        return [];
    }

    function focusInput() {
        input.forceActiveFocus();
    }

    function sendInput() {
        const text = input.text;
        input.text = "";
        AiChat.send(text);
    }

    // picked: fill the box, or run it
    function takeSuggestion(item) {
        if (item.args) {
            input.text = item.name + " ";
            input.cursorPosition = input.length;
        } else {
            input.text = "";
            AiChat.send(item.name);
        }
        input.forceActiveFocus();
    }

    // an answer split into Markdown and ``` code (an open block counts as code
    // while streaming)
    function segments(text) {
        const out = [];
        let buf = [], code = false, lang = "";
        for (const line of String(text).split("\n")) {
            const fence = /^\s*```\s*([\w+#.-]*)/.exec(line);
            if (!fence) {
                buf.push(line);
            } else if (code) {
                out.push({ code: true, lang: lang, text: buf.join("\n") });
                buf = [];
                code = false;
            } else {
                if (buf.join("").trim() !== "")
                    out.push({ code: false, text: buf.join("\n") });
                buf = [];
                code = true;
                lang = fence[1];
            }
        }
        if (code)
            out.push({ code: true, lang: lang, text: buf.join("\n") });
        else if (buf.join("").trim() !== "" || out.length === 0)
            out.push({ code: false, text: buf.join("\n") });
        return out;
    }

    function escapeHtml(text) {
        return String(text).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
    }

    onActiveChanged: if (active) AiChat.refreshModels()

    // ── The model and its temperature ─────────────────────────────────────
    Rectangle {
        id: status

        anchors.horizontalCenter: parent.horizontalCenter
        width: statusRow.implicitWidth + 28
        height: 32
        radius: height / 2
        color: Theme.tileFill

        Row {
            id: statusRow

            anchors.centerIn: parent
            spacing: 8

            Icon {
                anchors.verticalCenter: parent.verticalCenter
                text: AiChat.provider === "ollama" ? "\u{F06A9}" : "\u{F0337}"
                font.pixelSize: 14
                color: Theme.textMuted
            }

            Label {
                anchors.verticalCenter: parent.verticalCenter
                text: AiChat.provider === "ollama" ? "On this machine" : "Online"
                font.pixelSize: Theme.smallSize
                color: Theme.textMuted
            }

            Label {
                anchors.verticalCenter: parent.verticalCenter
                text: "·"
                color: Theme.textMuted
            }

            Icon {
                anchors.verticalCenter: parent.verticalCenter
                text: "\u{F050F}"
                font.pixelSize: 14
                color: Theme.textMuted
            }

            Label {
                anchors.verticalCenter: parent.verticalCenter
                text: AiChat.temperature.toFixed(1)
                font.pixelSize: Theme.smallSize
                color: Theme.textMuted
            }
        }
    }

    // ── The chat ──────────────────────────────────────────────────────────
    ListView {
        id: chat

        // follows the newest unless scrolled up
        property bool follow: true

        anchors.top: status.bottom
        anchors.topMargin: 10
        anchors.bottom: suggest.visible ? suggest.top : box.top
        anchors.bottomMargin: 10
        width: parent.width
        clip: true
        spacing: 10
        model: AiChat.messages
        boundsBehavior: Flickable.StopAtBounds

        onMovementEnded: follow = atYEnd
        onContentHeightChanged: if (follow) positionViewAtEnd()
        onCountChanged: {
            follow = true;
            positionViewAtEnd();
        }

        delegate: Item {
            id: message

            required property string role
            required property string text
            required property bool error
            required property string author
            required property string call
            required property string callState
            required property string context
            required property int index

            readonly property var parts: role === "assistant" && !error ? root.segments(text) : []
            readonly property var callData: call !== "" ? JSON.parse(call) : null
            property bool editing: false
            property bool source: false

            width: chat.width
            height: role === "note" ? noteText.implicitHeight : card.height

            // a command's answer or a stray error: its own line
            Label {
                id: noteText

                visible: message.role === "note"
                width: parent.width
                text: message.role === "note" ? message.text : ""
                wrapMode: Text.Wrap
                font.pixelSize: Theme.smallSize
                color: message.error ? Theme.error : Theme.textMuted
            }

            Rectangle {
                id: card

                visible: message.role !== "note"
                width: parent.width
                height: visible ? cardColumn.implicitHeight + 12 : 0
                radius: 20
                color: Theme.tileFill

                Column {
                    id: cardColumn

                    x: 6
                    y: 6
                    width: parent.width - 12
                    spacing: 10

                    // ── who, and the buttons ──
                    Rectangle {
                        width: parent.width
                        height: 40
                        radius: 14
                        color: Theme.tileFillHigh

                        Row {
                            x: 12
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 10

                            Icon {
                                anchors.verticalCenter: parent.verticalCenter
                                text: message.role === "user" ? "\u{F0013}" : message.role === "tool" ? "\u{F018D}" : "\u{F0674}"
                                font.pixelSize: 16
                                color: message.role === "assistant" ? Theme.primary : Theme.text
                            }

                            Label {
                                anchors.verticalCenter: parent.verticalCenter
                                text: message.role === "user" ? "You" : message.role === "tool" ? "Command output" : (message.author || "Model")
                                font.pixelSize: 15
                            }

                            // sent with What I'm on
                            Label {
                                visible: message.context !== ""
                                anchors.verticalCenter: parent.verticalCenter
                                text: "with what you're on"
                                font.pixelSize: Theme.smallSize
                                color: Theme.textMuted
                            }
                        }

                        Row {
                            anchors.right: parent.right
                            anchors.rightMargin: 6
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 2

                            CardButton {
                                visible: message.role === "assistant" && !AiChat.busy
                                glyph: "\u{F0450}"
                                tip: "Answer again"
                                onClicked: AiChat.regenerate(message.index)
                            }

                            CardButton {
                                glyph: "\u{F018F}"
                                tip: "Copy"
                                onClicked: Quickshell.execDetached(["wl-copy", "--", message.text])
                            }

                            CardButton {
                                visible: message.role !== "tool"
                                glyph: "\u{F03EB}"
                                tip: "Edit"
                                lit: message.editing
                                onClicked: {
                                    message.editing = !message.editing;
                                    if (message.editing) {
                                        editBox.text = message.text;
                                        editBox.forceActiveFocus();
                                    }
                                }
                            }

                            CardButton {
                                visible: message.role === "assistant"
                                glyph: "\u{F0174}"
                                tip: "As typed"
                                lit: message.source
                                onClicked: message.source = !message.source
                            }

                            CardButton {
                                visible: !AiChat.busy
                                glyph: "\u{F0156}"
                                tip: "Delete"
                                onClicked: AiChat.remove(message.index)
                            }
                        }
                    }

                    // ── what it says ──
                    Column {
                        x: 8
                        width: parent.width - 16
                        spacing: 6

                        // editing: text box, Save, Cancel
                        Rectangle {
                            visible: message.editing
                            width: parent.width
                            height: editBox.implicitHeight + 20
                            radius: 12
                            color: Theme.tileFillHigh
                            border.width: 1
                            border.color: Theme.primary

                            TextEdit {
                                id: editBox

                                x: 10
                                y: 10
                                width: parent.width - 20
                                wrapMode: TextEdit.Wrap
                                selectByMouse: true
                                font.family: Theme.font
                                font.pixelSize: 14
                                color: Theme.text
                                Keys.onEscapePressed: message.editing = false
                            }
                        }

                        Row {
                            visible: message.editing
                            spacing: 6

                            Repeater {
                                model: ["Save", "Cancel"]

                                Rectangle {
                                    required property string modelData
                                    width: editLabel.implicitWidth + 24
                                    height: 30
                                    radius: 15
                                    color: modelData === "Save" ? Theme.primary : Theme.tileFillHigh

                                    Label {
                                        id: editLabel
                                        anchors.centerIn: parent
                                        text: parent.modelData
                                        font.pixelSize: Theme.smallSize
                                        color: parent.modelData === "Save" ? Theme.primaryContent : Theme.text
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (parent.modelData === "Save")
                                                AiChat.edit(message.index, editBox.text);
                                            message.editing = false;
                                        }
                                    }
                                }
                            }
                        }

                        // error inside the answer (end-4)
                        Text {
                            visible: !message.editing && message.error
                            width: parent.width
                            text: "<b>Error</b>: " + root.escapeHtml(message.text)
                            textFormat: Text.StyledText
                            wrapMode: Text.Wrap
                            font.family: Theme.font
                            font.pixelSize: 14
                            color: Theme.text
                        }

                        // raw Markdown, your text, or command output
                        TextEdit {
                            visible: !message.editing && !message.error && (message.source || message.role !== "assistant")
                            width: parent.width
                            text: message.text
                            wrapMode: TextEdit.Wrap
                            readOnly: true
                            selectByMouse: true
                            font.family: message.role === "user" ? Theme.font : Theme.monoFont
                            font.pixelSize: message.role === "user" ? 14 : 12
                            color: Theme.text
                            selectionColor: Theme.withAlpha(Theme.primary, 0.4)
                        }

                        // answer: Markdown and code blocks (CodeBlock; plain if it can't load)
                        Repeater {
                            model: !message.editing && !message.source ? message.parts.length : 0

                            Item {
                                id: piece

                                required property int index
                                readonly property var part: message.parts[index] ?? { code: false, text: "" }

                                width: parent.width
                                height: !part.code ? markdown.height : block.status === Loader.Ready ? block.item.height : plain.height

                                TextEdit {
                                    id: markdown

                                    visible: !piece.part.code
                                    width: parent.width
                                    text: piece.part.code ? "" : (piece.part.text || (message.call ? "" : "…"))
                                    textFormat: TextEdit.MarkdownText
                                    wrapMode: TextEdit.Wrap
                                    readOnly: true
                                    selectByMouse: true
                                    font.family: Theme.font
                                    font.pixelSize: 14
                                    color: Theme.text
                                    selectionColor: Theme.withAlpha(Theme.primary, 0.4)
                                    onLinkActivated: link => Qt.openUrlExternally(link)
                                }

                                Loader {
                                    id: block
                                    active: piece.part.code
                                    width: parent.width
                                    source: "CodeBlock.qml"
                                }

                                Binding {
                                    target: block.item
                                    property: "code"
                                    value: piece.part.text
                                    when: block.status === Loader.Ready
                                }

                                Binding {
                                    target: block.item
                                    property: "lang"
                                    value: piece.part.lang ?? ""
                                    when: block.status === Loader.Ready
                                }

                                TextEdit {
                                    id: plain

                                    visible: piece.part.code && block.status !== Loader.Ready
                                    width: parent.width
                                    text: piece.part.code ? piece.part.text : ""
                                    wrapMode: TextEdit.Wrap
                                    readOnly: true
                                    selectByMouse: true
                                    font.family: Theme.monoFont
                                    font.pixelSize: 12
                                    color: Theme.text
                                }
                            }
                        }

                        // a command to run, with Allow/Deny
                        Rectangle {
                            visible: message.role === "assistant" && message.callData !== null
                            width: parent.width
                            height: callColumn.implicitHeight + 20
                            radius: 14
                            color: Theme.surfaceContainerLowest
                            border.width: 1
                            border.color: message.callState === "ask" ? Theme.primary : Theme.islandBorder

                            Column {
                                id: callColumn

                                x: 10
                                y: 10
                                width: parent.width - 20
                                spacing: 8

                                Label {
                                    text: message.callState === "ask" ? "Wants to run this command:" : message.callState === "ran" ? "Ran:" : "Not allowed:"
                                    font.pixelSize: Theme.smallSize
                                    color: Theme.textMuted
                                }

                                TextEdit {
                                    width: parent.width
                                    text: String(message.callData?.args?.command ?? "")
                                    wrapMode: TextEdit.WrapAnywhere
                                    readOnly: true
                                    selectByMouse: true
                                    font.family: Theme.monoFont
                                    font.pixelSize: 12
                                    color: Theme.text
                                }

                                Row {
                                    visible: message.callState === "ask"
                                    spacing: 6

                                    Repeater {
                                        model: ["Allow", "Deny"]

                                        Rectangle {
                                            required property string modelData
                                            width: callLabel.implicitWidth + 28
                                            height: 32
                                            radius: 16
                                            color: modelData === "Allow" ? Theme.primary : Theme.tileFillHigh

                                            Label {
                                                id: callLabel
                                                anchors.centerIn: parent
                                                text: parent.modelData
                                                font.pixelSize: Theme.smallSize
                                                color: parent.modelData === "Allow" ? Theme.primaryContent : Theme.text
                                            }

                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: AiChat.answerCall(message.index, parent.modelData === "Allow")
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

        footer: Item {
            width: chat.width
            height: AiChat.running ? 30 : 0

            Label {
                anchors.centerIn: parent
                visible: AiChat.running
                text: "Running the command…"
                font.pixelSize: Theme.smallSize
                color: Theme.textMuted
            }
        }

        SmoothWheel {
            flickable: chat
            onMoved: chat.follow = chat.atYEnd
        }
    }

    // empty chat: what this is and how to start (end-4)
    Column {
        anchors.centerIn: chat
        width: parent.width - 40
        visible: chat.count === 0
        spacing: 10

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 96
            height: 96
            radius: 24
            color: Theme.tileFillHigh

            Icon {
                anchors.centerIn: parent
                text: "\u{F09D1}"
                font.pixelSize: 48
                color: Theme.text
            }
        }

        Label {
            anchors.horizontalCenter: parent.horizontalCenter
            text: "Large language models"
            font.pixelSize: 18
            font.weight: Font.DemiBold
        }

        Label {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            color: Theme.textMuted
            text: (AiChat.usable.some(m => m.provider === "ollama") ? "" : "Local, free and private: sudo systemctl start ollama, then ollama pull llama3.2:3b\n")
                + "No key: pick gpt-oss-20b in the model list (free, one reply every 30 s, via Pollinations)\n"
                + "Online: /key gemini YOUR_KEY (free from aistudio.google.com)\n"
                + "Ctrl+O to widen the sidebar\nCtrl+P to pin it\nCtrl+D to make it a window"
        }
    }

    // ── "/": the commands that fit ────────────────────────────────────────
    Suggestions {
        id: suggest

        anchors.bottom: box.top
        anchors.bottomMargin: 8
        width: parent.width
        items: root.suggestions
        onChosen: item => root.takeSuggestion(item)
    }

    // ── Writing ───────────────────────────────────────────────────────────
    Rectangle {
        id: box

        anchors.bottom: footer.top
        anchors.bottomMargin: 8
        width: parent.width
        height: Math.min(140, input.implicitHeight + 32)
        radius: 22
        color: Theme.tileFill
        border.width: 1
        border.color: input.activeFocus ? Theme.primary : "transparent"

        Flickable {
            id: inputFlick

            x: 18
            y: 16
            width: parent.width - 36 - send.width
            height: parent.height - 32
            contentHeight: input.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            TextEdit {
                id: input

                width: inputFlick.width
                wrapMode: TextEdit.Wrap
                font.family: Theme.font
                font.pixelSize: 14
                color: Theme.text
                selectByMouse: true
                selectionColor: Theme.withAlpha(Theme.primary, 0.4)

                Keys.onPressed: event => {
                    // Tab or click takes; Up/Down move
                    if (suggest.visible && event.key === Qt.Key_Tab) {
                        suggest.take();
                        event.accepted = true;
                    } else if (suggest.visible && event.key === Qt.Key_Down) {
                        suggest.move(1);
                        event.accepted = true;
                    } else if (suggest.visible && event.key === Qt.Key_Up) {
                        suggest.move(-1);
                        event.accepted = true;
                    } else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && !(event.modifiers & Qt.ShiftModifier)) {
                        // an untyped suggestion: take it; else send
                        const item = suggest.visible ? root.suggestions[suggest.current] : null;
                        if (item && item.name !== input.text.trim())
                            root.takeSuggestion(item);
                        else
                            root.sendInput();
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Escape) {
                        if (input.text !== "")
                            input.text = "";
                        else if (!AiChat.detached)
                            Bus.card = "";
                        event.accepted = true;
                    }
                }
                onCursorRectangleChanged: {
                    const r = cursorRectangle;
                    if (r.y + r.height > inputFlick.contentY + inputFlick.height)
                        inputFlick.contentY = r.y + r.height - inputFlick.height;
                    else if (r.y < inputFlick.contentY)
                        inputFlick.contentY = r.y;
                }
            }

            Label {
                visible: input.text === ""
                text: AiChat.withContext ? "Message the model… what you're on goes with it" : "Message the model… \"/\" for commands"
                color: Theme.textMuted
            }
        }

        // send, or stop while answering
        Rectangle {
            id: send

            anchors.right: parent.right
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            width: 44
            height: 44
            radius: 14
            color: AiChat.busy || input.text.trim() !== "" ? Theme.primary : "transparent"

            Icon {
                anchors.centerIn: parent
                text: AiChat.busy ? "\u{F04DB}" : "\u{F048A}"
                font.pixelSize: 18
                color: AiChat.busy || input.text.trim() !== "" ? Theme.primaryContent : Theme.textMuted
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: AiChat.busy ? AiChat.stop() : root.sendInput()
            }
        }
    }

    // ── The model chip, Functions, and quick commands ─────────────────────
    Item {
        id: footer

        anchors.bottom: parent.bottom
        width: parent.width
        height: 32

        Row {
            spacing: 4

            FooterChip {
                glyph: "\u{F0674}"
                text: AiChat.modelLabel
                lit: input.text.startsWith("/model")
                // model pills over the box (like the Anime site chip)
                onClicked: {
                    AiChat.refreshModels();
                    if (AiChat.usable.length === 0) {
                        AiChat.send("/model");   // says there are none
                        return;
                    }
                    input.text = "/model ";
                    input.cursorPosition = input.length;
                    input.forceActiveFocus();
                }
            }

            FooterChip {
                glyph: "\u{F1064}"
                text: "Functions"
                lit: AiChat.tools
                onClicked: AiChat.send("/tool")
            }

            // distro, desktop, time and last app, with the next message only
            FooterChip {
                glyph: "\u{F0322}"
                text: "What I'm on"
                tip: (AiChat.withContext ? "Goes with your next message, then off: " : "Send with your next message: ") + AiChat.machine(true) + ", and the date and time"
                lit: AiChat.withContext
                onClicked: {
                    AiChat.withContext = !AiChat.withContext;
                    input.forceActiveFocus();
                }
            }
        }

        Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6

            Repeater {
                model: ["/", "/clear"]

                Rectangle {
                    id: quick

                    required property string modelData

                    width: quickLabel.implicitWidth + 22
                    height: 30
                    radius: 15
                    color: quickArea.containsMouse ? Theme.tileFillHigh : Theme.tileFill

                    Label {
                        id: quickLabel
                        anchors.centerIn: parent
                        text: quick.modelData
                        font.pixelSize: 14
                    }

                    MouseArea {
                        id: quickArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (quick.modelData === "/clear") {
                                AiChat.clear();
                            } else {
                                input.text = "/";
                                input.cursorPosition = 1;
                            }
                            input.forceActiveFocus();
                        }
                    }
                }
            }
        }
    }

    // small round header button
    component CardButton: Rectangle {
        id: cardButton

        property string glyph
        property string tip
        property bool lit: false
        signal clicked

        width: 30
        height: 30
        radius: 10
        color: lit ? Theme.secondaryContainer : cardArea.containsMouse ? Theme.hoverLayer : "transparent"

        Icon {
            anchors.centerIn: parent
            text: cardButton.glyph
            font.pixelSize: 15
            color: cardButton.lit ? Theme.secondaryContainerContent : Theme.text
        }

        MouseArea {
            id: cardArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: cardButton.clicked()
        }

        Tooltip {
            target: cardButton
            text: cardButton.tip
            hovered: cardArea.containsMouse
        }
    }

    // chip under the box: icon and word, lit while on
    component FooterChip: Rectangle {
        id: chip

        property string glyph
        property string text
        property bool lit: false
        property string tip: ""
        signal clicked

        width: chipRow.implicitWidth + 20
        height: 32
        radius: 16
        color: lit ? Theme.secondaryContainer : chipArea.containsMouse ? Theme.tileFillHigh : "transparent"

        Row {
            id: chipRow

            anchors.centerIn: parent
            spacing: 6

            Icon {
                anchors.verticalCenter: parent.verticalCenter
                text: chip.glyph
                font.pixelSize: 14
                color: chip.lit ? Theme.secondaryContainerContent : Theme.text
            }

            Label {
                anchors.verticalCenter: parent.verticalCenter
                text: chip.text
                font.pixelSize: Theme.smallSize
                color: chip.lit ? Theme.secondaryContainerContent : Theme.text
            }
        }

        MouseArea {
            id: chipArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: chip.clicked()
        }

        Tooltip {
            target: chip
            text: chip.tip
            hovered: chipArea.containsMouse && chip.tip !== ""
            up: true
        }
    }
}
