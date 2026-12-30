# ShuYoHarmony（SHU友 · 鸿蒙个人移植版）

![Language](https://img.shields.io/badge/Language-ArkTS-0080FF) ![Platform](https://img.shields.io/badge/Platform-HarmonyOS-0A59F7) ![License](https://img.shields.io/badge/License-GPL--3.0-green)

基于开源项目 [shuosc/ShuYo](https://github.com/shuosc/ShuYo) 移植的上海大学校园一站式服务原生 HarmonyOS 应用，采用 ArkTS 与 ArkUI 状态管理 V2 开发。

> **声明**：本应用为**个人移植版**，非上海大学官方出品，也**并非原开源项目的完全复刻**。

> [!IMPORTANT]
> **包名变更声明**：由于近期准备上架 AppTest 邀测，应用包名已由 `com.rsk2ayton.shuyo.harmony` 更改为 `com.rinzemorino.shuyo`。旧版本用户升级时需卸载原包后重新安装，请注意提前备份数据。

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

## `v0.9.2` 更新要点

> 正式纯净版（`com.rinzemorino.shuyo`），在 `v0.9.2-beta.1` 基础上修复通知公告详情页展示异常并合入 `main` 主分支。

1. **修复通知公告详情页展示异常（#3）**：关闭半模态系统悬浮 `showClose`，改在文档流顶部绘制标题栏与关闭按钮；标题独占全宽自然换行，「来源 · 日期」与操作按钮拆分为两行并支持 `Flex` 自动换行，避免裁切或遮挡。同时过滤 HTML 隐藏图片、追踪像素及小尺寸内联图标（如 26px 菱形项目符号图），保留 `◆ ` 列表前缀与原文顺序，并按图片声明/实际尺寸约束展示。
2. **SHU TRANSIT OS 数字导视主题与首次开屏确认弹窗（同步自 `next`）**：本版为新尝试的视觉与交互主题，灵感源于**莫斯科地铁**与**大阪轨道交通**，融合了上海地铁（校区与评课线路色）、圣彼得堡/北京地铁配色以及物理级 Solari 机械翻页课表、列车进站下节课播报动效等其他交通元素；首次打开 `v0.9.2` 时会弹出新主题确认说明（支持蓝色「确认」保留或红色「切换主题」一键跳转切换），设置页同时提供减弱动效开关。
3. **继承 `v0.9.1` 正式纯净版全部功能与适配**：课程评价排序与专业课/专选课分类、多形态响应式适配（`BreakpointType` / `WindowAdaptiveState`）、隐私官网与合规同步、图书馆/Store 模块拆分及 CI 门禁（不含额外未稳定接口/域名、AI 平台与实验性充值）。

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
| Bundle Name | `com.rinzemorino.shuyo`（原 `com.rsk2ayton.shuyo.harmony`） |
| 当前版本 | `v0.9.2`（`versionCode: 1000026`） |
| 目标 / 兼容 SDK | `HarmonyOS 26.0.0`（Stage 模型 / ArkUI V2） |
| 支持设备 | `phone`（含折叠屏 / 阔折叠）、`tablet` |
| 开源协议 | `GNU GPL v3.0`（见根目录 [LICENSE](LICENSE)） |

- 一键 CI 校验：`powershell -ExecutionPolicy Bypass -File .\scripts\ci-verify.ps1`
- 签名发行打包：`powershell -ExecutionPolicy Bypass -File .\scripts\release-package.ps1 -BuildMode release`
- Debug 构建：`devecocli build`
- 代码检查：`devecocli check lint`

## 开源许可与致谢

本项目是 [shuosc/ShuYo](https://github.com/shuosc/ShuYo) 的鸿蒙原生**个人移植版本**（并非原项目的完全复刻），沿用其 [GNU General Public License v3.0（GPL-3.0）](LICENSE) 开源协议。感谢原作者与各位贡献者们的付出。
