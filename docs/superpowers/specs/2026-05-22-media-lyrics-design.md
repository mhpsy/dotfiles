# 媒体控制 + 可视化歌词设计

日期:2026-05-22
范围:`quickshell/bar/`
分支:`feat/qs-media-spectrum-clock`

## 背景

bar 目前没有媒体模块。本设计新增:bar 上一个"正在播放"pill,悬停弹出
媒体悬浮窗 —— 封面、标题/艺人/专辑、上一首/播放暂停/下一首、可点击的
进度条,以及随播放滚动的同步歌词。

数据源:Quickshell `Mpris` 服务(MPRIS DBus);歌词联网查 `lrclib.net`
(免费同步歌词 API,无 key)。沿用现有 `pill + Card + Data 单例 + PopupState`
模式。

## 架构

```
Mpris (Quickshell DBus 服务)
   │  players: UntypedObjectModel<MprisPlayer>
   ▼
MediaData.qml (新单例)
   ├─ player: 选中的 MprisPlayer(优先 isPlaying 的,否则第一个,否则 null)
   ├─ title/artist/album/artUrl/length/playing/hasPlayer
   ├─ position: 插值得到的平滑播放位置(秒)
   └─ next() / previous() / toggle() / seek(sec)
        │                         │
        ▼                         ▼
   LyricsData.qml (新单例)    modules/Media.qml (pill)
   ├─ 监听 MediaData 曲目变化      └─ 音乐图标 + 标题;无 player 时隐藏
   ├─ curl 查 lrclib.net              悬停 → PopupState.openMedia()
   ├─ lines: [{t, text}] 解析自 LRC
   ├─ status: loading|ok|none|error
   └─ indexAt(posSec): 当前行下标
        │
        ▼
   MediaCard.qml (悬浮卡片)
   封面 + 元数据 + 控制按钮 + 进度条 + 歌词区
        │
   PopupState (media 条目) · shell.qml (挂载) · Bar.qml (加 Media pill)
```

## MediaData.qml(新单例)

- `readonly property var player`:从 `Mpris.players.values` 选 —— 优先
  `playbackState === Playing` 的;否则第一个;都没有则 `null`。
- 便捷只读属性(player 为 null 时给空值):`hasPlayer`、`title`、`artist`、
  `album`、`artUrl`、`length`(秒)、`playing`(bool)。
- **平滑 position**:player 的 `position` 不一定连续上报。MediaData 自己
  插值:记录 `_basePos`(上次同步到的秒数)+ `_baseTime`(Date.now());
  `position` = `playing ? _basePos + (now - _baseTime)/1000 : _basePos`,
  并 clamp 到 `[0, length]`。一个 250ms Timer(仅 playing 时跑)bump 一个
  `tick` 让 `position` 重算。曲目变化 / 暂停恢复 / seek 后用 `player.position`
  重新 snapshot;另外每 ~4s 用 `player.position` 校正一次漂移。
- 函数:`next()`、`previous()`、`toggle()`(调 player 对应方法);
  `seek(sec)`(`player.position = sec` 并重新 snapshot)。各函数先判 `player`
  与对应 `canGoNext/canGoPrevious/canControl` 能力。

## LyricsData.qml(新单例)

- 监听 `MediaData` 的 `title`/`artist`/`length`。三者任一变化 → 用一个
  ~800ms 的去抖 Timer 后发起查询(避免切歌瞬间连发)。
- 查询:`Process` 跑
  `curl -sG --max-time 8 https://lrclib.net/api/get
   --data-urlencode artist_name=<artist>
   --data-urlencode track_name=<title>
   --data-urlencode duration=<round(length)>`
  —— `duration` 仅在 length>0 时带上。
- 结果 JSON 用 `JSON.parse`;取 `syncedLyrics`(LRC 字符串)。
- LRC 解析:逐行匹配 `[mm:ss.xx]`(一行可有多个时间戳),产出
  `lines = [{ t: 秒(real), text: string }, ...]`,按 `t` 升序;空文本行保留
  (歌词间奏的空行)。
- `status`:`loading` / `ok`(有 syncedLyrics)/ `none`(查到但无同步歌词)
  / `error`(网络失败 / 未找到 / 解析失败)。
- `indexAt(posSec)`:返回最后一个 `t <= posSec` 的下标;无则 -1。
- 无 player 时清空 `lines`、status 置空。

## modules/Media.qml(新 pill)

- `visible: MediaData.hasPlayer`(无播放器时整个 pill 隐藏,宽 0)。
- 内容:音乐图标(FA ``)+ 标题文本(`Layout.maximumWidth` 上限、
  `elide: ElideRight`)。playing 与 paused 图标可不同(可选,保持简单:
  统一音乐图标,paused 时降低透明度)。
- 悬停 → `PopupState.openMedia()` / 移出 → `closeMedia()`。
- 左键 → `MediaData.toggle()`(顺手的播放/暂停);弹窗里也有按钮。
- 弹窗打开时 pill 高亮。`reportAnchor()` 三联上报 `mediaAnchorX`。

## MediaCard.qml(新悬浮卡片)

- 宽约 360。
- **顶部**:左侧封面(`Image` 取 `MediaData.artUrl`,~64×64 圆角;加载失败/
  无图 → 占位音乐图标块);右侧元数据列:标题(加粗、可两行 elide)、
  艺人、专辑(次要色)。
- **进度条**:一条可点击的进度条 —— 轨道 + 填充(`MediaData.position/length`);
  点击轨道某处 → `MediaData.seek(比例*length)`。两端小字显示
  `mm:ss` 当前 / 总时长。
- **控制按钮**:一行三个 —— 上一首 / 播放暂停 / 下一首(FA 图标;
  播放暂停按 `MediaData.playing` 切换图标;按钮按 `canGoNext` 等禁用置灰)。
- **歌词区**:固定高度(~150px)可视窗;
  - `status === ok`:用 `ListView` 渲染 `LyricsData.lines`,当前行
    (`LyricsData.indexAt(MediaData.position)`)高亮(主色 + 略大),
    其余暗;`positionViewAtIndex(currentIndex, ListView.Center)` 跟随播放
    自动滚动居中。
  - `loading` → "歌词加载中…";`none` → "无同步歌词";`error` → "未找到歌词"。
- 卡片内 MouseArea 与 blob 的悬停保活兼容(参照其它卡片)。

## 公共改动

- `PopupState.qml`:加 `media` 条目(`mediaAnchorX/CardW/CardH`、`mediaOpen`、
  `openMedia()`/`closeMedia()`),与现有 popup 对称。
- `shell.qml`:blob 卡片栈挂 `MediaCard`,加 `mediaCardW/H` 两条 Binding。
- `Bar.qml`:左侧 RowLayout 里 `ActiveWindow` 之前加 `Media {}`。

## 明确不做(范围外)

- ❌ 歌词逐字 / 卡拉 OK 高亮(只做逐行)。
- ❌ 歌词本地缓存(每次切歌现查;lrclib 查询很轻)。
- ❌ 音量控制(已有 Audio 模块)、播放列表、跨多 player 切换 UI。
- ❌ 进度条拖拽(只做点击跳转;拖拽以后再说)。

## 测试

无单测框架,运行时验证:

- 放一首歌(任意 MPRIS 播放器),确认 bar 出现 Media pill 显示标题;
  暂停后 pill 仍在、播放器全关后 pill 隐藏。
- 悬停 pill → 弹窗显示封面/标题/艺人/专辑;进度条随播放前进;
  点进度条某处能跳转;上一首/下一首/播放暂停按钮有效。
- 歌词:常见有同步歌词的歌曲确认歌词随播放滚动、当前行高亮;
  生僻歌曲确认显示"无同步歌词"/"未找到歌词"而非报错或卡死。
- 断网时切歌确认显示"未找到歌词",不卡 UI。
- `qs log` 无报错;`hyprctl layers` 弹窗几何正常。
