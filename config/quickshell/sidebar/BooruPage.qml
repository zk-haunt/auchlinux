import QtQuick
import QtQuick.Effects
import Quickshell
import qs.common
import qs.services
import qs.widgets

// Anime tab (after end-4): type tags (Enter asks; empty = newest); each answer
// is a card of pictures in two columns. Nothing loads until asked. "/"
// commands: /mode site, /next page, /clear, /lewd and /safe (NSFW switch),
// /key (Gelbooru key). Click a picture: open, copy link, save, add to or set
// as wallpaper. The asking is services/Booru.qml's.
Item {
    id: root

    property bool active: false
    // big picture, or null
    property var viewing: null

    // /lewd only while NSFW may be on and is off; /safe only while on
    readonly property var commands: [
        { name: "/mode", desc: "Pick the site: /mode and its name", args: true },
        { name: "/next", desc: "The next page of the last search", args: false },
        { name: "/clear", desc: "Clear the pictures", args: false },
        { name: "/safe", desc: "Safe-rated only again, and the last search again with it", args: false },
        { name: "/lewd", desc: "Allow NSFW (" + Booru.sites.filter(s => s.nsfw).map(s => s.name).join(", ") + " only), and the last search again with it", args: false },
        { name: "/key", desc: "A site's key, into the keyring: /key gelbooru KEY USERID, /key unsplash KEY, /key pexels KEY (none: removes it)", args: true }
    ].filter(c => c.name !== "/lewd" || (Booru.nsfwAllowed && !Booru.nsfw && Booru.current.nsfw)).filter(c => c.name !== "/safe" || Booru.nsfw)

    // word being typed, and its - or ~ prefix
    readonly property string lastWord: input.text.startsWith("/") ? "" : input.text.slice(input.text.lastIndexOf(" ") + 1)
    readonly property string wordSign: lastWord.match(/^[-~]*/)[0]

    // after "/": commands, then /mode's sites; else tags (Booru.tagHints)
    readonly property var suggestions: {
        const t = input.text;
        if (!t.startsWith("/")) {
            // last hints, narrowed to what's typed since
            const w = lastWord.slice(wordSign.length).toLowerCase();
            if (w === "" || Booru.tagHintsFor === "" || !w.startsWith(Booru.tagHintsFor))
                return [];
            // (Alcy kinds match by meaning: "land" finds fj)
            return Booru.tagHints.filter(h => h.name.startsWith(w) || (h.about ?? "").toLowerCase().split(" ").some(x => x.startsWith(w)))
                .map(h => ({ name: h.name, count: h.count ?? h.about, tag: true, desc: h.about ? "Alcy's kinds of picture" : Booru.current.name + "'s tags, most used first" }));
        }
        const sp = t.indexOf(" ");
        if (sp < 0)
            return commands.filter(c => c.name.startsWith(t));
        const rest = t.slice(sp + 1).toLowerCase();
        if (t.slice(0, sp) === "/mode")
            return Booru.sites.filter(s => s.name.toLowerCase().startsWith(rest) || s.id.startsWith(rest)).map(s => ({ name: "/mode " + s.id, label: s.name, desc: s.about + (s.nsfw ? " | SFW and NSFW" : " | Safe only"), args: false }));
        return [];
    }

    function focusInput() {
        input.forceActiveFocus();
    }

    function run(text) {
        const t = String(text).trim();
        input.text = "";
        viewing = null;
        if (!t.startsWith("/")) {
            Booru.search(t);
            return;
        }
        const [cmd, arg] = [t.split(/\s+/)[0], t.split(/\s+/).slice(1).join(" ")];
        if (cmd === "/mode")
            Booru.setSite(arg);
        else if (cmd === "/next")
            Booru.next();
        else if (cmd === "/clear")
            Booru.clear();
        else if (cmd === "/safe" || (cmd === "/lewd" && Booru.nsfwAllowed && Booru.current.nsfw)) {
            Booru.nsfw = cmd === "/lewd";
            Booru.again();
        }
        else if (cmd === "/key" && t.split(/\s+/)[1] === "gelbooru")
            Booru.setGelbooruKey(t.split(/\s+/)[2] ?? "", t.split(/\s+/)[3] ?? "");
        else if (cmd === "/key" && ["unsplash", "pexels"].includes(t.split(/\s+/)[1]))
            Booru.setApiKey(t.split(/\s+/)[1], t.split(/\s+/)[2] ?? "");
    }

    // Enter takes the suggestion (like Tab or a click); if already taken, runs
    // the command or searches
    function submit() {
        const item = suggest.visible ? suggestions[suggest.current] : null;
        const typed = item?.tag ? lastWord.slice(wordSign.length).toLowerCase() : input.text.trim();
        if (item && item.name !== typed)
            takeSuggestion(item);
        else
            run(input.text);
    }

    function takeSuggestion(item) {
        if (item.tag) {
            // the word becomes the tag, prefix kept
            input.text = input.text.slice(0, input.text.length - lastWord.length) + wordSign + item.name + " ";
            input.cursorPosition = input.length;
        } else if (item.args) {
            input.text = item.name + " ";
            input.cursorPosition = input.length;
        } else {
            run(item.name);
        }
        input.forceActiveFocus();
    }

    // pictures dealt into two columns, each to the shorter (extremes bounded)
    function columns(posts, width) {
        const cols = [[], []], h = [0, 0];
        for (const p of posts) {
            const c = h[0] <= h[1] ? 0 : 1;
            const ph = width * Math.min(2.2, Math.max(0.45, p.height / p.width));
            cols[c].push({ post: p, height: ph });
            h[c] += ph;
        }
        return cols;
    }

    // the big picture goes when NSFW stops being allowed
    Connections {
        target: Booru

        function onNsfwAllowedChanged() {
            if (!Booru.nsfwAllowed)
                root.viewing = null;
        }
    }

    // start with the newest, unless Work safety says wait for a search
    onActiveChanged: {
        if (!active)
            return;
        // rises and fades in on each open (after ii-p3drovfx)
        enter.restart();
        if (!Prefs.animeNoAutoload && Booru.responses.length === 0)
            Booru.search("");
    }

    transform: Translate {
        id: enterShift
    }

    ParallelAnimation {
        id: enter

        NumberAnimation { target: root; property: "opacity"; from: 0; to: 1; duration: Theme.normal + 60; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.emphasized }
        NumberAnimation { target: enterShift; property: "y"; from: 22; to: 0; duration: Theme.normal + 120; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.emphasized }
    }

    // ── The answers ───────────────────────────────────────────────────────
    ListView {
        id: answers

        visible: root.viewing === null
        anchors.top: parent.top
        anchors.bottom: suggest.visible ? suggest.top : box.top
        anchors.bottomMargin: 10
        width: parent.width
        clip: true
        spacing: 10
        model: Booru.responses
        boundsBehavior: Flickable.StopAtBounds
        onCountChanged: positionViewAtEnd()

        delegate: Rectangle {
            id: card

            required property var modelData
            required property int index
            // a new card rises in; rebuilt ones don't
            property real rise: 0
            transform: Translate {
                y: card.rise
            }
            Component.onCompleted: if (modelData.loading) cardIn.start()

            ParallelAnimation {
                id: cardIn

                NumberAnimation { target: card; property: "opacity"; from: 0; to: 1; duration: Theme.normal; easing.type: Easing.OutCubic }
                NumberAnimation { target: card; property: "rise"; from: 26; to: 0; duration: Theme.normal + 80; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.emphasized }
            }
            // newest card gets Next page
            readonly property bool newest: index === answers.count - 1
            readonly property real columnWidth: (width - 12 - 6) / 2
            readonly property var cols: root.columns(modelData.posts, columnWidth)

            width: answers.width
            height: cardColumn.implicitHeight + 12
            radius: 20
            color: Theme.tileFill

            Column {
                id: cardColumn

                x: 6
                y: 6
                width: parent.width - 12
                spacing: 8

                // site, tags, page
                Rectangle {
                    width: parent.width
                    height: 40
                    radius: 14
                    color: Theme.tileFillHigh

                    Row {
                        x: 12
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 24
                        spacing: 10

                        Icon {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "\u{F0674}"
                            font.pixelSize: 16
                            color: Theme.primary
                        }

                        Label {
                            anchors.verticalCenter: parent.verticalCenter
                            text: card.modelData.siteName
                            font.pixelSize: 15
                        }

                        Label {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - x
                            text: (card.modelData.tags || "newest") + (card.modelData.page > 1 ? " · page " + card.modelData.page : "") + (card.modelData.nsfw ? " · NSFW allowed" : "")
                            elide: Text.ElideRight
                            font.pixelSize: Theme.smallSize
                            color: Theme.textMuted
                        }
                    }
                }

                Label {
                    visible: card.modelData.loading || card.modelData.error !== ""
                    x: 8
                    text: card.modelData.loading ? "Asking " + card.modelData.siteName + "…" : card.modelData.error
                    color: card.modelData.error !== "" && !card.modelData.loading ? Theme.error : Theme.textMuted
                    bottomPadding: 6
                }

                // two columns
                Row {
                    visible: card.modelData.posts.length > 0
                    spacing: 6

                    Repeater {
                        model: card.cols

                        Column {
                            id: col

                            required property var modelData

                            width: card.columnWidth
                            spacing: 6

                            Repeater {
                                model: col.modelData

                                Item {
                                    id: cell

                                    required property var modelData

                                    width: col.width
                                    height: modelData.height

                                    Rectangle {
                                        anchors.fill: parent
                                        radius: 12
                                        color: Theme.tileFillHigh
                                    }

                                    Image {
                                        id: thumb
                                        anchors.fill: parent
                                        source: cell.modelData.post.preview
                                        fillMode: Image.PreserveAspectCrop
                                        asynchronous: true
                                        visible: false
                                    }

                                    Rectangle {
                                        id: thumbMask
                                        anchors.fill: parent
                                        radius: 12
                                        visible: false
                                        layer.enabled: true
                                    }

                                    MultiEffect {
                                        anchors.fill: parent
                                        source: thumb
                                        maskEnabled: true
                                        maskSource: thumbMask
                                        maskThresholdMin: 0.5
                                        maskSpreadAtMin: 1
                                        opacity: thumb.status === Image.Ready ? (cellArea.containsMouse ? 0.85 : 1) : 0
                                        Behavior on opacity {
                                            NumberAnimation { duration: Theme.fast }
                                        }
                                    }

                                    MouseArea {
                                        id: cellArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.viewing = cell.modelData.post
                                    }
                                }
                            }
                        }
                    }
                }

                // next page of the same search
                Rectangle {
                    visible: card.newest && !card.modelData.loading && card.modelData.posts.length > 0
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: nextRow.implicitWidth + 28
                    height: 36
                    radius: 18
                    color: nextArea.containsMouse ? Theme.tileFillHigh : Theme.surfaceContainer

                    Row {
                        id: nextRow

                        anchors.centerIn: parent
                        spacing: 6

                        Label {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Next page · " + (card.modelData.page + 1)
                            font.pixelSize: Theme.smallSize
                            font.weight: Font.DemiBold
                        }

                        Icon {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "\u{F0140}"
                            font.pixelSize: 14
                        }
                    }

                    MouseArea {
                        id: nextArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Booru.next()
                    }
                }
            }
        }

        // nothing asked yet
        Label {
            anchors.centerIn: parent
            visible: answers.count === 0
            width: parent.width - 40
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            text: "Type tags and Enter (landscape, sky, cat…), or \"/\" for the commands"
            color: Theme.textMuted
        }

        SmoothWheel {
            id: answersWheel

            flickable: answers
        }
    }

    // ── One picture, big ──────────────────────────────────────────────────
    Flickable {
        visible: root.viewing !== null
        anchors.top: parent.top
        anchors.bottom: box.top
        anchors.bottomMargin: 10
        width: parent.width
        contentHeight: viewer.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: viewer

            width: parent.width
            spacing: 10

            Item {
                width: parent.width
                height: Math.min(width * (root.viewing ? root.viewing.height / Math.max(1, root.viewing.width) : 0.75), 560)

                Image {
                    id: big
                    anchors.fill: parent
                    source: root.viewing?.sample ?? ""
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                }

                Label {
                    anchors.centerIn: parent
                    visible: big.status === Image.Loading
                    text: "Loading… " + Math.round(big.progress * 100) + "%"
                    color: Theme.textMuted
                }
            }

            Flow {
                width: parent.width
                spacing: 6

                Repeater {
                    model: [["\u{F004D}", "Back"], ["\u{F03CC}", "Open"], ["\u{F0337}", "Copy link"], ["\u{F018F}", "Copy picture"], ["\u{F01DA}", "Save"], ["\u{F02E9}", "To wallpapers"], ["\u{F0E09}", "Set wallpaper"]]

                    Rectangle {
                        id: action

                        required property var modelData

                        width: actionRow.implicitWidth + 24
                        height: 34
                        radius: 17
                        color: actionArea.containsMouse ? Theme.tileFillHigh : Theme.tileFill

                        Row {
                            id: actionRow

                            anchors.centerIn: parent
                            spacing: 6

                            Icon {
                                anchors.verticalCenter: parent.verticalCenter
                                text: action.modelData[0]
                                font.pixelSize: 14
                            }

                            Label {
                                anchors.verticalCenter: parent.verticalCenter
                                text: action.modelData[1]
                                font.pixelSize: Theme.smallSize
                            }
                        }

                        MouseArea {
                            id: actionArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                const p = root.viewing;
                                const what = action.modelData[1];
                                if (what === "Back")
                                    root.viewing = null;
                                else if (what === "Open")
                                    Qt.openUrlExternally(p.url);
                                else if (what === "Save")
                                    Booru.save(p);
                                else if (what === "To wallpapers")
                                    Booru.toWallpapers(p, false);
                                else if (what === "Set wallpaper")
                                    Booru.toWallpapers(p, true);
                                else if (what === "Copy picture")
                                    Booru.copyPicture(p);
                                else
                                    Booru.copyLink(p);
                            }
                        }
                    }
                }
            }

            Label {
                width: parent.width
                text: root.viewing?.tags ?? ""
                wrapMode: Text.Wrap
                font.pixelSize: Theme.smallSize
                color: Theme.textMuted
            }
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

    // ── Tags, or a command ────────────────────────────────────────────────
    Rectangle {
        id: box

        anchors.bottom: footer.top
        anchors.bottomMargin: 8
        width: parent.width
        height: 60
        radius: 22
        color: Theme.tileFill
        border.width: 1
        border.color: input.activeFocus ? Theme.primary : "transparent"

        TextInput {
            id: input

            anchors.left: parent.left
            anchors.leftMargin: 18
            anchors.right: send.left
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            font.family: Theme.font
            font.pixelSize: 14
            color: Theme.text
            clip: true

            // tag hints once typing pauses
            onTextChanged: hintSoon.restart()

            Timer {
                id: hintSoon
                interval: 250
                onTriggered: Booru.hintTags(root.lastWord.slice(root.wordSign.length))
            }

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
                } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    root.submit();
                    event.accepted = true;
                } else if (root.viewing === null && (event.key === Qt.Key_Home || event.key === Qt.Key_End) && (event.modifiers & Qt.ControlModifier)) {
                    // answers jump to top/end; plain Home/End still move the cursor
                    if (event.key === Qt.Key_Home)
                        answersWheel.toTop();
                    else
                        answersWheel.toBottom();
                    event.accepted = true;
                } else if (root.viewing === null && (event.key === Qt.Key_PageUp || event.key === Qt.Key_PageDown)) {
                    answersWheel.page(event.key === Qt.Key_PageUp ? -1 : 1);
                    event.accepted = true;
                } else if (event.key === Qt.Key_Escape) {
                    if (root.viewing)
                        root.viewing = null;
                    else if (input.text !== "")
                        input.text = "";
                    else
                        Bus.card = "";
                    event.accepted = true;
                }
            }
        }

        Label {
            anchors.left: input.left
            anchors.verticalCenter: parent.verticalCenter
            visible: input.text === ""
            text: "Enter tags, or \"/\" for commands"
            color: Theme.textMuted
        }

        Rectangle {
            id: send

            anchors.right: parent.right
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            width: 44
            height: 44
            radius: 14
            color: input.text.trim() !== "" ? Theme.primary : "transparent"

            Icon {
                anchors.centerIn: parent
                text: "\u{F048A}"
                font.pixelSize: 18
                color: input.text.trim() !== "" ? Theme.primaryContent : Theme.textMuted
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.run(input.text)
            }
        }
    }

    // ── The site, Allow NSFW, and quick commands ──────────────────────────
    Item {
        id: footer

        anchors.bottom: parent.bottom
        width: parent.width
        height: 32

        Row {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            Rectangle {
                width: siteRow.implicitWidth + 20
                height: 32
                radius: 16
                color: siteArea.containsMouse ? Theme.tileFillHigh : "transparent"

                Row {
                    id: siteRow

                    anchors.centerIn: parent
                    spacing: 6

                    Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "\u{F0674}"
                        font.pixelSize: 14
                    }

                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Booru.current.name
                        font.pixelSize: Theme.smallSize
                    }
                }

                MouseArea {
                    id: siteArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        input.text = "/mode ";
                        input.cursorPosition = input.length;
                        input.forceActiveFocus();
                    }
                }
            }

            // NSFW switch only when allowed (Booru.nsfwAllowed)
            Label {
                anchors.verticalCenter: parent.verticalCenter
                visible: Booru.nsfwAllowed
                text: "•"
                color: Theme.textMuted
            }

            Label {
                anchors.verticalCenter: parent.verticalCenter
                visible: Booru.nsfwAllowed
                text: "Allow NSFW"
                font.pixelSize: Theme.smallSize
                color: Booru.current.nsfw ? Theme.text : Theme.textMuted
            }

            // stays off on safe-only sites
            Rectangle {
                id: nsfwSwitch

                visible: Booru.nsfwAllowed
                anchors.verticalCenter: parent.verticalCenter
                width: 40
                height: 22
                radius: 11
                readonly property bool on: Booru.nsfw && Booru.current.nsfw

                opacity: Booru.current.nsfw ? 1 : 0.45
                color: on ? Theme.primary : Theme.tileFillHigh

                Rectangle {
                    x: nsfwSwitch.on ? parent.width - width - 3 : 3
                    anchors.verticalCenter: parent.verticalCenter
                    width: 16
                    height: 16
                    radius: 8
                    color: nsfwSwitch.on ? Theme.primaryContent : Theme.textMuted
                    Behavior on x {
                        NumberAnimation { duration: Theme.fast }
                    }
                }

                MouseArea {
                    id: nsfwArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Booru.current.nsfw ? Qt.PointingHandCursor : Qt.ForbiddenCursor
                    onClicked: if (Booru.current.nsfw) Booru.nsfw = !Booru.nsfw
                }

                Tooltip {
                    target: nsfwSwitch
                    text: Booru.current.nsfw ? (Booru.nsfw ? "On: NSFW too" : "Off: safe-rated pictures only") : "No NSFW on " + Booru.current.name + ": it's safe only"
                    hovered: nsfwArea.containsMouse
                }
            }
        }

        Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6

            Repeater {
                model: ["/mode", "/clear"]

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
                                root.run("/clear");
                            } else {
                                input.text = "/mode ";
                                input.cursorPosition = input.length;
                            }
                            input.forceActiveFocus();
                        }
                    }
                }
            }
        }
    }
}
