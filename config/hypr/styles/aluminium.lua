-- aluminium (Ctrl+Alt+W): ChromeOS-like rounded windows, no border, opaque.
-- Only fields onmeds' look states may be set (workflows.lua loads it fresh each time).
return {
    general    = { gaps_in = 4, gaps_out = 8, border_size = 0 },
    decoration = {
        rounding = 14,
        active_opacity = 1.0,
        inactive_opacity = 1.0,
    },
}
