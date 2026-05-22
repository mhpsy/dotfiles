# 音频可视化频谱 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax.

**Goal:** 媒体悬浮窗 MediaCard 加一条实时音频频谱(cava FFT,24 竖条)。

**Architecture:** `cava` 以 raw ascii 模式输出条值,`SpectrumData` 单例用 `Process` + `SplitParser` 逐行读取并归一化;`MediaCard` 用 Repeater 渲染竖条。cava 仅在媒体卡打开时运行。

**Tech Stack:** Quickshell 0.3.0 / QML;`cava`;`Quickshell.Io` 的 `Process`/`SplitParser`。无单测框架 —— 运行时验证。

---

## 文件结构

- `quickshell/bar/cava.conf` — 新建:cava raw 输出配置。
- `quickshell/bar/SpectrumData.qml` — 新建:cava 进程封装 + 条值解析单例。
- `quickshell/bar/MediaCard.qml` — 改:加频谱可视化段。

---

## Task 1: cava.conf + SpectrumData 单例

**Files:**
- Create: `quickshell/bar/cava.conf`
- Create: `quickshell/bar/SpectrumData.qml`

- [ ] **Step 1: 创建 `quickshell/bar/cava.conf`**

```
# cava config for the quickshell bar audio spectrum.
# raw ascii output → one line per frame, 24 ';'-separated values 0..1000.
[general]
framerate = 60
bars = 24

[output]
method = raw
raw_target = /dev/stdout
data_format = ascii
ascii_max_range = 1000
channels = mono

[smoothing]
noise_reduction = 0.4
```

- [ ] **Step 2: 创建 `quickshell/bar/SpectrumData.qml`**

```qml
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "."

// Audio spectrum source. Runs `cava` (raw ascii output) only while the media
// popup is open — no point doing FFT when nothing displays it. Each cava
// frame is one line of 24 ';'-separated integers 0..1000; exposed as `bars`,
// 24 floats in [0,1].
Singleton {
    id: root

    readonly property int barCount: 24
    property var bars: []

    function _zero() {
        const z = []
        for (let i = 0; i < root.barCount; i++) z.push(0)
        root.bars = z
    }
    Component.onCompleted: root._zero()

    Process {
        id: proc
        command: ["cava", "-p", Quickshell.env("HOME") + "/.config/quickshell/bar/cava.conf"]
        running: PopupState.mediaOpen
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: (line) => {
                const parts = ("" + line).split(";")
                const vals = []
                for (let i = 0; i < root.barCount; i++) {
                    const v = parseFloat(parts[i])
                    vals.push(isNaN(v) ? 0 : Math.max(0, Math.min(1, v / 1000)))
                }
                root.bars = vals
            }
        }
    }

    // Reset to flat when cava stops, so the next open starts from zero.
    Connections {
        target: proc
        function onRunningChanged() { if (!proc.running) root._zero() }
    }
}
```

- [ ] **Step 3: 验证** — `qs log 2>&1 | tail -20` 无新 QML 报错(SpectrumData 暂无消费方)。若 qs 未运行则报告。

- [ ] **Step 4: Commit**

```bash
git add quickshell/bar/cava.conf quickshell/bar/SpectrumData.qml
git commit -m "feat(bar): 新增 cava.conf + SpectrumData 单例 — 音频频谱数据源"
```

---

## Task 2: MediaCard 加频谱可视化

**Files:**
- Modify: `quickshell/bar/MediaCard.qml`

- [ ] **Step 1: 插入频谱段**

在 `MediaCard.qml` 里,控制按钮那个 `RowLayout`(`// ---- controls ----`)的闭合 `}` 之后、歌词那个 `// ---- lyrics ----` 的 `Item` 之前,插入:

```qml
        // ---- spectrum ----
        Item {
            Layout.fillWidth: true
            implicitHeight: 36
            Row {
                anchors.centerIn: parent
                spacing: 3
                Repeater {
                    model: SpectrumData.bars
                    delegate: Item {
                        required property var modelData
                        width:  7
                        height: 36
                        Rectangle {
                            anchors.bottom: parent.bottom
                            width:  parent.width
                            height: Math.max(2, modelData * 34)
                            radius: 2
                            color:  Theme.primary
                            Behavior on height { NumberAnimation { duration: 80 } }
                        }
                    }
                }
            }
        }
```

中文注释 / 现有内容不动。

- [ ] **Step 2: 验证 — 集成测试** — `qs log 2>&1 | tail -20` 无报错。放音乐 → 悬停 Media pill → 控制行下方出现 24 条频谱随音乐跳动;关闭媒体卡后 `pgrep cava` 应无输出(cava 已停)。若 qs / 图形会话不可达,如实报告,代码须正确并提交。

- [ ] **Step 3: Commit**

```bash
git add quickshell/bar/MediaCard.qml
git commit -m "feat(bar): MediaCard 加音频频谱可视化"
```

---

## 完成标准

- 媒体卡控制行与歌词之间有 24 条音频频谱,随音乐实时跳动。
- cava 仅在媒体卡打开时运行,关闭即停。
