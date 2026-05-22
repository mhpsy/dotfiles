# 媒体控制 + 可视化歌词 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** bar 新增"正在播放"pill,悬停弹出媒体悬浮窗(封面/元数据/进度条/播放控制 + 随播放滚动的同步歌词)。

**Architecture:** 沿用 `pill + Card + Data 单例 + PopupState` 模式。`MediaData` 包 Quickshell `Mpris` 服务并插值出平滑 position;`LyricsData` 用 curl 查 lrclib.net 并解析 LRC;`MediaCard` 渲染。

**Tech Stack:** Quickshell 0.3.0 / Qt 6.11 / QML;`Mpris` 服务;`curl` 查 lrclib.net。无单测框架 —— 运行时验证。FA 字形用 `\uXXXX` 转义。

---

## 文件结构

- `quickshell/bar/MediaData.qml` — 新建:活动 MPRIS 播放器封装 + 插值 position。
- `quickshell/bar/LyricsData.qml` — 新建:lrclib 歌词查询 + LRC 解析。
- `quickshell/bar/PopupState.qml` — 改:加 `media` 条目。
- `quickshell/bar/MediaCard.qml` — 新建:媒体悬浮卡片。
- `quickshell/bar/shell.qml` — 改:挂载 MediaCard。
- `quickshell/bar/modules/Media.qml` — 新建:正在播放 pill。
- `quickshell/bar/Bar.qml` — 改:加 Media pill。

任务顺序:MediaData(1)→ LyricsData(2,依赖 1)→ PopupState(3)→ MediaCard(4,依赖 1/2/3)→ shell 挂载(5)→ Media pill(6)→ Bar(7)。

---

## Task 1: MediaData 单例

**Files:**
- Create: `quickshell/bar/MediaData.qml`

- [ ] **Step 1: 创建 `quickshell/bar/MediaData.qml`**

```qml
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Mpris

// Active MPRIS player wrapper. Picks the most relevant player (a playing one,
// else the first available) and exposes a stable interface. `position` is
// interpolated locally so the seek bar and lyric sync stay smooth even when
// the player reports position changes rarely.
Singleton {
    id: root

    readonly property var player: {
        const ps = Mpris.players ? Mpris.players.values : []
        if (!ps || ps.length === 0) return null
        for (let i = 0; i < ps.length; i++)
            if (ps[i].playbackState === MprisPlaybackState.Playing) return ps[i]
        return ps[0]
    }

    readonly property bool   hasPlayer: player !== null
    readonly property bool   playing:   player ? player.playbackState === MprisPlaybackState.Playing : false
    readonly property string title:     player ? (player.trackTitle  || "") : ""
    readonly property string artist:    player ? (player.trackArtist || "") : ""
    readonly property string album:     player ? (player.trackAlbum  || "") : ""
    readonly property string artUrl:    player ? (player.trackArtUrl || "") : ""
    readonly property real   length:    player ? player.length : 0

    // --- interpolated position ---
    property real _basePos:   0    // player.position captured at last sync
    property real _baseTime:  0    // Date.now() ms at last sync
    property int  _tick:      0    // bumped by the timer so `position` re-evaluates
    property int  _driftCount: 0

    readonly property real position: {
        root._tick                                   // dependency
        if (!root.player) return 0
        let p = root._basePos
        if (root.playing) p += (Date.now() - root._baseTime) / 1000
        const len = root.length > 0 ? root.length : p
        return Math.max(0, Math.min(p, len))
    }

    function _resync() {
        root._basePos  = root.player ? root.player.position : 0
        root._baseTime = Date.now()
    }

    onPlayerChanged: root._resync()

    Connections {
        target: root.player
        ignoreUnknownSignals: true
        function onPlaybackStateChanged() { root._resync() }
        function onTrackTitleChanged()    { root._resync() }
        function onPositionChanged()      { root._resync() }
    }

    Timer {
        interval: 250
        running:  root.playing
        repeat:   true
        onTriggered: {
            root._tick++
            if (++root._driftCount >= 16) { root._driftCount = 0; root._resync() }
        }
    }

    function next()     { if (root.player && root.player.canGoNext)     root.player.next() }
    function previous() { if (root.player && root.player.canGoPrevious) root.player.previous() }
    function toggle()   { if (root.player && root.player.canControl)    root.player.togglePlaying() }
    function seek(sec) {
        if (!root.player) return
        root.player.position = Math.max(0, Math.min(sec, root.length))
        root._resync()
    }
}
```

- [ ] **Step 2: 验证** — `qs log 2>&1 | tail -20` 无新 QML 报错(MediaData 暂无消费方)。若 qs 未运行则报告。

- [ ] **Step 3: Commit**

```bash
git add quickshell/bar/MediaData.qml
git commit -m "feat(bar): 新增 MediaData 单例 — MPRIS 播放器封装 + 插值 position"
```

---

## Task 2: LyricsData 单例

**Files:**
- Create: `quickshell/bar/LyricsData.qml`

- [ ] **Step 1: 创建 `quickshell/bar/LyricsData.qml`**

```qml
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "."

// Synced lyrics for the current MediaData track, fetched from lrclib.net via
// curl. Parses LRC into timestamped lines; consumers map a playback position
// to a line index via indexAt().
Singleton {
    id: root

    property var    lines:  []     // [{ t: seconds, text: string }, ...] sorted by t
    property string status: ""     // "" | "loading" | "ok" | "none" | "error"

    Timer {
        id: debounce
        interval: 800
        onTriggered: root._fetch()
    }

    Connections {
        target: MediaData
        function onTitleChanged()  { root._schedule() }
        function onArtistChanged() { root._schedule() }
    }

    function _schedule() {
        if (!MediaData.hasPlayer || MediaData.title === "") {
            root.lines = []; root.status = ""; debounce.stop(); return
        }
        root.status = "loading"
        debounce.restart()
    }

    // single-quote a shell argument safely
    function _q(s) { return "'" + ("" + s).replace(/'/g, "'\\''") + "'" }

    function _fetch() {
        if (!MediaData.hasPlayer || MediaData.title === "") return
        const dur = MediaData.length > 0 ? Math.round(MediaData.length) : 0
        let cmd = "curl -sG --max-time 8 https://lrclib.net/api/get"
            + " --data-urlencode " + root._q("track_name=" + MediaData.title)
            + " --data-urlencode " + root._q("artist_name=" + MediaData.artist)
        if (dur > 0) cmd += " --data-urlencode " + root._q("duration=" + dur)
        fetchProc.running = false
        fetchProc.command = ["bash", "-c", cmd]
        fetchProc.running = true
    }

    Process {
        id: fetchProc
        stdout: StdioCollector {
            id: out
            waitForEnd: true
            onStreamFinished: root._parse(out.text)
        }
    }

    function _parse(text) {
        let synced = ""
        try {
            const j = JSON.parse(text)
            if (j && j.statusCode && j.statusCode >= 400) {
                root.lines = []; root.status = "error"; return
            }
            synced = (j && j.syncedLyrics) ? j.syncedLyrics : ""
        } catch (e) {
            root.lines = []; root.status = "error"; return
        }
        if (synced === "") { root.lines = []; root.status = "none"; return }

        const parsed = []
        const rx = /\[(\d+):(\d+(?:\.\d+)?)\]/g
        for (const raw of synced.split("\n")) {
            const stamps = []
            let m
            rx.lastIndex = 0
            while ((m = rx.exec(raw)) !== null)
                stamps.push(parseInt(m[1]) * 60 + parseFloat(m[2]))
            if (stamps.length === 0) continue
            const txt = raw.replace(rx, "").trim()
            for (const t of stamps) parsed.push({ t: t, text: txt })
        }
        parsed.sort((a, b) => a.t - b.t)
        root.lines  = parsed
        root.status = parsed.length > 0 ? "ok" : "none"
    }

    // index of the last line whose timestamp <= pos; -1 if none
    function indexAt(pos) {
        const ls = root.lines
        let lo = -1
        for (let i = 0; i < ls.length; i++) {
            if (ls[i].t <= pos) lo = i
            else break
        }
        return lo
    }
}
```

- [ ] **Step 2: 验证** — `qs log 2>&1 | tail -20` 无新 QML 报错。若 qs 未运行则报告。

- [ ] **Step 3: Commit**

```bash
git add quickshell/bar/LyricsData.qml
git commit -m "feat(bar): 新增 LyricsData 单例 — lrclib 歌词查询 + LRC 解析"
```

---

## Task 3: PopupState 加 media 条目

**Files:**
- Modify: `quickshell/bar/PopupState.qml`

- [ ] **Step 1: 加条目** — 与现有 popup 完全对称。

在 `property real windowAnchorX:` 这行后加:
```qml
    property real mediaAnchorX:        0
```
在 `property real windowCardW:` 后加:
```qml
    property real mediaCardW:          0
```
在 `property real windowCardH:` 后加:
```qml
    property real mediaCardH:          0
```
在 `readonly property bool windowOpen:` 那行后加:
```qml
    readonly property bool mediaOpen:  currentPopup === "media"
```
在 `function openWindow() { ... }` 后加:
```qml
    function openMedia() { _open("media", () => root.mediaAnchorX, () => root.mediaCardW, () => root.mediaCardH) }
```
在 `function closeWindow() { close() }` 后加:
```qml
    function closeMedia() { close() }
```

- [ ] **Step 2: 验证** — `qs log 2>&1 | tail -20` 无报错。

- [ ] **Step 3: Commit**

```bash
git add quickshell/bar/PopupState.qml
git commit -m "feat(bar): PopupState 加 media 悬浮窗条目"
```

---

## Task 4: MediaCard 悬浮卡片

**Files:**
- Create: `quickshell/bar/MediaCard.qml`

- [ ] **Step 1: 创建 `quickshell/bar/MediaCard.qml`**

```qml
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "."

// Media popup — album art + metadata, a clickable progress bar, prev/play-
// pause/next controls, and an auto-scrolling synced-lyrics view.
Item {
    id: card
    implicitWidth: 360
    implicitHeight: col.implicitHeight + 28

    readonly property int lyricIndex: LyricsData.indexAt(MediaData.position)

    function fmtTime(sec) {
        if (!sec || sec < 0 || !isFinite(sec)) return "0:00"
        const s = Math.floor(sec)
        return Math.floor(s / 60) + ":" + ("0" + (s % 60)).slice(-2)
    }

    ColumnLayout {
        id: col
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
        spacing: 11

        // ---- header: album art + metadata ----
        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            Rectangle {
                Layout.preferredWidth:  64
                Layout.preferredHeight: 64
                radius: 10
                color:  Theme.surfaceContainerHigh
                clip:   true
                Text {
                    anchors.centerIn: parent
                    visible: art.status !== Image.Ready
                    text:           "\uf001"
                    font.family:    Theme.glyphFont
                    font.styleName: Theme.glyphStyle
                    font.pixelSize: 22
                    color:          Theme.fgSurfaceVariant
                }
                Image {
                    id: art
                    anchors.fill: parent
                    source:   MediaData.artUrl
                    visible:  status === Image.Ready
                    fillMode: Image.PreserveAspectCrop
                    sourceSize.width:  64
                    sourceSize.height: 64
                    asynchronous: true
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 2
                Text {
                    Layout.fillWidth: true
                    text:             MediaData.title || "未在播放"
                    color:            Theme.fgSurface
                    font.family:      Theme.uiFont
                    font.pixelSize:   14
                    font.bold:        true
                    wrapMode:         Text.Wrap
                    maximumLineCount: 2
                    elide:            Text.ElideRight
                }
                Text {
                    Layout.fillWidth: true
                    visible:        text !== ""
                    text:           MediaData.artist
                    color:          Theme.fgSurfaceVariant
                    font.family:    Theme.uiFont
                    font.pixelSize: 11
                    elide:          Text.ElideRight
                }
                Text {
                    Layout.fillWidth: true
                    visible:        text !== ""
                    text:           MediaData.album
                    color:          Theme.outline
                    font.family:    Theme.uiFont
                    font.pixelSize: 10
                    elide:          Text.ElideRight
                }
            }
        }

        // ---- progress bar ----
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 3
            Rectangle {
                id: track
                Layout.fillWidth: true
                implicitHeight: 6
                radius: 3
                color:  Theme.surfaceContainerHigh
                Rectangle {
                    anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                    width:  parent.width * (MediaData.length > 0
                              ? Math.min(1, MediaData.position / MediaData.length) : 0)
                    radius: 3
                    color:  Theme.primary
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape:  Qt.PointingHandCursor
                    onClicked: (e) => {
                        if (MediaData.length > 0)
                            MediaData.seek(e.x / width * MediaData.length)
                    }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                Text {
                    text:        card.fmtTime(MediaData.position)
                    color:       Theme.fgSurfaceVariant
                    font.family: Theme.monoFont
                    font.pixelSize: 9
                }
                Item { Layout.fillWidth: true }
                Text {
                    text:        card.fmtTime(MediaData.length)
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
                    { act: "prev",   glyph: "\uf048" },
                    { act: "toggle", glyph: "" },
                    { act: "next",   glyph: "\uf051" }
                ]
                delegate: Text {
                    id: ctlBtn
                    required property var modelData
                    readonly property bool isToggle: modelData.act === "toggle"
                    text:           isToggle
                                    ? (MediaData.playing ? "\uf04c" : "\uf04b")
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
                            if (ctlBtn.modelData.act === "prev")        MediaData.previous()
                            else if (ctlBtn.modelData.act === "next")   MediaData.next()
                            else                                        MediaData.toggle()
                        }
                    }
                }
            }
        }

        // ---- lyrics ----
        Item {
            Layout.fillWidth: true
            implicitHeight: 150

            // message states
            Text {
                anchors.centerIn: parent
                visible:        LyricsData.status !== "ok"
                text:           LyricsData.status === "loading" ? "歌词加载中…"
                              : LyricsData.status === "none"    ? "无同步歌词"
                              : LyricsData.status === "error"   ? "未找到歌词"
                              :                                   "暂无歌词"
                color:          Theme.fgSurfaceVariant
                font.family:    Theme.uiFont
                font.pixelSize: 11
                font.italic:    true
            }

            // synced lyric lines
            ListView {
                id: lyricView
                anchors.fill: parent
                visible:      LyricsData.status === "ok"
                clip:         true
                interactive:  false
                model:        LyricsData.lines
                spacing:      4
                preferredHighlightBegin: height / 2 - 12
                preferredHighlightEnd:   height / 2 + 12
                highlightRangeMode:      ListView.StrictlyEnforceRange
                currentIndex:            Math.max(0, card.lyricIndex)
                delegate: Text {
                    required property var modelData
                    required property int index
                    width:          lyricView.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode:       Text.Wrap
                    text:           modelData.text || "♪"
                    color:          index === card.lyricIndex ? Theme.primary
                                                              : Theme.fgSurfaceVariant
                    opacity:        index === card.lyricIndex ? 1.0 : 0.5
                    font.family:    Theme.uiFont
                    font.pixelSize: index === card.lyricIndex ? 13 : 11
                    font.bold:      index === card.lyricIndex
                    Behavior on opacity { NumberAnimation { duration: 200 } }
                }
            }
        }
    }
}
```

注意:`\uXXXX` 是 FA 字形转义,按字面 ASCII 写入。中文字符(未在播放/歌词加载中/无同步歌词/未找到歌词/暂无歌词)原样保留。`""` 占位中括号里是音乐音符 `\uf001`(占位封面图标)与播放/暂停 —— 全部用 `\uXXXX` 写。

- [ ] **Step 2: 验证** — `qs log 2>&1 | tail -20` 无新 QML 报错(MediaCard 未挂载)。若 qs 未运行则报告。

- [ ] **Step 3: Commit**

```bash
git add quickshell/bar/MediaCard.qml
git commit -m "feat(bar): 新增 MediaCard 媒体悬浮卡片(封面/控制/进度/歌词)"
```

---

## Task 5: shell.qml 挂载 MediaCard

**Files:**
- Modify: `quickshell/bar/shell.qml`

- [ ] **Step 1: 加 Binding** — 在 `Binding { ... "windowCardH" ... }` 那行后加:

```qml
        Binding { target: PopupState; property: "mediaCardW";      value: mediaCard.implicitWidth       }
        Binding { target: PopupState; property: "mediaCardH";      value: mediaCard.implicitHeight      }
```

- [ ] **Step 2: 加卡片** — 在 blob 卡片栈里 `WindowCard { id: windowCard ... }` 块之后、blob 的 `MouseArea` 之前加:

```qml
            MediaCard {
                id: mediaCard
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top:              parent.top
                anchors.topMargin:
                    popupSurface.pad
                    - (implicitHeight + 5 + popupSurface.pad) * (1 - blob.openness)
                opacity:                  PopupState.currentPopup === "media" ? 1 : 0
                visible:                  opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: 450; easing.bezierCurve: [0.38, 1.21, 0.22, 1, 1, 1] } }
            }
```

- [ ] **Step 3: 验证** — `qs log 2>&1 | tail -20` 无报错。

- [ ] **Step 4: Commit**

```bash
git add quickshell/bar/shell.qml
git commit -m "feat(bar): shell.qml 挂载 MediaCard"
```

---

## Task 6: Media pill

**Files:**
- Create: `quickshell/bar/modules/Media.qml`

- [ ] **Step 1: 创建 `quickshell/bar/modules/Media.qml`**

```qml
import QtQuick
import QtQuick.Layouts
import ".."

// Now-playing pill — music glyph + track title. Hidden when no MPRIS player.
// Hover opens the MediaCard popup; left-click toggles play/pause.
Rectangle {
    id: root
    readonly property bool active: PopupState.mediaOpen

    visible: MediaData.hasPlayer
    radius:  Theme.radius
    color:   active ? Theme.primary : Theme.surfaceContainerHigh
    implicitWidth:  visible ? row.implicitWidth + 2 * Theme.pad : 0
    implicitHeight: Theme.pillHeight
    Behavior on color { ColorAnimation { duration: 200; easing.type: Easing.OutQuad } }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 6
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text:           "\uf001"
            font.family:    Theme.glyphFont
            font.styleName: Theme.glyphStyle
            font.pixelSize: Theme.glyphSize
            opacity:        MediaData.playing ? 1.0 : 0.55
            color:          root.active ? Theme.fgPrimaryContainer : Theme.fgSurfaceVariant
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text:           MediaData.title
            color:          root.active ? Theme.fgPrimaryContainer : Theme.fgSurface
            font.family:    Theme.uiFont
            font.pixelSize: Theme.textSize
            elide:          Text.ElideRight
            // cap pill width — long titles truncate
            width:          Math.min(implicitWidth, 220)
        }
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        cursorShape:  Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton
        onEntered: PopupState.openMedia()
        onExited:  PopupState.closeMedia()
        onClicked: MediaData.toggle()
    }

    function reportAnchor() { PopupState.mediaAnchorX = mapToItem(null, width / 2, 0).x }
    onXChanged:            reportAnchor()
    onWidthChanged:        reportAnchor()
    Component.onCompleted: reportAnchor()
}
```

- [ ] **Step 2: 验证** — `qs log 2>&1 | tail -20` 无报错(pill 未挂进 Bar.qml,Task 7 接)。

- [ ] **Step 3: Commit**

```bash
git add quickshell/bar/modules/Media.qml
git commit -m "feat(bar): 新增 Media pill — 正在播放,悬停弹出媒体卡"
```

---

## Task 7: Bar.qml 挂 Media pill

**Files:**
- Modify: `quickshell/bar/Bar.qml`

- [ ] **Step 1: 加 Media pill**

`Bar.qml` 左侧 RowLayout(`// ---- LEFT:` 注释下)里有一行 `ActiveWindow { Layout.maximumWidth: 360 }`。在那一行**之前**加一行:

```qml
        Media {}
```

(即 `Quotes {}` 与 `ActiveWindow { ... }` 之间;若顺序略有不同,放在左侧组里、`ActiveWindow` 之前即可。)

- [ ] **Step 2: 验证 — 完整集成测试**

`qs log 2>&1 | tail -20` 无报错。
- 启动一个 MPRIS 播放器放歌(如 `playerctl` 兼容的任意播放器、浏览器视频等),确认 bar 出现 Media pill 显示标题;hover → 弹出媒体卡。
- 卡片:封面/标题/艺人/专辑;进度条随播放前进;点进度条跳转;上一首/播放暂停/下一首有效。
- 歌词:有同步歌词的歌确认歌词滚动 + 当前行高亮;无歌词的确认显示提示文字不卡死。
- 关闭所有播放器,确认 Media pill 隐藏。
若 qs / 图形会话不可达无法实测,如实报告 —— 但代码须正确并提交。

- [ ] **Step 3: Commit**

```bash
git add quickshell/bar/Bar.qml
git commit -m "feat(bar): Bar 挂载 Media pill"
```

---

## 完成标准

- bar 有正在播放 pill(无播放器时隐藏);悬停弹出媒体卡。
- 媒体卡:封面、标题/艺人/专辑、可点击进度条、上一首/播放暂停/下一首。
- 歌词随播放滚动、当前行高亮;无歌词/加载中/出错有对应提示。
