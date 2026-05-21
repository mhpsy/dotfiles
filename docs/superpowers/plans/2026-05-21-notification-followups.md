# 通知后续(滚动 / 点击 / Toast)Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 通知卡片可滚动查看全部、点击通知触发其默认动作、新增右上角 toast 横幅子系统。

**Architecture:** 承接 `feat/qs-notification-popup` 分支上已有的通知系统。`NotificationData` 单例新增 `toasts` 列表(独立于 `entries`)与 action helper;`NotificationCard` 改为固定头部 + 滚动列表 + 行点击;新增 `ToastItem`(单个横幅,外观 B)与 `ToastHost`(独立 layer-shell 面 + 堆叠 Column),由 `shell.qml` 挂载。

**Tech Stack:** Quickshell 0.3.0 / Qt 6.11 / QML。无单测框架 —— 运行时验证:`qs log` 看报错,`notify-send` 注入通知,肉眼确认。Quickshell 对 QML 热重载;字形用 `\uXXXX` 转义(本计划新文件不含 PUA 字形,`✕` U+2715 是普通字符)。

---

## 文件结构

- `quickshell/bar/NotificationData.qml` — 改:`actionsSupported: true`;新增 `hasDefault`/`activate` helper;新增 `toasts` 列表 + DND 门控 + `removeToast`;`_remove` 同步清理 toasts。
- `quickshell/bar/NotificationCard.qml` — 重写:固定头部 + 可滚动 `ListView` + 行点击触发默认动作。
- `quickshell/bar/ToastItem.qml` — 新建:单个 toast 横幅(外观 B,含倒计时进度条)。
- `quickshell/bar/ToastHost.qml` — 新建:toast 的 `WlrLayershell` 面 + 堆叠 `Column`。
- `quickshell/bar/shell.qml` — 改:挂载 `ToastHost`。

任务顺序:Task 1(helper)先于 Task 2(行点击用 helper);Task 3(toasts 数据)先于 Task 4/5(toast UI 消费它);Task 5(ToastHost)消费 Task 4(ToastItem);Task 6(shell)消费 Task 5。

---

## Task 1: NotificationData — actionsSupported + action helper

**Files:**
- Modify: `quickshell/bar/NotificationData.qml`

- [ ] **Step 1: 打开 actionsSupported**

在 `NotificationData.qml` 的 `NotificationServer` 块里,把这一行:

```qml
        actionsSupported: false   // v1: no action buttons
```

改为:

```qml
        actionsSupported: true    // clicking a notification invokes its default action
```

- [ ] **Step 2: 新增 hasDefault / activate 两个 helper**

在 `toggleDnd()` 函数(`function toggleDnd() { root.dnd = !root.dnd }`)后面,加入:

```qml
    // True if the notification carries a "default" action — i.e. clicking it
    // does something. Consumers use this to decide on a pointing-hand cursor.
    function hasDefault(notif) {
        if (!notif || !notif.actions) return false
        for (let i = 0; i < notif.actions.length; i++)
            if (notif.actions[i].identifier === "default") return true
        return false
    }

    // Invoke the notification's default action, then dismiss it. No-op (and no
    // dismiss) when the notification has no default action.
    function activate(notif) {
        if (!notif || !notif.actions) return
        for (let i = 0; i < notif.actions.length; i++) {
            if (notif.actions[i].identifier === "default") {
                notif.actions[i].invoke()
                notif.dismiss()
                return
            }
        }
    }
```

- [ ] **Step 3: 验证**

保存后 quickshell 热重载。
Run: `qs log 2>&1 | tail -20`
Expected: 无新 QML 报错。

- [ ] **Step 4: Commit**

```bash
git add quickshell/bar/NotificationData.qml
git commit -m "feat(bar): NotificationData 开启 actionsSupported + 默认动作 helper"
```

---

## Task 2: NotificationCard — 滚动 + 行点击

**Files:**
- Modify: `quickshell/bar/NotificationCard.qml`(整体重写)

- [ ] **Step 1: 用以下内容整体覆盖 `quickshell/bar/NotificationCard.qml`**

```qml
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import "."

// Notification popup — pinned header (count + 清除全部), then a scrollable
// list of compact single-line rows (app icon + summary/body + relative time
// + ✕). Clicking a row triggers the notification's default action. Empty
// state shows 暂无通知.
Item {
    id: card
    implicitWidth: 320
    implicitHeight: col.implicitHeight + 28

    // The list viewport caps here; beyond this the list scrolls.
    readonly property int maxListHeight: 420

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

        // ---- header (pinned, never scrolls) ----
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

        // ---- scrollable notification list ----
        ListView {
            id: listView
            visible:                NotificationData.count > 0
            Layout.fillWidth:       true
            Layout.preferredHeight: Math.min(contentHeight, card.maxListHeight)
            clip:           true
            model:          NotificationData.list
            spacing:        4
            boundsBehavior: Flickable.StopAtBounds
            // Only grab wheel/drag when there is something to scroll.
            interactive:    contentHeight > height

            ScrollBar.vertical: ScrollBar {
                policy: listView.interactive ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff
            }

            delegate: Item {
                id: rowItem
                required property var modelData
                width:  ListView.view.width
                implicitHeight: rowLayout.implicitHeight
                height: implicitHeight

                readonly property bool actionable:
                    NotificationData.hasDefault(rowItem.modelData.notif)

                // whole-row click → trigger the notification's default action
                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape:  rowItem.actionable ? Qt.PointingHandCursor
                                                     : Qt.ArrowCursor
                    onClicked:    NotificationData.activate(rowItem.modelData.notif)
                }

                RowLayout {
                    id: rowLayout
                    anchors { left: parent.left; right: parent.right; top: parent.top }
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
                            visible:  (parent.img !== "" || parent.ipath !== "") && status !== Image.Error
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
                        font.family:    Theme.uiFont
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
        }
    }
}
```

注意:`✕`(U+2715)和中文字符必须原样保留。`ListView` 的 delegate 是一个 `Item`,行 `MouseArea` 在底层、`RowLayout` 在其上 —— `RowLayout` 本身不拦截鼠标,空白处的点击落到行 `MouseArea`;`✕` 的子 `MouseArea` 在最上层,优先吃掉 `✕` 上的点击。

- [ ] **Step 2: 验证**

保存后热重载。
Run: `qs log 2>&1 | tail -20`
Expected: 无新 QML 报错。
连发 10+ 条通知:`for i in $(seq 1 12); do notify-send "测试 $i" "正文内容 $i"; done`
Expected:悬停 Notification pill,卡片头部("通知 · 12" + 清除全部)固定不动,下方列表出现滚动条、可用滚轮滚动看到全部 12 条(不再 6 条封顶、无"还有 N 条")。通知少时卡片仍按内容收缩。

- [ ] **Step 3: Commit**

```bash
git add quickshell/bar/NotificationCard.qml
git commit -m "feat(bar): NotificationCard 改为固定头部+滚动列表,行点击触发默认动作"
```

---

## Task 3: NotificationData — toasts 列表 + DND 门控

**Files:**
- Modify: `quickshell/bar/NotificationData.qml`

- [ ] **Step 1: 更新文件头注释**

把文件顶部注释里这一段:

```qml
// No toast banners (v1): new notifications are stored silently. No persistence:
// the list empties on quickshell restart.
```

改为:

```qml
// New notifications also push a toast banner (unless DND is on) — see `toasts`.
// No persistence: both lists empty on quickshell restart.
```

- [ ] **Step 2: 新增 toasts 属性**

在 `readonly property int count: root.entries.length` 这一行后面,加入:

```qml

    // Notifications currently shown as toast banners — a subset of `entries`,
    // kept as a separate list. Capped at maxToasts; the oldest drops when full.
    property var toasts: []
    readonly property int maxToasts: 4
```

- [ ] **Step 3: `_remove` 同步清理 toasts**

把现有的 `_remove` 函数:

```qml
    function _remove(notif) {
        root.entries = root.entries.filter((e) => e.notif !== notif)
    }
```

改为:

```qml
    function _remove(notif) {
        root.entries = root.entries.filter((e) => e.notif !== notif)
        root.toasts  = root.toasts.filter((e) => e.notif !== notif)
    }
```

- [ ] **Step 4: 新增 removeToast 函数**

在 `_remove` 函数后面,加入:

```qml
    // Drop a toast banner only — the notification itself stays in `entries`
    // (the notification center). Called on toast timeout / toast ✕.
    function removeToast(notif) {
        root.toasts = root.toasts.filter((e) => e.notif !== notif)
    }
```

- [ ] **Step 5: onNotification 推送 toast(DND 门控)**

把 `NotificationServer` 块里的 `onNotification` 处理函数:

```qml
        onNotification: function (notif) {
            // Keep the object alive after the sending app is done with it.
            notif.tracked = true

            // Replacements (replaces_id) mutate the existing Notification
            // object's properties in place — Quickshell does NOT re-emit
            // onNotification for them — so we only handle new notifications.
            notif.closed.connect(function () { root._remove(notif) })
            root.entries = root.entries.concat([{ notif: notif, time: Date.now() }])
        }
```

改为:

```qml
        onNotification: function (notif) {
            // Keep the object alive after the sending app is done with it.
            notif.tracked = true

            // Replacements (replaces_id) mutate the existing Notification
            // object's properties in place — Quickshell does NOT re-emit
            // onNotification for them — so we only handle new notifications.
            notif.closed.connect(function () { root._remove(notif) })
            const entry = { notif: notif, time: Date.now() }
            root.entries = root.entries.concat([entry])

            // Push a toast unless Do-Not-Disturb is on. Keep at most maxToasts;
            // the oldest banner drops (the notification stays in `entries`).
            if (!root.dnd) {
                let t = root.toasts.concat([entry])
                if (t.length > root.maxToasts) t = t.slice(t.length - root.maxToasts)
                root.toasts = t
            }
        }
```

- [ ] **Step 6: 验证**

Run: `qs log 2>&1 | tail -20`
Expected: 无新 QML 报错(此刻 toasts 还没有 UI 消费方,Task 5 才接入)。

- [ ] **Step 7: Commit**

```bash
git add quickshell/bar/NotificationData.qml
git commit -m "feat(bar): NotificationData 新增 toasts 列表与 DND 门控"
```

---

## Task 4: ToastItem — 单个 toast 横幅

**Files:**
- Create: `quickshell/bar/ToastItem.qml`

- [ ] **Step 1: 创建 `quickshell/bar/ToastItem.qml`**

```qml
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Notifications
import "."

// A single toast banner (design B: rounded card + bottom countdown bar).
// Lives inside ToastHost's stacking Column — entrance/exit/reposition motion
// is handled by that Column's transitions. This file owns content, the 5s
// countdown, hover-pause, and click handling.
Item {
    id: toast
    required property var modelData
    readonly property var  notif:    modelData.notif
    readonly property bool critical: notif.urgency === NotificationUrgency.Critical

    implicitWidth:  320
    implicitHeight: bg.implicitHeight

    // Countdown 1 -> 0 over 5s; drives the progress bar. Critical toasts never
    // count down — they persist until manually dismissed.
    property real progress: 1

    NumberAnimation {
        id: countdown
        target:   toast
        property: "progress"
        from: 1; to: 0
        duration: 5000
        onFinished: NotificationData.removeToast(toast.notif)
    }
    Component.onCompleted: if (!toast.critical) countdown.start()

    // Pause the countdown while the pointer is anywhere over the toast.
    // HoverHandler reports hover regardless of child MouseAreas.
    HoverHandler {
        id: hover
        onHoveredChanged: hover.hovered ? countdown.pause() : countdown.resume()
    }

    Rectangle {
        id: bg
        width:  toast.width
        radius: 13
        // Near-opaque — toasts can land over bright windows; keep text crisp.
        color:  Qt.rgba(Theme.surface.r, Theme.surface.g, Theme.surface.b, 0.92)
        implicitHeight: rowLayout.implicitHeight + 22

        // body click → trigger the notification's default action
        MouseArea {
            anchors.fill: parent
            cursorShape:  NotificationData.hasDefault(toast.notif)
                          ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked:    NotificationData.activate(toast.notif)
        }

        RowLayout {
            id: rowLayout
            anchors {
                left:  parent.left;  right: parent.right
                top:   parent.top
                leftMargin: 12; rightMargin: 12; topMargin: 11
            }
            spacing: 9

            // app icon: notification image > themed app icon > first-letter block
            Item {
                Layout.preferredWidth:  30
                Layout.preferredHeight: 30
                Layout.alignment:       Qt.AlignTop

                readonly property string img: toast.notif.image || ""
                readonly property string ipath:
                    toast.notif.appIcon
                        ? Quickshell.iconPath(toast.notif.appIcon, true)
                        : ""

                Rectangle {
                    anchors.fill: parent
                    radius:  8
                    color:   Theme.primaryContainer
                    visible: parent.img === "" && parent.ipath === ""
                    Text {
                        anchors.centerIn: parent
                        text:  (toast.notif.appName || "?").charAt(0).toUpperCase()
                        color: Theme.fgPrimaryContainer
                        font.family:    Theme.uiFont
                        font.pixelSize: 13
                        font.bold:      true
                    }
                }
                Image {
                    anchors.fill: parent
                    source:   parent.img !== "" ? parent.img : parent.ipath
                    visible:  (parent.img !== "" || parent.ipath !== "") && status !== Image.Error
                    fillMode: Image.PreserveAspectFit
                    sourceSize.width:  30
                    sourceSize.height: 30
                }
            }

            // text column
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                Text {
                    Layout.fillWidth: true
                    text:           (toast.notif.appName || "通知").toUpperCase()
                    color:          toast.critical ? Theme.error : Theme.primary
                    font.family:    Theme.uiFont
                    font.pixelSize: 9
                    font.weight:    Font.DemiBold
                    elide:          Text.ElideRight
                }
                Text {
                    Layout.fillWidth: true
                    text:           toast.notif.summary || toast.notif.appName || "通知"
                    color:          Theme.fgSurface
                    font.family:    Theme.uiFont
                    font.pixelSize: 12
                    font.bold:      true
                    elide:          Text.ElideRight
                }
                Text {
                    Layout.fillWidth:  true
                    visible:           text !== ""
                    text:              (toast.notif.body || "").replace(/\n/g, " ")
                    color:             Theme.fgSurfaceVariant
                    font.family:       Theme.uiFont
                    font.pixelSize:    11
                    wrapMode:          Text.Wrap
                    maximumLineCount:  2
                    elide:             Text.ElideRight
                }
            }

            // dismiss this toast (the notification stays in the center)
            Text {
                Layout.alignment: Qt.AlignTop
                text:           "✕"
                color:          xMA.containsMouse ? Theme.error : Theme.outline
                font.family:    Theme.uiFont
                font.pixelSize: 11
                MouseArea {
                    id: xMA
                    anchors.fill:    parent
                    anchors.margins: -5
                    hoverEnabled:    true
                    cursorShape:     Qt.PointingHandCursor
                    onClicked:       NotificationData.removeToast(toast.notif)
                }
            }
        }

        // countdown progress bar — hidden for critical toasts
        Rectangle {
            visible:        !toast.critical
            anchors.bottom: parent.bottom
            anchors.left:   parent.left
            height: 3
            width:  bg.width * toast.progress
            color:  Theme.primary
            radius: 1.5
        }
    }
}
```

注意:`✕`(U+2715)、中文字符原样保留;文件无 PUA 字形。

- [ ] **Step 2: 验证**

Run: `qs log 2>&1 | tail -20`
Expected: 无新 QML 报错(ToastItem 未被引用,Task 5 才接入;只确认无与 ToastItem.qml 相关的解析错误)。

- [ ] **Step 3: Commit**

```bash
git add quickshell/bar/ToastItem.qml
git commit -m "feat(bar): 新增 ToastItem 单个 toast 横幅(外观 B,带倒计时)"
```

---

## Task 5: ToastHost — toast 面与堆叠

**Files:**
- Create: `quickshell/bar/ToastHost.qml`

- [ ] **Step 1: 创建 `quickshell/bar/ToastHost.qml`**

```qml
import QtQuick
import Quickshell
import Quickshell.Wayland
import "."

// Toast surface — a fixed-size overlay layer anchored top-right, just below
// the bar. New notifications (when DND is off) appear here as stacked
// banners. The surface size is FIXED — never bind it to content; animating a
// wlroots layer surface causes per-frame reconfigure jitter. `mask` follows
// the toast stack, so empty area stays click-through.
WlrLayershell {
    id: toastSurface
    namespace:     "qs-bar-toast"
    layer:         WlrLayer.Overlay
    exclusionMode: ExclusionMode.Ignore
    keyboardFocus: WlrKeyboardFocus.None
    color:         "transparent"

    anchors { top: true; right: true }
    margins.top:   Theme.barHeight + Theme.barTopMargin + 6
    margins.right: 12
    // Fixed constants. Width = toast (320) + slack for the slide-in overshoot.
    // Height = room for 4 stacked toasts. Never content-bound.
    implicitWidth:  360
    implicitHeight: 560

    mask: Region { item: stack }

    Column {
        id: stack
        anchors { top: parent.top; right: parent.right }
        width:   320
        spacing: 8

        // New toast: slide in from the right + fade in.
        add: Transition {
            ParallelAnimation {
                NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 240 }
                NumberAnimation {
                    property: "x"; from: 36; to: 0; duration: 320
                    easing.bezierCurve: [0.38, 1.21, 0.22, 1, 1, 1]
                }
            }
        }
        // A toast above was removed: the rest slide up into place.
        move: Transition {
            NumberAnimation {
                properties: "x,y"; duration: 280
                easing.bezierCurve: [0.38, 1.21, 0.22, 1, 1, 1]
            }
        }
        // Leaving toast: slide out to the right + fade out.
        remove: Transition {
            ParallelAnimation {
                NumberAnimation { property: "opacity"; to: 0; duration: 200 }
                NumberAnimation { property: "x"; to: 56; duration: 240 }
            }
        }

        Repeater {
            model:    NotificationData.toasts
            delegate: ToastItem {}
        }
    }
}
```

`ToastItem` 声明了 `required property var modelData`,`Repeater` 会自动把 `modelData` 注入 delegate,无需显式赋值。

- [ ] **Step 2: 验证**

Run: `qs log 2>&1 | tail -20`
Expected: 无新 QML 报错(ToastHost 未被挂载,Task 6 才接入)。

- [ ] **Step 3: Commit**

```bash
git add quickshell/bar/ToastHost.qml
git commit -m "feat(bar): 新增 ToastHost — toast 的 layer-shell 面与堆叠动画"
```

---

## Task 6: shell.qml 挂载 ToastHost

**Files:**
- Modify: `quickshell/bar/shell.qml`

- [ ] **Step 1: 在 ShellRoot 里挂载 ToastHost**

`shell.qml` 的 `ShellRoot` 内有两个并列的 `WlrLayershell`:`bar`(`id: bar`)和 popup(`id: popupSurface`)。在 `popupSurface` 这个 `WlrLayershell {...}` 块的**闭合 `}` 之后**、`ShellRoot` 的闭合 `}` 之前,加入:

```qml

    // ---- toast surface (top-right, below the bar) ----
    ToastHost {}
```

不改动其它任何内容。

- [ ] **Step 2: 验证 — 完整集成测试**

保存后热重载。
Run: `qs log 2>&1 | tail -20`
Expected: 无新 QML 报错。

集成测试:
```bash
notify-send "张三" "晚上的会议改到明天上午十点"
```
Expected: 屏幕右上角(bar 下方)滑入一个 toast 横幅,带应用名/标题/正文,底部进度条 5 秒内收缩,然后滑出消失。

```bash
notify-send "持久" "这条应该一直留着" -u critical
```
Expected: critical toast 弹出且**不自动消失**、无进度条收缩,需点 ✕ 才走。

其它验证:
- 鼠标悬停 toast → 进度条暂停;移开 → 继续。
- 点 toast 的 ✕ → toast 消失,但悬停 Notification pill 该通知仍在中心列表里。
- 点 toast 主体 → 触发默认动作(若该通知有)并消失。
- 连发 5 条:`for i in $(seq 1 5); do notify-send "通知$i" "正文$i"; done` → 右上角最多同时 4 条,最旧的提前消失;5 条都在通知中心。
- 右键 Notification pill 开 DND,再 `notify-send "静默" "不该弹"` → **不弹 toast**,但通知中心计数仍 +1。
- `hyprctl layers | grep qs-bar-toast` 确认 toast 面存在;无 toast 时其上方区域可正常点击穿透到下面的窗口。

- [ ] **Step 3: Commit**

```bash
git add quickshell/bar/shell.qml
git commit -m "feat(bar): shell.qml 挂载 ToastHost"
```

---

## 完成标准

- 通知卡片:头部固定,列表可滚动,不再 6 条封顶。
- 点击通知行/toast:有默认动作时触发并关闭,光标为小手;无默认动作不显示小手。
- 新通知右上角弹出 toast,5 秒倒计时(进度条可视),critical 不自消。
- 多 toast 垂直堆叠最多 4 条,带滑入/滑出/重排动画。
- 悬停暂停倒计时;✕ 仅移除 toast,通知留在中心。
- DND 开启时不弹 toast,但通知仍进中心。
