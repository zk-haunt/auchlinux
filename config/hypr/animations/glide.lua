-- Glide: a slow, critically damped spring (~0.56 s) and long fades; panels
-- slide in from their edge.
return {
    title = "Glide",
    description = "Slow, smooth, no overshoot, long fades: everything eases into place. Calm.",
    order = 40,
    curves = {
        glide = { type = "spring", mass = 1, stiffness = 110, dampening = 21 },   -- ~0.56 s, none
        decel = { type = "bezier", points = { {0.05, 0.7}, {0.1, 1} } },
        ease  = { type = "bezier", points = { {0.4, 0}, {0.2, 1} } },
        accel = { type = "bezier", points = { {0.3, 0}, {0.8, 0.15} } },
    },
    animations = {
        { leaf = "windows",          spring = "glide", style = "popin 90%" },
        { leaf = "windowsOut",       speed = 4, bezier = "ease", style = "popin 92%" },
        { leaf = "layersIn",         spring = "glide", style = "slide" },
        { leaf = "layersOut",        speed = 4, bezier = "accel", style = "fade" },
        { leaf = "fade",             speed = 6, bezier = "decel" },
        { leaf = "fadeOut",          speed = 4, bezier = "ease" },
        { leaf = "fadeDpms",         speed = 8, bezier = "ease" },
        { leaf = "border",           speed = 8, bezier = "ease" },
        { leaf = "workspaces",       spring = "glide", style = "slidefade 35%" },
        { leaf = "specialWorkspace", spring = "glide", style = "slidefadevert 35%" },
        { leaf = "zoomFactor",       spring = "glide" },
    },
}
