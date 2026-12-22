# ShuYoHarmony（SHU友 原生鸿蒙版）

![Language](https://img.shields.io/badge/Language-ArkTS-0080FF) ![Platform](https://img.shields.io/badge/Platform-HarmonyOS-0A59F7) ![License](https://img.shields.io/badge/License-GPL--3.0-green)

专为上海大学师生设计的校园一站式服务原生 HarmonyOS 应用，基于 ArkTS 与 ArkUI 状态管理 V2 开发，改编自开源项目 [shuosc/ShuYo](https://github.com/shuosc/ShuYo)。

<p align="center">
  <img src="assets/harmonyos-mode.jpg" alt="切换为鸿蒙模式" width="320" />
</p>

## 功能介绍

### 1. 身份认证与校园网络
- 支持**本科生 / 研究生**学籍系统切换。
- 支持上海大学统一身份认证登录、企业微信扫码登录及校园 WebVPN 校外访问切换。
- 登录凭据使用 HarmonyOS 硬件 Asset 安全存储，并提供**免登录演示模式**方便体验各页面。

### 2. 首页仪表盘与个性化定制
- **今日课程提醒**：按当前周次与东八区时间实时展示今日课程。
- **校园一卡通概览**：首页直显真实余额与近 30 天累计消费统计。
- **通知公告速览**：展示学校最新通知公告，正文支持图文与表格解析、滑动浏览及图片全屏预览。
- **首页布局自定义 & 桌面卡片**：可自由调整首页模块的显示与排序；内置桌面课表卡片展示当日日期与今日课程。

### 3. 课表、校历与考试查询
- **课表同步与管理**：支持教务课表同步、周视图课表展示、自定义课程编辑、课表合集管理与分享。
- **如何切换学期课表？** 在日程页点击**「起始周」**按钮，即可在弹出的下方校历预设中切换对应学年学期；已登录状态下将自动联动同步对应学期的课表。
- **本科考试信息查询（`N358105`）**：入口位于日程页周次栏右侧与首页工具箱。支持校园网直连 / WebVPN 访问、学年学期筛选（自动过滤 `2024及之前` 冬季学期）、考前倒计时排序、教师工号清洗、考场座号铭牌及详情弹窗一键复制。

### 4. 学业成绩与选课评课
- 支持历年成绩与 GPA 绩点查询、培养方案修读进度查看。
- 支持历届课程评价浏览与新评价发布。

### 5. 图书馆座位预约与分布图
- **在线选座预约**：支持按场馆、区域与时段在线预约座位（如宝山 24H 学习空间、钱伟长图书馆等），并内置预约规则与常见问题指引。
- **钱伟长图书馆座位分布图**：内置钱伟长图书馆**四楼（外圈 248 / 内圈 56）**与**五楼（外圈 123 / 内圈 58）**高清座位分布图（`2000×1525`）与实景选座视图，支持全屏双指缩放与拖拽预览。
- **宝山校本部图书馆惯例说明**：校本部图书馆（主馆）日常**几乎不使用线上预约**，校内惯例为「**先到先得**」，刷校园卡/人脸识别入馆后直接寻找空位就座即可（请勿用物品长期占座）。
- **取消预约说明**：当前版本**线上选座预约功能可正常使用**，但**取消预约目前需要前往学校官方预约系统或企业微信手动取消**，请及时核对以免产生违约记录。

### 6. 校园实用工具箱
- **课程录播与直播回放**：支持多学期课程目录、直播课程置顶、周录播时间表、全校录播搜索、多机位视角切换与双画面同屏播放（注：AI PPT 笔记定位跳转暂未实现）。
- **空教室查询**：按校区、教学楼、日期与节次快速查询空闲自习室。
- **校园一卡通**：支持查询真实余额及近 90 天分片消费账单同步。
- **三校区校园地图**：内置宝山、嘉定、延长三校区矢量地图查看。
- **动态口令（OTP）**：提供 6 位校园动态安全口令。

### 7. 界面体验与主题定制
- 悬浮液态玻璃底栏采用**唯一一枚滑动指示胶囊**配合原生 `Tabs` 横向切换动效，告别切换时新旧阴影重叠问题。
- 提供多套主题配色（含 Material Design 3）与深浅色外观切换。

## `v0.8.0` 更新亮点（性能优化、安全加固与稳定性修复）

### 主要更新
1. **冷启动主线程减负与分层加载**：非首屏 Tab 组件与非启动关键服务接入 ArkTS `import lazy`；真实模式下首帧前仅加载轻量配置与布局，课表/一卡通缓存异步并发恢复，图书馆预约与学业进度改为进入对应页面时按需异步加载，并延后首帧后的桌面卡片与首页网络同步；消除课表缓存二次 JSON 序列化/反序列化。
2. **AES-256-GCM 信封加密存储与偏好批合并**：`SecureStorageService` 针对大体积缓存重构为信封加密（`AssetStoreKit` 仅存 1 枚 32 字节硬件保护 DEK，密文原子落盘至沙箱私有文件 `<filesDir>/shuyo_sec_cache/<key>.enc`），支持从 `v0.5.4`/`v0.7.0` `Preferences` 与 `v0.7.1` 分片 `AssetStore` 无感异步迁移，并修复首次查空库 `24000008` 错误码；`PreferencesService` 改为 50ms 异步批合并刷盘并在退后台/销毁时同步落盘；桌面卡片载荷未变化时跳过重复写入。
3. **状态刷新域隔离与渲染期计算缓存**：将全局 `dataRevision` 拆分为 7 个业务域版本计数（课表、一卡通、学业、课评、公告、布局、预约），消除无关操作触发全量 Tab `@Computed` 失效及列表 key 污染；将首页近 30 天消费统计、日程周表头日期、筛选列表等渲染期重复计算统一收敛至 `@Computed`。
4. **长列表全面虚拟化（ArkUI V2 `Repeat.virtualScroll`）**：一卡通账单、学业修读（扁平化双模板复用）、空教室、课程录播（目录/周课次/搜索）、录播播放器（课时/PPT 笔记）、图书馆座位网格、校园地图地点列表、考试查询全面升级为 `Repeat(...).virtualScroll()` + 稳定业务主键；头像与 PPT 缩略图增加 `.sourceSize()` 解码尺寸约束。
5. **Canvas 绘制、资源缓存、后台控停与 CodeLinter 性能 0 告警**：`LibraryFloorPlanView` 接入 VSync `FrameCallback` 合并重绘、绘制顺序缓存与空间网格碰撞检测；`RawFileService` 增加有界文本缓存；`OtpTokenPage` 支持随 App 退后台自动停表、回前台校准；清零全部 `@performance/reuse-date-instances-check` 告警。
6. **跨版本升级白屏与深浅色递归崩溃修复**：修复 `EntryAbility.onConfigurationUpdate` 同步重入 `setColorMode` 导致的 `RangeError: Stack overflow!` 崩溃（`onConfigurationUpdate` 改为仅记录系统深浅色，`syncSystemColorMode` 增加重入锁与幂等去重），补齐 `Index` / `ShuYoAppStore` 启动容错边界（已在 Mate 80 / HarmonyOS 26.0.0 与 Pura 90 / 26.0.1 双环境实测通过）。
7. **移除跳转企业微信登录功能**：因鸿蒙端直接拉起企业微信完成 SSO 登录需校方配合，现已移除扫码登录页的「在企业微信中打开」直接跳转按钮及对应跳转逻辑（仅保留二维码扫码与「复制授权链接」粘贴至企业微信打开）。

## `v0.7.1` 更新亮点

### 主要更新
1. **安全审计全面加固**：硬件 Asset Store 存储收紧为 fail-closed（杜绝瞬态异常降级明文 Preferences）、URL/SSRF 主机名校验与 CookieJar 公共后缀/安全域隔离加固、RSA 登录加密改用 OS CSPRNG + `BigInt` 模幂、课表导入导出脱敏与 DoS 边界限制、公告实体防二次解码及敏感字符过滤。
2. **登录认证与二步验证体验修复**：修复 `认证失败（invaildStep）` 异常，并移除进入二步验证页面时自动发送验证码的行为，改为由用户主动触发。
3. **校园地图黑屏修复**：修复离线矢量地图 SVG CSS 净化过严导致地图黑屏的问题，保留 `<style>` 并改为就地安全过滤。
4. **WebVPN 动态口令修复**：补齐动态口令通过 WebVPN 访问时的会话预热、双斜杠路径折叠、`Refresh` 头跳转跟随及 Base64 `state` 参数保真处理。
5. **Beta 实验性功能开关（默认关闭）**：新增默认关闭的 Beta 实验性开关，内置实验性自定义金额校园卡充值入口（安全性未知，谨慎使用）。

## `v0.7.0` 更新亮点与已知限制

### 主要更新
1. **正式版稳定可用**：经实际使用验证，由 `v0.7.0-beta.1` 升级为 `v0.7.0` 正式版（`versionCode: 1000009`）并合入 `main` 主分支。
2. **底栏滑动胶囊与横向切换动效**：重构底栏指示胶囊与 `Tabs` 切换动效，解决切换页面时双阴影同时出现的问题。
3. **本科教务考试查询（`N358105`）**：支持学年学期筛选、倒计时排序、座号铭牌及一键复制。
4. **日程页学期切换提示与校历联动**：明确“点击起始周按钮在下方校历预设切换”的使用指引，切换预设自动联动同步学期课表。
5. **钱伟长图书馆四/五楼座位图与校本部惯例说明**：合入高清楼层分布图与全屏缩放预览，明确校本部「先到先得」惯例。
6. **补齐开源协议与统一仓库链接**：根目录补齐源自 `shuosc/ShuYo` 的 GPL-3.0 `LICENSE`，并统一 README 与设置页的开源仓库链接至 `rskzayton/ShuYoHarmony`。
7. **功能与体验加固**：包含全局 WebVPN 链路贯通、公告图文滑动与全屏预览、硬件 Asset 安全存储、Release 顶层混淆与东八区桌面卡片优化。

### 已知限制
- **企业微信直接跳转登录**：鸿蒙端直接跳转企业微信完成 SSO 授权需要校方配合，目前暂不支持；扫码登录页仍保留二维码扫码（可用另一台设备扫一扫）与「复制授权链接」粘贴至企业微信打开。
- **图书馆取消预约**：在线选座预约可用，但取消预约目前需前往学校官方预约系统或企业微信**手动取消**（应用内「我的预约」与 `QA.md` 均已标注提醒）。
- **课程录播 AI PPT 笔记定位跳转**：暂未实现。
- **Release 安装包签名**：仓库及 Release 附件不内置签名密钥，下载后需自行签名方可安装至真机。

## 项目信息

| 项目属性 | 说明 |
|---|---|
| 应用名称 | `SHU友` |
| Bundle Name | `com.rsk2ayton.shuyo.harmony` |
| 当前版本 | `v0.8.0`（`versionCode: 1000015`） |
| 目标 / 兼容 SDK | `HarmonyOS 26.0.0`（Stage 模型 / ArkUI V2） |
| 支持设备 | `phone` |
| 开源协议 | `GNU GPL v3.0`（见根目录 [LICENSE](LICENSE)） |

## 下载与安装

前往本仓库的 [Releases 页面](https://github.com/rskzayton/ShuYoHarmony/releases) 下载对应版本的安装包。

> [!NOTE]
> Release 附件中的 `ShuYoHarmony-v0.8.0-unsigned.hap` 为**未签名（unsigned）** HAP 安装包（本仓库不包含签名密钥）。  
> 如需在真机安装运行，请在 DevEco Studio 中配置自动签名（或执行 `devecocli signature generate` 后运行 `devecocli run`），或使用您自己的 HarmonyOS 签名证书与 Profile 对 HAP 进行签名后再安装。

## 构建与开发

本工程使用 HarmonyOS Stage 模型与 Hvigor 构建工具链，可通过 DevEco Studio 打开根目录，或使用 `devecocli` 命令行构建与检查：

- Debug 构建：`devecocli build`
- Release 构建：`devecocli build --build-mode release`
- 代码检查：`devecocli check lint`
- 部署运行：`devecocli run`

## 目录结构

```text
ShuYoHarmony/
├── AppScope/                          # 应用级配置与全局资源（app.json5、应用图标等）
├── entry/
│   └── src/main/
│       ├── ets/
│       │   ├── components/            # 公共 UI 组件
│       │   ├── core/                  # 常量配置、主题规范与加密工具
│       │   ├── entryability/          # 应用入口与备份 Ability
│       │   ├── entryformability/      # 桌面课表卡片 Ability
│       │   ├── models/                # 数据模型定义
│       │   ├── pages/                 # 主页面、Tabs 与各功能子页面
│       │   ├── services/              # 网络请求、认证、课表、考试、图书馆等服务封装
│       │   └── store/                 # ArkUI V2 全局状态管理
│       └── resources/
│           └── rawfile/               # 三校区地图、图书馆指引/分布图、演示数据与静态资源
├── LICENSE                            # GNU GPL v3.0 开源许可证（源自 shuosc/ShuYo）
├── build-profile.json5                # 工程构建与 SDK 配置
├── code-linter.json5                  # 代码规范检查配置
├── oh-package.json5                   # 工程依赖配置
└── README.md                          # 项目说明文档
```

## 开源许可与致谢

本项目改编自开源项目 [shuosc/ShuYo](https://github.com/shuosc/ShuYo)，沿用其 [GNU General Public License v3.0（GPL-3.0）](LICENSE) 开源协议。感谢原作者与各位贡献者们的付出。
