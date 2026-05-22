# 时钟进度条 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 在时钟悬浮窗 ClockCard 底部加一组时间进度条(今日/本周/本月/今年各过去百分之多少)。

**Architecture:** 纯前端,单文件改动。在 `ClockCard.qml` 加 4 个 `readonly property real` 比例值(由已有的 `clock` SystemClock 秒级驱动)和一段 Repeater 渲染的进度条 UI。

**Tech Stack:** Quickshell / QML。无单测框架 —— 运行时验证。

---

## Task 1: ClockCard 加时间进度条

**Files:**
- Modify: `quickshell/bar/ClockCard.qml`

- [ ] **Step 1: 加比例计算属性**

在 `ClockCard.qml` 中,`function dayOfYear() { ... }` 这个函数之后(它在 `ColumnLayout` 之前),加入这些属性和 helper:

```qml
    // ---- time-progress fractions (driven by `clock`, second precision) ----
    function _clamp(v) { return Math.max(0, Math.min(1, v)) }
    readonly property real daySecs:
        clock.date.getHours() * 3600 + clock.date.getMinutes() * 60 + clock.date.getSeconds()
    readonly property real dayFrac: _clamp(daySecs / 86400)
    readonly property real weekFrac: {
        const dow = (clock.date.getDay() + 6) % 7   // Mon=0 … Sun=6
        return _clamp((dow * 86400 + daySecs) / (7 * 86400))
    }
    readonly property real monthFrac: {
        const d = clock.date
        const daysInMonth = new Date(d.getFullYear(), d.getMonth() + 1, 0).getDate()
        return _clamp(((d.getDate() - 1) * 86400 + daySecs) / (daysInMonth * 86400))
    }
    readonly property real yearFrac: {
        const y = clock.date.getFullYear()
        const leap = (y % 4 === 0 && y % 100 !== 0) || (y % 400 === 0)
        return _clamp(((card.dayOfYear() - 1) * 86400 + daySecs) / ((leap ? 366 : 365) * 86400))
    }
```

- [ ] **Step 2: 加进度条 UI**

在 `ColumnLayout { id: col ... }` 内部最末尾 —— 即"detail + uptime"那个 `ColumnLayout` 块的闭合 `}` 之后、`col` 的闭合 `}` 之前 —— 加入:

```qml
        Rectangle {
            Layout.fillWidth: true; height: 1
            color: Theme.outline; opacity: 0.2
        }

        // ---- time progress ----
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 5
            Text {
                text: "时间进度"
                color: Theme.fgSurfaceVariant
                font.family: Theme.uiFont
                font.pixelSize: 10
                font.letterSpacing: 1
            }
            Repeater {
                model: [
                    { label: "今日", frac: card.dayFrac   },
                    { label: "本周", frac: card.weekFrac  },
                    { label: "本月", frac: card.monthFrac },
                    { label: "今年", frac: card.yearFrac  }
                ]
                delegate: RowLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: 8
                    Text {
                        Layout.preferredWidth: 32
                        text:        modelData.label
                        color:       Theme.fgSurface
                        font.family: Theme.uiFont
                        font.pixelSize: 11
                    }
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 6
                        radius: 3
                        color:  Theme.surfaceContainerHigh
                        Rectangle {
                            anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                            width:  parent.width * modelData.frac
                            radius: 3
                            color:  Theme.primary
                        }
                    }
                    Text {
                        Layout.preferredWidth: 44
                        horizontalAlignment: Text.AlignRight
                        text:        (modelData.frac * 100).toFixed(1) + "%"
                        color:       Theme.fgSurfaceVariant
                        font.family: Theme.monoFont
                        font.pixelSize: 10
                    }
                }
            }
        }
```

中文字符(时间进度/今日/本周/本月/今年)原样保留。

- [ ] **Step 3: 验证**

quickshell 热重载。Run: `qs log 2>&1 | tail -20` → 无新 QML 报错。
悬停时钟 pill → 弹窗底部出现"时间进度"四条进度条;百分比合理(今日与时间吻合)。
若 `qs` 未运行则报告。

- [ ] **Step 4: Commit**

```bash
git add quickshell/bar/ClockCard.qml
git commit -m "feat(bar): ClockCard 加时间进度条(今日/本周/本月/今年)"
```

---

## 完成标准

- 时钟悬浮窗底部多出"时间进度"区,4 条进度条带标签与百分比。
- 进度随秒刷新;比例 clamp 在 0–100%。
