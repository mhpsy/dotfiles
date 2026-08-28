-- 颜色来自 matugen 生成的 colors.conf(hyprlang 变量格式,hyprlock 也在用,
-- 且 matugen 模板保持不变)。这里在运行时解析 "$name = rgba(...)" 行。
local colors = {}
do
    local f = io.open(os.getenv("HOME") .. "/.config/hypr/colors.conf", "r")
    if f then
        for line in f:lines() do
            local name, value = line:match("^%s*%$([%w_]+)%s*=%s*(%S+)")
            if name then colors[name] = value end
        end
        f:close()
    end
end
-- colors.conf 缺失时的兜底,避免整段配置报错
setmetatable(colors, { __index = function() return "rgba(888888ff)" end })

hl.config({
    general = {
        gaps_in = 4,
        gaps_out = 8,
        border_size = 2,
        col = {
            active_border = colors.primary,
            inactive_border = colors.outline,
        },
        layout = "dwindle",
        resize_on_border = true,
    },

    group = {
        col = {
            border_active = colors.primary,
            border_inactive = colors.outline,
            border_locked_active = colors.primary,
            border_locked_inactive = colors.outline,
        },

        groupbar = {
            enabled = true,
            font_size = 14,
            height = 22,
            gradients = true,
            gradient_rounding = 8,
            gradient_round_only_edges = true,
            indicator_height = 0,
            indicator_gap = 0,
            render_titles = true,
            scrolling = true,
            text_color = colors.on_primary_container,
            col = {
                active = colors.primary_container,
                inactive = colors.surface_container_high,
            },
        },
    },
})
