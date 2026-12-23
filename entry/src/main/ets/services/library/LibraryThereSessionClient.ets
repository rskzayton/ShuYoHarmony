import { http } from '@kit.NetworkKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { ShuYoConstants } from '../../core/ShuYoConstants';
import { AuthService } from '../AuthService';
import { HttpClientService, ShuYoCookieJar, ShuYoHttpResult } from '../HttpClientService';
import { JsonHelpers } from '../JsonHelpers';
import { ShuYoWebVpnFailure, WebVpnAuthService } from '../WebVpnAuthService';

export interface ShuYoVenueMeta {
  roomType: string;
  mobilePath: string;
  isThere: boolean;
  isChaoxing: boolean;
}

/** Failure taxonomy mirrored from the Flutter client's ThereFailureKind. */
export enum ShuYoThereFailure {
  NONE = 'none',
  LOGIN_REQUIRED = 'loginRequired',
  WEBVPN_EXPIRED = 'webVpnLoginRequired',
  UNREACHABLE = 'unreachable',
  UNCERTAIN = 'uncertain'
}

export interface ShuYoThereSession {
  sessionId: string;
  failure: ShuYoThereFailure;
  message: string;
}

/**
 * `there.shu.edu.cn` 场馆会话握手、SSO OAuth/WebVPN 认证与带 CSRF 头的 API 请求客户端。
 */
export class LibraryThereSessionClient {
  private static readonly venueMetaMap: Map<string, ShuYoVenueMeta> = LibraryThereSessionClient.buildVenueMetaMap();
  private static thereSessionIds: Map<string, string> = new Map<string, string>();

  private static buildVenueMetaMap(): Map<string, ShuYoVenueMeta> {
    const m = new Map<string, ShuYoVenueMeta>();
    m.set('library', { roomType: 'LIB_SEAT', mobilePath: '/mobile/libseat', isThere: true, isChaoxing: false });
    m.set('studySpace', { roomType: 'STATION', mobilePath: '/mobile/seat2021', isThere: true, isChaoxing: false });
    m.set('yanchang', { roomType: 'SEAT', mobilePath: '/mobile/seat-mgr', isThere: true, isChaoxing: false });
    m.set('scienceArt', { roomType: 'CS_SEAT', mobilePath: '/mobile/csseat', isThere: true, isChaoxing: false });
    m.set('qianweichang', { roomType: 'CX_QWC', mobilePath: '', isThere: false, isChaoxing: true });
    m.set('wenhui', { roomType: 'CX_WH', mobilePath: '', isThere: false, isChaoxing: true });
    m.set('jiading', { roomType: 'CX_JD', mobilePath: '', isThere: false, isChaoxing: true });
    return m;
  }

  static getVenueMeta(venueId: string): ShuYoVenueMeta | undefined {
    return LibraryThereSessionClient.venueMetaMap.get(venueId);
  }

  static clearSession(): void {
    LibraryThereSessionClient.thereSessionIds.clear();
    ShuYoCookieJar.clearDomain(ShuYoConstants.thereHost);
    ShuYoCookieJar.clearDomain('https-there-shu-edu-cn-443.webvpn.shu.edu.cn');
    ShuYoCookieJar.clearDomain('http-there-shu-edu-cn-80.webvpn.shu.edu.cn');
  }

  static dropCachedSession(venueId: string, useWebVpn: boolean): void {
    LibraryThereSessionClient.thereSessionIds.delete(`${venueId}|${useWebVpn ? 'vpn' : 'dir'}`);
  }

  static thereBase(useWebVpn: boolean): string {
    return useWebVpn ? ShuYoConstants.thereWebVpnBaseUrl : ShuYoConstants.thereBaseUrl;
  }

  private static normalizeThereRedirect(baseUrl: string, location: string): string {
    if (location.length === 0) {
      return '';
    }
    const resolved = HttpClientService.resolveUrl(baseUrl, location);
    if (resolved.length === 0) {
      return '';
    }
    const host = HttpClientService.extractHost(resolved).toLowerCase();
    const path = HttpClientService.extractPath(resolved);
    const qIdx = resolved.indexOf('?');
    const hashIdx = resolved.indexOf('#');
    let querySuffix = '';
    if (qIdx >= 0 && (hashIdx < 0 || qIdx < hashIdx)) {
      querySuffix = hashIdx > qIdx ? resolved.substring(qIdx, hashIdx) : resolved.substring(qIdx);
    }
    if (host === ShuYoConstants.thereHost ||
      host === 'http-there-shu-edu-cn-80.webvpn.shu.edu.cn' ||
      host === 'https-there-shu-edu-cn-443.webvpn.shu.edu.cn') {
      return `${baseUrl}${path}${querySuffix}`;
    }
    return '';
  }

  private static extractSessionIdFromHtml(html: string): string | undefined {
    const m1 = new RegExp('\\bsessionId\\s*[=:]\\s*("(?:\\\\.|[^"\\\\])*"|\'(?:\\\\.|[^\'\\\\])*\')').exec(html) ??
      new RegExp('["\']sessionId["\']\\s*:\\s*("(?:\\\\.|[^"\\\\])*"|\'(?:\\\\.|[^\'\\\\])*\')').exec(html);
    if (m1 === null || m1[1] === undefined) {
      return undefined;
    }
    const literal = m1[1];
    let session = '';
    if (literal.startsWith('"')) {
      try {
        session = JSON.parse(literal) as string;
      } catch (_err) {
        return undefined;
      }
    } else if (literal.length >= 2) {
      session = literal.substring(1, literal.length - 1);
    } else {
      return undefined;
    }
    if (session.includes('\n') || session.includes('\r') || (session.length > 0 && session.trim().length === 0)) {
      return undefined;
    }
    return session;
  }

  private static logThere(stage: string, detail: string): void {
    hilog.info(0x5348, 'ShuYoThere', '%{public}s | %{public}s', stage, detail);
  }

  private static resolveThereLocation(baseUrl: string, rawLocation: string): string {
    if (rawLocation.length === 0) {
      return '';
    }
    return HttpClientService.resolveUrl(baseUrl, rawLocation);
  }

  private static isWeChatRedirect(statusCode: number, location: string): boolean {
    if (statusCode < 300 || statusCode >= 400 || location.length === 0) {
      return false;
    }
    const host = HttpClientService.extractHost(location).toLowerCase();
    return host === 'open.weixin.qq.com' ||
      host === 'weixin.qq.com' ||
      host === 'https-open-weixin-qq-com-443.webvpn.shu.edu.cn';
  }

  private static isWebVpnPortalRedirect(location: string): boolean {
    if (location.length === 0) {
      return false;
    }
    const host = HttpClientService.extractHost(location).toLowerCase();
    return host === 'webvpn.shu.edu.cn' || host === 'www.webvpn.shu.edu.cn';
  }

  private static isThereLoginRedirect(baseUrl: string, statusCode: number, location: string): boolean {
    if (statusCode === 401) {
      return true;
    }
    if (statusCode < 300 || statusCode >= 400 || location.length === 0) {
      return false;
    }
    const host = HttpClientService.extractHost(location).toLowerCase();
    const baseHost = HttpClientService.extractHost(baseUrl).toLowerCase();
    const path = HttpClientService.extractPath(location);
    if (host === baseHost && (path === '/login' || path === '/login-oauth2')) {
      return true;
    }
    return host.endsWith('.shu.edu.cn') &&
      (path.startsWith('/oauth/') || path.startsWith('/oauth2/') || path === '/login');
  }

  static withGatewayCookie(requestUrl: string, headers: Record<string, string>): Record<string, string> {
    const host = HttpClientService.extractHost(requestUrl).toLowerCase();
    if (!host.endsWith('.webvpn.shu.edu.cn')) {
      return headers;
    }
    if (ShuYoCookieJar.getCookieValue(requestUrl, 'webvpn-token').length > 0) {
      return headers;
    }
    const portalToken = ShuYoCookieJar.getCookieValue(ShuYoConstants.webVpnPortal, 'webvpn-token');
    if (portalToken.length === 0) {
      return headers;
    }
    const jarCookie = ShuYoCookieJar.headerFor(requestUrl);
    headers['Cookie'] = jarCookie.length > 0
      ? `webvpn-token=${portalToken}; ${jarCookie}`
      : `webvpn-token=${portalToken}`;
    return headers;
  }

  private static async completeThereSsoOAuth(
    baseUrl: string,
    useWebVpn: boolean
  ): Promise<ShuYoThereSession> {
    const unreachableFail: ShuYoThereSession = {
      sessionId: '',
      failure: ShuYoThereFailure.UNREACHABLE,
      message: '暂时无法连接预约系统 · 校外请开启 WebVPN 或连接校园网'
    };
    const webVpnExpired: ShuYoThereSession = {
      sessionId: '',
      failure: ShuYoThereFailure.WEBVPN_EXPIRED,
      message: 'WebVPN 会话已失效 · 请关闭 WebVPN 直连校园网，或重新登录 WebVPN'
    };
    if (!ShuYoCookieJar.hasCookie(ShuYoConstants.ssoBaseUrl, 'SHU_OAUTH2')) {
      return {
        sessionId: '',
        failure: ShuYoThereFailure.LOGIN_REQUIRED,
        message: '图书馆预约需要登录统一身份认证 · 请先在首页完成登录'
      };
    }

    try {
      const loginUrl = `${baseUrl}/login?from=web`;
      const loginResp = await HttpClientService.request(
        http.RequestMethod.GET,
        loginUrl,
        LibraryThereSessionClient.withGatewayCookie(loginUrl, { 'Accept': 'application/json,text/html,*/*' }),
        undefined,
        12000
      );
      const loginLoc = LibraryThereSessionClient.resolveThereLocation(loginUrl, loginResp.location);
      LibraryThereSessionClient.logThere(
        'oauth/login',
        `status=${loginResp.statusCode} hasLoc=${loginLoc.length > 0}`
      );
      if (useWebVpn && LibraryThereSessionClient.isWebVpnPortalRedirect(loginLoc)) {
        return webVpnExpired;
      }
      if (loginResp.statusCode < 300 || loginResp.statusCode >= 400 || loginLoc.length === 0) {
        return {
          sessionId: '',
          failure: loginResp.statusCode === 0 ? ShuYoThereFailure.UNREACHABLE : ShuYoThereFailure.UNCERTAIN,
          message: loginResp.statusCode === 0
            ? unreachableFail.message
            : '图书馆预约暂时无法启动登录，请稍后重试'
        };
      }
      const state = AuthService.extractQueryParam(loginLoc, 'state').trim();
      if (state.length === 0) {
        return {
          sessionId: '',
          failure: ShuYoThereFailure.UNCERTAIN,
          message: '图书馆预约未返回授权参数 · 请稍后重试'
        };
      }

      const authUrl =
        `${ShuYoConstants.ssoBaseUrl}/oauth/authorize?response_type=code` +
        `&client_id=${encodeURIComponent(ShuYoConstants.targetThere.clientId)}` +
        `&redirect_uri=${encodeURIComponent(ShuYoConstants.targetThere.redirectUri)}` +
        `&scope=${encodeURIComponent(ShuYoConstants.targetThere.scope)}` +
        `&state=${encodeURIComponent(state)}`;
      const ssoResp = await HttpClientService.request(
        http.RequestMethod.GET,
        authUrl,
        { 'Accept': 'text/html,application/xhtml+xml,*/*' },
        undefined,
        12000
      );
      const ssoLoc = LibraryThereSessionClient.resolveThereLocation(authUrl, ssoResp.location);
      LibraryThereSessionClient.logThere(
        'oauth/sso',
        `status=${ssoResp.statusCode} hasLoc=${ssoLoc.length > 0}`
      );
      if (ssoLoc.includes('/oauth2/login/')) {
        return {
          sessionId: '',
          failure: ShuYoThereFailure.LOGIN_REQUIRED,
          message: '统一身份认证已失效 · 请在「设置」退出后重新登录校园账号'
        };
      }
      if (ssoResp.statusCode < 300 || ssoResp.statusCode >= 400 || ssoLoc.length === 0) {
        return {
          sessionId: '',
          failure: ssoResp.statusCode === 0 ? ShuYoThereFailure.UNREACHABLE : ShuYoThereFailure.UNCERTAIN,
          message: '统一身份认证未返回预约授权回调 · 请稍后重试'
        };
      }
      const callbackUrl = LibraryThereSessionClient.normalizeThereRedirect(baseUrl, ssoLoc);
      if (callbackUrl.length === 0) {
        return {
          sessionId: '',
          failure: ShuYoThereFailure.UNCERTAIN,
          message: '图书馆预约授权回调地址不受信任 · 请重试'
        };
      }
      const returnedState = AuthService.extractQueryParam(callbackUrl, 'state');
      if (HttpClientService.extractPath(callbackUrl) !== '/login-oauth2' ||
        AuthService.extractQueryParam(callbackUrl, 'code').length === 0 ||
        returnedState !== state) {
        return {
          sessionId: '',
          failure: ShuYoThereFailure.UNCERTAIN,
          message: '图书馆预约授权回调无效或状态不匹配 · 请重试'
        };
      }

      const cbResp = await HttpClientService.request(
        http.RequestMethod.GET,
        callbackUrl,
        LibraryThereSessionClient.withGatewayCookie(callbackUrl, { 'Accept': 'text/html,application/xhtml+xml,*/*' }),
        undefined,
        12000
      );
      const cbLoc = LibraryThereSessionClient.resolveThereLocation(callbackUrl, cbResp.location);
      LibraryThereSessionClient.logThere(
        'oauth/callback',
        `status=${cbResp.statusCode} hasLoc=${cbLoc.length > 0}`
      );
      if (useWebVpn && LibraryThereSessionClient.isWebVpnPortalRedirect(cbLoc)) {
        return webVpnExpired;
      }
      if (cbResp.statusCode < 300 || cbResp.statusCode >= 400 || cbLoc.length === 0) {
        return {
          sessionId: '',
          failure: ShuYoThereFailure.UNCERTAIN,
          message: '图书馆预约未能建立业务会话 · 请重试'
        };
      }

      let nextUrl = LibraryThereSessionClient.normalizeThereRedirect(baseUrl, cbLoc);
      if (nextUrl.length === 0 || HttpClientService.extractPath(nextUrl) !== '/web') {
        return {
          sessionId: '',
          failure: ShuYoThereFailure.UNCERTAIN,
          message: '图书馆预约授权跳转路径异常 · 请重试'
        };
      }

      for (let hop = 0; hop < 4; hop++) {
        const pageResp = await HttpClientService.request(
          http.RequestMethod.GET,
          nextUrl,
          LibraryThereSessionClient.withGatewayCookie(nextUrl, { 'Accept': 'text/html,application/xhtml+xml,*/*' }),
          undefined,
          12000
        );
        const hopLoc = LibraryThereSessionClient.resolveThereLocation(nextUrl, pageResp.location);
        LibraryThereSessionClient.logThere(
          'oauth/web',
          `hop=${hop} status=${pageResp.statusCode} hasLoc=${hopLoc.length > 0}`
        );
        if (useWebVpn && LibraryThereSessionClient.isWebVpnPortalRedirect(hopLoc)) {
          return webVpnExpired;
        }
        if (pageResp.statusCode === 200) {
          return { sessionId: '', failure: ShuYoThereFailure.NONE, message: '' };
        }
        if (pageResp.statusCode >= 300 && pageResp.statusCode < 400 && hopLoc.length > 0) {
          const normalizedHop = LibraryThereSessionClient.normalizeThereRedirect(baseUrl, hopLoc);
          if (normalizedHop.length === 0) {
            return {
              sessionId: '',
              failure: ShuYoThereFailure.UNCERTAIN,
              message: '图书馆预约授权跳转目标不受信任 · 请重试'
            };
          }
          const hopPath = HttpClientService.extractPath(normalizedHop);
          if (hopPath.startsWith('/login')) {
            return {
              sessionId: '',
              failure: ShuYoThereFailure.UNCERTAIN,
              message: '图书馆预约会话兑换失败 · 请重试'
            };
          }
          nextUrl = normalizedHop;
        } else {
          break;
        }
      }
      return {
        sessionId: '',
        failure: ShuYoThereFailure.UNCERTAIN,
        message: '图书馆预约登录跳转次数过多 · 请稍后重试'
      };
    } catch (_err) {
      return unreachableFail;
    }
  }

  private static async probeThereEntry(
    venueId: string,
    useWebVpn: boolean,
    withWeComHeader: boolean
  ): Promise<ShuYoHttpResult> {
    const meta = LibraryThereSessionClient.venueMetaMap.get(venueId);
    const baseUrl = LibraryThereSessionClient.thereBase(useWebVpn);
    const entryUrl = meta !== undefined ? `${baseUrl}${meta.mobilePath}` : baseUrl;
    const headers: Record<string, string> = {
      'Accept': 'application/json,text/html,*/*'
    };
    if (withWeComHeader) {
      headers['X-Requested-With'] = 'com.tencent.wework';
    }
    return HttpClientService.request(
      http.RequestMethod.GET,
      entryUrl,
      LibraryThereSessionClient.withGatewayCookie(entryUrl, headers),
      undefined,
      12000
    );
  }

  private static async verifyThereProfile(
    venueId: string,
    sessionId: string,
    useWebVpn: boolean
  ): Promise<ShuYoThereFailure> {
    const profileJson = await LibraryThereSessionClient.thereApiGet(
      venueId,
      sessionId,
      useWebVpn,
      '/api/v3/my/profile'
    );
    if (profileJson === undefined) {
      return ShuYoThereFailure.UNCERTAIN;
    }
    const profileData = JsonHelpers.asObject(profileJson['data']);
    if (profileData === undefined || JsonHelpers.str(profileData, 'id', '').trim().length === 0) {
      return ShuYoThereFailure.LOGIN_REQUIRED;
    }
    if (JsonHelpers.bool(profileData, 'isAnonymous', false)) {
      return ShuYoThereFailure.LOGIN_REQUIRED;
    }
    return ShuYoThereFailure.NONE;
  }

  static async ensureThereSession(venueId: string, useWebVpn: boolean): Promise<ShuYoThereSession> {
    const meta = LibraryThereSessionClient.venueMetaMap.get(venueId);
    if (meta === undefined || !meta.isThere) {
      return { sessionId: '', failure: ShuYoThereFailure.UNCERTAIN, message: '该场馆暂不支持实时空位查询' };
    }
    const cacheKey = `${venueId}|${useWebVpn ? 'vpn' : 'dir'}`;
    const existing = LibraryThereSessionClient.thereSessionIds.get(cacheKey);
    if (existing !== undefined) {
      return { sessionId: existing, failure: ShuYoThereFailure.NONE, message: '' };
    }

    const baseUrl = LibraryThereSessionClient.thereBase(useWebVpn);
    const entryUrl = `${baseUrl}${meta.mobilePath}`;
    const webVpnExpired: ShuYoThereSession = {
      sessionId: '',
      failure: ShuYoThereFailure.WEBVPN_EXPIRED,
      message: 'WebVPN 会话已失效 · 请关闭 WebVPN 直连校园网，或重新登录 WebVPN'
    };

    if (useWebVpn) {
      const vpn = await WebVpnAuthService.ensureSession();
      if (vpn.failure !== ShuYoWebVpnFailure.NONE) {
        LibraryThereSessionClient.logThere(
          'webvpn/failed',
          `room=${meta.roomType} kind=${vpn.failure}`
        );
        if (vpn.failure === ShuYoWebVpnFailure.LOGIN_REQUIRED) {
          return {
            sessionId: '',
            failure: ShuYoThereFailure.WEBVPN_EXPIRED,
            message: `${vpn.message} · 也可关闭 WebVPN 用校园网直连`
          };
        }
        return {
          sessionId: '',
          failure: vpn.failure === ShuYoWebVpnFailure.UNREACHABLE
            ? ShuYoThereFailure.UNREACHABLE
            : ShuYoThereFailure.UNCERTAIN,
          message: `${vpn.message} · 也可关闭 WebVPN 用校园网直连`
        };
      }
    }

    let resp: ShuYoHttpResult;
    try {
      resp = await LibraryThereSessionClient.probeThereEntry(venueId, useWebVpn, true);
    } catch (_err) {
      LibraryThereSessionClient.logThere('entry/unreachable', `room=${meta.roomType} transport=${useWebVpn ? 'webvpn' : 'direct'}`);
      return {
        sessionId: '',
        failure: ShuYoThereFailure.UNREACHABLE,
        message: '暂时无法连接预约系统 · 校外请点「开 WebVPN」或连接校园网'
      };
    }
    let location = LibraryThereSessionClient.resolveThereLocation(entryUrl, resp.location);
    if (LibraryThereSessionClient.isWeChatRedirect(resp.statusCode, location)) {
      LibraryThereSessionClient.logThere(
        'entry/wecom-retry',
        `room=${meta.roomType} status=${resp.statusCode}`
      );
      try {
        resp = await LibraryThereSessionClient.probeThereEntry(venueId, useWebVpn, false);
      } catch (_err) {
        return {
          sessionId: '',
          failure: ShuYoThereFailure.UNREACHABLE,
          message: '暂时无法连接预约系统 · 校外请点「开 WebVPN」或连接校园网'
        };
      }
      location = LibraryThereSessionClient.resolveThereLocation(entryUrl, resp.location);
    }
    if (useWebVpn && LibraryThereSessionClient.isWebVpnPortalRedirect(location)) {
      return webVpnExpired;
    }

    const initialWeChatRedirect = LibraryThereSessionClient.isWeChatRedirect(resp.statusCode, location);
    const anonymous = resp.body.includes('"isAnonymous":true') || resp.body.includes("'isAnonymous':true");
    if (initialWeChatRedirect || anonymous || LibraryThereSessionClient.isThereLoginRedirect(baseUrl, resp.statusCode, location)) {
      if (initialWeChatRedirect) {
        LibraryThereSessionClient.logThere('entry/wechat-pre-oauth', `room=${meta.roomType}`);
      }
      const oauthRes = await LibraryThereSessionClient.completeThereSsoOAuth(baseUrl, useWebVpn);
      if (oauthRes.failure !== ShuYoThereFailure.NONE) {
        return oauthRes;
      }
      try {
        resp = await LibraryThereSessionClient.probeThereEntry(venueId, useWebVpn, true);
        location = LibraryThereSessionClient.resolveThereLocation(entryUrl, resp.location);
        if (LibraryThereSessionClient.isWeChatRedirect(resp.statusCode, location)) {
          resp = await LibraryThereSessionClient.probeThereEntry(venueId, useWebVpn, false);
          location = LibraryThereSessionClient.resolveThereLocation(entryUrl, resp.location);
        }
      } catch (_err) {
        return {
          sessionId: '',
          failure: ShuYoThereFailure.UNREACHABLE,
          message: '暂时无法连接预约系统 · 校外请点「开 WebVPN」或连接校园网'
        };
      }
      if (useWebVpn && LibraryThereSessionClient.isWebVpnPortalRedirect(location)) {
        return webVpnExpired;
      }
      if (LibraryThereSessionClient.isWeChatRedirect(resp.statusCode, location)) {
        LibraryThereSessionClient.logThere('entry/wechat-after-oauth', `room=${meta.roomType} status=${resp.statusCode}`);
        return {
          sessionId: '',
          failure: ShuYoThereFailure.UNCERTAIN,
          message: '预约入口仍跳转至微信授权，当前客户端暂时无法完成该认证'
        };
      }
    }

    if (resp.statusCode !== 200) {
      LibraryThereSessionClient.logThere(
        'entry/failed',
        `room=${meta.roomType} status=${resp.statusCode} transport=${useWebVpn ? 'webvpn' : 'direct'}`
      );
      return {
        sessionId: '',
        failure: resp.statusCode === 0 ? ShuYoThereFailure.UNREACHABLE : ShuYoThereFailure.UNCERTAIN,
        message: resp.statusCode === 0
          ? '暂时无法连接预约系统 · 请连接校园网或开启 WebVPN 后重试'
          : `预约入口返回 HTTP ${resp.statusCode} · 请检查校园网或 WebVPN 后重试`
      };
    }
    if (resp.body.includes('"isAnonymous":true') || resp.body.includes("'isAnonymous':true")) {
      return {
        sessionId: '',
        failure: ShuYoThereFailure.LOGIN_REQUIRED,
        message: '图书馆预约需要登录校园账号'
      };
    }
    const sessionId = LibraryThereSessionClient.extractSessionIdFromHtml(resp.body);
    if (sessionId === undefined) {
      return {
        sessionId: '',
        failure: ShuYoThereFailure.UNCERTAIN,
        message: '预约页面未返回可识别的会话 · 请稍后重试'
      };
    }
    const verified = await LibraryThereSessionClient.verifyThereProfile(venueId, sessionId, useWebVpn);
    if (verified !== ShuYoThereFailure.NONE) {
      LibraryThereSessionClient.logThere(
        'entry/profile',
        `room=${meta.roomType} result=${verified}`
      );
      return {
        sessionId: '',
        failure: verified,
        message: verified === ShuYoThereFailure.LOGIN_REQUIRED
          ? '预约系统未确认登录状态 · 请重新登录校园账号'
          : '预约系统暂时无法确认会话 · 请稍后重试'
      };
    }
    LibraryThereSessionClient.thereSessionIds.set(cacheKey, sessionId);
    LibraryThereSessionClient.logThere(
      'entry/ok',
      `room=${meta.roomType} transport=${useWebVpn ? 'webvpn' : 'direct'} ` +
        `mode=${sessionId.length > 0 ? 'header' : 'cookie'}`
    );
    return { sessionId: sessionId, failure: ShuYoThereFailure.NONE, message: '' };
  }

  static extractThereCsrfToken(rawCookieValue: string): string {
    const trimmed = rawCookieValue.trim();
    if (trimmed.length === 0) {
      return '';
    }
    let decoded = '';
    try {
      decoded = decodeURIComponent(trimmed);
    } catch (_err) {
      return '';
    }
    if (decoded.length === 0 || decoded.includes('\r') || decoded.includes('\n')) {
      return '';
    }
    return decoded;
  }

  static buildThereHeaders(
    venueId: string,
    sessionId: string,
    useWebVpn: boolean,
    method: http.RequestMethod,
    requestUrl?: string
  ): Record<string, string> {
    const meta = LibraryThereSessionClient.venueMetaMap.get(venueId)!;
    const baseUrl = LibraryThereSessionClient.thereBase(useWebVpn);
    const headers: Record<string, string> = {
      'Accept': 'application/json,text/html,*/*',
      'Content-Type': 'application/json',
      'x-room-type': meta.roomType,
      'x-hys-platform': 'UNDEFINE',
      'x-lang': 'zh',
      'X-Requested-With': 'com.tencent.wework',
      'Referer': `${baseUrl}${meta.mobilePath}`
    };
    if (sessionId.length > 0) {
      headers['x-hys-session'] = sessionId;
    }
    if (method !== http.RequestMethod.GET &&
      method !== http.RequestMethod.HEAD &&
      method !== http.RequestMethod.OPTIONS) {
      headers['Origin'] = baseUrl;
      const rawToken = ShuYoCookieJar.getCookieValue(requestUrl ?? baseUrl, 'authenticityToken');
      const csrfToken = LibraryThereSessionClient.extractThereCsrfToken(rawToken);
      if (csrfToken.length > 0) {
        headers['x-authenticity-token'] = csrfToken;
      }
    }
    return headers;
  }

  static async thereApiGet(
    venueId: string,
    sessionId: string,
    useWebVpn: boolean,
    pathWithQuery: string
  ): Promise<Record<string, Object> | undefined> {
    const baseUrl = LibraryThereSessionClient.thereBase(useWebVpn);
    const requestUrl = `${baseUrl}${pathWithQuery}`;
    const headers = LibraryThereSessionClient.withGatewayCookie(
      requestUrl,
      LibraryThereSessionClient.buildThereHeaders(venueId, sessionId, useWebVpn, http.RequestMethod.GET)
    );
    const resp = await HttpClientService.request(
      http.RequestMethod.GET,
      requestUrl,
      headers,
      undefined,
      12000
    );
    const route = pathWithQuery.split('?')[0];
    if (resp.statusCode === 401 || resp.statusCode === 403 || resp.statusCode === 302) {
      LibraryThereSessionClient.dropCachedSession(venueId, useWebVpn);
      LibraryThereSessionClient.logThere('api/session-lost', `route=${route} status=${resp.statusCode}`);
      return undefined;
    }
    if (resp.statusCode !== 200) {
      LibraryThereSessionClient.logThere('api/failed', `route=${route} status=${resp.statusCode}`);
      return undefined;
    }
    const obj = JsonHelpers.parseObject(resp.body);
    if (obj === undefined) {
      LibraryThereSessionClient.logThere('api/unparsable', `route=${route} chars=${resp.body.length}`);
      return undefined;
    }
    const code = JsonHelpers.num(obj, 'code', -1);
    if (code !== 0) {
      const message = JsonHelpers.str(obj, 'warnMessage', JsonHelpers.str(obj, 'message', ''));
      LibraryThereSessionClient.logThere('api/rejected', `route=${route} code=${code} msg=${message.length}`);
      return undefined;
    }
    return obj;
  }
}
