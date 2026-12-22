pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Design values for every panel: colours, type, sizes, shapes and motion.
// The style (Style.qml) can change most of them; each falls back to onmeds'.
// Colours come from the wallpaper: matugen writes
// ~/.local/state/quickshell/colors.json (wall-menu.sh runs it), re-read on
// every change. It lives outside ~/.config/quickshell because apply-config.sh
// syncs that folder with --delete. cypher brings its own palette.
Singleton {
    id: root

    property var palette: ({})
    // A new palette fades in over 0.6 s in a dozen steps (after prism-shell's),
    // so the colour bindings re-evaluate a dozen times, not every frame.
    property var fromPalette: ({})
    property real fadeT: 1
    // a style's own colours over the wallpaper's
    readonly property var own: Style.chromeLook?.palette ?? tokens.palette ?? null
    function pick(key, fallback) {
        const mine = root.own?.[key];
        if (mine)
            return mine;
        const to = root.palette[key] || fallback;
        if (root.fadeT >= 1)
            return to;
        return Qt.tint(root.fromPalette[key] || fallback, Qt.alpha(to, root.fadeT));
    }

    function takePalette(next) {
        // what is on screen now (mid-fade, the blend so far)
        const shown = {};
        for (const k of Object.keys(root.palette)) {
            const v = root.palette[k];
            if (typeof v === "string" && v.startsWith("#"))
                shown[k] = root.fadeT >= 1 ? v : String(pick(k, v));
        }
        root.fromPalette = shown;
        root.fadeT = Object.keys(shown).length ? 0 : 1;
        root.palette = next;
        if (root.fadeT < 1)
            fadeStep.restart();
    }

    Timer {
        id: fadeStep
        interval: 50
        repeat: true
        onTriggered: {
            root.fadeT = Math.min(1, root.fadeT + 1 / 12);
            if (root.fadeT >= 1)
                stop();
        }
    }

    // Qt.alpha, not Qt.rgba(c.r, ...): palette colours may be "#rrggbb" strings,
    // whose .r is undefined
    function withAlpha(c, a) {
        return Qt.alpha(c, a);
    }

    // ── Colour roles (Material 3, as matugen writes them) ──────────────────
    // on_* roles are named <role>Content (QML reads onFoo as a signal handler);
    // on_surface and on_surface_variant are text and textMuted.
    readonly property color primary: pick("primary", "#c1c1ff")
    readonly property color primaryContent: pick("on_primary", "#2a2a60")
    readonly property color primaryContainer: pick("primary_container", "#404178")
    readonly property color primaryContainerContent: pick("on_primary_container", "#e2dfff")
    readonly property color secondary: pick("secondary", "#c6c4dd")
    readonly property color secondaryContainer: pick("secondary_container", "#454559")
    readonly property color secondaryContainerContent: pick("on_secondary_container", "#e2e0f9")
    readonly property color tertiary: pick("tertiary", "#e9b9d3")
    readonly property color tertiaryContent: pick("on_tertiary", "#46263a")
    readonly property color tertiaryContainer: pick("tertiary_container", "#5f3c51")
    readonly property color tertiaryContainerContent: pick("on_tertiary_container", "#ffd8eb")
    readonly property color error: pick("error", "#ffb4ab")
    readonly property color errorContent: pick("on_error", "#690005")
    readonly property color errorContainer: pick("error_container", "#93000a")
    readonly property color errorContainerContent: pick("on_error_container", "#ffdad6")
    readonly property color surface: pick("surface", "#131318")
    readonly property color surfaceContainerLowest: pick("surface_container_lowest", "#0e0e13")
    readonly property color surfaceContainerLow: pick("surface_container_low", "#1b1b21")
    readonly property color surfaceContainer: pick("surface_container", "#1f1f25")
    readonly property color surfaceContainerHigh: pick("surface_container_high", "#2a292f")
    readonly property color surfaceContainerHighest: pick("surface_container_highest", "#35343a")
    readonly property color text: pick("on_surface", "#e4e1e9")
    readonly property color textMuted: pick("on_surface_variant", "#c8c5d0")
    readonly property color outline: pick("outline", "#918f9a")
    readonly property color outlineVariant: pick("outline_variant", "#47464f")
    // dark mode: the palette matugen wrote is dark
    readonly property bool dark: surface.hslLightness < 0.5

    // Material has no "good" or "careful" colour; these suit any palette (the
    // status scripts use the same pair; light mode deeper ones)
    readonly property color success: dark ? "#a6e3a1" : "#40a02b"
    readonly property color warning: dark ? "#f9e2af" : "#df8e1d"

    // ── Surfaces ───────────────────────────────────────────────────────────
    // Near-black, tinted by the wallpaper, slightly see-through over Hyprland's
    // blur. Prefs.glassTint (0 to 0.2) leans them toward the window ring's
    // second colour.
    property string ringSecond: "secondary"
    FileView {
        path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/auch/ring-second"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.ringSecond = text().trim() || "secondary"
        onLoadFailed: root.ringSecond = "secondary"
    }
    readonly property color secondHue: ringSecond === "tertiary" ? tertiary : ringSecond === "accent" ? primary
        : /^#[0-9a-fA-F]{6}$/.test(ringSecond) ? ringSecond : secondary
    function glassy(c) {
        const t = Math.max(0, Math.min(0.2, Prefs.glassTint ?? 0));
        return t > 0 ? Qt.tint(c, Qt.alpha(secondHue, t)) : c;
    }

    readonly property color islandFill: withAlpha(glassy(surfaceContainerLowest), alpha.island ?? 0.92)
    readonly property color islandBorder: withAlpha(outlineVariant, alpha.islandBorder ?? 0.5)
    readonly property color cardFill: withAlpha(glassy(surfaceContainerLowest), alpha.card ?? 0.97)
    readonly property color popupFill: cardFill
    // panels inside a card
    readonly property color tileFill: withAlpha(text, alpha.tile ?? 0.06)
    readonly property color tileFillHigh: withAlpha(text, alpha.tileHigh ?? 0.11)
    // a style that outlines tiles (cypher's `outlineTiles`): edge width and colour
    readonly property int tileEdge: tokens.outlineTiles ? 1 : 0
    readonly property color tileEdgeColor: withAlpha(primary, tokens.outlineTiles?.alpha ?? 0.4)
    // state layers: what hover and press lay over a control
    readonly property color hoverLayer: withAlpha(text, alpha.hover ?? 0.08)
    readonly property color pressLayer: withAlpha(text, alpha.press ?? 0.14)

    // ── Type ───────────────────────────────────────────────────────────────
    // (onmeds: Prefs.uiFont may pick another)
    readonly property string font: Style.onmeds && Prefs.uiFont ? Prefs.uiFont : (Style.chromeLook?.font || tokens.font || "Inter")
    // Nerd Font icons, the "Propo" cut (each icon its real width)
    readonly property string iconFont: tokens.iconFont ?? "JetBrainsMono Nerd Font Propo"
    readonly property string monoFont: tokens.monoFont ?? "JetBrainsMono Nerd Font"
    // Density (after vitrum-shell's): compact a size smaller, comfortable a size
    // larger
    readonly property string density: Prefs.density
    readonly property real densityF: density === "compact" ? 0.875 : density === "comfortable" ? 1.125 : 1
    function dense(n) {
        return density === "regular" ? n : Math.round(n * densityF);
    }
    readonly property int textSize: density === "regular" ? (tokens.textSize ?? 12) : (tokens.textSize ?? 12) + (density === "compact" ? -1 : 1)
    // the UI text weight; Normal for a font without a Medium cut
    readonly property int weight: tokens.weight ?? Font.Medium
    readonly property int smallSize: density === "regular" ? (tokens.smallSize ?? 11) : (tokens.smallSize ?? 11) + (density === "compact" ? -1 : 1)
    readonly property int iconSize: dense(tokens.iconSize ?? 15)

    // ── Geometry ───────────────────────────────────────────────────────────
    // onmeds' top bar; anything that only needs to keep clear of the bars
    // asks inset()
    readonly property int barHeight: dense(32)          // an island
    readonly property int itemHeight: barHeight - 8     // a control inside it: 4 px all round
    readonly property int barMarginTop: dense(8)
    readonly property int barMarginSide: dense(10)
    readonly property int gap: dense(8)                 // between islands

    // ── Where the style's bars are ─────────────────────────────────────────
    // onmeds' bar at any edge (icons only at a side); other styles' bars sit
    // where their tokens say
    readonly property string barEdge: Style.onmeds ? Prefs.barEdge : "top"
    readonly property bool barVertical: barEdge === "left" || barEdge === "right"
    // corners: "float", "rect" (Boxer), "frame" or "tabs"; groups: "pills" or
    // "lines". Old "hug" and "bezel" values mean "rect".
    readonly property string barCorner: !Style.onmeds ? "float" : ["hug", "bezel"].includes(Prefs.barCorner) ? "rect" : Prefs.barCorner
    readonly property bool barLines: Style.onmeds && Prefs.barGroups === "lines"
    // Frame and Tabs sit against the edge; Rect (Boxer) is a floating
    // square-cornered rectangle
    readonly property bool barFlush: barCorner === "frame" || barCorner === "tabs"
    readonly property bool barSquare: barCorner === "rect"
    // "frame" (after Caelestia's): a thin border round the screen, cards
    // growing out of it (FrameSurface.qml). "tabs" (after eclipse's Convex): a
    // thin band with a tab under each group, the dynamic island always on.
    readonly property bool barFrame: Style.onmeds && (barCorner === "frame" || barCorner === "tabs")
    readonly property bool barTabs: Style.onmeds && barCorner === "tabs"
    readonly property int frameWidth: 8
    readonly property int frameRadius: 20
    // the strip, the border and the cards from them: one surface
    readonly property color frameFill: withAlpha(glassy(surfaceContainerLowest), alpha.island ?? 0.92)
    readonly property bool barStrip: barFlush || barSquare || barLines
    // how deep the bar is from its edge
    readonly property int barThickness: barFlush || barSquare ? barHeight + 8 : barHeight
    // the room the bars take at `edge`, margins included (onmeds: 8 + 32)
    function inset(edge) {
        if (Style.onmeds)
            return edge === barEdge ? (barFlush ? 0 : barMarginTop) + barThickness : barFrame && Bus.barVisible ? frameWidth : 0;
        const v = tokens.insets?.[edge];
        return v ?? (edge === "top" ? barMarginTop + barHeight : 0);
    }
    // the side panels open from: "top", "bottom", "left" or "right"
    readonly property string flyoutEdge: Style.onmeds ? barEdge : (tokens.flyoutEdge ?? "top")
    // the popups' corner, and the OSD's place ("own": the style draws its own)
    readonly property string toastCorner: tokens.toast ?? "topRight"
    readonly property string osdPlace: Style.onmeds ? (barEdge === "bottom" ? "bottom" : "top") : (tokens.osd ?? "top")
    // corner panels' distance from the screen side, and popup width
    readonly property int edgeMargin: tokens.edgeMargin ?? barMarginSide
    readonly property int toastWidth: tokens.toastWidth ?? 380
    // the edges desktop widgets keep clear of
    readonly property var widgetSafe: tokens.widgetSafe ?? ({ top: 0, bottom: 0, left: 0, right: 0 })

    // ── Shape ──────────────────────────────────────────────────────────────
    // Radii and type sizes in shared panels go through these, so a style can
    // square or step them. Boxer squares every popup to match the bar.
    readonly property bool boxed: Style.onmeds && barSquare
    function box(px) {
        return boxed ? 0 : px;
    }

    // columns for a bar Grid: exactly the items it places (more would leave an
    // empty column and an extra gap)
    function rowColumns(grid, vertical) {
        if (vertical)
            return 1;
        let n = 0;
        const kids = grid.children;
        for (let i = 0; i < kids.length; i++)
            if (kids[i].visible && kids[i].width > 0 && kids[i].height > 0)
                n++;
        return Math.max(1, n);
    }

    function r(px) {
        return boxed ? 0 : tokens.radius ? tokens.radius(px) : px;
    }
    function fs(px) {
        return tokens.size ? tokens.size(px) : px;
    }
    function pill(h) {
        return boxed ? 0 : tokens.pill ? tokens.pill(h) : h / 2;
    }
    // the shared cards' corners: cypher squares them, the rest keep onmeds'
    function cr(px) {
        return boxed ? 0 : tokens.cardRadius ? tokens.cardRadius(px) : px;
    }
    // the tool menus (Style.qml explains each value); `plain`: search fields
    // bare on the card (onmeds')
    readonly property var menu: {
        const m = tokens.menu ?? ({ field: 50, row: 46, rowRadius: 16, indicator: false, underline: false });
        return Object.assign({}, m, { plain: m.plain ?? Style.onmeds }, boxed ? { rowRadius: 0 } : {});
    }
    // the Settings app (Style.qml explains each value)
    readonly property var settings: tokens.settings ?? ({ look: "onmeds", cards: false, sidebar: true, indicator: false, nav: 44, navRadius: 20, row: 58, title: { size: 24, weight: 700 }, heading: { size: 14, weight: 600, accent: true }, fluentSwitch: false })

    // ── Motion ─────────────────────────────────────────────────────────────
    readonly property int fast: tokens.fast ?? 150
    readonly property int normal: tokens.normal ?? 250
    readonly property int slow: tokens.slow ?? 450
    // Material 3's emphasized curves: arriving decelerates, leaving
    // accelerates; `emphasized` is what every popup opens and closes on
    readonly property var emphasized: [0.2, 0.0, 0.0, 1.0, 1, 1]
    readonly property var emphasizedIn: [0.05, 0.7, 0.1, 1.0, 1, 1]
    readonly property var emphasizedOut: [0.3, 0.0, 0.8, 0.15, 1, 1]

    // the style's values; {} if the table failed
    readonly property var tokens: Style.tokens ?? ({})
    readonly property var alpha: tokens.alpha ?? ({})

    FileView {
        id: colorsFile
        path: Quickshell.env("HOME") + "/.local/state/quickshell/colors.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                root.takePalette(JSON.parse(colorsFile.text()));
            } catch (e) {
                console.warn("Theme: colors.json is not valid JSON, keeping the old palette:", e);
            }
        }
    }
}
