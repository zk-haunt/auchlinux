-- Bouncy: underdamped springs; windows pop in and overshoot ~20 %, moves and
-- workspaces ~10 %. Closing stays quick.
return {
    title = "Bouncy",
    description = "Windows pop in and land with a bounce; workspaces swing a little past. Playful.",
    order = 30,
    curves = {
        bounce  = { type = "spring", mass = 1, stiffness = 200, dampening = 13 },   -- 20 % overshoot
        springy = { type = "spring", mass = 1, stiffness = 260, dampening = 19 },   -- 10 % overshoot
        soft    = { type = "spring", mass = 1, stiffness = 170, dampening = 25 },   -- none
        decel   = { type = "bezier", points = { {0.05, 0.7}, {0.1, 1} } },
        accel   = { type = "bezier", points = { {0.3, 0}, {0.8, 0.15} } },
        quint   = { type = "bezier", points = { {0.23, 1}, {0.32, 1} } },
    },
    animations = {
        { leaf = "windows",          spring = "springy", style = "popin 80%" },
        { leaf = "windowsIn",        spring = "bounce", style = "popin 70%" },
        { leaf = "windowsOut",       speed = 2, bezier = "accel", style = "popin 85%" },
        { leaf = "layersIn",         spring = "springy", style = "popin 85%" },
        { leaf = "layersOut",        speed = 2, bezier = "accel", style = "fade" },
        { leaf = "fade",             speed = 3, bezier = "decel" },
        { leaf = "fadeOut",          speed = 2, bezier = "accel" },
        { leaf = "fadeLayersOut",    speed = 2, bezier = "accel" },
        { leaf = "fadeDpms",         speed = 5, bezier = "decel" },
        { leaf = "border",           speed = 5, bezier = "quint" },
        { leaf = "workspaces",       spring = "springy", style = "slide" },
        { leaf = "specialWorkspace", spring = "springy", style = "slidevert" },
        { leaf = "zoomFactor",       spring = "soft" },
    },
}
