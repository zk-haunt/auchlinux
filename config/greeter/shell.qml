//@ pragma ShellId auch-greeter

// The auch login screen: a Quickshell greeter for greetd, in a Hyprland of
// its own (hyprland.lua), installed to /etc/greetd/auch by install-greeter.sh.
// The login screen on every screen (the first takes the typing); once you're
// signed in it hands your session to greetd and quits.
//
// Its look is the word in /etc/greetd/auch/look (install-greeter.sh look
// NAME): onmeds (LoginScreen.qml, the default) or one of the SDDM themes in
// themes/ (corners, candy, winter), which run on ThemeBridge.qml. A look that
// doesn't load falls back to onmeds.
//
//   AUCH_GREETER_PREVIEW=1 qs -p config/greeter    in a window, signing in
//                                                  does nothing
//   AUCH_GREETER_LOOK=winter                       another look than the file's
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
// the SDDM looks' folders, so Quickshell makes their modules (each Main.qml
// is loaded by its file)
import qs.themes.corners as CornersLook
import qs.themes.candy as CandyLook
import qs.themes.winter as WinterLook

ShellRoot {
    id: root

    readonly property bool preview: Quickshell.env("AUCH_GREETER_PREVIEW") === "1"
    readonly property var looks: ["onmeds", "corners", "candy", "winter"]
    property string fileLook: ""
    readonly property string wanted: Quickshell.env("AUCH_GREETER_LOOK") || fileLook
    readonly property string look: looks.includes(wanted) ? wanted : "onmeds"

    FileView {
        path: Quickshell.shellDir + "/look"
        printErrors: false
        onLoaded: root.fileLook = text().trim()
    }

    // the SDDM theme's theme.conf
    Binding {
        target: ThemeBridge
        property: "theme"
        value: root.look === "onmeds" ? "" : root.look
    }

    component Look: Loader {
        id: loader

        property bool main: true

        sourceComponent: root.look === "onmeds" || failed ? onmeds : undefined
        source: root.look !== "onmeds" && !failed && ThemeBridge.ready ? Qt.resolvedUrl("themes/" + root.look + "/Main.qml") : ""
        property bool failed: false
        onStatusChanged: {
            if (status === Loader.Error) {
                console.log("greeter: the", root.look, "look didn't load; onmeds instead");
                failed = true;
            }
        }

        Component {
            id: onmeds

            LoginScreen {
                login: Login
                main: loader.main
            }
        }
    }

    Variants {
        model: root.preview ? [] : Quickshell.screens

        PanelWindow {
            id: win

            required property ShellScreen modelData
            readonly property bool main: modelData === Quickshell.screens[0]

            screen: modelData
            anchors.top: true
            anchors.bottom: true
            anchors.left: true
            anchors.right: true
            exclusionMode: ExclusionMode.Ignore
            color: "black"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "auch-greeter"
            WlrLayershell.keyboardFocus: main ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            Look {
                anchors.fill: parent
                main: win.main
                focus: win.main
            }
        }
    }

    LazyLoader {
        active: root.preview

        FloatingWindow {
            implicitWidth: 1280
            implicitHeight: 720
            title: "auch login screen (preview: " + root.look + ")"

            Look {
                anchors.fill: parent
                focus: true
            }
        }
    }
}
