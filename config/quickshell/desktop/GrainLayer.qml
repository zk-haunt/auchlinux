import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.common
import qs.services

// Grain (Settings > Display > Grain) where Hyprland's blur grain can't
// reach (grain.frag): "wallpaper" (under widgets) or "everything" (on top,
// hidden over fullscreen). Drawn once; made only while on.
Scope {
    id: root

    required property ShellScreen modelData

    readonly property real strength: Math.min(1, Prefs.grain * 1.6)

    // (an inline component can't see this file's ids: what it needs comes in)
    component Film: PanelWindow {
        id: film

        property bool above: false
        property ShellScreen shellScreen
        property real strength: 0

        screen: shellScreen
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        mask: Region {}
        // not "auch-": those are blurred, and this must not be
        WlrLayershell.namespace: "grain-film"
        WlrLayershell.layer: above ? WlrLayer.Overlay : WlrLayer.Background
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        ShaderEffect {
            anchors.fill: parent
            readonly property size size: Qt.size(width, height)
            readonly property real strength: film.strength
            fragmentShader: Qt.resolvedUrl("grain.frag.qsb")
        }
    }

    LazyLoader {
        // the live wallpaper draws its own (LiveWallView's grain)
        active: Prefs.grain > 0 && Prefs.grainWhere === "wallpaper" && !Prefs.liveWallpaper

        Film {
            shellScreen: root.modelData
            strength: root.strength
        }
    }

    LazyLoader {
        active: Prefs.grain > 0 && Prefs.grainWhere === "everything" && !Notifs.fullscreen

        Film {
            above: true
            shellScreen: root.modelData
            strength: root.strength
        }
    }
}
