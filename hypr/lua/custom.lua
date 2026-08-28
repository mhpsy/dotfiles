-- Add your custom Hyprland configurations here

-- ── obs-record 录制增强快捷键 (leader 子模式) ─────────────────────────
-- SUPER+O 进入 obs-record 模式,单键触发命令,Esc/Enter 退出。
-- 放在子模式里是为了不占用任何全局键,和现有绑定零冲突。
-- 依赖: obs-record-cli 在 PATH 里 (~/.local/bin/),且 OBS 里已挂 "Hyprland 录制增强" 滤镜。
hl.bind("SUPER + O", hl.dsp.submap("obs-record"))
hl.define_submap("obs-record", function()
    hl.bind("Z", hl.dsp.exec_cmd("obs-record-cli zoom toggle"))
    hl.bind("C", hl.dsp.exec_cmd("obs-record-cli zoom cycle"))
    hl.bind("S", hl.dsp.exec_cmd("obs-record-cli spotlight toggle"))
    hl.bind("T", hl.dsp.exec_cmd("obs-record-cli trail toggle"))
    hl.bind("H", hl.dsp.exec_cmd("obs-record-cli highlight toggle"))
    hl.bind("A", hl.dsp.exec_cmd("obs-record-cli pin add"))
    hl.bind("B", hl.dsp.exec_cmd("obs-record-cli pin box"))
    hl.bind("U", hl.dsp.exec_cmd("obs-record-cli pin undo"))
    hl.bind("D", hl.dsp.exec_cmd("obs-record-cli pin clear"))
    hl.bind("escape", hl.dsp.submap("reset"))
    hl.bind("return", hl.dsp.submap("reset"))
end)
-- ─────────────────────────────────────────────────────────────────
