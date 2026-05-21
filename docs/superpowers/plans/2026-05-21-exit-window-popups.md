# 关机键 & 应用标题悬浮窗 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 给 quickshell bar 的关机键和应用标题两个模块加悬浮窗:关机键弹出电源菜单(开机信息 + 5 个动作 + 危险操作二次确认 + 重启提示),应用标题弹出窗口信息卡 + 窗口切换器;并移除独立的 Reboot pill。

**Architecture:** 沿用现有 `pill + Card + PopupState` 模式(已有 14 个 popup)。新增 `RebootData` 单例(重启检测)、`ExitCard`、`WindowCard`;重写 `Exit.qml` / `ActiveWindow.qml` 为悬浮 pill;`WindowCard` 用 `Quickshell.Hyprland` 的 `toplevels` 取窗口列表。

**Tech Stack:** Quickshell 0.3.0 / Qt 6.11 / QML。无单测框架 —— 运行时验证:`qs -c bar` 跑起来、`qs log` 看报错、肉眼/截图确认。Font Awesome 字形用 `\uXXXX` 转义写入。

---

## 文件结构

- `quickshell/bar/PopupState.qml` — 改:加 `exit` / `window` 两套 popup 条目。
- `quickshell/bar/RebootData.qml` — 新建:重启检测单例。
- `quickshell/bar/ExitCard.qml` — 新建:电源菜单卡片。
- `quickshell/bar/WindowCard.qml` — 新建:窗口信息 + 切换器卡片。
- `quickshell/bar/shell.qml` — 改:blob 卡片栈挂载 ExitCard + WindowCard。
- `quickshell/bar/modules/Exit.qml` — 改:悬浮 pill。
- `quickshell/bar/modules/ActiveWindow.qml` — 改:加悬浮。
- `quickshell/bar/modules/Reboot.qml` — 删除。
- `quickshell/bar/Bar.qml` — 改:移除 `Reboot {}`。

任务顺序:PopupState(1)先行;RebootData(2)先于 ExitCard(3);卡片(3、4)先于 shell 挂载(5);pill(6、7)依赖 PopupState 已就绪。

---

## Task 1: PopupState 加 exit / window 条目

**Files:**
- Modify: `quickshell/bar/PopupState.qml`

- [ ] **Step 1: 加锚点属性**

在 `property real notificationAnchorX: 0` 这行后面加:

```qml
    property real exitAnchorX:         0
    property real windowAnchorX:       0
```

- [ ] **Step 2: 加 CardW 属性**

在 `property real notificationCardW:   0` 这行后面加:

```qml
    property real exitCardW:           0
    property real windowCardW:         0
```

- [ ] **Step 3: 加 CardH 属性**

在 `property real notificationCardH:   0` 这行后面加:

```qml
    property real exitCardH:           0
    property real windowCardH:         0
```

- [ ] **Step 4: 加 Open 探针**

在 `readonly property bool notificationOpen: currentPopup === "notification"` 这行后面加:

```qml
    readonly property bool exitOpen:   currentPopup === "exit"
    readonly property bool windowOpen: currentPopup === "window"
```

- [ ] **Step 5: 加 open 函数**

在 `function openNotification() { ... }` 这行后面加:

```qml
    function openExit()   { _open("exit",   () => root.exitAnchorX,   () => root.exitCardW,   () => root.exitCardH)   }
    function openWindow() { _open("window", () => root.windowAnchorX, () => root.windowCardW, () => root.windowCardH) }
```

- [ ] **Step 6: 加 close 别名**

找到 `function closeNotification() { close() }`,在其后加:

```qml
    function closeExit()   { close() }
    function closeWindow() { close() }
```

- [ ] **Step 7: 验证**

Run: `qs log 2>&1 | tail -20`
Expected: 无新 QML 报错。

- [ ] **Step 8: Commit**

```bash
git add quickshell/bar/PopupState.qml
git commit -m "feat(bar): PopupState 加 exit / window 悬浮窗条目"
```

---

## Task 2: RebootData 单例

**Files:**
- Create: `quickshell/bar/RebootData.qml`

- [ ] **Step 1: 创建 `quickshell/bar/RebootData.qml`**

```qml
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Reboot-pending detector. On Arch, a pacman kernel upgrade removes the
// running kernel's /usr/lib/modules/<ver> directory — the canonical "needs
// reboot" signal. Polled every 5 minutes. Consumed by ExitCard.
Singleton {
    id: root

    property bool   pending:         false
    property string runningKernel:   ""
    property string installedKernel: ""

    function refresh() { if (!proc.running) proc.running = true }

    Process {
        id: proc
        // Prints 3 lines: running kernel / modules-dir-exists (1|0) / installed.
        command: ["bash", "-c",
            "r=$(uname -r); "
            + "[ -d \"/usr/lib/modules/$r\" ] && e=1 || e=0; "
            + "i=$(pacman -Q linux 2>/dev/null | awk '{print $2}'); "
            + "printf '%s\\n%s\\n%s\\n' \"$r\" \"$e\" \"$i\""]
        stdout: StdioCollector {
            id: out
            waitForEnd: true
            onStreamFinished: {
                const parts = out.text.trim().split("\n")
                if (parts.length < 2) return
                root.runningKernel   = parts[0].trim()
                root.pending         = parts[1].trim() === "0"
                root.installedKernel = parts.length > 2 ? parts[2].trim() : ""
            }
        }
    }

    Timer {
        interval: 5 * 60 * 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }
    Component.onCompleted: root.refresh()
}
```

- [ ] **Step 2: 验证**

Run: `qs log 2>&1 | tail -20`
Expected: 无新 QML 报错(RebootData 暂无消费方,Task 3 接入)。

- [ ] **Step 3: Commit**

```bash
git add quickshell/bar/RebootData.qml
git commit -m "feat(bar): 新增 RebootData 单例 — 内核重启检测"
```

---

## Task 3: ExitCard 电源菜单卡片

**Files:**
- Create: `quickshell/bar/ExitCard.qml`

- [ ] **Step 1: 创建 `quickshell/bar/ExitCard.qml`**

```qml
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "."

// Power menu popup — boot info line (+ a reboot-pending notice when due),
// then a row of 5 action buttons. Lock / suspend fire on a single click;
// logout / reboot / poweroff require a confirm click first (the button turns
// red and reads 确认… for 3s).
Item {
    id: card
    implicitWidth: 340
    implicitHeight: col.implicitHeight + 28

    // id of the dangerous action awaiting its confirm click ("" = none).
    property string pendingConfirm: ""
    Timer {
        id: confirmTimer
        interval: 3000
        onTriggered: card.pendingConfirm = ""
    }

    // uptime text, refreshed each time the card is shown.
    property string uptimeText: ""
    Process {
        id: uptimeProc
        command: ["bash", "-c", "uptime -p | sed 's/^up //'"]
        stdout: StdioCollector {
            id: upOut
            waitForEnd: true
            onStreamFinished: card.uptimeText = upOut.text.trim()
        }
    }
    onVisibleChanged: if (visible) uptimeProc.running = true
    Component.onCompleted: uptimeProc.running = true

    Process { id: actionProc }
    function run(cmd) {
        actionProc.command = ["bash", "-c", cmd]
        actionProc.running = true
    }

    // Lock / suspend run immediately; dangerous actions need a confirm click.
    function trigger(actId, cmd, dangerous) {
        if (!dangerous) { card.pendingConfirm = ""; run(cmd); return }
        if (card.pendingConfirm === actId) {
            card.pendingConfirm = ""
            confirmTimer.stop()
            run(cmd)
        } else {
            card.pendingConfirm = actId
            confirmTimer.restart()
        }
    }

    readonly property var actions: [
        { actId: "lock",     glyph: "\uf023", label: "锁屏", cmd: "hyprlock",              danger: false },
        { actId: "suspend",  glyph: "\uf186", label: "挂起", cmd: "systemctl suspend",     danger: false },
        { actId: "logout",   glyph: "\uf2f5", label: "注销", cmd: "hyprctl dispatch exit", danger: true  },
        { actId: "reboot",   glyph: "\uf021", label: "重启", cmd: "systemctl reboot",      danger: true  },
        { actId: "poweroff", glyph: "\uf011", label: "关机", cmd: "systemctl poweroff",    danger: true  }
    ]

    ColumnLayout {
        id: col
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
        spacing: 8

        // ---- boot info ----
        Text {
            Layout.fillWidth: true
            text:           "已开机 " + (card.uptimeText || "…")
                            + " · " + (RebootData.runningKernel || "")
            color:          Theme.fgSurfaceVariant
            font.family:    Theme.uiFont
            font.pixelSize: 11
            elide:          Text.ElideRight
        }

        // ---- reboot-pending notice (read-only) ----
        Rectangle {
            Layout.fillWidth: true
            visible:        RebootData.pending
            implicitHeight: noticeText.implicitHeight + 12
            radius:         8
            color:          Qt.rgba(Theme.error.r, Theme.error.g, Theme.error.b, 0.16)
            Text {
                id: noticeText
                anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter
                          leftMargin: 9; rightMargin: 9 }
                text:           "\uf071  内核已更新 · 运行 " + RebootData.runningKernel
                                + " · 已装 " + RebootData.installedKernel + " · 建议重启"
                color:          Theme.error
                font.family:    Theme.uiFont
                font.pixelSize: 10
                wrapMode:       Text.Wrap
            }
        }

        // ---- action buttons ----
        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: 2
            spacing: 7
            Repeater {
                model: card.actions
                delegate: Rectangle {
                    id: btn
                    required property var modelData
                    readonly property bool confirming: card.pendingConfirm === modelData.actId
                    Layout.fillWidth:       true
                    Layout.preferredHeight: 54
                    radius: 9
                    color:  confirming           ? Theme.error
                          : btnMA.containsMouse  ? Theme.surfaceContainerHigh
                          :                        Theme.surfaceContainer

                    Column {
                        anchors.centerIn: parent
                        spacing: 4
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text:           btn.modelData.glyph
                            font.family:    Theme.glyphFont
                            font.styleName: Theme.glyphStyle
                            font.pixelSize: 16
                            color:          btn.confirming        ? Theme.fgPrimaryContainer
                                          : btn.modelData.danger  ? Theme.error
                                          :                         Theme.fgSurfaceVariant
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text:           btn.confirming ? "确认?" : btn.modelData.label
                            font.family:    Theme.uiFont
                            font.pixelSize: 9
                            color:          btn.confirming ? Theme.fgPrimaryContainer
                                                           : Theme.fgSurfaceVariant
                        }
                    }
                    MouseArea {
                        id: btnMA
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape:  Qt.PointingHandCursor
                        onClicked:    card.trigger(btn.modelData.actId, btn.modelData.cmd, btn.modelData.danger)
                    }
                }
            }
        }
    }
}
```

注意:`\uXXXX` 是 Font Awesome 7 Free Solid 字形转义(`f023`锁/`f186`月/`f2f5`登出/`f021`旋转/`f011`电源/`f071`警告)。中文字符原样保留。验证时若某图标显示成方框,说明该 FA7 码位不对,换一个相近码位。

- [ ] **Step 2: 验证**

Run: `qs log 2>&1 | tail -20`
Expected: 无新 QML 报错(ExitCard 未挂载,Task 5 接入)。

- [ ] **Step 3: Commit**

```bash
git add quickshell/bar/ExitCard.qml
git commit -m "feat(bar): 新增 ExitCard 电源菜单卡片(开机信息+5动作+二次确认)"
```

---

## Task 4: WindowCard 窗口信息 + 切换器卡片

**Files:**
- Create: `quickshell/bar/WindowCard.qml`

- [ ] **Step 1: 创建 `quickshell/bar/WindowCard.qml`**

```qml
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell.Hyprland
import "."

// Window popup — top: the focused window's full title + app / workspace /
// PID. Below: a scrollable list of every open window; the focused one is
// highlighted; clicking a row focuses that window.
Item {
    id: card
    implicitWidth: 340
    implicitHeight: col.implicitHeight + 28

    readonly property int  maxListHeight: 300
    readonly property var  active: Hyprland.activeToplevel

    function wsName(tl) {
        return (tl && tl.workspace) ? tl.workspace.name : "—"
    }
    function classOf(tl) {
        if (!tl) return ""
        const o = tl.lastIpcObject
        return (o && o["class"]) ? o["class"] : ""
    }
    function pidOf(tl) {
        if (!tl) return ""
        const o = tl.lastIpcObject
        return (o && o.pid) ? ("" + o.pid) : "—"
    }

    ColumnLayout {
        id: col
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
        spacing: 5

        // ---- current window ----
        Text {
            text:               "当前窗口"
            color:              Theme.fgSurfaceVariant
            font.family:        Theme.uiFont
            font.pixelSize:     10
            font.letterSpacing: 1
        }
        Text {
            Layout.fillWidth: true
            text:             card.active ? (card.active.title || "—") : "无活动窗口"
            color:            Theme.fgSurface
            font.family:      Theme.uiFont
            font.pixelSize:   13
            font.bold:        true
            wrapMode:         Text.Wrap
            maximumLineCount: 3
            elide:            Text.ElideRight
        }
        Text {
            Layout.fillWidth: true
            visible:        card.active !== null
            text:           "应用  " + card.classOf(card.active)
                            + "      工作区  " + card.wsName(card.active)
                            + "      PID  " + card.pidOf(card.active)
            color:          Theme.fgSurfaceVariant
            font.family:    Theme.uiFont
            font.pixelSize: 10
            elide:          Text.ElideRight
        }

        // ---- all windows ----
        Text {
            Layout.topMargin:   6
            text:               "所有窗口 · " + Hyprland.toplevels.values.length
            color:              Theme.fgSurfaceVariant
            font.family:        Theme.uiFont
            font.pixelSize:     10
            font.letterSpacing: 1
        }
        ListView {
            id: list
            Layout.fillWidth:       true
            Layout.preferredHeight: Math.min(contentHeight, card.maxListHeight)
            clip:           true
            model:          Hyprland.toplevels
            spacing:        2
            boundsBehavior: Flickable.StopAtBounds
            interactive:    contentHeight > card.maxListHeight

            ScrollBar.vertical: ScrollBar {
                policy: list.interactive ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff
            }

            delegate: Rectangle {
                id: row
                required property var modelData
                width:  ListView.view.width
                height: 32
                radius: 6
                color:  modelData.activated      ? Theme.primaryContainer
                      : rowMA.containsMouse      ? Theme.surfaceContainerHigh
                      :                            "transparent"

                RowLayout {
                    anchors { fill: parent; leftMargin: 6; rightMargin: 8 }
                    spacing: 8

                    // first-letter block
                    Rectangle {
                        Layout.preferredWidth:  18
                        Layout.preferredHeight: 18
                        radius: 5
                        color:  Theme.surfaceContainerHigh
                        Text {
                            anchors.centerIn: parent
                            text:  (card.classOf(row.modelData) || row.modelData.title || "?")
                                       .charAt(0).toUpperCase()
                            color: Theme.fgSurface
                            font.family:    Theme.uiFont
                            font.pixelSize: 9
                            font.bold:      true
                        }
                    }
                    Text {
                        Layout.fillWidth: true
                        text:           row.modelData.title || card.classOf(row.modelData) || "—"
                        color:          row.modelData.activated ? Theme.fgPrimaryContainer
                                                                : Theme.fgSurface
                        font.family:    Theme.uiFont
                        font.pixelSize: 11
                        elide:          Text.ElideRight
                    }
                    Text {
                        text:           card.wsName(row.modelData)
                        color:          Theme.outline
                        font.family:    Theme.uiFont
                        font.pixelSize: 10
                    }
                }
                MouseArea {
                    id: rowMA
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape:  Qt.PointingHandCursor
                    onClicked:    Hyprland.dispatch("focuswindow address:" + row.modelData.address)
                }
            }
        }
    }
}
```

注意:中文字符原样保留;`class` 在 JS 里是保留字,故用 `o["class"]` 取值。

- [ ] **Step 2: 验证**

Run: `qs log 2>&1 | tail -20`
Expected: 无新 QML 报错(WindowCard 未挂载,Task 5 接入)。

- [ ] **Step 3: Commit**

```bash
git add quickshell/bar/WindowCard.qml
git commit -m "feat(bar): 新增 WindowCard 窗口信息+切换器卡片"
```

---

## Task 5: shell.qml 挂载 ExitCard + WindowCard

**Files:**
- Modify: `quickshell/bar/shell.qml`

- [ ] **Step 1: 加 4 条 Binding**

在 `shell.qml` 中,`Binding { target: PopupState; property: "notificationCardH"; ... }` 这行后面加:

```qml
        Binding { target: PopupState; property: "exitCardW";       value: exitCard.implicitWidth        }
        Binding { target: PopupState; property: "exitCardH";       value: exitCard.implicitHeight       }
        Binding { target: PopupState; property: "windowCardW";     value: windowCard.implicitWidth      }
        Binding { target: PopupState; property: "windowCardH";     value: windowCard.implicitHeight     }
```

- [ ] **Step 2: 在 blob 卡片栈加 ExitCard 和 WindowCard**

在 `NotificationCard { id: notificationCard ... }` 块之后、blob 的 `MouseArea` 之前,加:

```qml
            ExitCard {
                id: exitCard
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top:              parent.top
                anchors.topMargin:
                    popupSurface.pad
                    - (implicitHeight + 5 + popupSurface.pad) * (1 - blob.openness)
                opacity:                  PopupState.currentPopup === "exit" ? 1 : 0
                visible:                  opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: 450; easing.bezierCurve: [0.38, 1.21, 0.22, 1, 1, 1] } }
            }

            WindowCard {
                id: windowCard
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top:              parent.top
                anchors.topMargin:
                    popupSurface.pad
                    - (implicitHeight + 5 + popupSurface.pad) * (1 - blob.openness)
                opacity:                  PopupState.currentPopup === "window" ? 1 : 0
                visible:                  opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: 450; easing.bezierCurve: [0.38, 1.21, 0.22, 1, 1, 1] } }
            }
```

- [ ] **Step 3: 验证**

Run: `qs log 2>&1 | tail -20`
Expected: 无新 QML 报错。

- [ ] **Step 4: Commit**

```bash
git add quickshell/bar/shell.qml
git commit -m "feat(bar): shell.qml 挂载 ExitCard + WindowCard"
```

---

## Task 6: 重写 Exit pill

**Files:**
- Modify: `quickshell/bar/modules/Exit.qml`(整体重写)

- [ ] **Step 1: 用以下内容整体覆盖 `quickshell/bar/modules/Exit.qml`**

```qml
import QtQuick
import Quickshell.Io
import ".."

// Exit / power pill — hover opens the ExitCard power menu. Right-click is a
// quick hyprlock shortcut; left-click has no action (everything is in the
// popup). wlogout is no longer used.
Rectangle {
    id: root
    readonly property bool active: PopupState.exitOpen

    radius:  Theme.radius
    color:   active ? Theme.primary : Theme.surfaceContainerHigh
    implicitWidth:  icon.implicitWidth + 2 * Theme.pad
    implicitHeight: Theme.pillHeight
    Behavior on color { ColorAnimation { duration: 200; easing.type: Easing.OutQuad } }

    Text {
        id: icon
        anchors.centerIn: parent
        text:           "\uf011"   // fa-power-off
        font.family:    Theme.glyphFont
        font.styleName: Theme.glyphStyle
        font.pixelSize: Theme.textSize
        color:          root.active ? Theme.fgPrimaryContainer : Theme.fgSurfaceVariant
    }

    Process { id: hyprlockProc; command: ["bash", "-c", "hyprlock &"] }

    MouseArea {
        anchors.fill:    parent
        hoverEnabled:    true
        cursorShape:     Qt.PointingHandCursor
        acceptedButtons: Qt.RightButton           // left-click: no action
        onEntered:       PopupState.openExit()
        onExited:        PopupState.closeExit()
        onClicked:       hyprlockProc.running = true   // right-click → lock
    }

    function reportAnchor() { PopupState.exitAnchorX = mapToItem(null, width / 2, 0).x }
    onXChanged:            reportAnchor()
    onWidthChanged:        reportAnchor()
    Component.onCompleted: reportAnchor()
}
```

- [ ] **Step 2: 验证**

Run: `qs log 2>&1 | tail -20`
Expected: 无报错。bar 上关机键显示电源图标(非方框)。悬停 → 弹出电源菜单。

- [ ] **Step 3: Commit**

```bash
git add quickshell/bar/modules/Exit.qml
git commit -m "feat(bar): Exit pill 改为悬浮弹出电源菜单"
```

---

## Task 7: ActiveWindow pill 加悬浮

**Files:**
- Modify: `quickshell/bar/modules/ActiveWindow.qml`

- [ ] **Step 1: 加悬浮交互**

`ActiveWindow.qml` 当前根是一个 `Rectangle { id: root; color: "transparent" ... }`,内含一个 `Text { id: label ... }`。做两处改动。

(a) 把 `color: "transparent"` 改为弹窗打开时有淡背景:

```qml
    color: PopupState.windowOpen ? Theme.surfaceContainerHigh : "transparent"
    radius: Theme.radius
    Behavior on color { ColorAnimation { duration: 200; easing.type: Easing.OutQuad } }
```

(b) 在文件末尾、根 `Rectangle` 的闭合 `}` 之前,加悬浮 MouseArea 与锚点上报:

```qml
    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        cursorShape:  Qt.PointingHandCursor
        acceptedButtons: Qt.NoButton
        onEntered: PopupState.openWindow()
        onExited:  PopupState.closeWindow()
    }

    function reportAnchor() { PopupState.windowAnchorX = mapToItem(null, width / 2, 0).x }
    onXChanged:            reportAnchor()
    onWidthChanged:        reportAnchor()
    Component.onCompleted: reportAnchor()
```

其余内容(`tl` / `titleText` / `visible` / `implicitWidth` / `label`)保持不变。

- [ ] **Step 2: 验证**

Run: `qs log 2>&1 | tail -20`
Expected: 无报错。悬停应用标题 → 弹出窗口卡片;顶部显示当前窗口完整标题/应用/工作区/PID;下方列出所有窗口;点击某行该窗口被聚焦;当前窗口高亮。

- [ ] **Step 3: Commit**

```bash
git add quickshell/bar/modules/ActiveWindow.qml
git commit -m "feat(bar): ActiveWindow pill 加悬浮弹出窗口信息卡"
```

---

## Task 8: 移除独立 Reboot pill

**Files:**
- Delete: `quickshell/bar/modules/Reboot.qml`
- Modify: `quickshell/bar/Bar.qml`

- [ ] **Step 1: 删除 Reboot.qml**

```bash
git rm quickshell/bar/modules/Reboot.qml
```

- [ ] **Step 2: 从 Bar.qml 移除 Reboot**

`Bar.qml` 第 71 行是 `        Reboot {}`(在右侧 RowLayout 内,`Updates {}` 与 `Caffeine {}` 之间)。删除这一整行。

- [ ] **Step 3: 验证**

Run: `qs log 2>&1 | tail -20`
Expected: 无报错(尤其无 `Reboot is not a type` 之类)。bar 上不再有独立的重启小图标。需重启的提示现在只在关机键悬浮窗里。

- [ ] **Step 4: Commit**

```bash
git add quickshell/bar/Bar.qml
git commit -m "chore(bar): 移除独立 Reboot pill — 重启提示并入电源菜单"
```

---

## 完成标准

- 关机键悬停弹出电源菜单:开机时长/主机名内核信息行;5 个动作按钮。
- 锁屏/挂起单击直接执行;关机/重启/注销点一下变"确认?"、3 秒内再点才执行。
- 需重启时电源菜单显示红色只读提示行。
- 应用标题悬停弹出:顶部当前窗口完整标题 + 应用/工作区/PID;下方所有窗口列表,点击聚焦,当前窗口高亮,多则可滚动。
- bar 上不再有独立 Reboot 图标。
- 右键关机键直接锁屏。
