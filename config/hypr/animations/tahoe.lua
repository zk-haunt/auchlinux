-- Tahoe: macOS's feel, on while the Tahoe style is (change-style.sh). Spaces
-- slide on a soft spring; menus pop in from just under full size.
return {
    title = "Tahoe",
    description = "macOS's feel: windows grow in quickly and fade, close faster, spaces slide on a soft spring.",
    order = 45,
    curves = {
        -- macOS ease-out (arriving) and ease-in (leaving)
        macOut = { type = "bezier", points = { {0.32, 0.72}, {0, 1} } },
        macIn  = { type = "bezier", points = { {0.4, 0}, {1, 1} } },
        ease   = { type = "bezier", points = { {0.25, 0.1}, {0.25, 1} } },
        -- spaces: ~0.45 s, a hair of overshoot
        space  = { type = "spring", mass = 1, stiffness = 170, dampening = 23 },
    },
    animations = {
        { leaf = "windows",          speed = 3.2, bezier = "macOut", style = "popin 88%" },
        { leaf = "windowsMove",      speed = 3.6, bezier = "macOut" },
        { leaf = "windowsOut",       speed = 2.2, bezier = "macIn", style = "popin 92%" },
        { leaf = "layersIn",         speed = 2.6, bezier = "macOut", style = "popin 94%" },
        { leaf = "layersOut",        speed = 1.8, bezier = "macIn", style = "fade" },
        { leaf = "fade",             speed = 3.0, bezier = "macOut" },
        { leaf = "fadeOut",          speed = 2.0, bezier = "macIn" },
        { leaf = "fadeDpms",         speed = 6, bezier = "ease" },
        { leaf = "border",           speed = 6, bezier = "ease" },
        { leaf = "workspaces",       spring = "space", style = "slide" },
        { leaf = "specialWorkspace", spring = "space", style = "slidevert" },
        { leaf = "zoomFactor",       speed = 4, bezier = "macOut" },
    },
}
