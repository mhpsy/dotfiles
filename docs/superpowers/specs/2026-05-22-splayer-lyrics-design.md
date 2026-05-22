# SPlayer 歌词改造设计 —— WebSocket + 逐字 KTV

日期:2026-05-22
范围:`quickshell/bar/`
分支:新建

## 背景

刚做的媒体功能用 MPRIS + lrclib,与用户预期不符。改为对接 **SPlayer** 的
WebSocket(`ws://localhost:25885`)—— 它推送歌曲信息、播放进度、逐行歌词
(`lrcData`)和**逐字歌词**(`yrcData`)。bar 上直接显示当前歌词(小封面
+ 歌词,不显歌名);有逐字数据时按 KTV 卡拉 OK 式逐字高亮。

本设计**完全替换**现有 `MediaData`(MPRIS)与 `LyricsData`(lrclib)。

## SPlayer WebSocket 协议(已查证)

- 地址 `ws://localhost:25885`(SPlayer 设置里可改端口、默认关闭需手动开启)。
- 消息 JSON:`{ "type": ..., "data": {...} }`。
- **服务器广播**:
  - `welcome` —— 连接成功。
  - `status-change` —— `{ status: bool }` 播放/暂停。
  - `song-change` —— `{ title, name, artist, album, duration(ms) }`(**不含封面**)。
  - `progress-change` —— `{ currentTime(ms), duration(ms) }`,约 500ms 一次。
  - `lyric-change` —— `{ lrcData, yrcData }`。
- **客户端请求**:
  - `{ type:"get-song-info" }` → 回 `song-info`,`data` 含
    `playStatus / name / artists / album / cover / duration / currentTime /
    lrcData / yrcData`(**封面在此**,故连接后及每次 `song-change` 都要请求一次)。
  - `{ type:"control", data:{ command:"toggle|play|pause|next|prev" } }`。
  - 文本 `PING` → 服务器回 `PONG`(心跳)。
- 歌词数据:`lrcData` / `yrcData` 均为 `LyricLine[]`,
  `LyricLine = { words: LyricWord[], startTime(ms), endTime(ms),
  translatedLyric, romanLyric, isBG, isDuet }`,
  `LyricWord = { startTime(ms), endTime(ms), word }`。
  逐字 KTV 用 `yrcData`(每个 word 有独立起止);`lrcData` 为逐行。

## 架构

```
SPlayer 桌面应用 (WebSocket 服务, :25885)
        │
        ▼
SPlayerData.qml (新单例 — 替换 MediaData + LyricsData)
   ├─ WebSocket 客户端 + 自动重连 + PING 心跳
   ├─ connected / playing / hasPlayer
   ├─ songName / artists / album / cover / durationMs
   ├─ positionMs —— 由 progress-change 插值出的平滑播放位置
   ├─ lines —— 生效歌词行(yrcData 非空则用之,否则 lrcData);isKtv
   ├─ lineIndexAt(ms) —— 当前行下标
   └─ toggle() / next() / previous()
        │                      │
        ▼                      ▼
   modules/Media.qml       MediaCard.qml
   (bar 歌词条 pill)        (悬浮卡)
        └── 都用 ──► KtvLine.qml (共享的逐字歌词行渲染组件)
        │
   SpectrumData(不变)· PopupState media(不变)· shell.qml(不变)· Bar.qml(不变)
```

## SPlayerData.qml(新单例,替换 MediaData + LyricsData)

- 内含一个 `WebSocket`(`Quickshell` 用 QML `QtWebSockets` 的 `WebSocket`),
  `url: "ws://localhost:25885"`,`active: true`。
- 断开 / 出错时,用一个 Timer(~3s)重连(把 `active` 置 false 再置 true)。
- `onTextMessageReceived`:`PONG` 忽略;否则 `JSON.parse`,按 `type` 分发:
  - `welcome` / 连接打开 → 发送 `get-song-info`。
  - `song-change` → 发送 `get-song-info`(取封面 + 完整数据)。
  - `song-info` → 写入 name/artists/album/cover/durationMs/lrcData/yrcData,
    并以 `currentTime` 重置位置插值基准。
  - `progress-change` → 以 `currentTime` 重置位置插值基准、更新 durationMs。
  - `status-change` → `playing`。
  - `lyric-change` → 更新 lrcData/yrcData。
- 暴露属性:`connected`(WS 已连)、`playing`、`hasPlayer`(connected 且有
  songName)、`songName`、`artists`、`album`、`cover`、`durationMs`、
  `lrcData`、`yrcData`。
- `positionMs`:`progress-change` 约 500ms 才来一次,KTV 需要平滑 ——
  记录 `_baseMs` + `_baseTime`(Date.now()),`positionMs` =
  `playing ? _baseMs + (now-_baseTime) : _baseMs`,clamp 到 `[0,durationMs]`;
  一个 ~33ms Timer(仅 playing 时跑)bump tick 让其重算。
- `readonly property var lines`:`yrcData.length ? yrcData : lrcData`。
- `readonly property bool isKtv`:`yrcData.length > 0`。
- `lineIndexAt(ms)`:返回 `startTime <= ms` 的最后一行下标;无则 -1。
- `toggle()/next()/previous()`:发 `control` 消息;心跳 Timer 每 20s 发 `PING`。

## KtvLine.qml(新共享组件 —— 逐字歌词行)

把"渲染一行歌词、可选逐字 KTV 高亮"抽成一个可复用组件,pill 与卡片共用。

- 属性:`line`(一个 LyricLine 对象,可为 null)、`posMs`、`ktv`(bool)、
  `fontPx`、`baseColor`(未唱/暗)、`litColor`(已唱/亮)。
- 渲染:一个 `Row` 把 `line.words` 逐词渲染为暗色 Text(基底);其上叠一个
  `clip: true` 的 `Item`,内含**完全相同**的一行亮色 Text,该 Item 宽度 =
  当前演唱进度的像素位置 → 亮色只透出"已唱"部分。
- 进度像素 `fillX` 计算:
  - `ktv` 且 word 有独立时间 → 找到 `startTime<=pos<endTime` 的当前词,
    `fillX = 当前词.x + 当前词.width * (pos-词start)/(词end-词start)`;
    pos 超过整行 → `fillX = 整行宽`;pos 在行首之前 → 0。
  - 非 `ktv`(lrcData)→ 不做逐字推进,整行直接显亮色(`fillX = 整行宽`)。
- `line` 为 null → 组件不显示内容(由调用方决定占位)。

## modules/Media.qml(重写 —— bar 歌词条)

- **无背景**(`color: "transparent"`,像 `ActiveWindow`)。弹窗打开时给一个
  极淡的高亮背景(`surfaceContainerHigh`),带 200ms 颜色过渡。
- 内容:小封面缩略图(~18×18 圆角,`Image` 取 `SPlayerData.cover`,加载
  失败 → 占位音乐图标块)+ 当前歌词:
  - 有当前行 → 用 `KtvLine` 渲染(`ktv` 跟随 `SPlayerData.isKtv`)。
  - 无当前行(间奏/前奏)→ 显示一个音符字符 `♪`(暗色)。
  - 歌词文本设最大宽度上限,过长 elide。
- `visible: SPlayerData.hasPlayer`(SPlayer 没开 / 没连上 → pill 隐藏)。
- 悬停 → `PopupState.openMedia()`;左键 → `SPlayerData.toggle()`。
- `reportAnchor()` 三联上报 `mediaAnchorX`。

## MediaCard.qml(重写 —— 悬浮卡)

- 宽约 360。从上到下:
  1. **头部**:大封面(~78×78 圆角,`SPlayerData.cover`,占位图标兜底)
     + 元数据列(歌名加粗、艺人、专辑)。
  2. **进度条**:非交互(SPlayer WS 无 seek 命令)—— 轨道 + 填充
     (`positionMs/durationMs`)+ 两端 `mm:ss` 当前/总时长。
  3. **控制**:上一首 / 播放暂停 / 下一首(FA 图标,暂停态切换图标)。
  4. **频谱**:保留现有 24 条 cava 频谱(`SpectrumData`,不变)。
  5. **歌词**:多行滚动 `ListView`,渲染 `SPlayerData.lines`;当前行用
     `KtvLine`(高亮 + KTV),其余行普通暗色 Text;`StrictlyEnforceRange`
     居中自动滚动跟随播放。
- 无 player 时显示"未连接 SPlayer"之类占位。

## 删除 / 不变

- **删除** `MediaData.qml`、`LyricsData.qml`(MPRIS + lrclib 弃用)。
- **不变**:`SpectrumData.qml`(仍按 `PopupState.mediaOpen` 起停 cava)、
  `PopupState` 的 media 条目、`shell.qml` 的 MediaCard 挂载、`Bar.qml` 的
  `Media {}` 位置。

## 明确不做(范围外)

- ❌ 不做 seek(SPlayer WebSocket 协议无跳转命令)。
- ❌ 不做歌词翻译 / 罗马音显示(`translatedLyric`/`romanLyric` 暂不展示)。
- ❌ 不做音量控制、播放列表、收藏。
- ❌ SPlayer 端口写死 25885(协议默认值);如需可配后续再说。

## 测试

无单测框架,运行时验证:

- SPlayer 开启并启用 WebSocket → bar 出现歌词条:小封面 + 当前歌词;
  逐字歌曲确认 KTV 推进;逐行歌曲整行高亮;间奏显示音符。
- 悬停 → 悬浮窗:大封面/歌名/艺人/专辑;进度条随播放前进;上一首/播放
  暂停/下一首有效;频谱跳动;歌词多行滚动、当前行 KTV 高亮居中。
- SPlayer 未开 / WebSocket 未启用 → 歌词条 pill 隐藏,无报错、无卡死;
  SPlayer 启动后自动连上。
- `qs log` 无报错。
