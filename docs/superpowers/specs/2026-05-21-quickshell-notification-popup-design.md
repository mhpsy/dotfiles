# Quickshell Bar — 通知悬浮窗设计

日期:2026-05-21
范围:`quickshell/bar/`

## 背景

Quickshell bar 用一个"形变 blob"承载所有悬浮窗(`PopupState` 单例驱动,
pill 上报锚点,卡片上报尺寸)。当前 `modules/Notification.qml` 只是一个
点击切换 swaync 面板的 pill,拿不到通知内容。

本设计做两件事:

1. 给所有悬浮窗的背景板加透明度。
2. 让 Quickshell 自己当通知守护进程(弃用 swaync),Notification pill
   像其他 pill 一样支持悬浮弹出,卡片里显示通知列表。

## 1. 悬浮窗透明度

`shell.qml` 中 blob 的背景板 Rectangle(约 `shell.qml:181-188`)当前用不透明
的 `Theme.surface`。改为带 alpha 的颜色,与 bar 背景(0.6)风格一致:

```qml
color: Qt.rgba(Theme.surface.r, Theme.surface.g, Theme.surface.b, 0.85)
```

- alpha 取 **0.85**:悬浮窗内容比 bar 密,需保证文字对比度;单一常量,可调。
- 圆角、blob 形变动画不受影响。layer surface 本身已是 `transparent`。

## 2. 通知子系统(Quickshell 接管,弃用 swaync)

沿用现有 `pill + Card + Data 单例 + PopupState` 模式。系统中只能有一个通知
守护进程,因此 swaync 必须停用。

### 架构

```
NotificationServer (Quickshell 原生, DBus org.freedesktop.Notifications)
        │  收到新通知
        ▼
NotificationData.qml (新单例)
   ├─ notifications: 列表, 最新在前
   ├─ count / dnd
   └─ dismiss(id) / clearAll() / toggleDnd()
        │                    │
        ▼                    ▼
modules/Notification.qml   NotificationCard.qml
   (bar pill)                (悬浮卡片, 布局 A)
        │                    ▲
        └── PopupState ───────┘  (锚点 / 尺寸 / open-close)
                │
            shell.qml (blob 卡片栈里加 NotificationCard)
```

### ① `NotificationData.qml`(新单例)

- 内含 Quickshell 原生 `NotificationServer`,注册为 `org.freedesktop.Notifications`。
- 配置:`bodySupported: true`、`imageSupported: true`、`actionsSupported: false`
  (v1 不做 action 按钮)、`keepOnReload` 视实现而定。
- 维护属性:
  - `notifications` — 已跟踪通知的列表/模型,**最新在前**。每条暴露
    appName、appIcon、image、summary、body、urgency、时间戳、id。
  - `count` — `notifications.length`。
  - `dnd` — 布尔,默认 false。
- 新通知到达:静默加入列表(不弹 toast),`tracked` 置真以便在原应用关闭后
  仍保留,直到用户删除。
- 函数:
  - `dismiss(id)` — 移除单条。
  - `clearAll()` — 清空全部。
  - `toggleDnd()` — 翻转 `dnd`。
- 持久化:无。重启 quickshell 后列表清空(原生 server 无持久化)—— v1 接受。

### ② `modules/Notification.qml`(重写)

- 始终可见。铃铛图标;`dnd` 为真时显示铃铛斜杠图标。
- `count > 0` 时在图标右侧显示数字。
- 悬浮 → `PopupState.openNotification()`;移出 → `PopupState.closeNotification()`。
- 左键:无动作。右键:`NotificationData.toggleDnd()`。
- 弹窗打开时 pill 变主色高亮(与其他 pill 一致)。
- `reportAnchor()`:`onXChanged` / `onWidthChanged` / `Component.onCompleted`
  上报 `PopupState.notificationAnchorX`。

### ③ `NotificationCard.qml`(新)— 布局 A:紧凑单行

- `implicitWidth: 320`,`implicitHeight` 由内容决定。
- 头部一行:铃铛字形 + "通知 · N" + "清除全部"按钮(`count > 0` 时可见,
  点击 `NotificationData.clearAll()`)。
- 列表:`Repeater` 渲染 `notifications` 的**前 6 条**。每条一行:
  - **应用图标**:优先真图标 —— 有 `image` 用 image,否则用
    `Quickshell.iconPath(appIcon)` 解析图标名;都没有则回退到应用名首字母
    的小色块。统一为 18×18 圆角。
  - 文本两行:`summary`(加粗,单行)/ `body`(单行,`elide: ElideRight`)。
  - 相对时间("刚刚 / N分钟前 / N小时前 / HH:mm")。
  - ✕ 删除按钮,点击 `NotificationData.dismiss(id)`。
- `count > 6` 时底部显示"… 还有 N 条"。
- `count == 0` 时显示"暂无通知"。
- 相对时间由一个 60s `Timer` 触发重算刷新。
- 卡片内的"清除全部 / ✕ / 行"各自带 `MouseArea`(blob 的 MouseArea 是
  `Qt.NoButton` 仅悬停保活,不冲突)。

### ④ `PopupState.qml`

新增与其余 12 个 popup 完全对称的条目:

- 源属性:`notificationAnchorX` / `notificationCardW` / `notificationCardH`。
- 探针:`readonly property bool notificationOpen: currentPopup === "notification"`。
- 函数:`openNotification()` / `closeNotification()`。

### ⑤ `shell.qml`

- blob 卡片栈里新增 `NotificationCard { id: notificationCard ... }`,
  套用与其他卡片相同的 `anchors` / `topMargin` / `opacity` / `Behavior`。
- 新增两条 Binding:`notificationCardW` ← `notificationCard.implicitWidth`,
  `notificationCardH` ← `notificationCard.implicitHeight`。

### ⑥ 移除 swaync

- 停掉 swaync 进程(`pkill swaync` 或 `systemctl --user` 视实现)。
- `hypr/conf/autostart.conf:5` —— 删除 `exec-once = swaync`。
- `hypr/conf/windowrule.conf:54-60` —— 删除 swaync 相关的 7 条 layerrule。
- `hypr/conf/keybinding.conf:97` —— `Super+N` 原绑 `swaync-client -t -sw`。
  悬浮窗是纯悬停交互,没有可切换的目标 —— 此键删除(swaync-client 不在了
  会静默报错)。最终去留在 spec review 时确认。

## 明确不做(v1 范围外)

- ❌ 新通知右上角 toast 横幅(以后单独做;`dnd` 开关已为其预留)。
- ❌ 通知内的 action 按钮(`actionsSupported: false`)。
- ❌ 通知持久化(重启 quickshell 后清空)。
- ❌ 按应用分组(已选布局 A)。

## 测试

Quickshell 没有单测框架,靠运行时验证:

- `pgrep -x qs` 确认进程在;改完手动重载。
- `notify-send "标题" "正文"` 注入通知,确认进入列表、pill 计数 +1。
- 悬浮 Notification pill,确认卡片弹出、布局 A 正确、相对时间正常。
- 点 ✕ 删除单条、点"清除全部"清空,确认计数同步。
- 右键 pill 切换 DND,确认铃铛斜杠图标。
- 确认 swaync 已停、新通知只进 quickshell 不再有 swaync 弹窗。
- 用 `hyprctl layers` 确认悬浮窗几何正常、透明度生效。
