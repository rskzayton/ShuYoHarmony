import { http } from '@kit.NetworkKit';
import { ShuYoConstants } from '../core/ShuYoConstants';
import { ShuYoOtpToken } from '../models/ShuYoModels';
import { AuthService } from './AuthService';
import { HttpClientService, ShuYoCookieJar, ShuYoHttpResult } from './HttpClientService';
import { ShuYoWebVpnFailure, WebVpnAuthService } from './WebVpnAuthService';

export class OtpTokenService {
  private static readonly otpClientId: string = '05Q1L8woQK5350aK1U5o5GKh411ar3h1';
  private static readonly otpRegisteredRedirectUri: string = 'https://otp.shu.edu.cn//Callback.aspx';
  private static readonly otpScope: string = 'read write';
  private static readonly maxHops: number = 8;

  static fetchDemoToken(): ShuYoOtpToken {
    const period = 30;
    const nowSec = Math.floor(Date.now() / 1000);
    const rotation = Math.floor(nowSec / period);
    const remaining = period - (nowSec % period);
    const rawCode = String((rotation * 7919 + 123456) % 1000000);
    const padded = rawCode.padStart(6, '0');
    return {
      code: padded,
      account: 'DEMO0001',
      remaining: remaining,
      period: period
    };
  }

  static mapOtpUrl(rawUrl: string, useWebVpn: boolean): string {
    const upgraded = HttpClientService.upgradeShuHttpUrl(rawUrl);
    if (!HttpClientService.isHttpsUrl(upgraded)) {
      return '';
    }
    const host = HttpClientService.extractHost(upgraded).toLowerCase();
    if (host !== ShuYoConstants.otpDirectHost && host !== ShuYoConstants.otpWebVpnHost) {
      return '';
    }
    const targetHost = useWebVpn ? ShuYoConstants.otpWebVpnHost : ShuYoConstants.otpDirectHost;
    const origin = HttpClientService.extractOrigin(upgraded);
    if (origin.length === 0) {
      return '';
    }
    let suffix = upgraded.substring(origin.length);
    if (suffix.length === 0) {
      suffix = '/';
    } else if (suffix.startsWith('//')) {
      suffix = suffix.replace(new RegExp('^/+'), '/');
    }
    return `https://${targetHost}${suffix}`;
  }

  static extractRefreshTarget(
    refreshHeader: string | undefined,
    baseUrl: string,
    useWebVpn: boolean
  ): string {
    if (refreshHeader === undefined || refreshHeader.trim().length === 0) {
      return '';
    }
    const match = new RegExp('url\\s*=\\s*(.+)$', 'i').exec(refreshHeader.trim());
    if (match === null || match.length < 2) {
      return '';
    }
    const rawValue = match[1].trim().replace(new RegExp('^["\']|["\']$', 'g'), '').trim();
    if (rawValue.length === 0) {
      return '';
    }
    const baseScheme = HttpClientService.extractOrigin(baseUrl);
    const resolved = rawValue.startsWith('//') && baseScheme.length > 0
      ? HttpClientService.resolveUrl(baseUrl, rawValue.replace(new RegExp('^/+'), '/'))
      : HttpClientService.resolveUrl(baseUrl, rawValue);
    if (resolved.length === 0) {
      return '';
    }
    return OtpTokenService.mapOtpUrl(resolved, useWebVpn);
  }

  private static async sendOtpRequest(
    url: string,
    useWebVpn: boolean,
    isSso: boolean = false
  ): Promise<ShuYoHttpResult> {
    const headers: Record<string, string> = {
      'Accept': 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
      'Accept-Language': 'zh-CN,zh;q=0.9'
    };
    if (isSso) {
      headers['Referer'] = ShuYoConstants.ssoBaseUrl;
      headers['Origin'] = ShuYoConstants.ssoBaseUrl;
    }
    const resp = await HttpClientService.request(http.RequestMethod.GET, url, headers, undefined, 15000);
    if (useWebVpn && !isSso && resp.statusCode >= 300 && resp.statusCode < 400 && resp.location.length > 0) {
      const nextUrl = HttpClientService.resolveUrl(url, resp.location);
      if (nextUrl.length > 0 && HttpClientService.isWebVpnGatewayLoginUrl(nextUrl)) {
        throw new Error('WebVPN 会话已失效，请重新登录统一身份认证后重试');
      }
    }
    return resp;
  }

  private static extractRedirectState(resp: ShuYoHttpResult): string {
    if (resp.statusCode < 300 || resp.statusCode >= 400 || resp.location.length === 0) {
      return '';
    }
    return AuthService.extractQueryParam(resp.location, 'state').trim();
  }

  private static parseResponseToken(resp: ShuYoHttpResult): ShuYoOtpToken | undefined {
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      return undefined;
    }
    return OtpTokenService.parseHtml(resp.body, resp.headers['refresh']);
  }

  static async fetchLiveToken(useWebVpn: boolean): Promise<ShuYoOtpToken> {
    const targetHost = useWebVpn ? ShuYoConstants.otpWebVpnHost : ShuYoConstants.otpDirectHost;
    const entryUrl = `https://${targetHost}/`;
    const landingUrl = `https://${targetHost}${ShuYoConstants.otpLandingPath}`;

    if (useWebVpn) {
      const vpn = await WebVpnAuthService.ensureSession();
      if (vpn.failure !== ShuYoWebVpnFailure.NONE) {
        throw new Error(vpn.message.length > 0 ? vpn.message : 'WebVPN 网关认证失败，请先登录统一身份认证');
      }
    }

    const probeResp = await OtpTokenService.sendOtpRequest(entryUrl, useWebVpn, false);
    const directToken = OtpTokenService.parseResponseToken(probeResp);
    if (directToken !== undefined) {
      return directToken;
    }

    let state = OtpTokenService.extractRedirectState(probeResp);
    if (state.length === 0) {
      const landingProbe = await OtpTokenService.sendOtpRequest(landingUrl, useWebVpn, false);
      const landingToken = OtpTokenService.parseResponseToken(landingProbe);
      if (landingToken !== undefined) {
        return landingToken;
      }
      state = OtpTokenService.extractRedirectState(landingProbe);
    }

    if (state.length === 0) {
      throw new Error('暂时无法获取动态口令登录状态，请稍后重试');
    }

    if (!ShuYoCookieJar.hasCookie(ShuYoConstants.ssoBaseUrl, 'SHU_OAUTH2')) {
      throw new Error('动态口令会话未登录或已过期，请先登录统一身份认证');
    }

    const authorizeUrl =
      `${ShuYoConstants.ssoBaseUrl}/oauth/authorize?response_type=code` +
      `&client_id=${encodeURIComponent(OtpTokenService.otpClientId)}` +
      `&redirect_uri=${encodeURIComponent(OtpTokenService.otpRegisteredRedirectUri)}` +
      `&scope=${encodeURIComponent(OtpTokenService.otpScope)}` +
      `&state=${encodeURIComponent(state)}`;
    const authResp = await OtpTokenService.sendOtpRequest(authorizeUrl, useWebVpn, true);
    if (authResp.statusCode < 300 || authResp.statusCode >= 400 || authResp.location.length === 0) {
      throw new Error('动态口令授权失败，请稍后重试');
    }
    if (authResp.location.includes('/oauth2/login/')) {
      throw new Error('动态口令会话未登录或已过期，请先登录统一身份认证');
    }

    const rawCallback = HttpClientService.resolveUrl(authorizeUrl, authResp.location);
    const cbHost = HttpClientService.extractHost(rawCallback).toLowerCase();
    const cbPath = HttpClientService.extractPath(rawCallback).toLowerCase();
    if (!HttpClientService.isHttpsUrl(rawCallback) ||
      (cbHost !== ShuYoConstants.otpDirectHost && cbHost !== ShuYoConstants.otpWebVpnHost) ||
      !cbPath.endsWith('/callback.aspx') ||
      AuthService.extractQueryParam(rawCallback, 'code').length === 0) {
      throw new Error('动态口令登录授权异常，请稍后重试');
    }

    let current = OtpTokenService.mapOtpUrl(rawCallback, useWebVpn);
    if (current.length === 0) {
      throw new Error('动态口令回调地址异常，请稍后重试');
    }

    let finalResp: ShuYoHttpResult | undefined = undefined;
    for (let hop = 0; hop < OtpTokenService.maxHops; hop++) {
      const resp = await OtpTokenService.sendOtpRequest(current, useWebVpn, false);
      if (resp.statusCode >= 300 && resp.statusCode < 400 && resp.location.length > 0) {
        const resolved = HttpClientService.resolveUrl(current, resp.location);
        const mapped = OtpTokenService.mapOtpUrl(resolved, useWebVpn);
        if (mapped.length === 0) {
          throw new Error('动态口令页面跳转异常，请稍后重试');
        }
        current = mapped;
        continue;
      }
      const refreshNext = OtpTokenService.extractRefreshTarget(resp.headers['refresh'], current, useWebVpn);
      if (refreshNext.length > 0) {
        current = refreshNext;
        continue;
      }
      finalResp = resp;
      break;
    }

    if (finalResp !== undefined) {
      const cbToken = OtpTokenService.parseResponseToken(finalResp);
      if (cbToken !== undefined) {
        return cbToken;
      }
    }

    const finalLandingResp = await OtpTokenService.sendOtpRequest(landingUrl, useWebVpn, false);
    const finalToken = OtpTokenService.parseResponseToken(finalLandingResp);
    if (finalToken !== undefined) {
      return finalToken;
    }
    throw new Error('动态口令会话未登录或已过期，请先登录统一身份认证');
  }

  static parseHtml(html: string, refreshHeader?: string): ShuYoOtpToken | undefined {
    const codeMatch = new RegExp('id=["\']DataList1_LabelNum_\\d+["\'][^>]*>\\s*(\\d{4,8})\\s*<').exec(html);
    if (codeMatch === null || codeMatch[1].length !== 6) {
      return undefined;
    }
    const accMatch = new RegExp('id=["\']DataList1_LabelAccount_\\d+["\'][^>]*>\\s*([^<]*?)\\s*<').exec(html);
    const remMatch = new RegExp('let\\s+remainingSeconds\\s*=\\s*(\\d+)\\s*;').exec(html);
    const perMatch = new RegExp('const\\s+totalSeconds\\s*=\\s*(\\d+)\\s*;').exec(html);

    const period = perMatch !== null ? parseInt(perMatch[1], 10) : 30;
    let remaining = period;
    if (refreshHeader !== undefined && refreshHeader.trim().length > 0) {
      const h = parseInt(refreshHeader.trim(), 10);
      if (Number.isFinite(h)) {
        remaining = h;
      }
    } else if (remMatch !== null) {
      remaining = parseInt(remMatch[1], 10);
    }
    const clampedRemaining = Math.min(Math.max(remaining, 0), period);

    return {
      code: codeMatch[1],
      account: accMatch !== null ? accMatch[1].trim() : '',
      remaining: clampedRemaining,
      period: period
    };
  }

  static formatGroupedCode(code: string): string {
    if (code.length === 6) {
      return `${code.substring(0, 3)} ${code.substring(3)}`;
    }
    return code;
  }
}
