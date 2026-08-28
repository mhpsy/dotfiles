hl.config({
    animations = {
        enabled = true,
    },
})

hl.curve("linear",        { type = "bezier", points = { {0, 0},     {1, 1}     } })
hl.curve("snap",          { type = "bezier", points = { {0.2, 0.85}, {0.3, 1.16} } })
hl.curve("fling",         { type = "bezier", points = { {0.12, 0.82}, {0.2, 1.03} } })
hl.curve("glide",         { type = "bezier", points = { {0.16, 1},  {0.3, 1}   } })
hl.curve("punch",         { type = "bezier", points = { {0.18, 0.88}, {0.32, 1.1} } })
hl.curve("exit",          { type = "bezier", points = { {0.3, 0},   {0.8, 0.15} } })
hl.curve("border_switch", { type = "bezier", points = { {0.22, 1},  {0.36, 1}  } })
hl.curve("menu_in",       { type = "bezier", points = { {0.1, 1},   {0, 1}     } })
hl.curve("menu_out",      { type = "bezier", points = { {0.38, 0.04}, {1, 0.07} } })
hl.curve("overshot",      { type = "bezier", points = { {0.05, 0.9}, {0.1, 1.15} } })
hl.curve("bounce",        { type = "bezier", points = { {0.5, 1.6}, {0.5, 1.0} } })

hl.animation({ leaf = "windows",          enabled = true, speed = 4,   bezier = "overshot",      style = "slide" })
hl.animation({ leaf = "windowsIn",        enabled = true, speed = 4,   bezier = "punch",         style = "popin 80%" })
hl.animation({ leaf = "windowsOut",       enabled = true, speed = 3,   bezier = "bounce",        style = "popin 80%" })
hl.animation({ leaf = "border",           enabled = true, speed = 6,   bezier = "border_switch" })
hl.animation({ leaf = "borderangle",      enabled = true, speed = 35,  bezier = "linear",        style = "loop" })
hl.animation({ leaf = "fade",             enabled = true, speed = 3.5, bezier = "glide" })
hl.animation({ leaf = "fadeDim",          enabled = true, speed = 8,   bezier = "glide" })
hl.animation({ leaf = "layersIn",         enabled = true, speed = 4,   bezier = "menu_in",       style = "slide" })
hl.animation({ leaf = "layersOut",        enabled = true, speed = 2,   bezier = "menu_out",      style = "slide" })
hl.animation({ leaf = "fadeLayersIn",     enabled = true, speed = 2.5, bezier = "menu_in" })
hl.animation({ leaf = "fadeLayersOut",    enabled = true, speed = 4.5, bezier = "menu_out" })
hl.animation({ leaf = "workspaces",       enabled = true, speed = 7,   bezier = "fling",         style = "slide" })
hl.animation({ leaf = "specialWorkspace", enabled = true, speed = 4,   bezier = "snap",          style = "slidevert" })
