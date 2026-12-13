-- spyms: Windows-style maximised windows, edge to edge: no gaps, border or
-- rounding, opaque.
-- Only fields onmeds' look states may be set (workflows.lua loads it fresh each time).
return {
    general    = { gaps_in = 0, gaps_out = 0, border_size = 0 },
    decoration = {
        rounding = 0,
        active_opacity = 1.0,
        inactive_opacity = 1.0,
    },
}
