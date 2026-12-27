.pragma library

// The tahoe style's measurements (macOS 26, Apple's HIG): a thin menu bar, a
// floating magnifying glass dock, glass popovers with generous corners. pt
// drawn 1:1 as px.

var menuBarHeight = 28;

// The dock: icon size, the gap between icons, the platter's padding, how
// far it floats above the screen's edge, how much an icon grows under the
// pointer and over how many neighbours that fades out.
var dockIcon = 54;
var dockGap = 6;
var dockPadding = 6;
var dockLift = 6;
var magnify = 1.8;
var falloff = 2.6;

// Popovers and panels.
var panelRadius = 20;
var tileRadius = 16;
var panelGap = 6;
var sideMargin = 8;

// Motion: quick, eased out, as macOS opens things.
var enterMs = 220;
var exitMs = 160;
var enterCurve = [0.2, 0.9, 0.3, 1.0, 1, 1];
var exitCurve = [0.4, 0.0, 1.0, 1.0, 1, 1];
