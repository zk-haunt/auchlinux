-- SmoothSnap: the fallback when no preset is picked. Panels slide in from
-- the right, workspaces slide and fade.
return {
    title = "SmoothSnap",
    description = "Windows pop in with a small overshoot, panels slide in from the right, workspaces slide and fade.",
    order = 50,
    curves = {
        smoothOut     = { type = "bezier", points = { {0.36, 0}, {0.66, -0.56} } },
        smoothIn      = { type = "bezier", points = { {0.25, 1}, {0.5, 1} } },
        overshot      = { type = "bezier", points = { {0.05, 0.9}, {0.1, 1.05} } },
        softSnap      = { type = "bezier", points = { {0.4, 0}, {0.2, 1} } },
        easeOutQuint  = { type = "bezier", points = { {0.23, 1}, {0.32, 1} } },
    },
    animations = {
        { leaf = "windows",          speed = 5, bezier = "overshot", style = "popin 80%" },
        { leaf = "windowsIn",        speed = 5, bezier = "overshot", style = "popin 80%" },
        { leaf = "windowsOut",       speed = 4, bezier = "smoothOut", style = "popin 95%" },
        { leaf = "windowsMove",      speed = 4, bezier = "softSnap" },
        { leaf = "layersIn",         speed = 7, bezier = "smoothIn", style = "slide right" },
        { leaf = "layersOut",        speed = 8, bezier = "softSnap", style = "slide right" },
        { leaf = "fade",             speed = 4, bezier = "smoothIn" },
        { leaf = "fadeIn",           speed = 4, bezier = "smoothIn" },
        { leaf = "fadeOut",          speed = 4, bezier = "smoothOut" },
        { leaf = "fadeSwitch",       speed = 4, bezier = "smoothIn" },
        { leaf = "fadeShadow",       speed = 4, bezier = "smoothIn" },
        { leaf = "fadeDim",          speed = 4, bezier = "smoothIn" },
        { leaf = "fadeDpms",         speed = 4, bezier = "smoothIn" },
        { leaf = "fadeLayers",       speed = 3, bezier = "softSnap" },
        { leaf = "workspaces",       speed = 5, bezier = "overshot", style = "slidefade 30%" },
        { leaf = "specialWorkspace", speed = 5, bezier = "overshot", style = "slidefadevert 30%" },
        { leaf = "border",           speed = 5.39, bezier = "easeOutQuint" },
        { leaf = "zoomFactor",       speed = 7, bezier = "softSnap" },
    },
}
