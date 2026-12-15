-- Fluid: springs that settle in ~0.26 s with under 1 % overshoot; exits use
-- a short accelerating curve.
return {
    title = "Fluid",
    description = "Springs everywhere, a hint of overshoot: natural and unhurried. The everyday pick.",
    order = 10,
    curves = {
        fluid     = { type = "spring", mass = 1, stiffness = 240, dampening = 26 },   -- ~0.26 s, 0.8 % overshoot
        fluidSoft = { type = "spring", mass = 1, stiffness = 170, dampening = 25 },   -- ~0.41 s, none
        decel     = { type = "bezier", points = { {0.05, 0.7}, {0.1, 1} } },
        accel     = { type = "bezier", points = { {0.3, 0}, {0.8, 0.15} } },
        quint     = { type = "bezier", points = { {0.23, 1}, {0.32, 1} } },
    },
    animations = {
        { leaf = "windows",          spring = "fluid", style = "popin 85%" },
        { leaf = "windowsOut",       speed = 2.5, bezier = "accel", style = "popin 90%" },
        { leaf = "layersIn",         spring = "fluidSoft", style = "popin 92%" },
        { leaf = "layersOut",        speed = 2, bezier = "accel", style = "fade" },
        { leaf = "fade",             speed = 3, bezier = "decel" },
        { leaf = "fadeOut",          speed = 2, bezier = "accel" },
        { leaf = "fadeLayersOut",    speed = 2, bezier = "accel" },
        { leaf = "fadeDpms",         speed = 5, bezier = "decel" },
        { leaf = "border",           speed = 5, bezier = "quint" },
        { leaf = "workspaces",       spring = "fluid", style = "slidefade 20%" },
        { leaf = "specialWorkspace", spring = "fluid", style = "slidefadevert 20%" },
        { leaf = "zoomFactor",       spring = "fluidSoft" },
    },
}
