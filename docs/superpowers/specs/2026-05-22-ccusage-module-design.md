# AI 用量模块设计 —— ccusage

日期:2026-05-22
范围:`quickshell/bar/`
分支:`feat/qs-usage-module`

## 背景

bar 新增一个模块,显示用户的 AI(coding agent)用量,数据来自已全局安装的
`ccusage` 工具。pill 上显示今日花费 + 今日 token;悬停弹出悬浮窗,含本周
每日花费折线 + 今日/本周/本月花费 + 今日按模型的花费拆分。

## ccusage 数据(已查证)

- `ccusage` 经 mise 安装,在登录 shell 的 PATH 中。Quickshell `Process`
  须用 `bash -lc '...'` 调用,以加载 mise、让 `ccusage` 可达。
- `ccusage daily --json --offline` 输出
  `{ daily: [...], totals: {...} }`:
  - `totals` = `{ totalCost, totalTokens, inputTokens, outputTokens,
    cacheCreationTokens, cacheReadTokens }`(查询范围内的合计)。
  - 每个 `daily[i]` = `{ agent, period(日期), totalCost, totalTokens,
    modelBreakdowns:[{ modelName, cost, inputTokens, outputTokens,
    cacheCreationTokens, cacheReadTokens }], modelsUsed, metadata, ... }`。
  - `period` 为日期字符串(`YYYY-MM-DD`),按日期归组。
- `--offline` 用缓存价格,避免联网、快。

## 架构

```
ccusage (CLI, mise 安装)
   │  bash -lc 'ccusage daily --json --offline -s <31天前>'
   ▼
UsageData.qml (新单例 — Process 轮询 + 解析)
   ├─ todayCost / todayTokens
   ├─ weekCost / monthCost
   ├─ weekSeries: [{ label, date, cost }]  本周 7 天(周一→周日)
   └─ models: [{ name, cost }]  今日按模型,降序
        │                          │
        ▼                          ▼
   modules/Usage.qml (pill)    UsageCard.qml (悬浮卡)
        │
   PopupState(usage 条目)· shell.qml(挂载)· Bar.qml(加 pill)
```

## UsageData.qml(新单例)

- `Process` 命令:`["bash", "-lc", "ccusage daily --json --offline -s <YYYYMMDD>"]`,
  `<YYYYMMDD>` = 31 天前(覆盖本月 + 本周;`-lc` 登录 shell 让 mise PATH 生效)。
- `StdioCollector` 收全部输出 → `JSON.parse`。
- `Timer`:每 5 分钟轮询 + `triggeredOnStart` 启动即查;`refresh()` 带
  `if (!proc.running)` 守卫。
- 解析逻辑(全部基于本地日期):
  - 先把 `daily[]` 按 `period` 归到一个 `日期 → {cost, tokens, models{}}` 的表
    (一天可能有多个 agent 条目,累加;`modelBreakdowns` 按 `modelName` 累加 cost)。
  - `todayCost` / `todayTokens` = 今天那条。
  - `weekCost` = 本周(周一 00:00 起)各天之和;`monthCost` = 本月 1 号起之和。
  - `weekSeries` = 本周一到周日 7 项 `{ label:"一".."日", date, cost }`,
    无数据或未来的天 cost 为 0。
  - `models` = 今日各模型 cost 聚合,降序的 `[{name, cost}]`。
- 解析失败 / ccusage 不可用 / 输出非 JSON → 所有值保持 0 / 空数组,不报错、不刷屏。
- token 缩写 helper `abbrev(n)`:`<1e3` 原值;`<1e6` → `"…K"`;`<1e9` → `"…M"`;
  否则 `"…B"`(保留一位小数,如 `359.1M`)。

## modules/Usage.qml(新 pill)

- 放在 `Bar.qml` 右侧状态组(`SystemMonitor` 附近)。
- 内容:机器人字形(FA ``)+ `$` + `todayCost`(两位小数)
  + ` · ` + `abbrev(todayTokens)`。
- 始终可见(`todayCost` 默认 0 → 显示 `$0.00 · 0`)。
- 悬停 → `PopupState.openUsage()` / 移出 → `closeUsage()`;无点击动作。
- 弹窗打开时 pill 高亮(主色)。`reportAnchor()` 三联上报 `usageAnchorX`。

## UsageCard.qml(新悬浮卡)

宽约 320。自上而下:

1. **今日大号**:`$<todayCost>`(大字)+ 旁边 / 下方小字 `abbrev(todayTokens) tokens`。
2. **本周折线图**:一个固定高(~70px)区域,用 `Canvas` 画本周 7 天每日花费
   的折线 —— x 轴等距 7 点(周一→周日),y 轴按本周最大值归一化;折线
   `Theme.primary`,线下淡色填充,每个数据点小圆点;底部 7 个星期标签
   (一二三四五六日),今天那点高亮。`weekSeries` 变化时 `requestPaint()`。
   数据全 0 时画一条贴底的平线。
3. **今日 / 本周 / 本月**:三行 `标签 + $金额`。
4. **今日模型拆分**:`models` 的 `Repeater`,每行 = 模型名 + `$cost` +
   一条占比小条(cost / 今日最大模型 cost);最多显示约 5 行。
   今日无模型数据时显示"今日暂无用量"。

## 公共改动

- `PopupState.qml`:加 `usage` 条目(`usageAnchorX/CardW/CardH`、`usageOpen`、
  `openUsage()`/`closeUsage()`),与现有 popup 对称。
- `shell.qml`:blob 卡片栈挂 `UsageCard`,加 `usageCardW/H` 两条 Binding。
- `Bar.qml`:右侧 RowLayout 里(`SystemMonitor` 之后、`Tray` 之前)加 `Usage {}`。

## 明确不做(范围外)

- ❌ 不做超过一周的历史 / 月曲线。
- ❌ 不做预算告警 / 阈值变色。
- ❌ 不做点击钻取到某天 / 某 agent 详情。
- ❌ ccusage 命令写死;不做端口 / 路径可配。

## 测试

无单测框架,运行时验证:

- bar 右侧出现 Usage pill,显示 `$今日花费 · 今日token缩写`,数字与
  `ccusage daily` 今日合计一致。
- 悬停 → 弹窗:今日大号金额;本周折线图 7 个点形状合理、今天点高亮;
  今日/本周/本月三行金额合理;模型拆分行与 `ccusage` 输出一致。
- ccusage 暂时不可用(改名/断 mise)时,pill 显示 `$0.00 · 0`、弹窗
  不报错不卡死;恢复后下次轮询自动更新。
- `qs log` 无报错。
