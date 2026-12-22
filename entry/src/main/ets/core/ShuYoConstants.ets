import { ShanghaiClock } from './ShanghaiClock';

export interface ShuYoClassPeriod {
  period: number;
  startTime: string;
  endTime: string;
}

export interface ShuYoWeComOAuthTarget {
  kind: string;
  clientId: string;
  clientName: string;
  scope: string;
  redirectUri: string;
  generateState: boolean;
}

export class ShuYoConstants {
  static readonly appVersion: string = '0.8.3';
  static readonly buildNumber: number = 42;
  static readonly bundleName: string = 'com.rsk2ayton.shuyo.harmony';
  static readonly userAgent: string =
    'Mozilla/5.0 (Linux; Android 14; Pixel 7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Mobile Safari/537.36';

  static readonly jwxtBaseUrl: string = 'https://jwxt.shu.edu.cn';
  static readonly jwxtHost: string = 'jwxt.shu.edu.cn';
  static readonly jwxtScheduleIndexPath: string =
    '/jwglxt/kbcx/xskbcx_cxXskbcxIndex.html?gnmkdm=N2151&layout=default';
  static readonly jwxtScheduleDataPath: string =
    '/jwglxt/kbcx/xskbcx_cxXsgrkb.html?gnmkdm=N2151';
  static readonly jwxtExamIndexPath: string =
    '/jwglxt/kwgl/kscx_cxXsksxxIndex.html?gnmkdm=N358105&layout=default';
  static readonly jwxtExamQueryPath: string =
    '/jwglxt/kwgl/kscx_cxXsksxxIndex.html?doType=query&gnmkdm=N358105';

  static readonly yjsHost: string = 'yjs.shu.edu.cn';
  static readonly yjsBaseUrl: string = 'https://yjs.shu.edu.cn';

  static readonly ssoBaseUrl: string = 'https://newsso.shu.edu.cn';
  static readonly tenantId: string = '上海大学';

  static readonly webVpnPortal: string = 'https://webvpn.shu.edu.cn';
  static readonly webVpnUserInfo: string = 'https://webvpn.shu.edu.cn/api/access/user/info';
  static readonly webVpnCallback: string = 'https://webvpn.shu.edu.cn/callback/oauth2';
  static readonly webVpnCallbackPath: string = '/callback/oauth2';
  static readonly webVpnUserInfoPath: string = '/api/access/user/info';
  static readonly webVpnAuthStart: string = '/api/access/auth/start';
  static readonly webVpnAuthFinish: string = '/api/access/auth/finish';
  static readonly webVpnNewssoProxyHost: string = 'https-newsso-shu-edu-cn-443.webvpn.shu.edu.cn';
  static readonly webVpnExternalIdFallback: string = 'YJrvSXWl';

  static readonly classroomDirectHost: string = 'classroom.cc.shu.edu.cn';
  static readonly classroomDirectBase: string = 'https://classroom.cc.shu.edu.cn';
  static readonly classroomWebVpnHost: string =
    'https-classroom-cc-shu-edu-cn-443.webvpn.shu.edu.cn';
  static readonly classroomWebVpnBase: string =
    'https://https-classroom-cc-shu-edu-cn-443.webvpn.shu.edu.cn';

  static readonly otpDirectHost: string = 'otp.shu.edu.cn';
  static readonly otpWebVpnHost: string = 'https-otp-shu-edu-cn-443.webvpn.shu.edu.cn';
  static readonly otpLandingPath: string = '/Default.aspx';

  static readonly eportalHost: string = 'eportal.shu.edu.cn';
  static readonly eportalBaseUrl: string = 'https://eportal.shu.edu.cn';

  static readonly vodDirectHost: string = 'vod.cc.shu.edu.cn';
  static readonly vodDirectBase: string = 'https://vod.cc.shu.edu.cn';
  static readonly vodWebVpnHost: string = 'https-vod-cc-shu-edu-cn-443.webvpn.shu.edu.cn';
  static readonly vodWebVpnBase: string = 'https://https-vod-cc-shu-edu-cn-443.webvpn.shu.edu.cn';
  static readonly vodCasHost: string = 'vrm.cc.shu.edu.cn';
  static readonly vodCasWebVpnHost: string = 'https-vrm-cc-shu-edu-cn-443.webvpn.shu.edu.cn';
  static readonly vodMediaHost: string = 'vrmvod.cc.shu.edu.cn';
  static readonly vodMediaPort: number = 40443;
  static readonly vodMediaWebVpnHost: string = 'https-vrmvod-cc-shu-edu-cn-40443.webvpn.shu.edu.cn';
  static readonly vodLiveHost: string = 'rtc.cc.shu.edu.cn';
  static readonly vodLivePort: number = 32001;
  static readonly vodLiveWebVpnHost: string = 'https-rtc-cc-shu-edu-cn-32001.webvpn.shu.edu.cn';
  static readonly vodApiPath: string = '/jy-application-resourcemanage';
  static readonly vodUiPath: string = '/jy-application-resourcemanage-ui';

  static readonly thereHost: string = 'there.shu.edu.cn';
  static readonly thereBaseUrl: string = 'https://there.shu.edu.cn';
  static readonly thereWebVpnBaseUrl: string = 'https://https-there-shu-edu-cn-443.webvpn.shu.edu.cn';
  static readonly dsDirectHost: string = 'ds.shu.edu.cn';
  static readonly dsDirectBase: string = 'https://ds.shu.edu.cn';
  static readonly dsWebVpnHost: string = 'https-ds-shu-edu-cn-443.webvpn.shu.edu.cn';
  static readonly dsWebVpnBase: string = 'https://https-ds-shu-edu-cn-443.webvpn.shu.edu.cn';
  static readonly aiAgentDirectHost: string = 'aiagent.shu.edu.cn';
  static readonly aiAgentDirectBase: string = 'https://aiagent.shu.edu.cn';
  static readonly aiAgentWebVpnHost: string = 'https-aiagent-shu-edu-cn-443.webvpn.shu.edu.cn';
  static readonly aiAgentWebVpnBase: string = 'https://https-aiagent-shu-edu-cn-443.webvpn.shu.edu.cn';
  static readonly dsOAuthClientId: string = 're0owG1g776ng2eix7x3o8sa20W6OdA2';
  static readonly dsOAuthRedirectUri: string = 'https://ds.shu.edu.cn/login';
  static readonly aiAgentOAuthClientId: string = '8x7Cd65F6o2463A2g31026ho7Pmz26A2';
  static readonly dsShareIdR1: string = 'rjla9q8p3w7rrmqj9b24cth6';
  static readonly dsShareIdV3: string = '49imnzpquhvt2gnj8xqxmcch';
  static readonly chaoxingBaseUrl: string = 'https://office.chaoxing.com';
  static readonly chaoxingFidEnc: string = '00bae7f2bdea485a';
  static readonly clientBackendBaseUrl: string = 'https://api.shuyo.work';

  static readonly weComAppId: string = 'wxa8dea949443de641';
  static readonly weComAgentId: string = '1000059';
  static readonly weComRedirectUri: string = 'https://newsso.shu.edu.cn/oauth/wecom/qrcode';
  static readonly weComQrConnectBase: string = 'https://open.work.weixin.qq.com/wwopen/sso/qrConnect';
  static readonly weComConfirmBase: string = 'https://open.work.weixin.qq.com/wwopen/sso/confirm2';
  static readonly weComLongPollBase: string = 'https://open.work.weixin.qq.com/wwopen/sso/l/qrConnect';

  static readonly targetAcademic: ShuYoWeComOAuthTarget = {
    kind: 'academic',
    clientId: 'Km5t225E8KECKQ6ZDm5K2P6aS2459Cua',
    clientName: '本科生教务系统',
    scope: 'jw',
    redirectUri: 'https://jwxt.shu.edu.cn/sso/shulogin',
    generateState: true
  };

  static readonly targetWebVpn: ShuYoWeComOAuthTarget = {
    kind: 'webVpn',
    clientId: 'nn7sbb22j2tKE100T024tEp42777p755',
    clientName: 'WebVPN 访问控制系统',
    scope: '',
    redirectUri: 'https://webvpn.shu.edu.cn/callback/oauth2',
    generateState: false
  };

  static readonly targetCampusCard: ShuYoWeComOAuthTarget = {
    kind: 'campusCard',
    clientId: 'WUHWfrntnWYHZfzQ5QvXUCVy',
    clientName: '校园卡查询',
    scope: '1',
    redirectUri: 'https://eportal.shu.edu.cn/login',
    generateState: false
  };

  static readonly targetThere: ShuYoWeComOAuthTarget = {
    kind: 'there',
    clientId: 'eDrd-M0i0WoSWRxk7ShDC1n-fbS7jRvi',
    clientName: '图书馆预约',
    scope: '1',
    redirectUri: 'https://there.shu.edu.cn/login-oauth2',
    generateState: false
  };

  static readonly targetChaoxing: ShuYoWeComOAuthTarget = {
    kind: 'chaoxing',
    clientId: 'mK5y895566T96v8Z52z5M3J85K8Miv38',
    clientName: '超星图书馆预约',
    scope: '',
    redirectUri: 'https://zhstsg-jx.5read.com/oauthlogin/loginByCodeSchoolid?schoolid=2434&type=xxt',
    generateState: false
  };

  static readonly weekdayLabels: string[] = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];

  static readonly classPeriods: ShuYoClassPeriod[] = [
    { period: 1, startTime: '08:00', endTime: '08:45' },
    { period: 2, startTime: '08:55', endTime: '09:40' },
    { period: 3, startTime: '10:00', endTime: '10:45' },
    { period: 4, startTime: '10:55', endTime: '11:40' },
    { period: 5, startTime: '13:00', endTime: '13:45' },
    { period: 6, startTime: '13:55', endTime: '14:40' },
    { period: 7, startTime: '15:00', endTime: '15:45' },
    { period: 8, startTime: '15:55', endTime: '16:40' },
    { period: 9, startTime: '18:00', endTime: '18:45' },
    { period: 10, startTime: '18:55', endTime: '19:40' },
    { period: 11, startTime: '20:00', endTime: '20:45' },
    { period: 12, startTime: '20:55', endTime: '21:40' }
  ];

  static getPeriodTimeText(startSec: number, endSec: number): string {
    if (startSec < 1 || startSec > ShuYoConstants.classPeriods.length) {
      return '';
    }
    const endIdx = Math.min(Math.max(endSec, startSec), ShuYoConstants.classPeriods.length);
    const start = ShuYoConstants.classPeriods[startSec - 1].startTime;
    const end = ShuYoConstants.classPeriods[endIdx - 1].endTime;
    return `${start}-${end}`;
  }

  static isClassroomExternalAccessOpen(): boolean {
    const shanghaiHour = ShanghaiClock.nowParts().hour;
    return shanghaiHour >= 7 && shanghaiHour < 23;
  }
}
