# ShuYoHarmony（SHU友 · 鸿蒙个人移植版）

![Language](https://img.shields.io/badge/Language-ArkTS-0080FF) ![Platform](https://img.shields.io/badge/Platform-HarmonyOS-0A59F7) ![License](https://img.shields.io/badge/License-GPL--3.0-green)

基于开源项目 [shuosc/ShuYo](https://github.com/shuosc/ShuYo) 移植的上海大学校园一站式服务原生 HarmonyOS 应用，采用 ArkTS 与 ArkUI 状态管理 V2 开发。

> **声明**：本应用为**个人移植版**，非上海大学官方出品，也**并非原开源项目的完全复刻**。

<p align="center">
  <img src="assets/harmonyos-mode.jpg" alt="切换为鸿蒙模式" width="320" />
</p>

## 核心功能

- **身份认证与网络**：支持本科生/研究生切换、统一身份认证登录、校园 WebVPN 校外访问与免登录演示模式。
- **首页与桌面卡片**：今日课程、一卡通余额与消费记录、通知公告图文预览，支持首页布局自定义与桌面课表卡片。
- **课表、校历与考试**：周视图课表、自定义课程与合集分享；支持校历预设切换学期；内置本科考试信息查询（`N358105`）。
- **成绩与评课**：历年成绩、GPA、培养方案修读进度、课程评价浏览与发布。
- **图书馆选座与分布图**：支持在线预约与钱伟长图书馆 4/5 楼高清座位分布图预览。宝山校本部图书馆日常几乎不使用线上预约，惯例为「先到先得」。
- **校园工具箱**：课程录播与回放、空教室查询、一卡通账单（增量同步）、三校区矢量地图与动态口令（OTP）。
- **隐私合规与更新**：内置中文隐私政策与同意/撤回流程；设置页内置 GitHub Releases 检查更新与 Beta 通道开关。

## `v0.8.5-beta.1` 更新要点（`v0.9.0` 正式版前预发布）

> 当前为真机实测前的 Beta 预发布版本，完成真机回归与性能基准测试后再升级为 `v0.9.0` 正式版。

1. **拆分大型业务模块**：将 `LibraryBookingService`、`ShuYoAppStore`、`LibraryBookingPage` 拆解为独立子模块（`LibraryBookingDemoGenerator`、`LibraryBookingRecordParser`、`LibraryThereSessionClient`、`ShuYoStoreCacheCodec`、`LibraryRulesAndMapsView`），保持原有对外 API 零破坏变更。
2. **建立持续集成门禁**：新增 [ci-verify.ps1](scripts/ci-verify.ps1) 与 [.github/workflows/ci.yml](.github/workflows/ci.yml)，覆盖版本与包名一致性、路由与混淆规则校验、密钥泄露拦截、隐私政策版本同步、正式版功能隔离、单元测试、Lint 与构建。
3. **完善隐私政策与合规**：新增应用内 `PrivacyPolicyPage`、首次启动勾选同意弹窗、设置页隐私入口与撤回同意流程，以及 [PRIVACY_POLICY.md](docs/PRIVACY_POLICY.md) 与 [AGC_APPTEST_METADATA.md](docs/AGC_APPTEST_METADATA.md)，并统一显著标注“个人移植版 / 非完全复刻”。
4. **建立真机性能基准**：接入轻量 `HiTraceMeter` 封装 `PerfTrace`（7 处关键埋点），更新真机采集脚本 [profiler-ab-compare.ps1](scripts/profiler-ab-compare.ps1) 与 [PERFORMANCE_BENCHMARK.md](docs/PERFORMANCE_BENCHMARK.md)。
5. **完善签名及发行方案**：新增一键签名打包与 SHA-256 校验脚本 [release-package.ps1](scripts/release-package.ps1)、[SIGNING_AND_RELEASE.md](docs/SIGNING_AND_RELEASE.md)，并加固 `.gitignore` 防止签名密钥与产物误提交。

> 历史版本更新记录请见 [Releases 页面](https://github.com/rskzayton/ShuYoHarmony/releases)。

## 分支与工程文档

- `main` 分支：`SHU友` 正式纯净版（`com.rinzemorino.shuyo`），用于 AppTest 邀测与正式发行准备。
- `next` 分支：`SHU友 Next` 实验版（`com.rinzemorino.shuyo.next`），保留 AI 平台与实验性饭卡充值修复。
- 文档索引：[隐私政策](docs/PRIVACY_POLICY.md) · [AGC 元数据清单](docs/AGC_APPTEST_METADATA.md) · [真机性能基准](docs/PERFORMANCE_BENCHMARK.md) · [签名与发行方案](docs/SIGNING_AND_RELEASE.md)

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
| 应用名称 | `SHU友`（鸿蒙个人移植版） |
| Bundle Name | `com.rinzemorino.shuyo` |
| 当前版本 | `v0.8.5-beta.1`（`versionCode: 1000023`） |
| 目标 / 兼容 SDK | `HarmonyOS 26.0.0`（Stage 模型 / ArkUI V2） |
| 支持设备 | `phone` |
| 开源协议 | `GNU GPL v3.0`（见根目录 [LICENSE](LICENSE)） |

- 一键 CI 校验：`powershell -ExecutionPolicy Bypass -File .\scripts\ci-verify.ps1`
- 签名发行打包：`powershell -ExecutionPolicy Bypass -File .\scripts\release-package.ps1 -BuildMode release`
- Debug 构建：`devecocli build`
- 代码检查：`devecocli check lint`

## 开源许可与致谢

本项目是 [shuosc/ShuYo](https://github.com/shuosc/ShuYo) 的鸿蒙原生**个人移植版本**（并非原项目的完全复刻），沿用其 [GNU General Public License v3.0（GPL-3.0）](LICENSE) 开源协议。感谢原作者与各位贡献者们的付出。
