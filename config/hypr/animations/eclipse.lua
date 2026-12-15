-- Eclipse: the Eclipse style's motion (from t4lentles5/minflair), on while
-- that style is (change-style.sh). Leaves unnamed stay at Hyprland's defaults.
return {
    title = "Eclipse",
    description = "Eclipse's motion: windows pop in with a small overshoot, workspaces slide on it.",
    order = 46,
    curves = {
        ease     = { type = "bezier", points = { {0.25, 0.1}, {0.25, 1.0} } },
        overshot = { type = "bezier", points = { {0.13, 0.99}, {0.29, 1.05} } },
    },
    animations = {
        { leaf = "windowsIn",        speed = 4, bezier = "overshot", style = "popin 80%" },
        { leaf = "windowsOut",       speed = 3, bezier = "ease", style = "popin 85%" },
        { leaf = "windowsMove",      speed = 4, bezier = "overshot" },
        { leaf = "fade",             speed = 3, bezier = "ease" },
        { leaf = "fadeDim",          speed = 4, bezier = "ease" },
        { leaf = "border",           speed = 2, bezier = "ease" },
        { leaf = "workspaces",       speed = 5, bezier = "overshot", style = "slide" },
        { leaf = "specialWorkspace", speed = 5, bezier = "overshot", style = "slidevert" },
    },
}
