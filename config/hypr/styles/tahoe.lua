-- tahoe: macOS-like windows, rounder corners (12, power 4), no border, a large
-- soft shadow, opaque.
-- Only fields onmeds' look states may be set (workflows.lua loads it fresh each time).
return {
    general    = { gaps_in = 5, gaps_out = 10, border_size = 0 },
    decoration = {
        rounding = 12,
        rounding_power = 4,
        active_opacity = 1.0,
        inactive_opacity = 1.0,
        shadow = { range = 30 },
    },
}
