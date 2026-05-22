# Quickshell 通知 —— 后续(滚动 / 点击 / Toast)设计

日期:2026-05-21
范围:`quickshell/bar/`
分支:`feat/qs-notification-popup`(承接同分支上的通知悬浮窗工作)

## 背景

通知悬浮窗已落地:`NotificationData` 单例(Quickshell 原生通知守护进程)、
`NotificationCard`(布局 A 紧凑单行)、`Notification` pill。本设计是三项
后续改进:卡片可滚动、点击通知触发默认动作、新增 toast 子系统。

toast 在上一份 spec 中被明确推迟,`NotificationData.dnd` 当时即为它预留。

## 1. 通知卡片:滚动查看更多

`NotificationCard.qml` 改动:

- 去掉 6 条上限(`maxRows`)和"… 还有 N 条"溢出文本。
- 头部("通知 · N" + "清除全部")固定置顶,不参与滚动。
- 通知行从 `Repeater`(在 `ColumnLayout` 里)换成 `ListView`,
  `model: NotificationData.list`,delegate 即原来的紧凑单行。
- `ListView` 放在一个固定区域里:其高度 = `min(contentHeight, 420)`。
  - 通知少 → 区域随内容收缩,卡片照常变小。
  - 内容超过 420px → 区域定高 420,`ListView` 内部滚动。
- 配 `ScrollBar.vertical`(`ScrollBar` from `QtQuick.Controls`),
  仅在可滚动时可见。滚轮在悬停卡片时即可滚动。
- 卡片 `implicitHeight` = 头部高 + 列表区高 + padding,始终 ≤ 弹窗面
  `maxH`(800)。空状态"暂无通知"逻辑不变。

## 2. 点击通知 = 触发默认动作

- `NotificationCard` 的每个通知行加一个覆盖整行的 `MouseArea`;现有的 ✕
  删除按钮 `MouseArea` 叠在其上、优先响应(✕ 区域不触发行点击)。
- 行点击 → `NotificationData.activate(notif)`:调用该通知 `identifier`
  为 `"default"` 的 action 的 `.invoke()`,然后 `notif.dismiss()`。
- `NotificationData` 的 `NotificationServer.actionsSupported` 改为 `true`
  (否则发送方不会附带 action)。
- 光标:行 `MouseArea` 的 `cursorShape` 仅在 `NotificationData.hasDefault(notif)`
  为真时为 `PointingHandCursor`,否则为默认箭头 —— 没有默认动作的通知点了
  不会有反应,就不显示小手以免误导。
- `NotificationData` 新增两个 helper,供卡片行与 toast 共用:
  - `hasDefault(notif)` → bool:`notif.actions` 中是否存在 `identifier === "default"`。
  - `activate(notif)`:找到该 action 调 `invoke()`,再 `notif.dismiss()`;
    若不存在默认 action 则只是 no-op(不 dismiss)。

## 3. Toast 子系统

新通知到达时在屏幕右上角弹出横幅,5 秒后自动消失。

### 位置与堆叠

- 屏幕右上角,bar 下方,与 Notification pill 大致对齐(right 锚定)。
- 多条 toast 向下垂直堆叠,最多 **4** 条;来第 5 条时最旧的 toast 提前
  移除(通知本身仍保留在通知中心 `entries`)。

### 新文件 `ToastHost.qml`

- 一个独立的 `WlrLayershell`(`namespace: "qs-bar-toast"`,`WlrLayer.Overlay`,
  `keyboardFocus: None`,`color: "transparent"`,`exclusionMode: Ignore`)。
- top + right 锚定;`margins.top` = bar 底边(`Theme.barHeight + barTopMargin`)。
- **固定尺寸**:宽约 340,高足够容纳 4 条 toast + 间距(约 520)。绝不把
  尺寸绑定到内容 —— 动画 wlroots 面尺寸会逐帧 reconfigure 抖动。
- `mask: Region { item: <toast 堆叠 Column> }` —— 没有 toast 时 bbox 为空,
  整个面可点击穿透。
- 内部:一个顶对齐的 `Column`,`model: NotificationData.toasts` 经 `Repeater`
  渲染 `ToastItem`。`Column` 带 `add` / `move` 过渡动画(上方 toast 消失时,
  下方的平滑滑上来)。

### 新文件 `ToastItem.qml` —— 单个 toast(外观 B)

- 圆角卡片,与悬浮窗同色系。布局:应用图标 + 应用名 + 标题(summary)
  + 正文(body)+ ✕ 按钮 + 底部倒计时进度条。
- 图标回退链与 `NotificationCard` 一致:`image` → `Quickshell.iconPath(appIcon, true)`
  → 应用名首字母色块。
- 入场动画:从右侧滑入 + 淡入。出场:滑出 + 淡出。
- 倒计时:一个 `NumberAnimation` 在 5000ms 内把 `progress` 属性从 1 驱动到 0,
  底部进度条宽度 = `progress * 卡片宽`;动画结束 → 该 toast 从
  `NotificationData.toasts` 移除。
- 鼠标悬停:暂停倒计时动画(进度条定住),移开继续。
- 点击卡片主体:`NotificationData.activate(notif)`(触发默认动作 + dismiss)。
- ✕ 按钮:仅把该 toast 从 `NotificationData.toasts` 移除(不 dismiss 通知,
  通知仍留在通知中心)。
- `urgency === NotificationUrgency.Critical`:与普通通知一样走 5 秒倒计时
  并自动消失(用户要求所有通知都自动消失);仅保留红色强调 —— 应用名与
  进度条用 `Theme.error` 着色,以示区别。
  〔2026-05-21 修订:初版设计为 critical 不自消,实测后用户改为统一自消。〕

### `NotificationData.qml` 改动

- `NotificationServer.actionsSupported: true`(见第 2 节)。
- 新增 `property var toasts: []` —— 当前作为 toast 显示的通知子集,独立于
  `entries`。每项复用 `{ notif, time }` 结构。
- `onNotification` 中,在加入 `entries` 之后:若 `dnd` 为 false,把该项也
  推入 `toasts`;若 `toasts` 已有 4 项,先移除最旧一项。`dnd` 为 true 则
  跳过 toast。**—— DND 开关在此首次产生实际效果。**
- 新增 `removeToast(notif)`:仅从 `toasts` 移除(toast 超时/✕ 调用),
  不影响 `entries`。
- `_remove(notif)`(通知被 dismiss 时)同时从 `entries` 和 `toasts` 移除,
  保证已 dismiss 的通知不会还挂着 toast。

### `shell.qml` 改动

- 在 `ShellRoot` 内加一行 `ToastHost {}`(与 bar、popup 两个 `WlrLayershell`
  并列)。

## 明确不做(范围外)

- ❌ toast 内的 action 按钮(只支持整体点击触发默认动作)。
- ❌ toast 持久化 / 历史回放。
- ❌ toast 提示音。
- ❌ 通知分组、富文本 body 渲染。

## 测试

无单测框架,运行时验证:

- 卡片:连发 >10 条 `notify-send`,确认卡片不再 6 条封顶、出现滚动条、
  滚轮可滚、头部固定;通知少时卡片仍按内容收缩。
- 点击:`notify-send` 一条带默认动作的通知(如来自聊天软件的真实通知),
  悬停行显示小手、点击触发动作并消失;无默认动作的通知行为默认箭头、
  点击无反应。
- Toast:`notify-send` 触发 toast 右上角滑入,进度条 5 秒收缩后滑出;
  悬停暂停;点击触发默认动作;✕ 移除 toast 但通知仍在中心;连发 5 条
  确认最多 4 条、最旧被挤掉;`urgency=critical`(`notify-send -u critical`)
  的 toast 同样 5 秒自消,仅进度条/应用名为红色。
- DND:右键 pill 开 DND,再 `notify-send` —— 确认不弹 toast,但通知仍进
  中心、计数 +1。
- `hyprctl layers` 确认 toast 面几何正常、无 toast 时可点击穿透。
