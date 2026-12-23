# ShuYoHarmony 真机性能基准与 DevEco Profiler 指南（v0.9.0）

> **说明**：根据华为官方 DevEco Profiler 规范，**性能基准必须通过 USB 或无线连接的 HarmonyOS 真机采集，不支持模拟器结果替代真机数据**。当前仓库尚未绑定自动化真机实验室，下表中的真机实测列保留为 `待测`。

## 1. 应用内置 HiTraceMeter 埋点（7 处关键切片）

工程在 [PerfTrace.ets](file:///D:/Rsk2ayton_Workplace/ShuYoHarmony/entry/src/main/ets/core/PerfTrace.ets) 中封装 HarmonyOS API 19+ `hiTraceMeter`（`HiTraceOutputLevel.COMMERCIAL`，未开启 trace 捕获或单元测试环境下自动零开销跳过）：

| Trace 名称 | 类型 | 所属模块 | 覆盖场景 |
|---|---|---|---|
| `ShuYo_Ability_OnCreate` | Sync | `EntryAbility.ets` | 应用入口 `onCreate()` 初始化耗时 |
| `ShuYo_Store_InitIfNeeded` | Sync | `ShuYoAppStore.ets` | 首帧前同步 Preferences 与主题配置读取耗时 |
| `ShuYo_ColdStart_Hydrate` | Async (`Startup`) | `ShuYoAppStore.ets` | 首帧后异步解密课表与校园卡缓存耗时 |
| `ShuYo_CampusCard_Sync` | Async (`Network`) | `CampusCardService.ets` | 校园卡增量/全量同步总耗时（含 `days=N,force=0/1`） |
| `ShuYo_CampusCard_FetchedDays` | Counter | `CampusCardService.ets` | 单次同步实际向校方接口拉取的账单天数 |
| `ShuYo_Widget_Reload` | Async (`IPC`) | `ScheduleWidgetService.ets` | Form Kit 桌面卡片 `reloadForms` IPC 耗时 |
| `ShuYo_Reminder_Sync` | Async (`IPC`) | `ClassReminderService.ets` | 课程代理提醒串行同步耗时（含 `force=0/1`） |
| `ShuYo_FloorPlan_Build` | Sync | `LibraryFloorPlanLayout.ets` | 图书馆座位平面图坐标计算耗时（含 `n=座位数`） |

## 2. v0.9.0 正式版真机 SLO 目标

| 指标 | SLO 目标值 | 采集方式 |
|---|---|---|
| 冷启动首帧 Median (`onCreate` → `Succeeded in loading ShuYo content`) | **≤ 1100 ms** | `profiler-ab-compare.ps1`（5 次冷启） |
| `ShuYo_Store_InitIfNeeded` 主线程耗时 | **≤ 120 ms** | DevEco Profiler Launch / `.ftrace` |
| 校园卡二次打开（TTL 内）请求天数 | **0 天**（增量窗口 **≤ 3 天**） | `ShuYo_CampusCard_FetchedDays` |
| 图书馆平面图坐标构建（单馆最大 485 座） | **≤ 50 ms** | `ShuYo_FloorPlan_Build` |
| 冷启动稳定后 Total PSS 内存 | **≤ 220 MB** | `hidumper --mem` |
| 长列表滑动丢帧率（Jank Rate） | **≤ 5%** | DevEco Profiler Frame 模板 |

## 3. 一键真机采集脚本

连接真机后执行 [profiler-ab-compare.ps1](file:///D:/Rsk2ayton_Workplace/ShuYoHarmony/scripts/profiler-ab-compare.ps1)（默认包名 `com.rinzemorino.shuyo`）：

```powershell
# 单版本基线采集（当前已安装应用）
powershell -ExecutionPolicy Bypass -File .\scripts\profiler-ab-compare.ps1 -ColdRuns 5

# A/B 双版本对照采集
powershell -ExecutionPolicy Bypass -File .\scripts\profiler-ab-compare.ps1 `
  -BaselineHap .\dist\v0.8.4\entry-default-signed.hap `
  -BaselineLabel v0.8.4 `
  -CandidateHap .\dist\v0.9.0\entry-default-signed.hap `
  -CandidateLabel v0.9.0 `
  -ColdRuns 5 `
  -OutDir .\profiler_results
```

脚本自动输出：
- `profiler_results\comparison_report.md`（冷启动 Median / P90、Total PSS / ArkTS Heap / Native Heap 中位数及 SLO 判定）
- `profiler_results\<label>.ftrace`（可在 DevEco Studio → **Profiler → Open File** 中直接检视 `ShuYo_*` 泳道）

## 4. 真机基准记录表

| 指标 | 基线 (`v0.8.4`) | 当前 (`v0.9.0`) | SLO 判定 |
|---|---:|---:|---|
| 设备型号 / HarmonyOS 版本 | 待填 | 待填 | — |
| 冷启动首帧 Median / P90 (ms) | 待测 | 待测 | 待测 |
| `ShuYo_Ability_OnCreate` (ms) | 待测 | 待测 | 待测 |
| `ShuYo_Store_InitIfNeeded` (ms) | 待测 | 待测 | 待测 |
| `ShuYo_ColdStart_Hydrate` (ms) | 待测 | 待测 | 待测 |
| 校园卡二次打开请求天数 | 待测 | 待测 | 待测 |
| `ShuYo_FloorPlan_Build` (ms) | 待测 | 待测 | 待测 |
| 冷启动后 Total PSS (MB) | 待测 | 待测 | 待测 |
| ArkTS Heap / Native Heap (MB) | 待测 | 待测 | 待测 |
| 长列表滑动丢帧率 (%) | 待测 | 待测 | 待测 |
