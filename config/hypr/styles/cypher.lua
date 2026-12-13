-- cypher: square corners, tight gaps and a thicker frame, like the HUD's panels.
-- Only fields onmeds' look states may be set (workflows.lua loads it fresh each time).
return {
    general    = { gaps_in = 4, gaps_out = 8, border_size = 2 },
    decoration = {
        rounding = 0,
        active_opacity = 0.97,
        inactive_opacity = 0.9,
    },
}
