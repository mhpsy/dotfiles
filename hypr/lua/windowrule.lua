-- Dolphin (file manager)
hl.window_rule({
    name = "dolphin",
    match = { class = "^(org\\.kde\\.dolphin)$" },
    float = true,
    center = true,
    size = { 1200, 750 },
})

-- Gwenview
hl.window_rule({
    name = "gwenview",
    match = { class = "^(org\\.kde\\.gwenview)$" },
    float = true,
    center = true,
    size = { 1400, 900 },
})

-- Waypaper
hl.window_rule({
    name = "waypaper",
    match = { class = "^(waypaper)$" },
    float = true,
    center = true,
    size = { 900, 600 },
})

-- Satty (screenshot annotation) — float by default
hl.window_rule({
    name = "satty",
    match = { class = "^(com\\.gabm\\.[Ss]atty|[Ss]atty)$" },
    float = true,
    center = true,
    size = { 1400, 900 },
})

-- Overlay layer blur / dim
hl.layer_rule({ match = { namespace = "waybar" }, blur = true })

hl.layer_rule({
    match = { namespace = "rofi" },
    blur = true,
    ignore_alpha = 0.5,
    dim_around = true,
})
hl.layer_rule({
    match = { namespace = ".*[Rr]ofi.*" },
    blur = true,
    ignore_alpha = 0.5,
    dim_around = true,
})

hl.layer_rule({
    match = { namespace = "wlogout" },
    blur = true,
    ignore_alpha = 0.5,
    dim_around = true,
})

-- Rofi can appear as a normal window on some builds.
hl.window_rule({
    name = "rofi-overlay-class",
    match = { class = ".*[Rr]ofi.*" },
    float = true,
    center = true,
    dim_around = true,
    opacity = "0.98 0.98",
})

hl.window_rule({
    name = "rofi-overlay-title",
    match = { title = "^(rofi-launcher|rofi-clipboard)$" },
    float = true,
    center = true,
    dim_around = true,
    opacity = "0.98 0.98",
})

-- Chat drawer apps
hl.window_rule({
    name = "chat-drawer-wechat",
    match = { class = "^(wechat)$" },
    workspace = "special:chat silent",
})

hl.window_rule({
    name = "chat-drawer-telegram",
    match = { class = "^(org\\.telegram\\.desktop)$" },
    workspace = "special:chat silent",
})

hl.window_rule({
    name = "chat-drawer-discord",
    match = { class = "^([Dd]iscord)$" },
    workspace = "special:chat silent",
})

-- Entertainment drawer apps
hl.window_rule({
    name = "entertainment-drawer-splayer",
    match = { class = "^(SPlayer)$" },
    workspace = "special:entertainment silent",
})

-- Pavucontrol
hl.window_rule({
    name = "pavucontrol",
    match = { class = "(.*org.pulseaudio.pavucontrol.*)" },
    float = true,
    center = true,
    pin = true,
    size = { 700, 600 },
})

-- Blueman Manager
hl.window_rule({
    name = "blueman-manager",
    match = { class = "(blueman-manager)" },
    float = true,
    center = true,
    size = { 800, 600 },
})

-- Picture-in-Picture
hl.window_rule({
    name = "Picture-in-Picture",
    match = { title = "^([Pp]icture[-\\s]?[Ii]n[-\\s]?[Pp]icture)(.*)$" },
    float = true,
    pin = true,
    center = true,
})

-- Hyprland Share Picker
hl.window_rule({
    name = "hyprland-share-picker",
    match = { class = "(hyprland-share-picker)" },
    float = true,
    pin = true,
    center = true,
    size = { 600, 400 },
})

-- nm-connection-editor
hl.window_rule({
    name = "nm-connection-editor",
    match = { class = "(nm-connection-editor)" },
    float = true,
    center = true,
    size = { 800, 700 },
})

-- Gnome Calculator
hl.window_rule({
    name = "gnome-calculator",
    match = { class = "(org.gnome.Calculator)" },
    float = true,
    center = true,
    size = { 700, 600 },
})

-- Ghostty (默认使用 kitty,ghostty 仅用于弹窗类 TUI 如 bluetuith)
hl.window_rule({
    name = "ghostty",
    match = { class = "^(com\\.mitchellh\\.ghostty)$" },
    float = true,
    center = true,
    size = { 1000, 650 },
})

-- --- Electron popup ghosting fix (WeChat & Claude Desktop) ---
-- XWayland override-redirect popup(菜单/工具提示)class 和 title 都是空的
-- 只对 popup 本身禁用装饰,不动主窗口(保持原本的 blur/opacity 视觉效果)
hl.window_rule({
    name = "xwayland-empty-popup-no-decoration",
    match = { class = "^$", xwayland = true },
    no_shadow = true,
    no_blur = true,
    no_anim = true,
    no_dim = true,
    rounding = 0,
})

-- --- Fcitx5 输入法候选窗 ---
-- 去掉 Hyprland 给它画的边框/阴影/圆角,并 pin 起来跨工作区显示
-- (否则在 special workspace 的 WeChat 里候选窗会被压在底层不可见)
-- 必须按 class 匹配:X11 候选窗映射瞬间 title 还没设置,title 规则永远匹配不上
hl.window_rule({
    name = "fcitx5-input-window",
    match = { class = "^(fcitx).*" },
    border_size = 0,
    no_shadow = true,
    no_blur = true,
    no_anim = true,
    no_dim = true,
    rounding = 0,
    pin = true,
})

-- --- WeChat (微信) 图片/视频预览 ---
hl.window_rule({
    name = "wechat-popups",
    match = { class = "^(wechat)$", title = "^(Photos and Videos|图片查看|文件传输助手)$" },
    float = true,
    center = true,
})

-- --- QQ 图片查看器 ---
hl.window_rule({
    name = "qq-popups",
    match = { class = "^(QQ)$", title = "^(图片查看器)$" },
    float = true,
    center = true,
})

-- --- Feishu (飞书) 弹窗/图片预览 ---
-- 飞书图片预览标题待确认,先匹配非主窗口的常见标题
hl.window_rule({
    name = "feishu-popups",
    match = { class = "^(Feishu)$", title = "^(ImagePreview|图片预览|图片查看|Picture)" },
    float = true,
    center = true,
})

-- --- Telegram 媒体查看器 ---
hl.window_rule({
    name = "telegram-media-viewer",
    match = { class = "^(org\\.telegram\\.desktop)$", title = "^(Media viewer)$" },
    float = true,
    center = true,
})

-- --- Recordly (Electron 录屏/编辑器) ---
-- 浮动 + 居中 + 固定尺寸,避免被平铺压扁 / 尺寸错乱
hl.window_rule({
    name = "recordly",
    match = { class = "^(Recordly)$" },
    float = true,
    center = true,
    size = { 1500, 950 },
})
