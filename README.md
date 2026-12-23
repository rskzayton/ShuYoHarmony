# ShuYoHarmony Next（SHU友 Next 实验版）

> [!NOTE]
> 当前分支为 **`next`（实验版）**，包名 `com.rinzemorino.shuyo.next`，可与正式版（`main` 分支，`com.rinzemorino.shuyo`）同机并存。本分支包含上大 AI（DeepSeek R1/V3）与一卡通自定义金额充值等实验性功能。

![Language](https://img.shields.io/badge/Language-ArkTS-0080FF) ![Platform](https://img.shields.io/badge/Platform-HarmonyOS-0A59F7) ![License](https://img.shields.io/badge/License-GPL--3.0-green)

专为上海大学师生设计的校园一站式服务原生 HarmonyOS 应用，基于 ArkTS 与 ArkUI 状态管理 V2 开发。

<p align="center">
  <img src="assets/harmonyos-mode.jpg" alt="切换为鸿蒙模式" width="320" />
</p>

## 核心功能

- **身份认证与网络**：支持本科生/研究生切换、统一身份认证登录、校园 WebVPN 校外访问与免登录演示模式。
- **首页与桌面卡片**：今日课程、一卡通余额与近 30 天消费、通知公告图文预览，支持首页布局自定义与桌面课表卡片。
- **课表、校历与考试**：周视图课表、自定义课程与合集分享；点击日程页「起始周」可在下方校历预设切换学期；内置本科考试信息查询（`N358105`）。
- **成绩与评课**：历年成绩、GPA、培养方案修读进度、课程评价浏览与发布。
- **图书馆选座与分布图**：支持在线预约与钱伟长图书馆 4/5 楼高清座位分布图预览。宝山校本部图书馆日常几乎不使用线上预约，惯例为「先到先得」。
- **校园工具箱**：上大 AI（DeepSeek R1/V3）、课程录播与回放、空教室查询、一卡通账单（近 90 天）、三校区矢量地图与动态口令（OTP）。
- **外观与应用更新**：多套主题配色与深浅色切换；设置页内置 GitHub Releases 检查更新与 Beta 通道开关。

## `v0.8.4` 更新要点

1. **上大 AI 登录恢复与前后台生命周期管理**：补齐登录返回后的自动恢复与 ArkWeb 重新挂载时序保护，完善页面显隐及前后台切换时的保活启停、WebView `onActive`/`onInactive` 状态同步与在途请求代次校验。
2. **修复更新检查结果误判**：严格校验 HTTP 状态、网络异常、本地 SemVer 版本号与 JSON 数组结构，切换 Beta 通道时作废在途请求并扩大 Releases 分页范围至 30 条。
3. **完善图书馆预约跨端状态同步**：超星通道始终补拉 `reservelist` 获取终态记录，引入按场馆成功/失败元数据驱动的跨端状态对账，并在页面重新显示及回到前台时自动静默同步。
4. **增加课表缓存加载状态**：为冷启动本地加密课表及一卡通缓存读取增加 `isHydratingSchedule` / `isHydratingCampusCard` 状态展示，避免首帧误显空课表。
5. **实现校园卡增量同步**：支持 2 天重叠尾部增量刷新与扩大查询范围头部补拉，按日期窗口无损合并并保留同秒真实多笔消费记录，内置 3 分钟软 TTL 与会话代次防护。
6. **分离桌面卡片与课程提醒刷新**：将桌面课表卡片快照刷新与系统课前提醒同步解耦，新增载荷幂等判断与提醒指纹去重，减少无关设置切换触发的 IPC 开销。
7. **新增回归测试**：补充页面生命周期状态机、异步代次保护、更新检查防误判、跨端预约对账、课表加载态、校园卡增量同步及卡片/提醒解耦单元测试。
8. **Next 版修复与包名切换**：修复自定义金额充值页面因 `controller` 未挂载、校外直连、`http://` 重定向拦截、`mixedMode` 与 WebVPN 域名判断导致的无法加载问题；补齐 `CampusAiPageBuilder` 混淆保留；切换为 `SHU友 Next`（`com.rinzemorino.shuyo.next`）。

> 历史版本更新记录请见 [Releases 页面](https://github.com/rskzayton/ShuYoHarmony/releases)。

## 已知限制

- **企业微信直接跳转登录**：鸿蒙端暂不支持直接拉起企业微信完成 SSO 授权，请使用跨设备扫码或复制授权链接打开。
- **课程录播 AI PPT 笔记定位跳转**：暂未实现。

## 下载与安装

前往本仓库的 [Releases 页面](https://github.com/rskzayton/ShuYoHarmony/releases) 下载最新版本的 `.hap` 安装包。

> [!NOTE]
> 本项目暂未上架华为应用市场，Release 附件中的 `*-unsigned.hap` 为**未签名**安装包（本仓库不包含签名密钥）：
> - **普通用户**：需使用第三方鸿蒙侧载工具进行安装。本仓库仅提供安装包，不提供侧载工具推荐与安装教程，请自行搜索了解相关方法。
> - **开发者**：可在 DevEco Studio 中配置自动签名（或执行 `devecocli signature generate` 后运行 `devecocli run`），或使用您自己的 HarmonyOS 签名证书与 Profile 对 HAP 签名后再安装至真机。

## 项目信息与构建

| 项目属性 | 说明 |
|---|---|
| 应用名称 | `SHU友 Next` |
| Bundle Name | `com.rinzemorino.shuyo.next` |
| 当前版本 | `v0.8.4`（`versionCode: 1000022`） |
| 目标 / 兼容 SDK | `HarmonyOS 26.0.0`（Stage 模型 / ArkUI V2） |
| 支持设备 | `phone` |
| 开源协议 | `GNU GPL v3.0`（见根目录 [LICENSE](LICENSE)） |

- Debug 构建：`devecocli build`
- Release 构建：`devecocli build --build-mode release`
- 代码检查：`devecocli check lint`
- 部署运行：`devecocli run`

## 开源许可与致谢

本项目是 [shuosc/ShuYo](https://github.com/shuosc/ShuYo) 的鸿蒙原生移植版本，已获得原项目作者授权开发，并沿用其 [GNU General Public License v3.0（GPL-3.0）](LICENSE) 开源协议。感谢原作者与各位贡献者们的付出。
