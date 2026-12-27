.pragma library

// The aluminium style's measurements (Material 3 Expressive, ChromeOS-like):
// 32 dp status bar, 50 dp taskbar, 28 dp panel corners on opaque tonal
// surfaces, pills for buttons and search. dp drawn 1:1 as px.

var statusHeight = 32;
var taskbarHeight = 50;

// Panels: corners, and how far from a bar and the screen's side they sit.
var panelRadius = 28;
var panelGap = 8;
var sideMargin = 8;

// The taskbar: the launcher pill, the app circles and their spacing (centre
// to centre about 59 dp), the running line under an app.
var launcherWidth = 60;
var launcherHeight = 36;
var appSize = 36;
var appPitch = 52;

// Quick settings: a slider's track, a big tile, a round tile.
var sliderHeight = 30;
var bigTileHeight = 56;
var smallTileHeight = 50;

// Motion: M3's emphasized curves. Coming in decelerates for 400 ms; going
// out accelerates away in 200.
var enterMs = 400;
var exitMs = 200;
var enterCurve = [0.05, 0.7, 0.1, 1.0, 1, 1];
var exitCurve = [0.3, 0.0, 0.8, 0.15, 1, 1];
