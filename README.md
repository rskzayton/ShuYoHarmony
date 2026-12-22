# ShuYoHarmony（SHU友 原生鸿蒙版）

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
- **校园工具箱**：课程录播与回放、空教室查询、一卡通账单（近 90 天）、三校区矢量地图与动态口令（OTP）。
- **外观与应用更新**：多套主题配色与深浅色切换；设置页内置 GitHub Releases 检查更新与 Beta 通道开关。

## `v0.8.2` 更新要点

1. **修复图书馆在线取消预约并新增提前退座**：`there.shu.edu.cn` 写请求补齐 `x-authenticity-token` CSRF 校验头，修正为 `DELETE /api/v3/bookings/{id}/cancel` 与 `PUT /api/v3/bookings/{id}/finish`；超星图书馆修正为 `GET /data/apps/seat/cancel` 与 `POST /data/apps/seat/signback`（兼容校园网直连与 WebVPN）。
2. **修复「我的预约」列表同步、时间与状态显示**：正确解析超星毫秒时间戳及状态码 `0/1/2/3/7`，已退座/已结束的历史履约记录不再误标为生效中；`there` 列表切换至 `/api/v3/my/bookings/recent`；自动清洗旧缓存脏数据并区分待签到/使用中/已结束/已取消操作按钮。
3. **新增上大校史随机小彩蛋**：内置 10 条经史料核校的上海大学校史与校园冷知识，首页底部轻巧纸条随机呈现（点「换一条」不重复随机切换），设置页底部连点版本号 3 次也可解锁完整目录弹窗。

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
| 应用名称 | `SHU友` |
| Bundle Name | `com.rsk2ayton.shuyo.harmony` |
| 当前版本 | `v0.8.2`（`versionCode: 1000017`） |
| 目标 / 兼容 SDK | `HarmonyOS 26.0.0`（Stage 模型 / ArkUI V2） |
| 支持设备 | `phone` |
| 开源协议 | `GNU GPL v3.0`（见根目录 [LICENSE](LICENSE)） |

- Debug 构建：`devecocli build`
- Release 构建：`devecocli build --build-mode release`
- 代码检查：`devecocli check lint`
- 部署运行：`devecocli run`

## 开源许可与致谢

本项目是 [shuosc/ShuYo](https://github.com/shuosc/ShuYo) 的鸿蒙原生移植版本，已获得原项目作者授权开发，并沿用其 [GNU General Public License v3.0（GPL-3.0）](LICENSE) 开源协议。感谢原作者与各位贡献者们的付出。
