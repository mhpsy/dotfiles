# Quickshell 通知悬浮窗 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 给 quickshell bar 的悬浮窗加透明度,并让 Quickshell 自己当通知守护进程(弃用 swaync),Notification pill 像其他 pill 一样悬浮弹出紧凑通知列表。

**Architecture:** 沿用现有 `pill + Card + Data 单例 + PopupState` 模式。新增 `NotificationData` 单例包一个 Quickshell 原生 `NotificationServer`(注册为 DBus `org.freedesktop.Notifications`),维护带到达时间的通知列表。`NotificationCard` 渲染列表(布局 A:紧凑单行),`modules/Notification.qml` 重写为标准悬浮 pill。

**Tech Stack:** Quickshell 0.3.0 / Qt 6.11 / QML。无单元测试框架 —— 用运行时验证:`qs log` 看报错,`notify-send` 注入通知,肉眼确认。

**说明:** Quickshell 对 QML 文件热重载;编辑保存后自动生效。字形用 `\uXXXX` 转义写入(避免 Write 工具吞掉 PUA 字符,QML 字符串解析器会还原)。

---

## 文件结构

- `quickshell/bar/shell.qml` — 改:悬浮窗背景板透明度;加 NotificationData 锚点引用;blob 卡片栈加 NotificationCard。
- `quickshell/bar/NotificationData.qml` — 新建:通知服务端单例。
- `quickshell/bar/PopupState.qml` — 改:加 notification 的锚点/尺寸/open-close。
- `quickshell/bar/NotificationCard.qml` — 新建:悬浮卡片(布局 A)。
- `quickshell/bar/modules/Notification.qml` — 重写:通知 pill。
- `hypr/conf/autostart.conf` / `windowrule.conf` / `keybinding.conf` — 改:移除 swaync。

任务顺序经过排序:先移除 swaync(否则两个通知守护进程争 DBus 名),再上 NotificationData。

---

## Task 1: 悬浮窗透明度

**Files:**
- Modify: `quickshell/bar/shell.qml:181-188`

- [ ] **Step 1: 改背景板颜色为带 alpha**

把 blob 里那块背景板 Rectangle 的 `color` 从不透明 `Theme.surface` 改成带 alpha:

当前(`shell.qml:181-188`):

```qml
            Rectangle {
                anchors.fill: parent
                color:   Theme.surface
                topLeftRadius:     0
                topRightRadius:    0
                bottomLeftRadius:  popupSurface.bottomR
                bottomRightRadius: popupSurface.bottomR
            }
```

改为:

```qml
            Rectangle {
                anchors.fill: parent
                // ~85% opaque — lets a bit of wallpaper bleed through while
                // keeping dense popup text legible. alpha set on the color
                // (not the Rectangle) so child cards stay 100% opaque.
                color:   Qt.rgba(Theme.surface.r, Theme.surface.g, Theme.surface.b, 0.85)
                topLeftRadius:     0
                topRightRadius:    0
                bottomLeftRadius:  popupSurface.bottomR
                bottomRightRadius: popupSurface.bottomR
            }
```

- [ ] **Step 2: 验证**

保存后 quickshell 自动热重载。
Run: `qs log 2>&1 | tail -20`
Expected: 无新报错。悬浮任意 pill(如 Updates / Clock),弹出的卡片背景能透出一点点壁纸/底下窗口,文字依然清晰。

- [ ] **Step 3: Commit**

```bash
git add quickshell/bar/shell.qml
git commit -m "feat(bar): 悬浮窗背景板加 85% 透明度"
```

---

## Task 2: 移除 swaync

**Files:**
- Modify: `hypr/conf/autostart.conf:5`
- Modify: `hypr/conf/windowrule.conf:54-60`
- Modify: `hypr/conf/keybinding.conf:97`

- [ ] **Step 1: 删除自启动行**

`hypr/conf/autostart.conf` 第 5 行删除:

```
exec-once = swaync
```

- [ ] **Step 2: 删除 swaync 的 layerrule**

`hypr/conf/windowrule.conf` 删除第 54-60 行这 7 条:

```
layerrule2 = blur, swaync-control-center
layerrule2 = blur, swaync-notification-window
layerrule2 = ignorezero, swaync-control-center
layerrule2 = ignorezero, swaync-notification-window
layerrule2 = ignorealpha 0.5, swaync-control-center
layerrule2 = ignorealpha 0.5, swaync-notification-window
layerrule2 = dimaround, swaync-control-center
```

- [ ] **Step 3: 删除 Super+N 键位**

`hypr/conf/keybinding.conf` 第 97 行删除(swaync 没了之后这个键无目标,悬浮窗是纯悬停交互):

```
bind = $mainMod, N, exec, swaync-client -t -sw
```

- [ ] **Step 4: 停掉正在运行的 swaync 并重载 Hyprland**

```bash
pkill -x swaync
hyprctl reload
```

- [ ] **Step 5: 验证**

```bash
pgrep -x swaync
```
Expected: 无输出(swaync 已停)。

```bash
busctl --user status org.freedesktop.Notifications 2>/dev/null | head -1
```
Expected: 此刻可能无人持有该 DBus 名(NotificationData 还没上)—— 正常。

- [ ] **Step 6: Commit**

```bash
git add hypr/conf/autostart.conf hypr/conf/windowrule.conf hypr/conf/keybinding.conf
git commit -m "chore(hypr): 移除 swaync 自启动/规则/键位,改由 quickshell 接管通知"
```

---

## Task 3: NotificationData 单例

**Files:**
- Create: `quickshell/bar/NotificationData.qml`
- Modify: `quickshell/bar/shell.qml`(加单例锚点引用)

- [ ] **Step 1: 创建 NotificationData.qml**

新建 `quickshell/bar/NotificationData.qml`:

```qml
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Notifications

// Quickshell-native notification daemon — replaces swaync. Registers as the
// DBus org.freedesktop.Notifications service via NotificationServer.
//
// We keep our OWN list (`entries`) rather than using server.trackedNotifications
// directly, because freedesktop notifications carry no arrival timestamp and
// the card needs one for relative-time labels. Each entry is { notif, time }.
//
// No toast banners (v1): new notifications are stored silently. No persistence:
// the list empties on quickshell restart.
Singleton {
    id: root

    // Forward-prep for a future toast feature; toggled by the pill's right-click.
    // Has no functional effect yet (nothing to suppress without toasts).
    property bool dnd: false

    // [{ notif: Notification, time: <ms epoch> }, ...] — insertion order.
    property var entries: []

    // Newest-first view the card renders.
    readonly property var list: root.entries.slice().reverse()
    readonly property int count: root.entries.length

    function _remove(notif) {
        root.entries = root.entries.filter((e) => e.notif !== notif)
    }

    // Dismiss one notification — dismiss() emits `closed`, which _remove()s it.
    function dismiss(notif) { if (notif) notif.dismiss() }

    function clearAll() {
        const es = root.entries.slice()
        for (let i = 0; i < es.length; i++) es[i].notif.dismiss()
    }

    function toggleDnd() { root.dnd = !root.dnd }

    NotificationServer {
        id: server
        bodySupported:    true
        imageSupported:   true
        actionsSupported: false   // v1: no action buttons
        keepOnReload:     false   // v1: no persistence

        onNotification: function (notif) {
            // Keep the object alive after the sending app is done with it.
            notif.tracked = true

            const existing = root.entries.find((e) => e.notif === notif)
            if (existing) {
                // Same object re-fired (replaces_id) — just refresh its time.
                existing.time = Date.now()
                root.entries = root.entries.slice()
            } else {
                notif.closed.connect(function () { root._remove(notif) })
                root.entries = root.entries.concat([{ notif: notif, time: Date.now() }])
            }
        }
    }
}
```

- [ ] **Step 2: 在 shell.qml 锚定该单例**

通知守护进程必须在 shell 运行期间一直在线 —— 不能依赖 pill 是否被悬停。在 `shell.qml` 的 `ShellRoot` 里、现有 `Binding { target: WordData ... }` 之后,加一个属性引用强制实例化单例。

当前 `shell.qml:48-54`:

```qml
ShellRoot {
    Binding {
        target:   WordData
        property: "active"
        value:    PopupState.wordOpen
    }
```

在那个 `Binding` 块后面加:

```qml
    // Anchor the notification daemon so it's alive whenever the shell runs,
    // independent of whether the Notification pill is visible.
    readonly property var _notifAnchor: NotificationData
```

- [ ] **Step 3: 验证**

保存后 quickshell 热重载。
Run: `qs log 2>&1 | tail -20`
Expected: 无 QML 报错(`NotificationData.qml` / `NotificationServer` 正常加载)。

```bash
busctl --user status org.freedesktop.Notifications 2>/dev/null | grep -i 'name\|pid' | head -3
notify-send "测试" "Quickshell 接管了通知"
qs log 2>&1 | tail -5
```
Expected: `org.freedesktop.Notifications` 现在由 qs 进程持有;`notify-send` 不报错、无新错误日志(此刻还看不到 UI,Task 7 才接上 pill)。

- [ ] **Step 4: Commit**

```bash
git add quickshell/bar/NotificationData.qml quickshell/bar/shell.qml
git commit -m "feat(bar): 新增 NotificationData 单例,quickshell 接管通知守护进程"
```

---

## Task 4: PopupState 加 notification 条目

**Files:**
- Modify: `quickshell/bar/PopupState.qml`

- [ ] **Step 1: 加源属性(锚点/尺寸)**

`PopupState.qml` 里在 `dateAnchorX`(`:38`)后面加一行:

```qml
    property real notificationAnchorX:  0
```

在 `dateCardW`(`:49`)后面加:

```qml
    property real notificationCardW:    0
```

在 `dateCardH`(`:62`)后面加:

```qml
    property real notificationCardH:    0
```

- [ ] **Step 2: 加 open 探针**

在 `dateOpen`(`:100`)后面加:

```qml
    readonly property bool notificationOpen: currentPopup === "notification"
```

- [ ] **Step 3: 加 open 函数**

在 `openDate()`(`:132`)后面加:

```qml
    function openNotification() { _open("notification", () => root.notificationAnchorX, () => root.notificationCardW, () => root.notificationCardH) }
```

- [ ] **Step 4: 加 close 别名**

在 `closeDate()`(`:151`)后面加:

```qml
    function closeNotification() { close() }
```

- [ ] **Step 5: 验证**

Run: `qs log 2>&1 | tail -20`
Expected: 无 QML 报错。

- [ ] **Step 6: Commit**

```bash
git add quickshell/bar/PopupState.qml
git commit -m "feat(bar): PopupState 加 notification 悬浮窗条目"
```

---

## Task 5: NotificationCard

**Files:**
- Create: `quickshell/bar/NotificationCard.qml`

- [ ] **Step 1: 创建 NotificationCard.qml**

新建 `quickshell/bar/NotificationCard.qml`(布局 A:紧凑单行):

```qml
import QtQuick
import QtQuick.Layouts
import Quickshell
import "."

// Notification popup — header (count + "清除全部"), then up to 6 compact
// single-line rows (app icon + summary/body + relative time + ✕). Overflow
// collapses to "… 还有 N 条". Empty state shows "暂无通知".
Item {
    id: card
    implicitWidth: 320
    implicitHeight: col.implicitHeight + 28

    readonly property int maxRows: 6

    // Bumped every 60s so the relative-time labels re-evaluate.
    property int tick: 0
    Timer {
        interval: 60000; running: true; repeat: true
        onTriggered: card.tick++
    }

    function relTime(ms) {
        const diff = Date.now() - ms
        const m = Math.floor(diff / 60000)
        if (m < 1)  return "刚刚"
        if (m < 60) return m + "分钟前"
        const h = Math.floor(m / 60)
        if (h < 24) return h + "小时前"
        const d = new Date(ms)
        return ("0" + d.getHours()).slice(-2) + ":" + ("0" + d.getMinutes()).slice(-2)
    }

    ColumnLayout {
        id: col
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
        spacing: 6

        // ---- header ----
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Text {
                Layout.fillWidth: true
                text:           NotificationData.count > 0
                                ? "通知 · " + NotificationData.count
                                : "通知"
                color:          Theme.fgSurface
                font.family:    Theme.uiFont
                font.pixelSize: 14
                font.bold:      true
            }
            Text {
                id: clearBtn
                visible:        NotificationData.count > 0
                text:           "清除全部"
                color:          clearMA.containsMouse ? Theme.primary : Theme.fgSurfaceVariant
                font.family:    Theme.uiFont
                font.pixelSize: 10
                font.italic:    true
                MouseArea {
                    id: clearMA
                    anchors.fill: parent
                    anchors.margins: -4
                    hoverEnabled: true
                    cursorShape:  Qt.PointingHandCursor
                    onClicked:    NotificationData.clearAll()
                }
            }
        }

        // ---- empty state ----
        Text {
            visible:          NotificationData.count === 0
            Layout.fillWidth: true
            Layout.topMargin: 2
            text:             "暂无通知"
            color:            Theme.fgSurfaceVariant
            font.family:      Theme.uiFont
            font.pixelSize:   11
            font.italic:      true
        }

        // ---- notification rows ----
        Repeater {
            model: NotificationData.list.slice(0, card.maxRows)
            delegate: RowLayout {
                id: rowItem
                required property var modelData
                Layout.fillWidth: true
                Layout.topMargin: 1
                spacing: 8

                // app icon: notification image > themed app icon > first-letter block
                Item {
                    Layout.preferredWidth:  18
                    Layout.preferredHeight: 18
                    Layout.alignment:       Qt.AlignTop

                    readonly property string img: rowItem.modelData.notif.image || ""
                    readonly property string ipath:
                        rowItem.modelData.notif.appIcon
                            ? Quickshell.iconPath(rowItem.modelData.notif.appIcon, true)
                            : ""

                    Rectangle {
                        anchors.fill: parent
                        radius:  5
                        color:   Theme.primaryContainer
                        visible: parent.img === "" && parent.ipath === ""
                        Text {
                            anchors.centerIn: parent
                            text:  (rowItem.modelData.notif.appName || "?").charAt(0).toUpperCase()
                            color: Theme.fgPrimaryContainer
                            font.family:    Theme.uiFont
                            font.pixelSize: 9
                            font.bold:      true
                        }
                    }
                    Image {
                        anchors.fill: parent
                        source:   parent.img !== "" ? parent.img : parent.ipath
                        visible:  parent.img !== "" || parent.ipath !== ""
                        fillMode: Image.PreserveAspectFit
                        sourceSize.width:  18
                        sourceSize.height: 18
                    }
                }

                // text column
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    Text {
                        Layout.fillWidth: true
                        text:           rowItem.modelData.notif.summary
                                        || rowItem.modelData.notif.appName || "通知"
                        color:          Theme.fgSurface
                        font.family:    Theme.uiFont
                        font.pixelSize: 12
                        font.weight:    Font.DemiBold
                        elide:          Text.ElideRight
                    }
                    Text {
                        Layout.fillWidth: true
                        visible:        text !== ""
                        text:           (rowItem.modelData.notif.body || "").replace(/\n/g, " ")
                        color:          Theme.fgSurfaceVariant
                        font.family:    Theme.uiFont
                        font.pixelSize: 11
                        elide:          Text.ElideRight
                    }
                }

                // relative time — depends on card.tick so it refreshes every 60s
                Text {
                    Layout.alignment: Qt.AlignTop
                    text:           (card.tick, card.relTime(rowItem.modelData.time))
                    color:          Theme.outline
                    font.family:    Theme.uiFont
                    font.pixelSize: 10
                }

                // dismiss
                Text {
                    Layout.alignment: Qt.AlignTop
                    text:           "✕"
                    color:          xMA.containsMouse ? Theme.error : Theme.outline
                    font.pixelSize: 10
                    MouseArea {
                        id: xMA
                        anchors.fill:    parent
                        anchors.margins: -4
                        hoverEnabled:    true
                        cursorShape:     Qt.PointingHandCursor
                        onClicked:       NotificationData.dismiss(rowItem.modelData.notif)
                    }
                }
            }
        }

        // ---- overflow ----
        Text {
            visible:          NotificationData.count > card.maxRows
            Layout.fillWidth: true
            Layout.topMargin: 2
            text:             "… 还有 " + (NotificationData.count - card.maxRows) + " 条"
            color:            Theme.fgSurfaceVariant
            font.family:      Theme.uiFont
            font.pixelSize:   10
            font.italic:      true
        }
    }
}
```

- [ ] **Step 2: 验证**

Run: `qs log 2>&1 | tail -20`
Expected: 无 QML 报错(此刻 NotificationCard 还没被挂进 blob,只验证文件本身能解析 —— quickshell 会编译所有引用到的 .qml,但未引用的文件要到 Task 6 才编译;若想立即验证可临时在 shell.qml 引用后撤销,非必须)。

- [ ] **Step 3: Commit**

```bash
git add quickshell/bar/NotificationCard.qml
git commit -m "feat(bar): 新增 NotificationCard 通知悬浮卡片(布局 A 紧凑单行)"
```

---

## Task 6: 把 NotificationCard 挂进 blob

**Files:**
- Modify: `quickshell/bar/shell.qml`

- [ ] **Step 1: 加 CardW/CardH Binding**

`shell.qml` 里在 `dateCardH` 那条 Binding(`:130-131`)后面加两条:

```qml
        Binding { target: PopupState; property: "notificationCardW"; value: notificationCard.implicitWidth  }
        Binding { target: PopupState; property: "notificationCardH"; value: notificationCard.implicitHeight }
```

- [ ] **Step 2: 在 blob 卡片栈里加 NotificationCard**

在 `DateCard { id: dateCard ... }` 块(`:331-341`)之后、`MouseArea`(`:343`)之前,加(与其他卡片完全同构):

```qml
            NotificationCard {
                id: notificationCard
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top:              parent.top
                anchors.topMargin:
                    popupSurface.pad
                    - (implicitHeight + 5 + popupSurface.pad) * (1 - blob.openness)
                opacity:                  PopupState.currentPopup === "notification" ? 1 : 0
                visible:                  opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: 450; easing.bezierCurve: [0.38, 1.21, 0.22, 1, 1, 1] } }
            }
```

- [ ] **Step 3: 验证**

Run: `qs log 2>&1 | tail -20`
Expected: 无 QML 报错。NotificationCard 现已编译进 blob(还没有 pill 触发它打开,Task 7 接上)。

- [ ] **Step 4: Commit**

```bash
git add quickshell/bar/shell.qml
git commit -m "feat(bar): 把 NotificationCard 挂进 blob 卡片栈"
```

---

## Task 7: 重写 Notification pill

**Files:**
- Modify: `quickshell/bar/modules/Notification.qml`(整体重写)

- [ ] **Step 1: 重写 modules/Notification.qml**

用以下内容整体覆盖 `quickshell/bar/modules/Notification.qml`。铃铛字形用 `\uXXXX` 转义(``=铃铛,``=铃铛斜杠),QML 字符串解析器会还原:

```qml
import QtQuick
import ".."

// Notification pill — bell icon (bell-slash when DND), notification count
// when > 0. Always visible. Reads from NotificationData (quickshell-native
// notification daemon — swaync replacement).
//
//   * Hover  → NotificationCard popup (same morphing-blob mechanism as
//     every other pill).
//   * Left-click  → no action.
//   * Right-click → toggle DND (forward-prep for a future toast feature).
Rectangle {
    id: root
    readonly property bool active: PopupState.notificationOpen
    readonly property bool dnd:    NotificationData.dnd
    readonly property int  count:  NotificationData.count

    radius:  Theme.radius
    color:   active ? Theme.primary : Theme.surfaceContainerHigh
    implicitWidth:  row.implicitWidth + 2 * Theme.pad
    implicitHeight: Theme.pillHeight
    Behavior on color { ColorAnimation { duration: 200; easing.type: Easing.OutQuad } }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 4
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text:           root.dnd ? "" : ""   // bell-slash / bell
            font.family:    Theme.glyphFont
            font.styleName: Theme.glyphStyle
            font.pixelSize: Theme.glyphSize
            color:          root.dnd    ? Theme.error
                          : root.active ? Theme.fgPrimaryContainer
                          :               Theme.fgSurfaceVariant
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible:        root.count > 0
            text:           root.count.toString()
            font.family:    Theme.uiFont
            font.pixelSize: Theme.textSize
            color:          root.active ? Theme.fgPrimaryContainer : Theme.fgSurface
        }
    }

    MouseArea {
        anchors.fill:    parent
        hoverEnabled:    true
        cursorShape:     Qt.PointingHandCursor
        acceptedButtons: Qt.RightButton          // left-click: no action
        onEntered:       PopupState.openNotification()
        onExited:        PopupState.closeNotification()
        onClicked:       NotificationData.toggleDnd()
    }

    function reportAnchor() { PopupState.notificationAnchorX = mapToItem(null, width / 2, 0).x }
    onXChanged:            reportAnchor()
    onWidthChanged:        reportAnchor()
    Component.onCompleted: reportAnchor()
}
```

- [ ] **Step 2: 验证 — 无报错 + 字形正确**

Run: `qs log 2>&1 | tail -20`
Expected: 无 QML 报错。bar 右侧 Notification pill 显示铃铛图标(不是方框/问号 —— 若是方框说明 `` 没还原)。

- [ ] **Step 3: 验证 — 完整集成测试**

```bash
notify-send "张三" "晚上的会议改到明天上午十点"
notify-send "Thunderbird" "你有 2 封新邮件"
```
Expected:
- pill 上铃铛右侧出现数字 `2`。
- 鼠标悬停 pill → 悬浮窗弹出,布局 A:每条一行(图标 + 标题/正文 + 相对时间"刚刚" + ✕)。
- 点某条的 ✕ → 该条消失,计数变 `1`。
- 点头部"清除全部" → 列表清空,显示"暂无通知",计数归零、pill 只剩铃铛。
- 右键 pill → 铃铛变成斜杠铃铛(红色),再右键变回。
- 连发 7 条 `notify-send`,确认只显示 6 条 + 底部"… 还有 1 条"。

- [ ] **Step 4: 验证 — swaync 确已退场**

```bash
pgrep -x swaync
```
Expected: 无输出。新通知只进 quickshell 悬浮窗,无 swaync 弹窗。

- [ ] **Step 5: Commit**

```bash
git add quickshell/bar/modules/Notification.qml
git commit -m "feat(bar): 重写 Notification pill — 悬浮弹出通知列表,右键切 DND"
```

---

## 完成标准

- 悬浮窗背景半透明,文字清晰。
- swaync 已停、已从自启动/规则/键位移除。
- Quickshell 持有 `org.freedesktop.Notifications` DBus 名。
- Notification pill 始终显示铃铛,有通知时显示数量,悬浮弹出布局 A 卡片。
- 卡片支持单条删除、清除全部、超 6 条折叠、空状态、相对时间。
- 右键 pill 切换 DND(铃铛斜杠图标),为后续 toast 预留。
