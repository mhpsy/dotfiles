hl.on("hyprland.start", function()
    hl.exec_cmd("hyprctl setcursor Bibata-Modern-Ice 24")
end)

hl.config({
    cursor = {
        -- 放大时缩放区域刚性跟随光标(配合 Ctrl+Super+滚轮 缩放)
        zoom_rigid = true,

        -- 软件光标:NVIDIA 的硬件光标在独立图层、不进主 framebuffer,
        -- PipeWire/portal 屏幕录制(OpenScreen 等)捕获不到 -> 强制软件合成,
        -- 光标才能录进画面。代价是极轻微延迟,日常基本无感。
        no_hardware_cursors = true,
    },
})
