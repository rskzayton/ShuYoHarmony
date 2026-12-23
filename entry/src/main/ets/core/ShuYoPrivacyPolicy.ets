export interface ShuYoPrivacySection {
  title: string;
  body: string;
}

/**
 * 应用内隐私政策元数据与声明内容（与 docs/PRIVACY_POLICY.md 保持版本同步）。
 */
export class ShuYoPrivacyPolicy {
  static readonly policyVersion: string = '2026-12-23';
  static readonly effectiveDate: string = '2026-12-23';
  static readonly appDisplayName: string = 'SHU友（鸿蒙个人移植版）';
  static readonly onlinePolicyUrl: string =
    'https://github.com/rskzayton/ShuYoHarmony/blob/main/docs/PRIVACY_POLICY.md';
  static readonly issuesUrl: string = 'https://github.com/rskzayton/ShuYoHarmony/issues';

  static readonly personalPortNotice: string =
    '本应用是基于开源项目 shuosc/ShuYo 打造的 HarmonyOS 个人移植版，非学校官方应用，也并非原项目的完全复刻。相关校园业务接口均直接连接上海大学官方系统。';

  static readonly summaryText: string =
    '我们遵循“最小必要、本地优先”原则：您的账号凭据、会话 Cookie、课表与一卡通缓存仅加密保存于设备本地（Asset Store Kit + AES-256-GCM），不会上传至开发者服务器。';

  static readonly sections: ShuYoPrivacySection[] = [
    {
      title: '一、应用性质与声明',
      body:
        '「SHU友（鸿蒙个人移植版）」（包名：com.rinzemorino.shuyo）由个人开发者维护，用于探索 HarmonyOS 原生校园服务体验。本应用不是上海大学官方出品，也并非开源社区 shuosc/ShuYo 的完全复刻版本。'
    },
    {
      title: '二、我们如何收集与使用信息',
      body:
        '• 校园统一身份认证（学号、会话 Cookie）：仅用于您主动登录时直连上海大学 newsso/jwxt/yjs/eportal/there 等官方服务及超星预约平台，以拉取课表、考试安排、学业进度、校园卡账单与图书馆预约记录。\n' +
        '• 课程表与一卡通缓存：仅在您授权登录后保存在本机应用沙箱中，用于离线查看、桌面卡片展示与课程提醒。\n' +
        '• 个性化资料（可选）：您在本地设置的自定义昵称或头像仅存储于本机，不上传任何外部服务器。\n' +
        '• 演示模式：免登录体验模式完全使用内置模拟数据，不收集真实学号或访问校园网络。'
    },
    {
      title: '三、系统权限说明',
      body:
        '• ohos.permission.INTERNET / GET_NETWORK_INFO：访问上海大学官方校园服务、超星图书馆预约以及可选的 GitHub 版本更新检查。\n' +
        '• ohos.permission.PUBLISH_AGENT_REMINDER：仅在您手动开启“上课提醒”后，用于向系统注册本地代理提醒。\n' +
        '• ohos.permission.APPROXIMATELY_LOCATION / LOCATION：仅在您主动进入“校园地图”并点击定位时使用，不会在后台持续采集位置。'
    },
    {
      title: '四、数据存储与安全保护',
      body:
        '• 敏感会话与本地业务缓存优先使用 HarmonyOS Asset Store Kit 与 AES-256-GCM 加密存储于设备本地。\n' +
        '• 开发者不运营收集学生账号密码或校园账单的中心化后端服务器。\n' +
        '• 退出登录时将清理本地会话 Cookie、加密业务缓存、自定义头像及课程提醒。'
    },
    {
      title: '五、第三方服务与网络通信',
      body:
        '• 上海大学官方平台（newsso、jwxt、yjs、eportal、there、webvpn、vod、classroom、otp 等）及超星预约系统：由您发起登录/查询后直接通信。\n' +
        '• GitHub 公开 Releases 接口：仅在您点击“检查更新”时发送不含个人身份信息的匿名请求，用于获取公开版本号。'
    },
    {
      title: '六、您的权利与撤回同意',
      body:
        '您可以随时在本页面底部点击「撤回同意并退出登录」，应用将清除隐私同意记录、退出当前账号并清理本地会话与业务缓存。撤回同意后，如需继续使用需重新阅读并同意本隐私政策。'
    },
    {
      title: '七、联系我们',
      body:
        '如您对本隐私政策或数据处理有任何疑问、建议或删除诉求，请通过开源仓库 GitHub Issues 联系开发者：\n' +
        'https://github.com/rskzayton/ShuYoHarmony/issues'
    }
  ];

  static isAcceptedVersionValid(version: string): boolean {
    return version.trim() === ShuYoPrivacyPolicy.policyVersion;
  }
}
