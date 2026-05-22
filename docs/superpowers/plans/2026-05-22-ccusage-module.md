# AI 用量模块(ccusage) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax.

**Goal:** bar 新增一个 AI 用量模块:pill 显示今日花费 + 今日 token;悬停弹出悬浮窗(本周花费折线 + 今日/本周/本月花费 + 今日按模型拆分)。数据来自 `ccusage`。

**Architecture:** `UsageData` 单例用 `Process` 跑 `bash -lc 'ccusage daily --json'` 并解析;`Usage` pill 与 `UsageCard` 悬浮卡消费它,沿用 bar 的 `pill + Card + Data 单例 + PopupState` 模式。折线用 `Canvas` 画。

**Tech Stack:** Quickshell 0.3.0 / Qt 6.11 / QML;`ccusage`(已全局安装)。无单测框架 —— 运行时验证。FA 字形用 `\uXXXX` 转义。

---

## 文件结构

- `quickshell/bar/UsageData.qml` — 新建:ccusage 轮询 + 解析单例。
- `quickshell/bar/PopupState.qml` — 改:加 `usage` 条目。
- `quickshell/bar/UsageCard.qml` — 新建:用量悬浮卡(含本周折线 Canvas)。
- `quickshell/bar/shell.qml` — 改:挂载 UsageCard。
- `quickshell/bar/modules/Usage.qml` — 新建:用量 pill。
- `quickshell/bar/Bar.qml` — 改:右侧加 Usage pill。

任务顺序:UsageData(1)→ PopupState(2)→ UsageCard(3)→ shell 挂载(4)→ Usage pill(5)→ Bar(6)。

---

## Task 1: UsageData 单例

**Files:**
- Create: `quickshell/bar/UsageData.qml`

- [ ] **Step 1: 创建 `quickshell/bar/UsageData.qml`**

```qml
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// AI usage from `ccusage`. Polls `ccusage daily --json` (covering ~31 days),
// derives today / this-week / this-month cost, a 7-day weekly cost series,
// and today's per-model cost breakdown. `ccusage daily` emits one row per
// date (agent "all" aggregate), so summing rows never double-counts.
Singleton {
    id: root

    property real todayCost:   0
    property real todayTokens: 0
    property real weekCost:    0
    property real monthCost:   0
    property var  weekSeries:  []   // [{ label, date, cost, isToday }] Mon..Sun
    property var  models:      []   // [{ name, cost }] today, desc

    // human-readable token count: 1234 -> "1.2K", 3.5e8 -> "350.0M"
    function abbrev(n) {
        n = n || 0
        if (n < 1000)       return "" + Math.round(n)
        if (n < 1000000)    return (n / 1000).toFixed(1) + "K"
        if (n < 1000000000) return (n / 1000000).toFixed(1) + "M"
        return (n / 1000000000).toFixed(1) + "B"
    }

    function _ymd(d) {
        return d.getFullYear() + "-"
             + ("0" + (d.getMonth() + 1)).slice(-2) + "-"
             + ("0" + d.getDate()).slice(-2)
    }

    function refresh() { if (!proc.running) proc.running = true }

    Process {
        id: proc
        // -lc: a login shell so mise puts `ccusage` on PATH.
        command: ["bash", "-lc", root._cmd()]
        stdout: StdioCollector {
            id: out
            waitForEnd: true
            onStreamFinished: root._parse(out.text)
        }
    }

    function _cmd() {
        const since = new Date(Date.now() - 31 * 86400000)
        const s = "" + since.getFullYear()
                + ("0" + (since.getMonth() + 1)).slice(-2)
                + ("0" + since.getDate()).slice(-2)
        return "ccusage daily --json --offline -s " + s
    }

    function _parse(text) {
        let j
        try { j = JSON.parse(text) } catch (e) { return }
        if (!j || !Array.isArray(j.daily)) return

        // date -> { cost, tokens, models: { name -> cost } }
        const byDate = ({})
        for (let i = 0; i < j.daily.length; i++) {
            const e = j.daily[i]
            const d = e.period
            if (!d) continue
            if (!byDate[d]) byDate[d] = { cost: 0, tokens: 0, models: ({}) }
            byDate[d].cost   += e.totalCost   || 0
            byDate[d].tokens += e.totalTokens || 0
            if (Array.isArray(e.modelBreakdowns)) {
                for (let k = 0; k < e.modelBreakdowns.length; k++) {
                    const m = e.modelBreakdowns[k]
                    const nm = m.modelName || "?"
                    byDate[d].models[nm] = (byDate[d].models[nm] || 0) + (m.cost || 0)
                }
            }
        }

        const now = new Date()
        const today = root._ymd(now)
        const td = byDate[today] || { cost: 0, tokens: 0, models: ({}) }
        root.todayCost   = td.cost
        root.todayTokens = td.tokens

        // Monday 00:00 of this week, and the 1st of this month
        const monday = new Date(now)
        monday.setHours(0, 0, 0, 0)
        monday.setDate(monday.getDate() - ((now.getDay() + 6) % 7))
        const month1 = new Date(now.getFullYear(), now.getMonth(), 1)

        let wc = 0, mc = 0
        for (const d in byDate) {
            const dt = new Date(d + "T00:00:00")
            if (dt >= monday) wc += byDate[d].cost
            if (dt >= month1) mc += byDate[d].cost
        }
        root.weekCost  = wc
        root.monthCost = mc

        const labels = ["一", "二", "三", "四", "五", "六", "日"]
        const series = []
        for (let i = 0; i < 7; i++) {
            const dd = new Date(monday)
            dd.setDate(monday.getDate() + i)
            const key = root._ymd(dd)
            series.push({
                label:   labels[i],
                date:    key,
                cost:    byDate[key] ? byDate[key].cost : 0,
                isToday: key === today
            })
        }
        root.weekSeries = series

        const arr = []
        for (const nm in td.models) arr.push({ name: nm, cost: td.models[nm] })
        arr.sort((a, b) => b.cost - a.cost)
        root.models = arr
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

- [ ] **Step 2: 验证** — `qs log 2>&1 | tail -20` 无新 QML 报错。`ccusage daily --json --offline -s <31天前>` 能在登录 shell 跑通(`bash -lc 'ccusage daily --json --offline -s '$(date -d '31 days ago' +%Y%m%d)' | head -c 80'` 应输出 JSON 开头)。若 qs 未运行则报告。

- [ ] **Step 3: Commit**

```bash
git add quickshell/bar/UsageData.qml
git commit -m "feat(bar): 新增 UsageData 单例 — ccusage 用量轮询解析"
```

---

## Task 2: PopupState 加 usage 条目

**Files:**
- Modify: `quickshell/bar/PopupState.qml`

- [ ] **Step 1: 加条目** — 与现有 `media` 条目完全对称。

在 `property real mediaAnchorX:` 后加:
```qml
    property real usageAnchorX:        0
```
在 `property real mediaCardW:` 后加:
```qml
    property real usageCardW:          0
```
在 `property real mediaCardH:` 后加:
```qml
    property real usageCardH:          0
```
在 `readonly property bool mediaOpen:` 那行后加:
```qml
    readonly property bool usageOpen:  currentPopup === "usage"
```
在 `function openMedia() { ... }` 后加:
```qml
    function openUsage() { _open("usage", () => root.usageAnchorX, () => root.usageCardW, () => root.usageCardH) }
```
在 `function closeMedia() { close() }` 后加:
```qml
    function closeUsage() { close() }
```

- [ ] **Step 2: 验证** — `qs log 2>&1 | tail -20` 无报错。

- [ ] **Step 3: Commit**

```bash
git add quickshell/bar/PopupState.qml
git commit -m "feat(bar): PopupState 加 usage 悬浮窗条目"
```

---

## Task 3: UsageCard 悬浮卡

**Files:**
- Create: `quickshell/bar/UsageCard.qml`

- [ ] **Step 1: 创建 `quickshell/bar/UsageCard.qml`**

```qml
import QtQuick
import QtQuick.Layouts
import "."

// AI usage popup — today's cost (large), a weekly daily-cost line chart, the
// today / this-week / this-month cost rows, and today's per-model breakdown.
Item {
    id: card
    implicitWidth: 320
    implicitHeight: col.implicitHeight + 28

    ColumnLayout {
        id: col
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
        spacing: 10

        // ---- today headline ----
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            Text {
                text:           "今日 AI 用量"
                color:          Theme.fgSurfaceVariant
                font.family:    Theme.uiFont
                font.pixelSize: 10
                font.letterSpacing: 1
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Text {
                    text:           "$" + UsageData.todayCost.toFixed(2)
                    color:          Theme.fgSurface
                    font.family:    Theme.monoFont
                    font.pixelSize: 30
                    font.bold:      true
                }
                Text {
                    Layout.alignment: Qt.AlignBottom
                    Layout.bottomMargin: 4
                    text:           UsageData.abbrev(UsageData.todayTokens) + " tokens"
                    color:          Theme.fgSurfaceVariant
                    font.family:    Theme.uiFont
                    font.pixelSize: 11
                }
            }
        }

        // ---- weekly cost line chart ----
        Text {
            text: "本周每日花费"
            color: Theme.fgSurfaceVariant
            font.family: Theme.uiFont
            font.pixelSize: 10
            font.letterSpacing: 1
        }
        Canvas {
            id: chart
            Layout.fillWidth: true
            implicitHeight: 64
            readonly property var series: UsageData.weekSeries
            onSeriesChanged: requestPaint()
            onWidthChanged:  requestPaint()
            Component.onCompleted: requestPaint()
            onPaint: {
                const ctx = getContext("2d")
                ctx.reset()
                const s = chart.series || []
                const n = s.length
                if (n === 0) return
                const padX = 6, padTop = 6, padBot = 6
                const w = chart.width - 2 * padX
                const h = chart.height - padTop - padBot
                let max = 0
                for (let i = 0; i < n; i++) if (s[i].cost > max) max = s[i].cost
                if (max <= 0) max = 1
                const pts = []
                for (let i = 0; i < n; i++) {
                    const x = padX + (n === 1 ? w / 2 : w * i / (n - 1))
                    const y = padTop + h - h * (s[i].cost / max)
                    pts.push({ x: x, y: y })
                }
                // area fill
                ctx.beginPath()
                ctx.moveTo(pts[0].x, padTop + h)
                for (let i = 0; i < n; i++) ctx.lineTo(pts[i].x, pts[i].y)
                ctx.lineTo(pts[n - 1].x, padTop + h)
                ctx.closePath()
                ctx.fillStyle = Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.15)
                ctx.fill()
                // line
                ctx.beginPath()
                ctx.moveTo(pts[0].x, pts[0].y)
                for (let i = 0; i < n; i++) ctx.lineTo(pts[i].x, pts[i].y)
                ctx.strokeStyle = Theme.primary
                ctx.lineWidth = 2
                ctx.lineJoin = "round"
                ctx.stroke()
                // dots — today's is larger
                for (let i = 0; i < n; i++) {
                    ctx.beginPath()
                    ctx.arc(pts[i].x, pts[i].y, s[i].isToday ? 4 : 2.5, 0, 2 * Math.PI)
                    ctx.fillStyle = Theme.primary
                    ctx.fill()
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            Repeater {
                model: UsageData.weekSeries
                delegate: Text {
                    required property var modelData
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text:           modelData.label
                    color:          modelData.isToday ? Theme.primary : Theme.fgSurfaceVariant
                    font.family:    Theme.uiFont
                    font.pixelSize: 9
                    font.bold:      modelData.isToday
                }
            }
        }

        Rectangle { Layout.fillWidth: true; height: 1; color: Theme.outline; opacity: 0.2 }

        // ---- today / week / month ----
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 3
            Repeater {
                model: [
                    { k: "今日", v: UsageData.todayCost },
                    { k: "本周", v: UsageData.weekCost  },
                    { k: "本月", v: UsageData.monthCost }
                ]
                delegate: RowLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    Text {
                        Layout.fillWidth: true
                        text:           modelData.k
                        color:          Theme.fgSurface
                        font.family:    Theme.uiFont
                        font.pixelSize: 12
                    }
                    Text {
                        text:           "$" + modelData.v.toFixed(2)
                        color:          Theme.fgSurfaceVariant
                        font.family:    Theme.monoFont
                        font.pixelSize: 12
                    }
                }
            }
        }

        Rectangle { Layout.fillWidth: true; height: 1; color: Theme.outline; opacity: 0.2 }

        // ---- today's per-model breakdown ----
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4
            Text {
                text: "今日按模型"
                color: Theme.fgSurfaceVariant
                font.family: Theme.uiFont
                font.pixelSize: 10
                font.letterSpacing: 1
            }
            Text {
                visible:        UsageData.models.length === 0
                text:           "今日暂无用量"
                color:          Theme.fgSurfaceVariant
                font.family:    Theme.uiFont
                font.pixelSize: 11
                font.italic:    true
            }
            Repeater {
                model: UsageData.models.slice(0, 5)
                delegate: RowLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: 8
                    Text {
                        text:           modelData.name
                        color:          Theme.fgSurface
                        font.family:    Theme.uiFont
                        font.pixelSize: 11
                        elide:          Text.ElideRight
                        Layout.preferredWidth: 150
                    }
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 5
                        radius: 2.5
                        color:  Theme.surfaceContainerHigh
                        Rectangle {
                            anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                            width:  parent.width * (UsageData.models.length > 0
                                      && UsageData.models[0].cost > 0
                                      ? modelData.cost / UsageData.models[0].cost : 0)
                            radius: 2.5
                            color:  Theme.primary
                        }
                    }
                    Text {
                        text:           "$" + modelData.cost.toFixed(2)
                        color:          Theme.fgSurfaceVariant
                        font.family:    Theme.monoFont
                        font.pixelSize: 10
                        Layout.preferredWidth: 52
                        horizontalAlignment: Text.AlignRight
                    }
                }
            }
        }
    }
}
```

中文字符原样保留;无 PUA 字形。

- [ ] **Step 2: 验证** — `qs log 2>&1 | tail -20` 无新 QML 报错(UsageCard 未挂载,Task 4 接)。

- [ ] **Step 3: Commit**

```bash
git add quickshell/bar/UsageCard.qml
git commit -m "feat(bar): 新增 UsageCard — 今日用量/本周折线/月度/模型拆分"
```

---

## Task 4: shell.qml 挂载 UsageCard

**Files:**
- Modify: `quickshell/bar/shell.qml`

- [ ] **Step 1: 加 Binding** — 在 `Binding { ... "mediaCardH" ... }` 那行后加:

```qml
        Binding { target: PopupState; property: "usageCardW";      value: usageCard.implicitWidth       }
        Binding { target: PopupState; property: "usageCardH";      value: usageCard.implicitHeight      }
```

- [ ] **Step 2: 加卡片** — 在 blob 卡片栈里 `MediaCard { id: mediaCard ... }` 块之后、blob 的 `MouseArea` 之前加:

```qml
            UsageCard {
                id: usageCard
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top:              parent.top
                anchors.topMargin:
                    popupSurface.pad
                    - (implicitHeight + 5 + popupSurface.pad) * (1 - blob.openness)
                opacity:                  PopupState.currentPopup === "usage" ? 1 : 0
                visible:                  opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: 450; easing.bezierCurve: [0.38, 1.21, 0.22, 1, 1, 1] } }
            }
```

- [ ] **Step 3: 验证** — `qs log 2>&1 | tail -20` 无报错。

- [ ] **Step 4: Commit**

```bash
git add quickshell/bar/shell.qml
git commit -m "feat(bar): shell.qml 挂载 UsageCard"
```

---

## Task 5: Usage pill

**Files:**
- Create: `quickshell/bar/modules/Usage.qml`

- [ ] **Step 1: 创建 `quickshell/bar/modules/Usage.qml`**

```qml
import QtQuick
import QtQuick.Layouts
import ".."

// AI usage pill — robot glyph + today's cost + today's token total.
// Always visible. Hover opens the UsageCard popup; no click action.
Rectangle {
    id: root
    readonly property bool active: PopupState.usageOpen

    radius:  Theme.radius
    color:   active ? Theme.primary : Theme.surfaceContainerHigh
    implicitWidth:  row.implicitWidth + 2 * Theme.pad
    implicitHeight: Theme.pillHeight
    Behavior on color { ColorAnimation { duration: 200; easing.type: Easing.OutQuad } }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 6
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text:           "\uf544"
            font.family:    Theme.glyphFont
            font.styleName: Theme.glyphStyle
            font.pixelSize: Theme.glyphSize
            color:          root.active ? Theme.fgPrimaryContainer : Theme.fgSurfaceVariant
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text:           "$" + UsageData.todayCost.toFixed(2)
                            + " · " + UsageData.abbrev(UsageData.todayTokens)
            color:          root.active ? Theme.fgPrimaryContainer : Theme.fgSurface
            font.family:    Theme.uiFont
            font.pixelSize: Theme.textSize
        }
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        cursorShape:  Qt.PointingHandCursor
        acceptedButtons: Qt.NoButton
        onEntered: PopupState.openUsage()
        onExited:  PopupState.closeUsage()
    }

    function reportAnchor() { PopupState.usageAnchorX = mapToItem(null, width / 2, 0).x }
    onXChanged:            reportAnchor()
    onWidthChanged:        reportAnchor()
    Component.onCompleted: reportAnchor()
}
```

`\uf544` 是 FA 机器人字形,按字面 ASCII 写入(写完 `grep -c uf544 quickshell/bar/modules/Usage.qml` 应为 1)。

- [ ] **Step 2: 验证** — `qs log 2>&1 | tail -20` 无报错(pill 未挂进 Bar.qml,Task 6 接)。

- [ ] **Step 3: Commit**

```bash
git add quickshell/bar/modules/Usage.qml
git commit -m "feat(bar): 新增 Usage pill — 今日 AI 花费 + token"
```

---

## Task 6: Bar.qml 挂 Usage pill

**Files:**
- Modify: `quickshell/bar/Bar.qml`

- [ ] **Step 1: 加 Usage pill**

`Bar.qml` 右侧 RowLayout(`// ---- RIGHT:` 注释下)里有一行 `SystemMonitor {}`。在那一行**之后**加一行:

```qml
        Usage {}
```

- [ ] **Step 2: 验证 — 集成测试** — `qs log 2>&1 | tail -20` 无报错。bar 右侧出现 Usage pill,显示 `$今日花费 · token缩写`;悬停 → 弹窗显示今日大号金额、本周折线(7 点、今天点大)、今日/本周/本月、模型拆分。数字与 `ccusage daily` 一致。若 qs / 图形会话不可达,如实报告。

- [ ] **Step 3: Commit**

```bash
git add quickshell/bar/Bar.qml
git commit -m "feat(bar): Bar 挂载 Usage pill"
```

---

## 完成标准

- bar 右侧有 AI 用量 pill:今日花费 + 今日 token 缩写。
- 悬停弹窗:今日大号金额、本周每日花费折线(今天点高亮)、今日/本周/本月花费、今日按模型拆分。
- ccusage 不可用时 pill 显示 `$0.00 · 0`,不报错。
