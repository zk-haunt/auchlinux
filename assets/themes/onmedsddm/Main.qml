import QtQuick
import QtQuick.Effects
import QtQml

// onmeds login screen: blurred wallpaper, a big clock, three islands.
// Wallpaper and colours come from dataDir (login-screen-sync.sh).
Rectangle {
    id: root

    width: 1920
    height: 1080
    color: c("surface_container_lowest", "#0f1115")

    readonly property string dataDir: (config.dataDir && String(config.dataDir) !== "") ? String(config.dataDir) : "/var/lib/onmeds-sddm"
    readonly property string textFont: "Inter"
    readonly property string iconFont: "JetBrainsMono Nerd Font Propo"

    // ── The desktop's colours, else a dark default ──
    // palette.png: a marker pixel, then one per name (same order as
    // login-screen-sync.sh)
    readonly property var paletteNames: ["surface_container_lowest", "primary", "on_primary", "surface_container", "on_surface", "on_surface_variant", "outline_variant", "error", "on_error"]
    readonly property string paletteSrc: "file://" + dataDir + "/palette.png"
    property var pal: ({})
    Canvas {
        width: root.paletteNames.length + 1
        height: 1
        opacity: 0
        Component.onCompleted: loadImage(root.paletteSrc)
        onImageLoaded: requestPaint()
        onPaint: {
            if (!isImageLoaded(root.paletteSrc))
                return;
            const ctx = getContext("2d");
            ctx.clearRect(0, 0, width, height);
            ctx.drawImage(root.paletteSrc, 0, 0);
            const d = ctx.getImageData(0, 0, width, 1).data;
            ctx.clearRect(0, 0, width, height);
            // no marker: defaults
            if (d[0] !== 97 || d[1] !== 117 || d[2] !== 1 || d[3] !== 255)
                return;
            const out = {};
            for (let i = 0; i < root.paletteNames.length; i++) {
                const o = (i + 1) * 4;
                if (d[o + 3] === 255)
                    out[root.paletteNames[i]] = Qt.rgba(d[o] / 255, d[o + 1] / 255, d[o + 2] / 255, 1);
            }
            root.pal = out;
        }
    }
    function c(name, fallback) {
        return pal[name] !== undefined ? pal[name] : fallback;
    }
    readonly property color primary: c("primary", "#adc6ff")
    readonly property color onPrimary: c("on_primary", "#002e69")
    readonly property color surfaceContainer: c("surface_container", "#1d2024")
    readonly property color text: c("on_surface", "#e2e2e9")
    readonly property color muted: c("on_surface_variant", "#c4c6d0")
    readonly property color outline: c("outline_variant", "#44474f")
    readonly property color error: c("error", "#ffb4ab")
    readonly property color onError: c("on_error", "#690005")
    function alpha(col, a) {
        return Qt.rgba(col.r, col.g, col.b, a);
    }

    // ── The time ──
    property date now: new Date()
    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: root.now = new Date()
    }

    // ── Who, which session, what's said ──
    Instantiator {
        id: users
        model: userModel
        delegate: QtObject {
            required property string name
            required property string realName
            readonly property string shown: realName !== "" ? realName : name
        }
    }
    Instantiator {
        id: sessions
        model: sessionModel
        delegate: QtObject {
            required property string name
        }
    }
    property int userIndex: userModel.lastIndex >= 0 ? userModel.lastIndex : 0
    property int sessionIndex: sessionModel.lastIndex >= 0 ? sessionModel.lastIndex : 0
    readonly property var user: users.count > 0 ? users.objectAt(Math.min(userIndex, users.count - 1)) : null
    readonly property var session: sessions.count > 0 ? sessions.objectAt(Math.min(sessionIndex, sessions.count - 1)) : null
    readonly property string userName: user ? user.name : ""
    readonly property string userShown: user ? user.shown : ""
    readonly property string sessionShown: session ? session.name : ""
    readonly property string layoutShown: keyboard && keyboard.layouts && keyboard.layouts.length > keyboard.currentLayout
        ? String(keyboard.layouts[keyboard.currentLayout].shortName).toUpperCase() : ""

    property string note: ""
    property bool noteIsError: false
    property bool busy: false
    // power buttons need a second press within 3 s
    property string armed: ""

    function say(text, isError) {
        note = text;
        noteIsError = isError;
        noteTimer.restart();
    }
    Timer {
        id: noteTimer
        interval: 4000
        onTriggered: root.note = ""
    }
    Timer {
        id: armTimer
        interval: 3000
        onTriggered: root.armed = ""
    }

    function logIn() {
        if (busy || userName === "")
            return;
        busy = true;
        say("Signing in…", false);
        sddm.login(userName, input.text, Math.min(sessionIndex, Math.max(0, sessions.count - 1)));
    }
    function power(what) {
        if (armed !== what) {
            armed = what;
            armTimer.restart();
            say(what === "sleep" ? "Again to sleep" : what === "reboot" ? "Again to restart" : "Again to power off", false);
            return;
        }
        armed = "";
        if (what === "sleep")
            sddm.suspend();
        else if (what === "reboot")
            sddm.reboot();
        else
            sddm.powerOff();
    }

    Connections {
        target: sddm
        function onLoginFailed() {
            root.busy = false;
            input.text = "";
            root.say("Wrong password", true);
            shakeAnim.restart();
            input.forceActiveFocus();
        }
        function onLoginSucceeded() {
            root.say("Welcome", false);
        }
        function onInformationMessage(message) {
            root.say(message, false);
        }
    }

    // ── The wallpaper, zoomed and blurred ──
    Image {
        id: wallpaper
        anchors.fill: parent
        source: "file://" + root.dataDir + "/background.jpg"
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: false
        visible: false
    }
    MultiEffect {
        anchors.fill: parent
        source: wallpaper
        blurEnabled: true
        blurMax: 64
        blur: 1
        brightness: -0.2
        saturation: -0.05
        scale: 1.1
        opacity: wallpaper.status === Image.Ready ? 1 : 0
        Behavior on opacity {
            NumberAnimation { duration: 500 }
        }
    }

    // ── The clock ──
    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height * 0.27
        spacing: 4

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatTime(root.now, "hh:mm")
            font.family: root.textFont
            font.pixelSize: 160
            font.weight: Font.Bold
            color: root.alpha(root.text, 0.95)
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatDate(root.now, "dddd, d MMMM")
            font.family: root.textFont
            font.pixelSize: 22
            font.weight: Font.Medium
            color: root.alpha(root.text, 0.85)
        }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            topPadding: 14
            spacing: 8
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "\u{F0004}"
                font.family: root.iconFont
                font.pixelSize: 15
                color: root.alpha(root.text, 0.75)
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: sddm.hostName ? "Welcome to " + sddm.hostName : "Welcome"
                font.family: root.textFont
                font.pixelSize: 15
                font.weight: Font.Medium
                color: root.alpha(root.text, 0.75)
            }
        }
    }

    // ── What's said: a wrong password, Caps Lock, the power button armed ──
    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: bar.top
        anchors.bottomMargin: 14
        text: root.note !== "" ? root.note : keyboard && keyboard.capsLock ? "Caps Lock is on" : ""
        visible: text !== ""
        font.family: root.textFont
        font.pixelSize: 13
        font.weight: Font.DemiBold
        color: root.noteIsError ? root.error : root.text
    }

    // ── The bar: three islands ──
    component Island: Rectangle {
        height: 56
        radius: height / 2
        color: root.alpha(root.surfaceContainer, 0.88)
        border.width: 1
        border.color: root.alpha(root.outline, 0.6)
    }
    component Glyph: Text {
        font.family: root.iconFont
        font.pixelSize: 18
        color: root.muted
    }
    component Words: Text {
        font.family: root.textFont
        font.pixelSize: 13
        color: root.muted
    }

    Row {
        id: bar
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 28
        spacing: 10

        // Who, and the keyboard layout.
        Island {
            width: who.implicitWidth + 32

            Row {
                id: who
                anchors.centerIn: parent
                spacing: 10

                Glyph {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "\u{F0004}"
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.userShown
                    font.family: root.textFont
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                    color: root.text
                    MouseArea {
                        anchors.fill: parent
                        enabled: users.count > 1
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.userIndex = (root.userIndex + 1) % users.count;
                            input.forceActiveFocus();
                        }
                    }
                }
                Glyph {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.layoutShown !== ""
                    leftPadding: 6
                    text: "\u{F030C}"
                }
                Words {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.layoutShown !== ""
                    text: root.layoutShown
                    MouseArea {
                        anchors.fill: parent
                        enabled: keyboard && keyboard.layouts && keyboard.layouts.length > 1
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            keyboard.currentLayout = (keyboard.currentLayout + 1) % keyboard.layouts.length;
                            input.forceActiveFocus();
                        }
                    }
                }
            }
        }

        // The password: one shape per character.
        Island {
            id: field
            width: 360
            border.width: 1.5
            border.color: root.noteIsError && root.note !== "" ? root.error
                : input.activeFocus ? root.alpha(root.primary, 0.6) : root.alpha(root.outline, 0.6)

            transform: Translate { id: shake }
            SequentialAnimation {
                id: shakeAnim
                NumberAnimation { target: shake; property: "x"; to: -12; duration: 50 }
                NumberAnimation { target: shake; property: "x"; to: 12; duration: 70 }
                NumberAnimation { target: shake; property: "x"; to: -8; duration: 60 }
                NumberAnimation { target: shake; property: "x"; to: 0; duration: 50 }
            }

            TextInput {
                id: input
                anchors.fill: parent
                opacity: 0
                echoMode: TextInput.Password
                focus: true
                enabled: !root.busy
                Keys.onReturnPressed: root.logIn()
                Keys.onEnterPressed: root.logIn()
                Keys.onEscapePressed: text = ""
                onTextChanged: {
                    if (root.noteIsError)
                        root.note = "";
                    field.syncTyped();
                }
            }
            function syncTyped() {
                const n = Math.min(input.text.length, 24);
                while (typed.count < n)
                    typed.append({ c: 0 });
                while (typed.count > n)
                    typed.remove(typed.count - 1);
            }
            ListModel {
                id: typed
            }

            Row {
                anchors.left: parent.left
                anchors.leftMargin: 24
                anchors.right: go.left
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4
                clip: true

                Repeater {
                    model: typed
                    PasswordShape {
                        required property int index
                        anchors.verticalCenter: parent.verticalCenter
                        kind: index
                        color: root.text
                        scale: 0
                        Component.onCompleted: scale = 1
                        Behavior on scale {
                            NumberAnimation { duration: 160; easing.type: Easing.OutBack }
                        }
                    }
                }
            }

            Text {
                anchors.left: parent.left
                anchors.leftMargin: 24
                anchors.verticalCenter: parent.verticalCenter
                visible: input.text === ""
                text: root.busy ? "Checking…" : "Enter password"
                font.family: root.textFont
                font.pixelSize: 14
                color: root.alpha(root.muted, 0.8)
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.IBeamCursor
                onClicked: input.forceActiveFocus()
            }

            // Log in.
            Rectangle {
                id: go
                anchors.right: parent.right
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                width: 42
                height: 42
                radius: 21
                color: root.primary
                opacity: root.busy ? 0.5 : 1

                Text {
                    anchors.centerIn: parent
                    text: "\u{F0054}"
                    font.family: root.iconFont
                    font.pixelSize: 20
                    color: root.onPrimary
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.logIn()
                }
            }
        }

        // The session, sleep, restart, power off.
        Island {
            width: power.implicitWidth + 24

            Row {
                id: power
                anchors.centerIn: parent
                spacing: 4

                // beside the row, not in it (avoids a layout loop)
                Item {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.sessionShown !== ""
                    width: sessionRow.implicitWidth
                    height: 40

                    Row {
                        id: sessionRow
                        anchors.verticalCenter: parent.verticalCenter
                        leftPadding: 8
                        rightPadding: 8
                        spacing: 8
                        Glyph {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "\u{F0379}"
                        }
                        Words {
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.sessionShown
                        }
                    }
                    MouseArea {
                        anchors.fill: parent
                        enabled: sessions.count > 1
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.sessionIndex = (root.sessionIndex + 1) % sessions.count;
                            input.forceActiveFocus();
                        }
                    }
                }

                Repeater {
                    model: [["sleep", "\u{F0904}", sddm.canSuspend], ["reboot", "\u{F0709}", sddm.canReboot], ["poweroff", "\u{F0425}", sddm.canPowerOff]]

                    Rectangle {
                        id: pbtn
                        required property var modelData
                        readonly property bool chosen: root.armed === modelData[0]
                        anchors.verticalCenter: parent.verticalCenter
                        // faint when SDDM can't do it
                        opacity: modelData[2] ? 1 : 0.35
                        width: 40
                        height: 40
                        radius: 20
                        color: chosen ? root.error : pArea.containsMouse ? root.alpha(root.text, 0.1) : "transparent"

                        Text {
                            anchors.centerIn: parent
                            text: pbtn.modelData[1]
                            font.family: root.iconFont
                            font.pixelSize: 18
                            color: pbtn.chosen ? root.onError : root.text
                        }
                        MouseArea {
                            id: pArea
                            anchors.fill: parent
                            enabled: pbtn.modelData[2]
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.power(pbtn.modelData[0]);
                                input.forceActiveFocus();
                            }
                        }
                    }
                }
            }
        }
    }

    Component.onCompleted: input.forceActiveFocus()
}
