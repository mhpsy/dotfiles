# 音频可视化频谱设计

日期:2026-05-22
范围:`quickshell/bar/`
分支:`feat/qs-media-spectrum-clock`

## 背景

给媒体悬浮窗加一条实时音频频谱可视化。Quickshell 无 FFT;用已安装的
`cava` 做 FFT 并以 raw ascii 模式输出条值,quickshell 用 `SplitParser`
逐行读取、渲染竖条。频谱放进 `MediaCard`(功能① 已建)—— 音频可视化与
"正在播放"卡同处一窗最自然。

## 设计

### `cava.conf`(新文件,`quickshell/bar/cava.conf`)

cava 配置,raw ascii 输出:

```
# cava config for the quickshell bar audio spectrum.
# raw ascii output → one line per frame, 24 ';'-separated values.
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

(`[input]` 留空 → cava 自动探测 PipeWire/Pulse 输入。)

### `SpectrumData.qml`(新单例)

- `readonly property int barCount: 24`。
- `property var bars`:24 个 `0..1` 的浮点(条高比例),初始全 0。
- 一个 `Process` 跑 `cava -p <HOME>/.config/quickshell/bar/cava.conf`,
  `running` 绑定到 `PopupState.mediaOpen` —— **只在媒体悬浮窗打开时跑 cava**
  (没人看时不做 FFT,省 CPU)。
- `stdout` 用 `SplitParser`(`splitMarker: "\n"`),`onRead` 每帧:把行按
  `;` 切开,取前 24 个数,`v/1000` 并 clamp 到 `[0,1]` → 写入 `bars`。
- cava 停止时(`onRunningChanged` 且 `!running`)把 `bars` 归零,下次打开
  从 0 起。

### `MediaCard.qml`(修改)

在控制按钮行与歌词区之间,插入一段频谱可视化:

- 一个固定高(~36px)的 `Item`,内含一个居中的 `Row`(spacing 3)。
- `Repeater` over `SpectrumData.bars`,每条 delegate = 宽 7px、高 36px 的
  `Item`,内含一个 `Rectangle`:`anchors.bottom`(从底向上长)、
  `width: 7`、`height: max(2, modelData * 34)`、圆角 2、`Theme.primary` 色、
  `Behavior on height { NumberAnimation { duration: 80 } }` 平滑。
- cava 未跑(频谱全 0)时显示为一排 2px 最小高的小条,不突兀。

## 明确不做(范围外)

- ❌ 频谱不放进 bar 常驻条(只在媒体卡里);不做独立频谱悬浮窗。
- ❌ 不做颜色随频率渐变 / 镜像 / 峰值保持等花样(v1 纯竖条)。
- ❌ cava 不随系统音频常驻运行(仅媒体卡打开时)。

## 测试

- 放音乐 → 悬停 Media pill → 媒体卡控制行下方出现 24 条频谱,随音乐跳动。
- 关闭媒体卡 → cava 进程应停止(`pgrep cava` 无);再打开 → 重新跑。
- 静音 / 无音频 → 频谱平息为最小高小条,不报错。
- `qs log` 无报错。
