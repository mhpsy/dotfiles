# 关机键 & 应用标题悬浮窗设计

日期:2026-05-21
范围:`quickshell/bar/`
分支:`feat/qs-notification-popup`(承接同分支上的 bar 工作)

## 背景

bar 上 14 个模块已支持"悬停弹出形变 blob 弹窗"。本设计给另两个模块补上
悬浮窗:关机键(`Exit`)和应用标题(`ActiveWindow`)。沿用现有
`pill + Card + PopupState` 模式。

## Part 1 · 关机键 → 电源菜单

### `modules/Exit.qml`(改)

- 保留 power-off 图标。
- 悬停 → `PopupState.openExit()`,移出 → `PopupState.closeExit()`。
- 右键 → `hyprlock`(保留快捷锁屏);左键无动作(动作都在弹窗里)。
- 弹窗打开时 pill 变主色高亮(与其它 pill 一致)。
- `reportAnchor()`:`onXChanged` / `onWidthChanged` / `Component.onCompleted`
  上报 `PopupState.exitAnchorX`。

### `ExitCard.qml`(新)—— 布局 B:电源菜单 + 开机信息

- 宽约 320。
- 顶部信息行:`开机时长 · 主机名 · 内核版本`。
  - 开机时长:`Process` 跑 `uptime -p`(弹窗打开时刷新)。
  - 主机名:`Quickshell.env("HOSTNAME")` 或 `Process` 跑 `hostname`。
  - 内核版本:来自 `RebootData.runningKernel`。
- 当 `RebootData.pending` 为真,信息行下方多一条高亮**只读**提示:
  `⚠ 内核已更新 · 运行 <runningKernel> · 已装 <installedKernel> · 建议重启`。
- 一行 5 个动作按钮:锁屏 / 挂起 / 注销 / 重启 / 关机。
  - 重启 / 关机 / 注销 用红色调(`Theme.error`)。
- **二次确认**:点 关机 / 重启 / 注销 → 该按钮就地把文字换成"确认关机?"
  等,并启动一个 3 秒 `Timer`;3 秒内再点一次 → 执行;超时 → 文字复位。
  锁屏 / 挂起 单击直接执行,无确认。
  - 同一时刻最多一个按钮处于"待确认"态;点另一个危险按钮时前一个复位。
- 动作命令:
  - 锁屏 → `hyprlock`
  - 挂起 → `systemctl suspend`
  - 注销 → `hyprctl dispatch exit`
  - 重启 → `systemctl reboot`
  - 关机 → `systemctl poweroff`

### `RebootData.qml`(新单例)

- 沿用 `reboot.sh` 逻辑:运行内核(`uname -r`)的 `/usr/lib/modules/<ver>`
  目录若已被 pacman 升级删除 → 需重启。
- 直接在 QML 里用 `Process` 实现(不依赖外部脚本),暴露:
  - `pending`(bool)
  - `runningKernel`(string,`uname -r`)
  - `installedKernel`(string,`pacman -Q linux` 的版本;无则为 "")
- 每 5 分钟轮询一次 + 启动时立即查。
- 由 `ExitCard` 消费。

### 移除

- 删除 `quickshell/bar/modules/Reboot.qml`。
- 从 `Bar.qml` 的右侧 RowLayout 中移除 `Reboot {}`。
- 重启提示改由 `ExitCard` 承担。

## Part 2 · 应用标题 → 窗口信息 + 切换器

### `modules/ActiveWindow.qml`(改)

- 保留活动窗口标题显示与 `visible: titleText.length > 0`(无窗口时 pill
  隐藏,自然也无从悬停)。
- 悬停 → `PopupState.openWindow()`,移出 → `PopupState.closeWindow()`。
- 左/右键无动作。
- `reportAnchor()` 上报 `PopupState.windowAnchorX`。

### `WindowCard.qml`(新)—— 布局 C:当前窗口信息 + 切换器

- 宽约 320。
- 顶部"当前窗口"区:
  - 完整标题(`wrapMode: Text.Wrap`,最多 2-3 行,不截断)。
  - 应用名(class / appId)。
  - 工作区编号。
  - PID。
- 下方"所有窗口 · N"区:`Repeater`/`ListView` 列出所有窗口,每行 =
  应用图标或首字母块 + 标题(单行省略号)+ 工作区号;当前(聚焦)窗口
  高亮;点击某行 → 聚焦该窗口。窗口多时此区可滚动(参照 NotificationCard
  的滚动列表做法)。

### 数据源

- 窗口列表 / 标题 / 工作区 / 聚焦:用 `Quickshell.Hyprland` 的
  `Hyprland.toplevels`(响应式 model,每项有 `title`、`workspace`、
  `activate()`、`wayland` 关联的 wl Toplevel、`address`)。
- PID:`Hyprland.toplevels` 项若不直接带 PID,则在弹窗打开时跑一次
  `hyprctl clients -j`,按 `address` 匹配补 PID。若实现成本过高,PID 可
  降级为"取不到则不显示该行"。
- 当前窗口 = `Hyprland.toplevels` 中聚焦的那一项(`Hyprland.activeToplevel`
  或带 `activated` 标记的项)。窗口卡片统一以 `Hyprland.toplevels` 为唯一
  数据源,不混用 `ToplevelManager`。

## 公共改动

- `PopupState.qml`:新增 `exit` 与 `window` 两套条目(`*AnchorX` /
  `*CardW` / `*CardH` / `*Open` 探针 / `open*()` / `close*()`),与现有
  14 个 popup 完全对称。
- `shell.qml`:blob 卡片栈新增 `ExitCard` 与 `WindowCard`(套用统一的
  anchors/topMargin/opacity/Behavior),各加两条 `CardW`/`CardH` Binding。

## 明确不做(范围外)

- ❌ 电源菜单的全局快捷键。
- ❌ 窗口切换器的拖拽 / 关闭窗口(只支持聚焦)。
- ❌ wlogout 不再被调用(但保留其配置文件不动)。
- ❌ 重启提示不可点击(只读;要重启用电源菜单的重启按钮)。

## 测试

无单测框架,运行时验证:

- 关机键:悬停弹出电源菜单;信息行显示开机时长/主机名/内核;点 锁屏
  立即锁屏;点 关机 → 变"确认关机?" → 3 秒内再点才关、超时复位;右键
  pill 直接锁屏。
- 重启提示:在需重启的机器上(或临时构造)确认 `RebootData.pending`
  为真时 ExitCard 显示高亮提示行。
- 移除验证:`Bar.qml` 不再有独立 Reboot 图标。
- 应用标题:悬停弹出;顶部显示当前窗口完整标题/应用/工作区/PID;下方
  列出所有窗口,点击某行该窗口被聚焦;当前窗口高亮;窗口多时可滚动。
- `hyprctl layers` 确认两个新卡片随 blob 正常显示。
