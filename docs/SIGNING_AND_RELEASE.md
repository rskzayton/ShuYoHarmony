# 签名与正式发行方案（v0.9.0）

## 1. 分支与包名矩阵

| 分支 | 应用名称 | 包名 (`bundleName`) | 内容定位 | 分发渠道 |
|---|---|---|---|---|
| `main` | `SHU友`（个人移植版） | `com.rinzemorino.shuyo` | 纯净正式版（已剔除 AI 平台、实验性饭卡充值与支付 `querySchemes`） | 华为 AppTest 邀测 / 应用市场审核准备 |
| `next` | `SHU友 Next` | `com.rinzemorino.shuyo.next` | 探索测试版（保留 AI 平台与自定义金额充值修复） | 内部调试与新特性验证 |

> **注意**：两条分支使用不同的 `bundleName`，需要在华为 AGC 中分别创建应用与对应签名 Profile（`.p7b`），严禁混用签名配置文件。

## 2. 签名密钥与安全规范

以下文件及目录已写入 `.gitignore`，**绝对禁止提交至 Git 仓库**：

- `/.sign/`（含本地 `.sign/sign-config.json5`）
- `*.p12`、`*.jks`、`*.keystore`（签名密钥库）
- `*.cer`、`*.p7b`、`*.csr`（证书、Profile 与证书请求文件）
- `/dist/`（发行产物输出目录）
- `/profiler_results/`（真机性能采集输出）

建议将 Release 签名材料离线加密备份（例如密码管理器 + 独立加密压缩包），并在 CI 静态门禁中自动拦截任何意外暂存的签名文件。

## 3. 正式版发布与 AppTest 上传流程

1. 确认当前分支为 `main`，工作区干净。
2. 确认版本号已在以下 3 处同步更新（`ci-verify.ps1` 会自动校验）：
   - `AppScope/app.json5` (`versionName`、`versionCode`、`bundleName`)
   - `entry/oh-package.json5` (`version`)
   - `entry/src/main/ets/core/ShuYoConstants.ets` (`appVersion`、`buildNumber`、`bundleName`)
3. 确认 `.sign/sign-config.json5` 绑定了 `com.rinzemorino.shuyo` 的正式/测试 Profile。
4. 运行一键发行打包脚本：

```powershell
# Release 正式签名包
powershell -ExecutionPolicy Bypass -File .\scripts\release-package.ps1 -BuildMode release

# Debug 调试签名包（本地安装/真机回归）
powershell -ExecutionPolicy Bypass -File .\scripts\release-package.ps1 -BuildMode debug
```

脚本会依次执行：
1. `scripts/ci-verify.ps1 -SkipBuild`（静态合规检查 + 本地单元测试 + Lint 检查）
2. 校验 `.sign/sign-config.json5` 包名匹配
3. 执行签名构建
4. 将签名产物拷贝至 `dist/v<version>/` 并生成 `SHA256SUMS.txt`

5. 前往华为 AppGallery Connect → **分发 → 邀请测试（AppTest）**：
   - 上传 `dist/v0.9.0/` 中生成的已签名 `.app` / `.hap` 产物；
   - 按 [AGC_APPTEST_METADATA.md](file:///D:/Rsk2ayton_Workplace/ShuYoHarmony/docs/AGC_APPTEST_METADATA.md) 填写应用名称、介绍、隐私政策链接与审核备注（明确注明“个人移植版，并非完全复刻”，并提供演示模式入口说明）。

## 4. 发版前检查清单

- [ ] `scripts/ci-verify.ps1` 全绿（静态门禁 PASS、0 失败用例、0 lint error、构建成功）。
- [ ] `docs/PRIVACY_POLICY.md` 与 `ShuYoPrivacyPolicy.ets` 版本号一致且外网可正常打开。
- [ ] 首次启动勾选隐私政策后，演示模式与真实登录均可正常工作。
- [ ] 已在「设置 → 隐私政策」验证「撤回同意并退出登录」能清理本地缓存并返回引导页。
- [ ] `dist/v<version>/SHA256SUMS.txt` 已校验无误，且未将历史 `.hap`/`.app` 或 `.sign/` 提交到仓库。
- [ ] 已准备 ≥3 张不含真实学号/姓名的真机清晰竖屏截图。
