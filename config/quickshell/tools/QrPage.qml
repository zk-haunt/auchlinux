import QtQuick
import Quickshell
import Quickshell.Io
import qs.common
import qs.widgets

// QR code page (Super+Q → Make a QR code; Alt+Q in clipboard history; >qr in
// the launcher, via Bus.qrText): the code draws as you type, black on white;
// copy or save to ~/Pictures/QR. Starts with a clipboard link. "Wi-Fi" makes
// the join code for the current network (qr-wifi.sh) with its password.
Column {
    id: root

    signal back

    readonly property bool live: visible && Bus.showing("hub")
    // the Wi-Fi join code while one is up (the field then shows its name)
    property string wifiCode: ""
    property string wifiName: ""
    readonly property string payload: wifiCode !== "" ? wifiCode : field.text
    // the Wi-Fi password as text (P: field, unescaped)
    readonly property string wifiPassword: {
        const m = /;P:((?:\\.|[^;\\])*);/.exec(wifiCode);
        return m ? m[1].replace(/\\(.)/g, "$1") : "";
    }
    // the code's modules, a string of '1' and '0' per row
    property var rows: []
    property string problem: ""
    property string done: ""

    spacing: 14

    function setText(t) {
        wifiCode = "";
        wifiName = "";
        field.text = t;
        field.cursorPosition = field.text.length;
    }

    // a saved network's join code (qr-wifi.sh SSID), or the one you're on
    function shareWifi(ssid) {
        field.text = "";
        wifi.command = [Paths.script("network/qr-wifi.sh")].concat(ssid ? [ssid] : []);
        wifi.running = true;
    }

    // made already open when the tools card loads on demand: start as if opened
    Component.onCompleted: if (live) liveChanged()
    onLiveChanged: if (live) {
        done = "";
        if (Bus.qrWifi !== "") {
            shareWifi(Bus.qrWifi);
            Bus.qrWifi = "";
        } else if (Bus.qrText !== "") {
            setText(Bus.qrText);
            Bus.qrText = "";
        } else if (field.text === "" && wifiCode === "") {
            clip.running = true;
        }
        field.forceActiveFocus();
    }

    Connections {
        target: Bus
        function onQrWifiChanged() {
            if (root.live && Bus.qrWifi !== "") {
                root.shareWifi(Bus.qrWifi);
                Bus.qrWifi = "";
            }
        }
        function onQrTextChanged() {
            if (root.live && Bus.qrText !== "") {
                root.setText(Bus.qrText);
                Bus.qrText = "";
            }
        }
    }

    onPayloadChanged: {
        done = "";
        redraw.restart();
    }

    Timer {
        id: redraw
        interval: 120
        onTriggered: {
            if (root.payload === "") {
                root.rows = [];
                root.problem = "";
                return;
            }
            make.command = ["qrencode", "-t", "ASCII", "-m", "0", "-l", "M", "--", root.payload];
            make.running = true;
        }
    }

    // qrencode's ASCII: two characters a module, "##" dark
    Process {
        id: make
        stdout: StdioCollector {
            id: makeOut
        }
        stderr: StdioCollector {
            id: makeErr
        }
        onExited: code => {
            if (code !== 0) {
                root.rows = [];
                root.problem = /too large/i.test(makeErr.text) ? "Too long for a QR code (about 2,300 letters at most)" : (makeErr.text.trim() || "qrencode failed");
                return;
            }
            root.problem = "";
            root.rows = makeOut.text.split("\n").filter(l => l.length > 0).map(l => {
                let r = "";
                for (let i = 0; i < l.length; i += 2)
                    r += l[i] === "#" ? "1" : "0";
                return r;
            });
        }
    }

    // a link on the clipboard, to start with
    Process {
        id: clip
        command: ["sh", "-c", "wl-paste -l 2>/dev/null | grep -q '^text/plain' && wl-paste -n -t text/plain 2>/dev/null | head -c 2500"]
        stdout: StdioCollector {
            onStreamFinished: {
                const t = text.trim();
                if (field.text === "" && root.wifiCode === "" && /^(https?:\/\/|www\.)\S+$/i.test(t))
                    root.setText(t);
            }
        }
    }
    Process {
        id: fromClipboard
        command: ["sh", "-c", "wl-paste -n -t text/plain 2>/dev/null | head -c 2500"]
        stdout: StdioCollector {
            onStreamFinished: if (text !== "")
                root.setText(text)
        }
    }

    Process {
        id: wifi
        command: [Paths.script("network/qr-wifi.sh")]
        stdout: StdioCollector {
            id: wifiOut
        }
        stderr: StdioCollector {
            id: wifiErr
        }
        onExited: code => {
            const lines = wifiOut.text.split("\n");
            if (code !== 0 || lines.length < 2) {
                root.problem = wifiErr.text.trim() || "No Wi-Fi code";
                return;
            }
            root.wifiName = lines[0];
            root.wifiCode = lines[1];
        }
    }

    // the picture: copied, or saved in ~/Pictures/QR
    Process {
        id: picture
        property string what: ""
        onExited: code => {
            if (code === 0)
                root.done = what === "copy" ? "Copied the picture" : "Saved in ~/Pictures/QR";
            else
                root.done = "Couldn't make the picture";
        }
    }

    function copyPicture() {
        picture.what = "copy";
        picture.command = ["sh", "-c", "qrencode -s 12 -m 4 -l M -o - -- \"$1\" | wl-copy -t image/png", "sh", payload];
        picture.running = true;
    }

    function savePicture() {
        const name = (wifiCode !== "" ? "wifi-" : "qr-") + Qt.formatDateTime(new Date(), "yyyy-MM-dd-HHmmss") + ".png";
        picture.what = "save";
        picture.command = ["sh", "-c", "mkdir -p \"$2\" && qrencode -s 12 -m 4 -l M -o \"$2/$3\" -- \"$1\"", "sh", payload, Paths.home + "/Pictures/QR", name];
        picture.running = true;
    }

    // ── Header ────────────────────────────────────────────────────────────
    Item {
        width: parent.width
        height: 30

        BarButton {
            anchors.verticalCenter: parent.verticalCenter
            icon: "\u{F0141}"
            text: "QR code"
            onClicked: root.back()
        }

        Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6

            BarButton {
                icon: "\u{F05A9}"
                text: "Wi-Fi"
                tooltip: "A code that joins this Wi-Fi: a phone's camera reads it"
                onClicked: root.shareWifi("")
            }

            BarButton {
                icon: "\u{F0192}"
                text: "Clipboard"
                tooltip: "What's on the clipboard"
                onClicked: fromClipboard.running = true
            }

            // scan with the webcam (zbarcam; first code ends it, nothing saved)
            BarButton {
                icon: "\u{F05A0}"
                text: webcamScan.running ? "Stop" : "Webcam"
                tooltip: "Read a code held up to the webcam"
                onClicked: {
                    if (webcamScan.running) {
                        webcamScan.running = false;
                        return;
                    }
                    root.problem = "";
                    root.done = "Hold the code up to the webcam…";
                    webcamScan.running = true;
                }
            }
        }
    }

    Process {
        id: webcamScan
        command: ["sh", "-c", "command -v zbarcam >/dev/null || { echo 'NOZBAR'; exit 0; }; exec timeout 60 zbarcam --oneshot --raw 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: {
                const t = text.trim();
                if (t === "NOZBAR") {
                    root.done = "";
                    root.problem = "Needs zbar: sudo pacman -S zbar";
                } else if (t !== "") {
                    root.setText(t);
                    root.done = "Read from the webcam";
                } else {
                    root.done = "";
                    root.problem = "No code read (a minute passed, or it was stopped)";
                }
            }
        }
    }

    // ── What goes in it ───────────────────────────────────────────────────
    Rectangle {
        width: parent.width
        height: 44
        radius: 14
        color: Theme.tileFill
        border.width: field.activeFocus ? 2 : 1
        border.color: field.activeFocus ? Theme.primary : Theme.islandBorder

        Icon {
            id: lead
            x: 14
            anchors.verticalCenter: parent.verticalCenter
            text: root.wifiCode !== "" ? "\u{F05A9}" : "\u{F0432}"
            font.pixelSize: 16
            color: Theme.primary
        }

        TextInput {
            id: field

            anchors.left: lead.right
            anchors.leftMargin: 12
            anchors.right: clear.left
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            visible: root.wifiCode === ""
            font.family: Theme.font
            font.pixelSize: 14
            color: Theme.text
            clip: true
            selectByMouse: true
            maximumLength: 3000
            inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
            Keys.onEscapePressed: Bus.card = ""

            Label {
                anchors.verticalCenter: parent.verticalCenter
                visible: field.text === ""
                text: "A link, or any text"
                color: Theme.textMuted
            }
        }

        Label {
            anchors.left: lead.right
            anchors.leftMargin: 12
            anchors.right: copyPassword.visible ? copyPassword.left : clear.left
            anchors.verticalCenter: parent.verticalCenter
            visible: root.wifiCode !== ""
            elide: Text.ElideRight
            textFormat: Text.StyledText
            text: "“" + root.wifiName + "”" + (root.wifiPassword !== "" ? "  ·  password <b>" + root.wifiPassword.replace(/&/g, "&amp;").replace(/</g, "&lt;") + "</b>" : "  ·  no password")
        }

        // the password on the clipboard (marked sensitive: history skips it)
        BarButton {
            id: copyPassword
            anchors.right: clear.left
            anchors.rightMargin: 4
            anchors.verticalCenter: parent.verticalCenter
            visible: root.wifiPassword !== ""
            icon: "\u{F018F}"
            tooltip: "Copy the password"
            onClicked: {
                Quickshell.execDetached(["sh", "-c", "printf %s \"$1\" | wl-copy --sensitive", "sh", root.wifiPassword]);
                root.done = "Copied the password";
            }
        }

        BarButton {
            id: clear
            anchors.right: parent.right
            anchors.rightMargin: 6
            anchors.verticalCenter: parent.verticalCenter
            visible: root.payload !== ""
            icon: "\u{F0156}"
            tooltip: "Clear"
            onClicked: {
                root.setText("");
                field.forceActiveFocus();
            }
        }
    }

    // ── The code ──────────────────────────────────────────────────────────
    Row {
        width: parent.width
        spacing: 16

        Rectangle {
            id: paper

            width: 220
            height: 220
            radius: 18
            color: root.rows.length > 0 ? "#ffffff" : Theme.tileFill

            Canvas {
                id: canvas

                anchors.fill: parent
                anchors.margins: 12
                visible: root.rows.length > 0
                onPaint: {
                    const c = getContext("2d");
                    c.reset();
                    const n = root.rows.length;
                    if (n === 0)
                        return;
                    // whole pixels a module, the rest left as the white quiet zone
                    const cell = Math.max(1, Math.floor(width / n));
                    const off = Math.floor((width - cell * n) / 2);
                    c.fillStyle = "#000000";
                    for (let y = 0; y < n; y++) {
                        const r = root.rows[y];
                        for (let x = 0; x < r.length; x++)
                            if (r[x] === "1")
                                c.fillRect(off + x * cell, off + y * cell, cell, cell);
                    }
                }

                Connections {
                    target: root
                    function onRowsChanged() {
                        canvas.requestPaint();
                    }
                }
            }

            Icon {
                anchors.centerIn: parent
                visible: root.rows.length === 0
                text: "\u{F0432}"
                font.pixelSize: 64
                color: Theme.withAlpha(Theme.textMuted, 0.35)
            }
        }

        Column {
            width: parent.width - paper.width - parent.spacing
            anchors.verticalCenter: parent.verticalCenter
            spacing: 10

            Label {
                width: parent.width
                wrapMode: Text.WordWrap
                text: root.problem !== "" ? root.problem
                    : root.rows.length === 0 ? "Type or paste something, and its code draws here."
                    : (root.wifiCode !== "" ? "Wi-Fi “" + root.wifiName + "”" : root.payload.length + (root.payload.length === 1 ? " character" : " characters")) + " · " + root.rows.length + " × " + root.rows.length
                color: root.problem !== "" ? Theme.error : Theme.textMuted
                font.pixelSize: Theme.smallSize
            }

            BarButton {
                visible: root.rows.length > 0
                icon: "\u{F018F}"
                text: "Copy picture"
                onClicked: root.copyPicture()
            }

            BarButton {
                visible: root.rows.length > 0
                icon: "\u{F0193}"
                text: "Save picture"
                onClicked: root.savePicture()
            }

            Label {
                visible: root.done !== ""
                text: root.done
                color: Theme.primary
                font.pixelSize: Theme.smallSize
            }
        }
    }

    Label {
        width: parent.width
        wrapMode: Text.WordWrap
        text: "Super+Q opens this (or scans a code on the screen); Webcam reads one held up to the camera; Alt+Q on a text in the clipboard history, >qr and a link typed in the launcher do too."
        font.pixelSize: 10
        color: Theme.textMuted
    }
}
