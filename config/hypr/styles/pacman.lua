-- pacman: rounded cards with a hairline edge, opaque.
-- Only fields onmeds' look states may be set (workflows.lua loads it fresh each time).
return {
    general    = { gaps_in = 5, gaps_out = 10, border_size = 1 },
    decoration = {
        rounding = 16,
        active_opacity = 1.0,
        inactive_opacity = 1.0,
    },
}
