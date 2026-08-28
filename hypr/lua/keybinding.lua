local mainMod = "SUPER"

-- Applications
hl.bind(mainMod .. " + RETURN", hl.dsp.exec_cmd("kitty"))
hl.bind(mainMod .. " + B", hl.dsp.exec_cmd("google-chrome-stable"))
hl.bind(mainMod .. " + E", hl.dsp.exec_cmd("dolphin"))

-- Windows
hl.bind(mainMod .. " + Q", hl.dsp.window.close())
hl.bind(mainMod .. " + F", hl.dsp.window.fullscreen({ mode = "fullscreen" }))
hl.bind(mainMod .. " + M", hl.dsp.window.fullscreen({ mode = "maximized" }))
hl.bind(mainMod .. " + T", hl.dsp.window.float())
hl.bind(mainMod .. " + CTRL + J", hl.dsp.layout("togglesplit"))
hl.bind(mainMod .. " + backslash", hl.dsp.layout("swapsplit"))

-- Focus (vim style)
hl.bind(mainMod .. " + h", hl.dsp.focus({ direction = "l" }))
hl.bind(mainMod .. " + l", hl.dsp.focus({ direction = "r" }))
hl.bind(mainMod .. " + k", hl.dsp.focus({ direction = "u" }))
hl.bind(mainMod .. " + j", hl.dsp.focus({ direction = "d" }))

-- Focus (arrow keys)
hl.bind(mainMod .. " + left",  hl.dsp.focus({ direction = "l" }))
hl.bind(mainMod .. " + right", hl.dsp.focus({ direction = "r" }))
hl.bind(mainMod .. " + up",    hl.dsp.focus({ direction = "u" }))
hl.bind(mainMod .. " + down",  hl.dsp.focus({ direction = "d" }))

-- Move window with mouse
hl.bind(mainMod .. " + mouse:272", hl.dsp.window.drag(),   { mouse = true })
hl.bind(mainMod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })

-- Resize (arrow keys)
hl.bind(mainMod .. " + SHIFT + right", hl.dsp.window.resize({ x = 100,  y = 0,    relative = true }))
hl.bind(mainMod .. " + SHIFT + left",  hl.dsp.window.resize({ x = -100, y = 0,    relative = true }))
hl.bind(mainMod .. " + SHIFT + down",  hl.dsp.window.resize({ x = 0,    y = 100,  relative = true }))
hl.bind(mainMod .. " + SHIFT + up",    hl.dsp.window.resize({ x = 0,    y = -100, relative = true }))

-- Resize mode
hl.bind(mainMod .. " + R", hl.dsp.submap("resize"))
hl.define_submap("resize", function()
    hl.bind("h", hl.dsp.window.resize({ x = -60, y = 0,   relative = true }), { repeating = true })
    hl.bind("l", hl.dsp.window.resize({ x = 60,  y = 0,   relative = true }), { repeating = true })
    hl.bind("j", hl.dsp.window.resize({ x = 0,   y = 60,  relative = true }), { repeating = true })
    hl.bind("k", hl.dsp.window.resize({ x = 0,   y = -60, relative = true }), { repeating = true })
    hl.bind("SHIFT + h", hl.dsp.window.move({ x = -40, y = 0,   relative = true }), { repeating = true })
    hl.bind("SHIFT + l", hl.dsp.window.move({ x = 40,  y = 0,   relative = true }), { repeating = true })
    hl.bind("SHIFT + j", hl.dsp.window.move({ x = 0,   y = 40,  relative = true }), { repeating = true })
    hl.bind("SHIFT + k", hl.dsp.window.move({ x = 0,   y = -40, relative = true }), { repeating = true })
    hl.bind("escape", hl.dsp.submap("reset"))
    hl.bind("return", hl.dsp.submap("reset"))
    hl.bind(mainMod .. " + R", hl.dsp.submap("reset"))
end)

-- Swap window
hl.bind(mainMod .. " + ALT + left",  hl.dsp.window.swap({ direction = "l" }))
hl.bind(mainMod .. " + ALT + right", hl.dsp.window.swap({ direction = "r" }))
hl.bind(mainMod .. " + ALT + up",    hl.dsp.window.swap({ direction = "u" }))
hl.bind(mainMod .. " + ALT + down",  hl.dsp.window.swap({ direction = "d" }))
hl.bind(mainMod .. " + ALT + h",     hl.dsp.window.swap({ direction = "l" }))
hl.bind(mainMod .. " + ALT + l",     hl.dsp.window.swap({ direction = "r" }))
hl.bind(mainMod .. " + ALT + k",     hl.dsp.window.swap({ direction = "u" }))
hl.bind(mainMod .. " + ALT + j",     hl.dsp.window.swap({ direction = "d" }))

-- Move floating window (vim)
hl.bind(mainMod .. " + SHIFT + ALT + h", hl.dsp.window.move({ x = -50, y = 0,   relative = true }))
hl.bind(mainMod .. " + SHIFT + ALT + l", hl.dsp.window.move({ x = 50,  y = 0,   relative = true }))
hl.bind(mainMod .. " + SHIFT + ALT + k", hl.dsp.window.move({ x = 0,   y = -50, relative = true }))
hl.bind(mainMod .. " + SHIFT + ALT + j", hl.dsp.window.move({ x = 0,   y = 50,  relative = true }))

-- Alt-Tab
hl.bind("ALT + Tab", function()
    hl.dispatch(hl.dsp.window.cycle_next())
    hl.dispatch(hl.dsp.window.bring_to_top())
end, { repeating = true })

-- Window group
hl.bind(mainMod .. " + G", hl.dsp.group.toggle())
hl.bind(mainMod .. " + bracketright", hl.dsp.group.next())
hl.bind(mainMod .. " + bracketleft",  hl.dsp.group.prev())
hl.bind(mainMod .. " + SHIFT + G", hl.dsp.window.move({ out_of_group = true }))
hl.bind(mainMod .. " + CTRL + h", hl.dsp.window.move({ into_group = "l" }))
hl.bind(mainMod .. " + CTRL + j", hl.dsp.window.move({ into_group = "d" }))
hl.bind(mainMod .. " + CTRL + k", hl.dsp.window.move({ into_group = "u" }))
hl.bind(mainMod .. " + CTRL + l", hl.dsp.window.move({ into_group = "r" }))

-- Actions
hl.bind(mainMod .. " + CTRL + R", hl.dsp.exec_cmd("hyprctl reload"))
hl.bind(mainMod .. " + F1", hl.dsp.exec_cmd("~/.config/hypr/scripts/screenshot.sh --copy"))
hl.bind(mainMod .. " + F2", hl.dsp.exec_cmd("~/.config/hypr/scripts/screenshot.sh --full"))
hl.bind(mainMod .. " + SHIFT + F1", hl.dsp.exec_cmd("~/.config/hypr/scripts/screenshot.sh --edit"))
hl.bind(mainMod .. " + CTRL + Q", hl.dsp.exec_cmd("hyprlock"))
hl.bind(mainMod .. " + CTRL + W", hl.dsp.exec_cmd("wlogout"))
hl.bind("ALT + Space", hl.dsp.exec_cmd("pkill rofi || rofi -normal-window -window-title rofi-launcher -show drun -replace -i"))

-- Clipboard
hl.bind(mainMod .. " + V", hl.dsp.exec_cmd("~/.config/hypr/scripts/clipboard-toggle.sh"))

-- Special workspace drawer
hl.bind(mainMod .. " + X", hl.dsp.workspace.toggle_special("drawer"))
hl.bind(mainMod .. " + SHIFT + X", hl.dsp.window.move({ workspace = "special:drawer" }))
hl.bind(mainMod .. " + CTRL + X", hl.dsp.window.move({ workspace = "previous_per_monitor" }))
hl.bind(mainMod .. " + ALT + X",  hl.dsp.window.move({ workspace = "previous_per_monitor" }))

-- Chat drawer
hl.bind(mainMod .. " + C", hl.dsp.workspace.toggle_special("chat"))
hl.bind(mainMod .. " + SHIFT + C", hl.dsp.window.move({ workspace = "special:chat" }))
hl.bind(mainMod .. " + CTRL + C", hl.dsp.window.move({ workspace = "previous_per_monitor" }))
hl.bind(mainMod .. " + ALT + C",  hl.dsp.window.move({ workspace = "previous_per_monitor" }))

-- Entertainment drawer
hl.bind(mainMod .. " + Z", hl.dsp.workspace.toggle_special("entertainment"))
hl.bind(mainMod .. " + SHIFT + Z", hl.dsp.window.move({ workspace = "special:entertainment" }))
hl.bind(mainMod .. " + CTRL + Z", hl.dsp.window.move({ workspace = "previous_per_monitor" }))
hl.bind(mainMod .. " + ALT + Z",  hl.dsp.window.move({ workspace = "previous_per_monitor" }))

-- Waybar
hl.bind(mainMod .. " + SHIFT + B", hl.dsp.exec_cmd("~/.config/waybar/launch.sh"))

-- Display zoom (Ctrl + Super + scroll to zoom, Ctrl + Super + middle click to reset)
-- Lua 配置下 hyprctl keyword 已废弃,直接用 hl.get_config/hl.config,免去 shell 往返
local function zoom_by(delta)
    return function()
        local cur = tonumber(hl.get_config("cursor.zoom_factor")) or 1
        local v = cur + delta
        if v < 1 then v = 1 end
        hl.config({ cursor = { zoom_factor = v } })
    end
end
hl.bind(mainMod .. " + CTRL + mouse_down", zoom_by(0.1))
hl.bind(mainMod .. " + CTRL + mouse_up",   zoom_by(-0.1))
hl.bind(mainMod .. " + CTRL + mouse:274",  function() hl.config({ cursor = { zoom_factor = 1 } }) end)

-- Workspaces (script closes open special workspaces first)
for i = 1, 10 do
    local key = i % 10 -- 10 maps to key 0
    hl.bind(mainMod .. " + " .. key, hl.dsp.exec_cmd("~/.config/hypr/scripts/switch-workspace.sh " .. i))
    hl.bind(mainMod .. " + SHIFT + " .. key, hl.dsp.window.move({ workspace = i }))
end

hl.bind(mainMod .. " + Tab", hl.dsp.focus({ workspace = "m+1" }))
hl.bind(mainMod .. " + SHIFT + Tab", hl.dsp.focus({ workspace = "m-1" }))

hl.bind(mainMod .. " + mouse_down", hl.dsp.focus({ workspace = "e+1" }))
hl.bind(mainMod .. " + mouse_up",   hl.dsp.focus({ workspace = "e-1" }))
hl.bind(mainMod .. " + CTRL + down", hl.dsp.focus({ workspace = "empty" }))

-- Keychron Q11 encoder (knob, Layer 3) -> workspace switch.
-- VIA sends KC_F13/KC_F14, but xkb maps those keycodes to these syms.
-- Script closes open special workspaces first (like Super+1).
hl.bind("XF86Tools",   hl.dsp.exec_cmd("~/.config/hypr/scripts/knob-workspace.sh -1"))
hl.bind("XF86Launch5", hl.dsp.exec_cmd("~/.config/hypr/scripts/knob-workspace.sh +1"))

-- Move workspace to monitor
hl.bind(mainMod .. " + SHIFT + comma",  hl.dsp.workspace.move({ monitor = "l" }))
hl.bind(mainMod .. " + SHIFT + period", hl.dsp.workspace.move({ monitor = "r" }))

-- Fn keys
hl.bind("XF86MonBrightnessUp",   hl.dsp.exec_cmd("brightnessctl -q s +10%"))
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("brightnessctl -q s 10%-"))
hl.bind("XF86AudioRaiseVolume",  hl.dsp.exec_cmd("wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+"), { locked = true, repeating = true })
hl.bind("XF86AudioLowerVolume",  hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"),      { locked = true, repeating = true })
hl.bind("XF86AudioMute",    hl.dsp.exec_cmd("pactl set-sink-mute @DEFAULT_SINK@ toggle"))
hl.bind("XF86AudioPlay",    hl.dsp.exec_cmd("playerctl play-pause"))
hl.bind("XF86AudioPause",   hl.dsp.exec_cmd("playerctl pause"))
hl.bind("XF86AudioNext",    hl.dsp.exec_cmd("playerctl next"))
hl.bind("XF86AudioPrev",    hl.dsp.exec_cmd("playerctl previous"))
hl.bind("XF86AudioMicMute", hl.dsp.exec_cmd("pactl set-source-mute @DEFAULT_SOURCE@ toggle"))
-- 旧配置写的 XF86Lock 不是合法 keysym(hyprlang 时代就从未生效),
-- 改为标准的锁屏键 XF86ScreenSaver
hl.bind("XF86ScreenSaver",  hl.dsp.exec_cmd("hyprlock"))
