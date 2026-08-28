hl.config({
    decoration = {
        rounding = 10,
        active_opacity = 1.0,
        inactive_opacity = 0.88,
        fullscreen_opacity = 1.0,

        dim_inactive = false,
        dim_strength = 0.08,
        dim_special = 0.4,

        blur = {
            enabled = true,
            size = 3,
            passes = 2,
            new_optimizations = true,
            ignore_opacity = true,
            xray = true,
        },

        shadow = {
            enabled = true,
            range = 10,
            render_power = 3,
            color = "rgba(00000040)",
            color_inactive = "rgba(00000040)",
            offset = { 0, 3 },
            scale = 1.0,
        },
    },
})
