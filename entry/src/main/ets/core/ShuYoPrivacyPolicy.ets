export interface ShuYoPrivacySection {
  title: string;
  body: string;
}

/**
 * 应用内隐私政策元数据与声明内容（与 docs/PRIVACY_POLICY.md 保持版本同步）。
 */
export class ShuYoPrivacyPolicy {
  // Generated from docs/PRIVACY_POLICY.md by scripts/sync-privacy.py.
  static readonly policyVersion: string = '2026-12-24';
  static readonly effectiveDate: string = '2026-12-24';
  static readonly appDisplayName: string = 'SHU友（鸿蒙个人移植版）';
  static readonly onlinePolicyUrl: string = 'https://rskzayton.github.io/ShuYoHarmony/privacy/';
  static readonly issuesUrl: string = 'https://github.com/rskzayton/ShuYoHarmony/issues';
  static readonly personalPortNotice: string = '本应用由个人开发者 rskzayton 基于开源项目 shuosc/ShuYo 制作，是 HarmonyOS 个人移植版，非上海大学或上游社区官方发布，也并非原项目的完全复刻。';
  static readonly summaryText: string = '开发者没有自建校园业务服务器。应用在本机保存部分数据，并按功能连接学校和第三方服务。发布真实课评涉及向第三方提供学号和教务会话标识，请先阅读第三节。';

  static readonly sections: ShuYoPrivacySection[] = [
    {
      title: '一、适用范围与登录',
      body:
        '本政策适用于 SHU友 正式版（com.rinzemorino.shuyo）和配套网站。演示模式使用示例数据，无需输入校园账号。加载公告、打开外部网页等操作仍可能联网。\n\n' +
        '使用统一身份认证时，应用将你输入的学号、密码及所需验证码提交给上海大学认证系统（newsso.shu.edu.cn），使用返回的身份信息和会话 Cookie 登录、维持会话及同步数据。选择企业微信扫码时，腾讯企业微信（open.work.weixin.qq.com）与学校处理授权请求、二维码、扫码确认信息和登录结果。请勿转发二维码或授权链接。\n\n' +
        '通过学校 WebVPN（webvpn.shu.edu.cn）访问时，应用还会使用本机生成的设备标识和认证会话。拒绝提供登录所需信息将无法查询本人真实数据。'
    },
    {
      title: '二、校园服务使用哪些信息',
      body:
        '教务与学习。应用通过上海大学本科生、研究生教务等系统（jwxt.shu.edu.cn、yjs.shu.edu.cn 等）获取学号、姓名、课程、教师、教室、考试安排、成绩和修读进度，用于课表、考试和学业展示。空教室查询、公告、动态口令和课程录播会访问相应校方服务（classroom.cc.shu.edu.cn、there.shu.edu.cn、otp.shu.edu.cn、vod.cc.shu.edu.cn 等），按需使用会话、校区、日期、教室或课程信息。\n\n' +
        '校园一卡通。应用通过学校门户（eportal.shu.edu.cn）获取卡片状态、余额、消费时间、商户与金额，用于显示账单和消费统计。账单可能反映消费习惯与活动轨迹，请妥善保管。\n\n' +
        '图书馆。学校图书馆与超星预约平台（office.chaoxing.com）按需处理身份认证信息、预约会话、场馆、座位、时间和预约记录，用于查询、预约和管理座位。'
    },
    {
      title: '三、第三方课评与单独授权',
      body:
        '课评由独立第三方服务 api.shuyo.work 提供。浏览和搜索会按需向其请求课程、教师及评价信息，发送搜索词、课程或评价单元标识等查询条件。浏览无需同意发布时的身份核验。\n\n' +
        '提交真实评价前，应用会单独征求你的同意。需要核验身份或更新短期评课令牌时，应用会向该服务发送学号、教务会话标识（本科 JSESSIONID 及可能存在的路由标记 route，研究生 GS_SESSIONID）、教务系统来源、设备平台 HarmonyOS 和用户主动发起标记，以核验在籍身份并取得令牌。会话标识代表登录状态，泄露可能导致账号被冒用。\n\n' +
        '应用使用评课令牌向该服务提交评价单元、评分和问卷选项。拒绝授权会取消真实评价的提交，不影响浏览。授权记录保存在本机，后续提交可能再次核验。退出登录会清除本地评课令牌并重置授权，已提交的内容仍由评课服务管理。'
    },
    {
      title: '四、设备权限与可选功能',
      body:
        '网络（ohos.permission.INTERNET、ohos.permission.GET_NETWORK_INFO）用于访问上述服务、获取公告、判断网络状态和检查更新。联网服务通常会接收 IP 地址、请求时间及必要的客户端信息。\n\n' +
        '位置（ohos.permission.APPROXIMATELY_LOCATION、ohos.permission.LOCATION）用于你在校园地图中主动定位时，在本机地图上标注大致或精确位置。精确位置可能暴露行踪。仅在前台使用，拒绝后仍可浏览地图。\n\n' +
        '课程提醒（ohos.permission.PUBLISH_AGENT_REMINDER）用于开启提醒后向系统注册课程时间和提醒内容。桌面卡片会展示课表，锁屏通知和桌面可能被旁人看见。可关闭提醒、移除卡片或在系统设置中管理权限。\n\n' +
        '头像和分享。你选择的头像和昵称保存在本机。使用系统相册选图时，应用读取你选择的图片。主动复制课表、公告、授权链接等会写入系统剪贴板。导入时应用解析你粘贴的课表内容。分享前请检查课程、地点、时间和其他个人信息。'
    },
    {
      title: '五、存储、保护与保留期限',
      body:
        '应用使用 HarmonyOS Asset Store Kit 和 AES-256-GCM 保护本机敏感会话及主要业务缓存。偏好设置、同意记录、昵称、头像和桌面卡片等数据按功能在本机保存。会话用于维持登录，可能到期失效。缓存会随同步更新，也可按第七节清理。部分设置会保留至重置或清除应用数据。\n\n' +
        '学校、超星、企业微信和独立课评服务分别管理其系统中的记录，具体保存地点、期限和删除方式请向相应提供方核实。清理手机上的数据不会删除这些记录。开发者无法代你注销校园账号。'
    },
    {
      title: '六、网站、版本检查与反馈',
      body:
        '点击检查更新时，应用会访问 GitHub Releases 获取公开版本信息。网站由 GitHub Pages 静态托管，无登录表单，不嵌入第三方统计或广告。访问网站、仓库或公开议题时，GitHub 可能处理 IP 地址、访问时间和浏览器信息，相关数据可能在境外处理。\n\n' +
        '通过邮件反馈时，开发者会使用你的邮箱地址、来信内容和你提供的必要附件来处理请求并回复。邮件由 Outlook 等邮件服务商传递和存储，可能涉及境外处理。开发者仅在处理请求和履行法定义务所需的期限内保留相关来信，之后删除或匿名化。请不要发送密码、验证码、会话凭据或完整账单。'
    },
    {
      title: '七、访问、更正、删除与撤回',
      body:
        '你可以查看应用中展示的资料，在「设置与外观」修改昵称、更换头像或选择「清除本地缓存」。清缓存会保留登录状态和课表合集。若要清理本机账号数据，请选择「退出当前会话 / 重新选择身份」并确认退出登录。\n\n' +
        '在「设置与外观 → 隐私政策」选择「撤回同意并退出登录」并确认，可删除本机隐私同意记录，退出账号并清理会话、主要业务缓存、昵称及自定义头像。撤回不影响此前基于同意开展的处理。你也可以通过系统设置清除应用数据。自行分享、复制或另存的内容需要另行清理。\n\n' +
        '申请查阅、复制、更正、删除开发者持有的信息或撤回相关同意，请发邮件说明请求和涉及的功能。我们会在必要范围内核实身份，回复处理结果或说明限制。学校记录、图书馆预约及已发布的课评请联系对应服务方。需要协助查找渠道时可联系开发者。'
    },
    {
      title: '八、未成年人、更新与联系',
      body:
        '本应用面向高校用户。未成年人请在监护人指导下阅读和使用。未满十四周岁请勿提交个人信息。监护人如发现相关情况，可联系开发者协助处理。\n\n' +
        '若处理目的、方式或信息范围发生变化，我们会更新政策版本及日期，并依法履行告知和征求同意的义务。\n\n' +
        '开发者 rskzayton。客服与隐私申请邮箱 shuyoharmony@outlook.com。GitHub Issues 对所有人公开，仅用于不含个人信息的建议和问题。\n\n' +
        '在线隐私政策 https://rskzayton.github.io/ShuYoHarmony/privacy/\n\n' +
        '隐私权利与数据删除 https://rskzayton.github.io/ShuYoHarmony/privacy-rights/'
    }
  ];
  // End generated policy.

  static isAcceptedVersionValid(version: string): boolean {
    return version.trim() === ShuYoPrivacyPolicy.policyVersion;
  }
}
