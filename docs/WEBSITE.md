# SHU友 静态官网与上架网址

网站面向正式版 `com.rinzemorino.shuyo`。网页位于 `site/`，直接打开 `site/index.html` 即可离线检查。目录中的示例课表使用虚构数据。网站无需自建服务器、数据库或 Node.js 项目。

## 华为后台填写

下表是以仓库 `rskzayton/ShuYoHarmony` 发布到默认 GitHub Pages 域名后的目标地址。请在部署完成并确认两个隐私网址均可直接访问后再填写。后台选择「自定义隐私政策」。

| 字段 | 目标地址 |
| --- | --- |
| 隐私政策网址 | https://rskzayton.github.io/ShuYoHarmony/privacy/ |
| 隐私权利 | https://rskzayton.github.io/ShuYoHarmony/privacy-rights/ |
| 用户协议 | https://rskzayton.github.io/ShuYoHarmony/terms/ |
| 应用官网 | https://rskzayton.github.io/ShuYoHarmony/ |
| 意见反馈 | https://rskzayton.github.io/ShuYoHarmony/feedback/ |
| 客服与隐私邮箱 | shuyoharmony@outlook.com |

## 首次部署

1. 核对开发者信息、客服邮箱能否收信、政策及用户协议的生效日期、邮件留存安排和第三方服务说明。应用的在线政策入口会打开上表中的网址。若改变域名或路径，请一并更新应用、网页和资料中的链接。
2. 在仓库 **Settings → Pages → Build and deployment → Source** 选择 **GitHub Actions**。确保仓库允许 Actions，且 GitHub Pages 可用。
3. 确认 `python scripts/sync-privacy.py --check` 通过。检查待提交的改动，仅提交要发布的文件。网站相关文件包括 `site/`、`.github/workflows/pages.yml`、`scripts/sync-privacy.py`、`docs/PRIVACY_POLICY.md` 与 `entry/src/main/ets/core/ShuYoPrivacyPolicy.ets`。首次提交请同时检查应用的引导和评课授权文案。发布前先核对本地尚未推送的提交。
4. 网站相关改动推送至 `main` 后会触发部署。若文件已在远端，进入 **Actions → Deploy GitHub Pages → Run workflow** 并选择 `main`。工作流会检查政策同步，仅上传五页 HTML 和四个静态资源。实验分支不会触发发布。
5. 等待部署完成，在未登录的手机浏览器和目标用户网络中访问上表链接，确认无登录要求、无 404、正文可读且政策版本与应用一致。GitHub Pages 在不同网络的可达性可能不同。确认可用后再提交 AGC。上线前请同步更新待分发的安装包。
6. 用真机检查首次启动、升级后的政策确认、撤回后返回引导页、评课拒绝与授权流程。重新构建前生成的安装包不会自动包含本次文案变更。

## 维护政策

`docs/PRIVACY_POLICY.md` 是正文来源。请保留一级标题、版本、日期和两段摘要，以二级标题划分章节，段落间空一行。正文使用纯文本，不插入 HTML。运行以下命令需要 Python 3.10 或更高版本，无需安装其他依赖。

```text
python scripts/sync-privacy.py
python scripts/sync-privacy.py --check
```

第一条命令更新应用政策类中标记的文本区域和网页的正文。第二条只校验，不写文件。新增权限时请补充用途和触发场景。更改政策版本或联系信息时，还需核对用户协议、隐私权利页、反馈页、页尾、引导文案和 AGC 清单。

用户协议、隐私权利、反馈页和首页可直接编辑对应 HTML。新增公开资源时请同步调整 Pages 工作流中的上传清单。隐私申请走邮件，公开议题仅限不含个人信息的反馈。
