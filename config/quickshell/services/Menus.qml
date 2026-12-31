pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// Shell side of lib/qs-dmenu: scripts' menus arrive as JSON lines on
// $XDG_RUNTIME_DIR/auch-menu.sock, show in MenuWindow, the pick goes back.
// A newer menu cancels the old.
Singleton {
    id: root

    // current request, or null
    property var request: null
    property var client: null
    readonly property bool open: request !== null
    // a style draws the menu itself (eclipse's Convex bar, from Bus.card
    // "menu"): MenuWindow stays down
    property bool hosted: false

    function accept(answer) {
        send(Object.assign({ ok: true }, answer));
    }

    function cancel() {
        send({ ok: false });
    }

    function send(answer) {
        const c = root.client;
        root.request = null;
        root.client = null;
        if (Bus.card === "menu")
            Bus.card = "";
        if (c && c.connected) {
            c.write(JSON.stringify(answer) + "\n");
            c.flush();
        }
    }

    function receive(conn, line) {
        let req;
        try {
            req = JSON.parse(line);
        } catch (e) {
            return;
        }
        if (root.client)
            root.cancel();
        root.client = conn;
        root.request = req;
        Bus.show("menu");
    }

    function dropped(conn) {
        if (conn === root.client) {
            root.request = null;
            root.client = null;
            if (Bus.card === "menu")
                Bus.card = "";
        }
    }

    // a card opening cancels the menu
    Connections {
        target: Bus
        function onCardChanged() {
            if (root.request && Bus.card !== "menu")
                root.cancel();
        }
    }

    SocketServer {
        active: true
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/auch-menu.sock"
        handler: Socket {
            id: conn
            parser: SplitParser {
                onRead: line => root.receive(conn, line)
            }
            onConnectionStateChanged: if (!connected) root.dropped(conn)
        }
    }
}
