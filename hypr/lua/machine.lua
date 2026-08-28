-- Monitor 配置。
--
-- 通用兜底规则(入库、机器无关)先注册,保证任何机器在 nwg-displays
-- 跑过之前都有可用显示;随后解析 nwg-displays 生成的本机文件
-- (../monitors.conf + ../workspaces.conf,gitignore,hyprlang 格式),
-- 其具体规则覆盖兜底。nwg-displays 只会写 hyprlang,所以这里在运行时
-- 解析它的输出,而不是要求它产出 lua。

hl.monitor({
    output   = "",
    mode     = "preferred",
    position = "auto",
    scale    = 1,
})

local confDir = os.getenv("HOME") .. "/.config/hypr/"

local function each_line(path)
    local f = io.open(path, "r")
    if not f then return function() return nil end end
    local iter = f:lines()
    return function()
        local line = iter()
        if line == nil then f:close() end
        return line
    end
end

local function trim(s)
    return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

-- monitors.conf: "monitor=HDMI-A-2,3840x2160@60.0,0x0,1.25"
for line in each_line(confDir .. "monitors.conf") do
    local spec = line:match("^%s*monitor%s*=%s*(.+)")
    if spec then
        local fields = {}
        for field in spec:gmatch("[^,]+") do
            fields[#fields + 1] = trim(field)
        end
        if fields[2] == "disable" then
            hl.monitor({ output = fields[1], disabled = true })
        elseif #fields >= 4 then
            hl.monitor({
                output   = fields[1],
                mode     = fields[2],
                position = fields[3],
                scale    = tonumber(fields[4]) or fields[4],
            })
        end
    end
end

-- workspaces.conf: "workspace=1, monitor:HDMI-A-2" (+ 可选 default:true 等)
for line in each_line(confDir .. "workspaces.conf") do
    local spec = line:match("^%s*workspace%s*=%s*(.+)")
    if spec then
        local rule = nil
        for rawField in spec:gmatch("[^,]+") do
            local field = trim(rawField)
            if rule == nil then
                rule = { workspace = field }
            else
                local k, v = field:match("^([%w_]+):%s*(.+)$")
                if k == "monitor" then
                    rule.monitor = v
                elseif k == "default" then
                    rule.default = (v == "true" or v == "1")
                elseif k == "persistent" then
                    rule.persistent = (v == "true" or v == "1")
                end
            end
        end
        if rule and (rule.monitor or rule.default or rule.persistent) then
            hl.workspace_rule(rule)
        end
    end
end
