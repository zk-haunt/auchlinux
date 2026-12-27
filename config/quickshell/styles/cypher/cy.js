.pragma library

// The cypher style's tokens: a netrunner HUD of our own (ideas from
// arcangel0/cyberarch-dotfiles and AndreaNec/Cyberpunk-quickshell, neither
// licensed, so nothing copied; no game art). Red main, cyan second, on
// near-black; Oxanium and Share Tech Mono (OFL, install-fonts.sh cypher).

var red = "#ff2d3d";
var redDim = "#7a1620";
var cyan = "#2de2ff";
var cyanDim = "#13525e";
var yellow = "#f5e663";
var green = "#5cff9d";
var bg = "#0a0a0f";
var panel = "#0f0f16";
var raised = "#181822";
var text = "#e6e8ef";
var dim = "#7c8190";

var font = "Oxanium";
var mono = "Share Tech Mono";

// the top HUD strip: its height; how far panels keep from the screen's edges
var barHeight = 56;
var barMargin = 6;
// the corners cut off every frame
var cut = 10;

// a panel's wipe on arrival and leaving (ms; DecodeReveal.qml)
var revealIn = 240;
var revealOut = 150;
// text decoding into place (CipherText.qml): a frame this often (ms), this
// many frames, from these glyphs
var decodeStep = 32;
var decodeFrames = 12;
var glyphs = "0123456789ABCDEF#$%&*+=<>/\\|";

// a colour with alpha, from "#rrggbb" (or a QML color, "#aarrggbb")
function a(hex, alpha) {
    var s = String(hex);
    var rgb = s.length === 9 ? s.slice(3) : s.slice(1);
    var v = Math.round(Math.max(0, Math.min(1, alpha)) * 255).toString(16);
    return "#" + (v.length < 2 ? "0" + v : v) + rgb;
}
