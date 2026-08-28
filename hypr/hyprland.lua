-- Hyprland Lua 配置入口 (>= 0.55; .conf 在 0.57 移除)
-- 旧 hyprlang 配置迁移而来;.conf 文件保留一个周期以便回退。
-- 注意:hyprland.lua 存在时优先于 hyprland.conf(启动时检查一次)。

-- Monitor:通用兜底 + nwg-displays 生成的本机布局(lua/machine.lua 会
-- 在运行时解析 monitors.conf / workspaces.conf,nwg-displays 无需改动)
require("lua/machine")

-- Cursor
require("lua/cursor")

-- Environment
require("lua/environment")

-- Keyboard
require("lua/keyboard")

-- Autostart
require("lua/autostart")

-- Window / Decoration / Layout / Misc
require("lua/window")
require("lua/decoration")
require("lua/layout")
require("lua/misc")

-- Keybindings
require("lua/keybinding")

-- Window rules
require("lua/windowrule")

-- Animation
require("lua/animation")

-- XDG Desktop Portal
hl.on("hyprland.start", function()
    hl.exec_cmd("dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP")
end)

-- Custom (your overrides go here)
require("lua/custom")
