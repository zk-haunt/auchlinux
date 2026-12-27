.pragma library

// The pacman style's values: Nothing OS on a desktop: black surfaces, white
// type, one red accent, dot-matrix numbers; the wallpaper's colours stay out
// (the shared cards keep Theme's palette).

var statusHeight = 32;
var dockIcon = 44;
var dockPad = 8;
var dockLift = 8;
var panelRadius = 24;
var tileRadius = 18;

// Nothing's red, for what's live: recording, unread, today, the focused app.
var red = "#D71921";

// The greys, dark (the default) or light.
function palette(dark) {
    return dark ? {
        bg: "#000000",
        surface: "#0E0E0E",
        raised: "#1C1C1C",
        line: "#2A2A2A",
        text: "#FFFFFF",
        muted: "#8C8C8C",
        on: "#FFFFFF",
        onInk: "#000000"
    } : {
        bg: "#F2F2F2",
        surface: "#FFFFFF",
        raised: "#E6E6E6",
        line: "#D4D4D4",
        text: "#000000",
        muted: "#6E6E6E",
        on: "#000000",
        onInk: "#FFFFFF"
    };
}

// Motion: brisk and plain.
var enterMs = 240;
var exitMs = 160;
