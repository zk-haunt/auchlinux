-- Snappy: stiff, critically damped springs (~0.23 s, no overshoot) and short fades.
return {
    title = "Snappy",
    description = "Stiff springs, no overshoot, short fades: feels instant but you still see where things go.",
    order = 20,
    curves = {
        snap     = { type = "spring", mass = 1, stiffness = 600, dampening = 48 },   -- ~0.23 s, none
        snapSoft = { type = "spring", mass = 1, stiffness = 420, dampening = 40 },   -- ~0.27 s, none
        decel    = { type = "bezier", points = { {0.05, 0.7}, {0.1, 1} } },
        accel    = { type = "bezier", points = { {0.3, 0}, {0.8, 0.15} } },
    },
    animations = {
        { leaf = "windows",          spring = "snap", style = "popin 92%" },
        { leaf = "windowsOut",       speed = 1.5, bezier = "accel", style = "popin 95%" },
        { leaf = "layersIn",         spring = "snapSoft", style = "popin 95%" },
        { leaf = "layersOut",        speed = 1.2, bezier = "accel", style = "fade" },
        { leaf = "fade",             speed = 1.8, bezier = "decel" },
        { leaf = "fadeOut",          speed = 1.2, bezier = "accel" },
        { leaf = "fadeLayersOut",    speed = 1.2, bezier = "accel" },
        { leaf = "fadeDpms",         speed = 3, bezier = "decel" },
        { leaf = "border",           speed = 2.5, bezier = "decel" },
        { leaf = "workspaces",       spring = "snap", style = "slide" },
        { leaf = "specialWorkspace", spring = "snap", style = "slidevert" },
        { leaf = "zoomFactor",       spring = "snap" },
    },
}
