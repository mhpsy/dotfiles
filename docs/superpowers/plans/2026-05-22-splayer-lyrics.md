# SPlayer 歌词改造 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax.

**Goal:** 把媒体功能从 MPRIS/lrclib 换成对接 SPlayer WebSocket;bar 上直接显示当前歌词(小封面 + 逐字 KTV 高亮),悬浮窗显示大封面/详情/控制/频谱/滚动歌词。

**Architecture:** 新 `SPlayerData` 单例用 QML `QtWebSockets` 连 `ws://localhost:25885`,镜像 SPlayer 播放状态与歌词(lrcData / 逐字 yrcData)。新 `KtvLine` 共享组件渲染单行歌词的卡拉 OK 逐字填充。`Media` pill 与 `MediaCard` 重写消费它们。删除旧 `MediaData`/`LyricsData`。

**Tech Stack:** Quickshell 0.3.0 / Qt 6.11 / QML;`QtWebSockets`。无单测框架 —— 运行时验证。FA 字形用 `\uXXXX` 转义。

---

## 文件结构

- `quickshell/bar/SPlayerData.qml` — 新建:SPlayer WebSocket 客户端单例。
- `quickshell/bar/KtvLine.qml` — 新建:逐字歌词行渲染组件(pill 与卡片共用)。
- `quickshell/bar/modules/Media.qml` — 重写:bar 歌词条 pill。
- `quickshell/bar/MediaCard.qml` — 重写:媒体悬浮卡。
- `quickshell/bar/MediaData.qml` / `LyricsData.qml` — 删除。
- 不变:`SpectrumData.qml`、`PopupState.qml`、`shell.qml`、`Bar.qml`。

任务顺序:SPlayerData(1)→ KtvLine(2)→ Media 重写(3)→ MediaCard 重写(4)→ 删除旧文件(5,须在 3/4 之后,此时已无引用)。

---

## Task 1: SPlayerData 单例

**Files:**
- Create: `quickshell/bar/SPlayerData.qml`

- [ ] **Step 1: 创建 `quickshell/bar/SPlayerData.qml`**

```qml
pragma Singleton
import QtQuick
import QtWebSockets
import Quickshell

// SPlayer integration via its WebSocket API (ws://localhost:25885). Mirrors
// SPlayer's now-playing state — song info, cover, interpolated position, and
// lyrics (lrcData line lyrics + yrcData word-by-word KTV lyrics). Replaces the
// old MPRIS/lrclib media stack.
//
// SPlayer unit quirk: `song-info` reports duration/currentTime in SECONDS;
// the `progress-change` / `song-change` broadcasts use MILLISECONDS. We
// normalise everything to ms internally.
Singleton {
    id: root

    readonly property bool connected: ws.status === WebSocket.Open
    property bool   playing:    false
    property string songName:   ""
    property string artists:    ""
    property string album:      ""
    property string cover:      ""
    property real   durationMs: 0
    property var    lrcData:    []
    property var    yrcData:    []

    readonly property bool hasPlayer: connected && songName !== ""
    readonly property var  lines:     yrcData.length > 0 ? yrcData : lrcData
    readonly property bool isKtv:     yrcData.length > 0

    // --- interpolated position (ms) ---
    property real _baseMs:   0
    property real _baseTime: 0
    property int  _tick:     0
    readonly property real positionMs: {
        root._tick                                  // dependency
        let p = root._baseMs
        if (root.playing) p += Date.now() - root._baseTime
        if (p < 0) p = 0
        return (root.durationMs > 0) ? Math.min(p, root.durationMs) : p
    }
    function _syncPos(ms) { root._baseMs = ms; root._baseTime = Date.now() }

    Timer {
        interval: 33
        running:  root.playing && root.connected
        repeat:   true
        onTriggered: root._tick++
    }

    // index of the last lyric line whose startTime <= ms; -1 if none
    function lineIndexAt(ms) {
        const ls = root.lines
        let lo = -1
        for (let i = 0; i < ls.length; i++) {
            if (ls[i] && ls[i].startTime <= ms) lo = i
            else break
        }
        return lo
    }

    function _send(obj) {
        if (ws.status === WebSocket.Open) ws.sendTextMessage(JSON.stringify(obj))
    }
    function toggle()   { root._send({ type: "control", data: { command: "toggle" } }) }
    function next()     { root._send({ type: "control", data: { command: "next"   } }) }
    function previous() { root._send({ type: "control", data: { command: "prev"   } }) }

    // song-info: duration/currentTime are in SECONDS
    function _applySongInfo(d) {
        root.songName = d.name || ""
        root.artists  = d.artists || ""
        root.album    = d.album || ""
        root.cover    = d.cover || ""
        if (typeof d.duration === "number")    root.durationMs = d.duration * 1000
        if (Array.isArray(d.lrcData))          root.lrcData = d.lrcData
        if (Array.isArray(d.yrcData))          root.yrcData = d.yrcData
        if (typeof d.currentTime === "number") root._syncPos(d.currentTime * 1000)
        if (d.playStatus)                      root.playing = d.playStatus === "play"
    }

    function _onMessage(msg) {
        if (msg === "PONG") return
        let m
        try { m = JSON.parse(msg) } catch (e) { return }
        if (!m || !m.type) return
        const d = m.data || {}
        switch (m.type) {
        case "welcome":         root._send({ type: "get-song-info" }); break
        case "song-info":       root._applySongInfo(d); break
        case "song-change":     root._send({ type: "get-song-info" }); break
        case "progress-change":
            if (typeof d.currentTime === "number") root._syncPos(d.currentTime)
            if (typeof d.duration === "number" && d.duration > 0) root.durationMs = d.duration
            break
        case "status-change":   root.playing = !!d.status; break
        case "lyric-change":
            if (Array.isArray(d.lrcData)) root.lrcData = d.lrcData
            if (Array.isArray(d.yrcData)) root.yrcData = d.yrcData
            break
        }
    }

    function _reset() {
        root.playing  = false
        root.songName = ""
    }

    WebSocket {
        id: ws
        url:    "ws://localhost:25885"
        active: true
        onStatusChanged: {
            if (status === WebSocket.Open) {
                root._send({ type: "get-song-info" })
            } else if (status === WebSocket.Closed || status === WebSocket.Error) {
                root._reset()
                reconnect.restart()
            }
        }
        onTextMessageReceived: (msg) => root._onMessage(msg)
    }

    // SPlayer may be closed or its WebSocket disabled — retry every 3s.
    Timer {
        id: reconnect
        interval: 3000
        onTriggered: { ws.active = false; ws.active = true }
    }

    // heartbeat
    Timer {
        interval: 20000
        running:  root.connected
        repeat:   true
        onTriggered: ws.sendTextMessage("PING")
    }
}
```

- [ ] **Step 2: 验证** — `qs log 2>&1 | tail -20` 无新 QML 报错(SPlayerData 暂无消费方;若报 `QtWebSockets` 模块缺失则记录为 BLOCKED)。若 qs 未运行则报告。

- [ ] **Step 3: Commit**

```bash
git add quickshell/bar/SPlayerData.qml
git commit -m "feat(bar): 新增 SPlayerData 单例 — SPlayer WebSocket 客户端"
```

---

## Task 2: KtvLine 逐字歌词行组件

**Files:**
- Create: `quickshell/bar/KtvLine.qml`

- [ ] **Step 1: 创建 `quickshell/bar/KtvLine.qml`**

```qml
import QtQuick
import "."

// Renders one lyric line. When `ktv` is true and the line carries per-word
// timing, paints a karaoke fill (sung portion bright, unsung dim) that tracks
// `posMs`. When `ktv` is false (plain line lyrics), the whole line shows the
// lit colour. `line` is a SPlayer LyricLine: { words:[{startTime,endTime,
// word}], startTime, endTime }.
Item {
    id: ktvLine

    property var    line: null
    property real   posMs: 0
    property bool   ktv: false
    property int    fontPx: 12
    property string fontFamily: Theme.uiFont
    property color  baseColor: Theme.fgSurfaceVariant
    property color  litColor:  Theme.primary
    property bool   bold: false

    readonly property var _words: (line && line.words) ? line.words : []

    implicitWidth:  baseRow.implicitWidth
    implicitHeight: baseRow.implicitHeight

    // pixel x of the karaoke front within the row
    readonly property real _fillX: {
        if (!ktvLine.line) return 0
        if (!ktvLine.ktv)  return baseRow.width        // plain line: fully lit
        const n = ktvLine._words.length
        if (n === 0) return 0
        const p = ktvLine.posMs
        if (p >= ktvLine.line.endTime) return baseRow.width
        let fx = 0
        for (let i = 0; i < n; i++) {
            const it = wordRep.itemAt(i)
            if (!it) break
            const w = ktvLine._words[i]
            if (p >= w.endTime)   { fx = it.x + it.width; continue }
            if (p <  w.startTime) { break }
            const span = w.endTime - w.startTime
            const frac = span > 0 ? (p - w.startTime) / span : 1
            fx = it.x + it.width * Math.max(0, Math.min(1, frac))
            break
        }
        return fx
    }

    Row {
        id: baseRow
        Repeater {
            id: wordRep
            model: ktvLine._words
            delegate: Text {
                required property var modelData
                text:           modelData.word
                color:          ktvLine.baseColor
                font.family:    ktvLine.fontFamily
                font.pixelSize: ktvLine.fontPx
                font.bold:      ktvLine.bold
            }
        }
    }

    Item {
        clip:   true
        height: baseRow.height
        width:  ktvLine._fillX
        Row {
            Repeater {
                model: ktvLine._words
                delegate: Text {
                    required property var modelData
                    text:           modelData.word
                    color:          ktvLine.litColor
                    font.family:    ktvLine.fontFamily
                    font.pixelSize: ktvLine.fontPx
                    font.bold:      ktvLine.bold
                }
            }
        }
    }
}
```

- [ ] **Step 2: 验证** — `qs log 2>&1 | tail -20` 无新 QML 报错。

- [ ] **Step 3: Commit**

```bash
git add quickshell/bar/KtvLine.qml
git commit -m "feat(bar): 新增 KtvLine 组件 — 逐字 KTV 歌词行渲染"
```

---

## Task 3: 重写 Media pill(bar 歌词条)

**Files:**
- Modify: `quickshell/bar/modules/Media.qml`(整体重写)

- [ ] **Step 1: 用以下内容整体覆盖 `quickshell/bar/modules/Media.qml`**

```qml
import QtQuick
import ".."

// Bar lyrics ticker — small album cover + the current lyric line (word-by-word
// KTV when SPlayer provides yrcData). No background. Hidden when SPlayer is
// not connected. Hover opens the MediaCard popup; left-click toggles playback.
Rectangle {
    id: root
    readonly property bool active:  PopupState.mediaOpen
    readonly property int  curLine: SPlayerData.lineIndexAt(SPlayerData.positionMs)

    visible: SPlayerData.hasPlayer
    radius:  Theme.radius
    color:   active ? Theme.surfaceContainerHigh : "transparent"
    Behavior on color { ColorAnimation { duration: 200; easing.type: Easing.OutQuad } }
    implicitWidth:  visible ? row.implicitWidth + 2 * Theme.pad : 0
    implicitHeight: Theme.pillHeight

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 7

        // album cover thumbnail
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width:  18
            height: 18
            radius: 5
            color:  Theme.surfaceContainerHigh
            clip:   true
            Image {
                id: coverImg
                anchors.fill: parent
                source:   SPlayerData.cover
                visible:  status === Image.Ready
                fillMode: Image.PreserveAspectCrop
                sourceSize.width:  18
                sourceSize.height: 18
                asynchronous: true
            }
            Text {
                anchors.centerIn: parent
                visible:        coverImg.status !== Image.Ready
                text:           ""
                font.family:    Theme.glyphFont
                font.styleName: Theme.glyphStyle
                font.pixelSize: 9
                color:          Theme.fgSurfaceVariant
            }
        }

        // current lyric line (KTV) — or a music note during instrumental gaps
        Item {
            anchors.verticalCenter: parent.verticalCenter
            width:  Math.min(ktv.implicitWidth, 360)
            height: row.height
            clip:   true
            KtvLine {
                id: ktv
                anchors.verticalCenter: parent.verticalCenter
                visible:    root.curLine >= 0
                line:       root.curLine >= 0 ? SPlayerData.lines[root.curLine] : null
                posMs:      SPlayerData.positionMs
                ktv:        SPlayerData.isKtv
                fontPx:     Theme.textSize
                baseColor:  Theme.fgSurfaceVariant
                litColor:   root.active ? Theme.fgPrimaryContainer : Theme.fgSurface
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible:        root.curLine < 0
                text:           "♪"
                color:          Theme.fgSurfaceVariant
                font.family:    Theme.uiFont
                font.pixelSize: Theme.textSize
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        cursorShape:  Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton
        onEntered: PopupState.openMedia()
        onExited:  PopupState.closeMedia()
        onClicked: SPlayerData.toggle()
    }

    function reportAnchor() { PopupState.mediaAnchorX = mapToItem(null, width / 2, 0).x }
    onXChanged:            reportAnchor()
    onWidthChanged:        reportAnchor()
    Component.onCompleted: reportAnchor()
}
```

注意:`""` 处是 FA 音乐字形,按字面 `\uf001` 写入(`coverImg` 加载失败的占位)。`♪`(U+266A)是普通字符。中文无。

- [ ] **Step 2: 验证** — `qs log 2>&1 | tail -20` 无报错。bar 上(SPlayer 在放歌时)出现无背景的歌词条。

- [ ] **Step 3: Commit**

```bash
git add quickshell/bar/modules/Media.qml
git commit -m "feat(bar): 重写 Media pill — SPlayer 歌词条(小封面+逐字歌词,无背景)"
```

---

## Task 4: 重写 MediaCard 悬浮卡

**Files:**
- Modify: `quickshell/bar/MediaCard.qml`(整体重写)

- [ ] **Step 1: 用以下内容整体覆盖 `quickshell/bar/MediaCard.qml`**

```qml
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "."

// Media popup (SPlayer) — big album art + metadata, a non-interactive
// progress bar, prev/play-pause/next controls, the cava spectrum, and an
// auto-scrolling lyrics view with word-by-word KTV highlight on the current
// line. SPlayer's WebSocket has no seek command, so the progress bar is
// display-only.
Item {
    id: card
    implicitWidth: 360
    implicitHeight: col.implicitHeight + 28

    readonly property int curLine: SPlayerData.lineIndexAt(SPlayerData.positionMs)

    function fmtTime(ms) {
        if (!ms || ms < 0 || !isFinite(ms)) return "0:00"
        const s = Math.floor(ms / 1000)
        return Math.floor(s / 60) + ":" + ("0" + (s % 60)).slice(-2)
    }
    function lineText(ln) {
        if (!ln || !ln.words) return ""
        let t = ""
        for (let i = 0; i < ln.words.length; i++) t += ln.words[i].word
        return t
    }

    ColumnLayout {
        id: col
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
        spacing: 11

        // ---- header: album art + metadata ----
        RowLayout {
            Layout.fillWidth: true
            spacing: 13
            Rectangle {
                Layout.preferredWidth:  78
                Layout.preferredHeight: 78
                radius: 11
                color:  Theme.surfaceContainerHigh
                clip:   true
                Text {
                    anchors.centerIn: parent
                    visible:        bigArt.status !== Image.Ready
                    text:           ""
                    font.family:    Theme.glyphFont
                    font.styleName: Theme.glyphStyle
                    font.pixelSize: 26
                    color:          Theme.fgSurfaceVariant
                }
                Image {
                    id: bigArt
                    anchors.fill: parent
                    source:   SPlayerData.cover
                    visible:  status === Image.Ready
                    fillMode: Image.PreserveAspectCrop
                    sourceSize.width:  78
                    sourceSize.height: 78
                    asynchronous: true
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 3
                Text {
                    Layout.fillWidth: true
                    text:             SPlayerData.songName || "未连接 SPlayer"
                    color:            Theme.fgSurface
                    font.family:      Theme.uiFont
                    font.pixelSize:   15
                    font.bold:        true
                    wrapMode:         Text.Wrap
                    maximumLineCount: 2
                    elide:            Text.ElideRight
                }
                Text {
                    Layout.fillWidth: true
                    visible:        text !== ""
                    text:           SPlayerData.artists
                    color:          Theme.fgSurfaceVariant
                    font.family:    Theme.uiFont
                    font.pixelSize: 11
                    elide:          Text.ElideRight
                }
                Text {
                    Layout.fillWidth: true
                    visible:        text !== ""
                    text:           SPlayerData.album
                    color:          Theme.outline
                    font.family:    Theme.uiFont
                    font.pixelSize: 10
                    elide:          Text.ElideRight
                }
            }
        }

        // ---- progress (display-only) ----
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 3
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 4
                radius: 2
                color:  Theme.surfaceContainerHigh
                Rectangle {
                    anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                    width:  parent.width * (SPlayerData.durationMs > 0
                              ? Math.min(1, SPlayerData.positionMs / SPlayerData.durationMs) : 0)
                    radius: 2
                    color:  Theme.primary
                }
            }
            RowLayout {
                Layout.fillWidth: true
                Text {
                    text:        card.fmtTime(SPlayerData.positionMs)
                    color:       Theme.fgSurfaceVariant
                    font.family: Theme.monoFont
                    font.pixelSize: 9
                }
                Item { Layout.fillWidth: true }
                Text {
                    text:        card.fmtTime(SPlayerData.durationMs)
                    color:       Theme.fgSurfaceVariant
                    font.family: Theme.monoFont
                    font.pixelSize: 9
                }
            }
        }

        // ---- controls ----
        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: 26
            Repeater {
                model: [
                    { act: "prev",   glyph: "" },
                    { act: "toggle", glyph: "" },
                    { act: "next",   glyph: "" }
                ]
                delegate: Text {
                    id: ctlBtn
                    required property var modelData
                    readonly property bool isToggle: modelData.act === "toggle"
                    text:           isToggle
                                    ? (SPlayerData.playing ? "" : "")
                                    : modelData.glyph
                    font.family:    Theme.glyphFont
                    font.styleName: Theme.glyphStyle
                    font.pixelSize: isToggle ? 20 : 15
                    color:          ctlMA.containsMouse ? Theme.primary : Theme.fgSurface
                    MouseArea {
                        id: ctlMA
                        anchors.fill:    parent
                        anchors.margins: -6
                        hoverEnabled:    true
                        cursorShape:     Qt.PointingHandCursor
                        onClicked: {
                            if (ctlBtn.modelData.act === "prev")      SPlayerData.previous()
                            else if (ctlBtn.modelData.act === "next") SPlayerData.next()
                            else                                      SPlayerData.toggle()
                        }
                    }
                }
            }
        }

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
                        required property real v
                        width:  7
                        height: 36
                        Rectangle {
                            anchors.bottom: parent.bottom
                            width:  parent.width
                            height: Math.max(2, v * 34)
                            radius: 2
                            color:  Theme.primary
                            Behavior on height { NumberAnimation { duration: 80 } }
                        }
                    }
                }
            }
        }

        // ---- lyrics ----
        Item {
            Layout.fillWidth: true
            implicitHeight: 150

            Text {
                anchors.centerIn: parent
                visible:        SPlayerData.lines.length === 0
                text:           SPlayerData.hasPlayer ? "暂无歌词" : "未连接 SPlayer"
                color:          Theme.fgSurfaceVariant
                font.family:    Theme.uiFont
                font.pixelSize: 11
                font.italic:    true
            }

            ListView {
                id: lyricView
                anchors.fill: parent
                visible:      SPlayerData.lines.length > 0
                clip:         true
                interactive:  false
                model:        SPlayerData.lines
                spacing:      5
                preferredHighlightBegin: height / 2 - 14
                preferredHighlightEnd:   height / 2 + 14
                highlightRangeMode:      ListView.StrictlyEnforceRange
                currentIndex:            Math.max(0, card.curLine)
                delegate: Item {
                    id: lyricRow
                    required property var modelData
                    required property int index
                    readonly property bool isCur: index === card.curLine
                    width:  lyricView.width
                    implicitHeight: Math.max(plain.implicitHeight, ktvLine.implicitHeight)
                    height: implicitHeight

                    // non-current line: plain dim text
                    Text {
                        id: plain
                        anchors.centerIn: parent
                        visible:             !lyricRow.isCur
                        width:               lyricView.width
                        horizontalAlignment: Text.AlignHCenter
                        text:                card.lineText(lyricRow.modelData)
                        color:               Theme.fgSurfaceVariant
                        opacity:             0.5
                        font.family:         Theme.uiFont
                        font.pixelSize:      11
                        elide:               Text.ElideRight
                    }
                    // current line: KTV-highlighted
                    KtvLine {
                        id: ktvLine
                        anchors.centerIn: parent
                        visible:    lyricRow.isCur
                        line:       lyricRow.modelData
                        posMs:      SPlayerData.positionMs
                        ktv:        SPlayerData.isKtv
                        fontPx:     13
                        bold:       true
                        baseColor:  Theme.fgSurfaceVariant
                        litColor:   Theme.primary
                    }
                }
            }
        }
    }
}
```

注意:`""` 占位是 FA 字形,按字面 `\uXXXX` 写入(`\uf001` 音乐、`\uf048` 上一首、`\uf04b` 播放、`\uf04c` 暂停、`\uf051` 下一首)。控制 Repeater 的 `toggle` 项 `glyph` 留空字符串即可(delegate 用 playing 决定播放/暂停图标)。中文(未连接 SPlayer / 暂无歌词)与 `♪` 原样保留。

- [ ] **Step 2: 验证** — `qs log 2>&1 | tail -20` 无报错(MediaCard 已被 shell.qml 挂载;此刻它引用 SPlayerData/KtvLine/SpectrumData,都已存在)。

- [ ] **Step 3: Commit**

```bash
git add quickshell/bar/MediaCard.qml
git commit -m "feat(bar): 重写 MediaCard — SPlayer 大封面/控制/频谱/滚动 KTV 歌词"
```

---

## Task 5: 删除旧 MediaData / LyricsData

**Files:**
- Delete: `quickshell/bar/MediaData.qml`
- Delete: `quickshell/bar/LyricsData.qml`

- [ ] **Step 1: 确认无引用** — Run: `grep -rn "MediaData\|LyricsData" quickshell/bar/` —— 预期只在(将被删的)这两个文件自身、以及 docs 之外无任何引用。`Media.qml`/`MediaCard.qml` 此时应只引用 `SPlayerData`。若仍有引用则停下报告。

- [ ] **Step 2: 删除**

```bash
git rm quickshell/bar/MediaData.qml quickshell/bar/LyricsData.qml
```

- [ ] **Step 3: 验证** — `qs log 2>&1 | tail -20` 无报错(尤其无 `MediaData is not a type` / 未解析引用)。

- [ ] **Step 4: Commit**

```bash
git add -A quickshell/bar/MediaData.qml quickshell/bar/LyricsData.qml
git commit -m "chore(bar): 删除旧 MediaData/LyricsData — 已由 SPlayerData 替代"
```

---

## 完成标准

- SPlayer(启用 WebSocket)放歌时,bar 出现无背景歌词条:小封面 + 当前歌词;
  逐字歌曲 KTV 推进,逐行歌曲整行高亮,间奏显示音符。
- 悬停弹出媒体卡:大封面 + 歌名/艺人/专辑 + 进度条 + 上一首/播放暂停/下一首
  + 24 条频谱 + 多行滚动歌词(当前行 KTV 高亮居中)。
- SPlayer 未开 / WebSocket 未启用 → 歌词条隐藏,无报错;SPlayer 启动后自动连上。
- 旧 MediaData/LyricsData 已删除,无残留引用。
