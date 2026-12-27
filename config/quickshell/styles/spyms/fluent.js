.pragma library

// The Fluent icons spyms uses: Microsoft's Fluent UI System Icons (MIT),
// installed by install-fonts.sh at commit 463d58b8186f874ab2f51cf0a08b4ff5097c912f;
// codepoints from that commit's 20 px name maps, so regenerate if the pin
// moves. Each name: [regular, filled].

var regularFont = "FluentSystemIcons-Regular";
var filledFont = "FluentSystemIcons-Filled";

var icons = {
    search: [0xf68f, 0xf699],
    window_multiple: [0xf8bc, 0xf8d4],
    apps: [0xf133, 0xf133],
    grid: [0xf462, 0xf466],
    apps_list: [0xf8cb, 0xf8e3],
    desktop: [0xf359, 0xf359],
    wifi_1: [0xf8ac, 0xf8c4],
    wifi_2: [0xf8ae, 0xf8c6],
    wifi_3: [0xf8b0, 0xf8c8],
    wifi_4: [0xf8b2, 0xf8ca],
    wifi_off: [0xee59, 0xee59],
    wifi_warning: [0xee5c, 0xee5c],
    bluetooth: [0xf1de, 0xf1de],
    bluetooth_disabled: [0xe153, 0xe160],
    bluetooth_connected: [0xe152, 0xe15f],
    airplane: [0xf10f, 0xf10f],
    speaker_0: [0xeb38, 0xeb41],
    speaker_1: [0xeb3d, 0xeb46],
    speaker_2: [0xeb42, 0xeb4b],
    speaker_mute: [0xeb4a, 0xeb53],
    speaker_off: [0xeb4f, 0xeb58],
    battery_0: [0xf1bb, 0xf1bb],
    battery_1: [0xf1bd, 0xf1bd],
    battery_2: [0xf1bf, 0xf1bf],
    battery_3: [0xf1c1, 0xf1c1],
    battery_4: [0xf1c3, 0xf1c3],
    battery_5: [0xf1c5, 0xf1c5],
    battery_6: [0xf1c7, 0xf1c7],
    battery_7: [0xf1c9, 0xf1c9],
    battery_8: [0xf1cb, 0xf1cb],
    battery_9: [0xf1cd, 0xf1cd],
    battery_10: [0xe143, 0xe14e],
    battery_charge: [0xf1cf, 0xf1cf],
    battery_saver: [0xf1d3, 0xf1d3],
    chevron_up: [0xf2b6, 0xf2b6],
    chevron_down: [0xf2a3, 0xf2a3],
    chevron_left: [0xf2aa, 0xf2aa],
    chevron_right: [0xf2b0, 0xf2b0],
    power: [0xf60e, 0xf618],
    settings: [0xf6a9, 0xf6b2],
    person: [0xf5bd, 0xf5c7],
    lock_closed: [0xe78f, 0xe79d],
    arrow_clockwise: [0xf13d, 0xf13d],
    weather_moon: [0xf87d, 0xf895],
    sign_out: [0xeafa, 0xeb03],
    arrow_exit: [0xe0c4, 0xe0c4],
    dark_theme: [0xe452, 0xe45e],
    drink_coffee: [0xf3c4, 0xf3c4],
    alert: [0xf114, 0xf114],
    alert_off: [0xf118, 0xf118],
    alert_snooze: [0xf11c, 0xf11c],
    alert_badge: [0xe018, 0xe018],
    brightness_high: [0xe1f7, 0xe20b],
    brightness_low: [0xe1fd, 0xe211],
    dismiss: [0xf369, 0xf369],
    delete: [0xf34c, 0xf34c],
    pin: [0xf601, 0xf60b],
    pin_off: [0xf603, 0xf60d],
    add: [0xf109, 0xf109],
    subtract: [0xebd0, 0xebca],
    play: [0xf605, 0xf60f],
    pause: [0xf5a1, 0xf5ab],
    previous: [0xf628, 0xf632],
    next: [0xf569, 0xf573],
    music_note_2: [0xe854, 0xe862],
    mic: [0xe7f9, 0xe807],
    mic_off: [0xe7fe, 0xe80c],
    eye: [0xe5f2, 0xe5ff],
    eye_off: [0xe5f5, 0xe602],
    arrow_right: [0xf181, 0xf181],
    arrow_left: [0xf15b, 0xf15b],
    calendar: [0xf0284, 0xf0297],
    calendar_ltr: [0xe24e, 0xe262],
    star: [0xf70f, 0xf718],
    options: [0xf587, 0xf591],
    more_horizontal: [0xe824, 0xe832],
    open: [0xf582, 0xf58c],
    checkmark: [0xf294, 0xf294],
    copy: [0xf32b, 0xf32b],
    weather_sunny: [0xf8a1, 0xf8b9],
    weather_cloudy: [0xf86e, 0xf886],
    weather_rain: [0xf886, 0xf89e],
    document: [0xf378, 0xf378],
    folder: [0xf418, 0xf41c],
    image: [0xf488, 0xf48f],
    video: [0xf84c, 0xf864],
    globe: [0xf45a, 0xf45e],
    shield_checkmark: [0xeac8, 0xead1],
    timer: [0xed88, 0xed88],
    camera: [0xf254, 0xf254],
    record: [0xf661, 0xf66b],
    screenshot: [0xf68d, 0xf697],
    clipboard_paste: [0xf2d5, 0xf2d5],
    headphones: [0xe6ee, 0xe6fb],
    broom: [0xf201, 0xf201],
    // the magic pen's card (PenCard.qml)
    sparkle: [0xeb33, 0xeb3c],
    translate: [0xf833, 0xf84b],
    stop: [0xf72a, 0xf742]
};

// The glyph for `name` (filled or not); "" for a name that isn't here.
function glyph(name, filled) {
    var cp = Object.prototype.hasOwnProperty.call(icons, name) ? icons[name][filled ? 1 : 0] : 0;
    return cp ? String.fromCodePoint(cp) : "";
}

// ── Look ───────────────────────────────────────────────────────────────────
// From Microsoft's WinUI and Fluent 2 tokens (MIT): radii, motion, how much
// of the text colour a control's fill takes. The colours themselves are
// Theme's, from the wallpaper, so the accent follows it as Windows' does.

// Radii: flyouts, menus and dialogs; controls; nothing where things touch.
var radius = 8;
var controlRadius = 4;

// Opacity of Theme.text over a surface: a control at rest, hovered, pressed;
// a card inside a flyout; the 1 px outline; secondary text.
var fill = { rest: 0.06, hover: 0.085, pressed: 0.035, card: 0.05, stroke: 0.08, secondary: 0.77 };

// Taskbar flyouts slide up when they open and down when they close
// (WinUI: entrance cubic-bezier(0,0,0,1) over ~200 ms, exit (1,0,1,1) over
// ~150 ms). For Easing.BezierSpline: [x1, y1, x2, y2, 1, 1].
var enterCurve = [0, 0, 0, 1, 1, 1];
var exitCurve = [1, 0, 1, 1, 1, 1];
var enterMs = 200;
var exitMs = 150;

// The taskbar: its height, a button's width, the hover plate inside it.
var taskbarHeight = 48;
var buttonWidth = 44;
var plate = 40;
