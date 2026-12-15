-- Spyms: Windows 11's feel on Fluent's motion curves, on while the Spyms
-- style is (change-style.sh). The shell's flyouts move themselves, so layers only fade.
return {
    title = "Spyms",
    description = "Windows 11's feel: windows zoom up and fade in, close quicker, snaps glide, desktops slide.",
    order = 47,
    curves = {
        -- Fluent's decelerate (arriving), accelerate (leaving), point to point (moving)
        decel  = { type = "bezier", points = { {0.1, 0.9}, {0.2, 1} } },
        accel  = { type = "bezier", points = { {0.7, 0}, {1, 0.5} } },
        p2p    = { type = "bezier", points = { {0.55, 0.55}, {0, 1} } },
        ease   = { type = "bezier", points = { {0.25, 0.1}, {0.25, 1} } },
    },
    animations = {
        { leaf = "windowsIn",        speed = 2.6, bezier = "decel", style = "popin 85%" },
        { leaf = "windowsOut",       speed = 1.6, bezier = "accel", style = "popin 90%" },
        { leaf = "windowsMove",      speed = 3.0, bezier = "p2p" },
        { leaf = "layersIn",         speed = 1.6, bezier = "decel", style = "fade" },
        { leaf = "layersOut",        speed = 1.2, bezier = "accel", style = "fade" },
        { leaf = "fadeIn",           speed = 2.2, bezier = "decel" },
        { leaf = "fadeOut",          speed = 1.4, bezier = "accel" },
        { leaf = "fadeDim",          speed = 3.0, bezier = "ease" },
        { leaf = "fadeDpms",         speed = 6, bezier = "ease" },
        { leaf = "border",           speed = 2, bezier = "ease" },
        { leaf = "workspaces",       speed = 3.4, bezier = "decel", style = "slide" },
        { leaf = "specialWorkspace", speed = 2.8, bezier = "decel", style = "slidefadevert 30%" },
        { leaf = "zoomFactor",       speed = 4, bezier = "decel" },
    },
}
