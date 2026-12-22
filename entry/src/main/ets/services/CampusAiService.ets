import { http } from '@kit.NetworkKit';
import { webview } from '@kit.ArkWeb';
import { ShuYoConstants } from '../core/ShuYoConstants';
import { AuthService } from './AuthService';
import { HttpClientService, ShuYoCookieJar } from './HttpClientService';
import { ShuYoWebVpnFailure, WebVpnAuthService } from './WebVpnAuthService';

export type ShuYoAiModelKey = 'R1' | 'V3';

export interface ShuYoAiModelSpec {
  key: ShuYoAiModelKey;
  label: string;
  subtitle: string;
  shareId: string;
}

export enum ShuYoAiFailure {
  NONE = 'none',
  LOGIN_REQUIRED = 'loginRequired',
  WEBVPN_EXPIRED = 'webVpnExpired',
  UNREACHABLE = 'unreachable',
  UNCERTAIN = 'uncertain'
}

export interface ShuYoAiCodeResult {
  code: string;
  failure: ShuYoAiFailure;
  message: string;
}

export interface ShuYoAiLaunchResult {
  ok: boolean;
  failure: ShuYoAiFailure;
  message: string;
  targetUrl: string;
  useWebVpn: boolean;
  userId: string;
}

/**
 * 校内大模型平台（aiagent.shu.edu.cn FastGPT）接入与 WebVPN 持续保活服务。
 * 通过 aiagent 真实 OAuth client_id 静默换码并在原生 HTTP 内完成重定向，直达 /chat/share 对话页。
 */
export class CampusAiService {
  static readonly models: ShuYoAiModelSpec[] = [
    {
      key: 'R1',
      label: 'DeepSeek R1',
      subtitle: '深度推理',
      shareId: ShuYoConstants.dsShareIdR1
    },
    {
      key: 'V3',
      label: 'DeepSeek V3',
      subtitle: '快速对话',
      shareId: ShuYoConstants.dsShareIdV3
    }
  ];

  static getShareId(modelKey: ShuYoAiModelKey): string {
    return modelKey === 'V3' ? ShuYoConstants.dsShareIdV3 : ShuYoConstants.dsShareIdR1;
  }

  static buildAiAgentRedirectUri(modelKey: ShuYoAiModelKey): string {
    const shareId = CampusAiService.getShareId(modelKey);
    return `${ShuYoConstants.aiAgentDirectBase}/prod-api/oauth_redirect/${shareId}`;
  }

  static buildModelEntryUrl(modelKey: ShuYoAiModelKey, code: string, useWebVpn: boolean): string {
    const base = useWebVpn ? ShuYoConstants.aiAgentWebVpnBase : ShuYoConstants.aiAgentDirectBase;
    const shareId = CampusAiService.getShareId(modelKey);
    return `${base}/prod-api/oauth_redirect/${shareId}?code=${encodeURIComponent(code)}`;
  }

  static isAiAgentPageUrl(rawUrl: string): boolean {
    const host = HttpClientService.extractHost(rawUrl).toLowerCase();
    return host === ShuYoConstants.aiAgentDirectHost || host === ShuYoConstants.aiAgentWebVpnHost;
  }

  /**
   * 将直连或 WebVPN 代理形式的 aiagent 地址统一归一化到当前通道域名，保留路径与查询参数。
   */
  static normalizeAiAgentUrl(rawLocation: string, useWebVpn: boolean): string {
    const trimmed = rawLocation.trim();
    if (trimmed.length === 0) {
      return '';
    }
    const base = useWebVpn ? ShuYoConstants.aiAgentWebVpnBase : ShuYoConstants.aiAgentDirectBase;
    const resolved = HttpClientService.resolveUrl(base, trimmed);
    if (resolved.length === 0) {
      return '';
    }
    const host = HttpClientService.extractHost(resolved).toLowerCase();
    const isAiAgentHost = host === ShuYoConstants.aiAgentDirectHost ||
      host === ShuYoConstants.aiAgentWebVpnHost ||
      host === 'http-aiagent-shu-edu-cn-80.webvpn.shu.edu.cn';
    if (!isAiAgentHost) {
      return '';
    }
    const path = HttpClientService.extractPath(resolved);
    const qIdx = resolved.indexOf('?');
    const hashIdx = resolved.indexOf('#');
    let querySuffix = '';
    if (qIdx >= 0 && (hashIdx < 0 || qIdx < hashIdx)) {
      querySuffix = hashIdx > qIdx ? resolved.substring(qIdx, hashIdx) : resolved.substring(qIdx);
    }
    return `${base}${path}${querySuffix}`;
  }

  /**
   * 允许所有上海大学 HTTPS 域名（*.shu.edu.cn，含全部 *.webvpn.shu.edu.cn 代理域名）在应用内加载。
   */
  static isAllowedWebViewUrl(rawUrl: string): boolean {
    const trimmed = rawUrl.trim();
    if (trimmed.length === 0) {
      return false;
    }
    if (trimmed === 'about:blank') {
      return true;
    }
    if (!HttpClientService.isHttpsUrl(trimmed)) {
      return false;
    }
    const host = HttpClientService.extractHost(trimmed).toLowerCase();
    return host === 'shu.edu.cn' || host.endsWith('.shu.edu.cn');
  }

  static isWebVpnLoginRedirect(rawUrl: string): boolean {
    const trimmed = rawUrl.trim();
    if (!HttpClientService.isHttpsUrl(trimmed)) {
      return false;
    }
    const host = HttpClientService.extractHost(trimmed).toLowerCase();
    if (host !== 'webvpn.shu.edu.cn' && host !== 'www.webvpn.shu.edu.cn') {
      return false;
    }
    const path = HttpClientService.extractPath(trimmed).toLowerCase();
    return path === '/' || path.length === 0 || path.startsWith('/auth') || trimmed.toLowerCase().includes('returnurl=');
  }

  /**
   * 同时识别直连与 WebVPN 代理形式的统一身份认证 OAuth 跳转。
   */
  static isSsoAuthorizeRedirect(rawUrl: string): boolean {
    const trimmed = rawUrl.trim();
    if (!HttpClientService.isHttpsUrl(trimmed)) {
      return false;
    }
    const host = HttpClientService.extractHost(trimmed).toLowerCase();
    const isSsoHost = host === 'newsso.shu.edu.cn' || host === ShuYoConstants.webVpnNewssoProxyHost;
    if (!isSsoHost) {
      return false;
    }
    const path = HttpClientService.extractPath(trimmed).toLowerCase();
    return path.startsWith('/oauth/') || path.startsWith('/oauth2/');
  }

  /**
   * 将 ShuYoCookieJar 中的 webvpn-token 及 aiagent 业务 Cookie 同步写入 ArkWeb。
   */
  static async syncWebVpnCookiesToArkWeb(useWebVpn: boolean = true): Promise<boolean> {
    try {
      let wroteAny = false;
      const token = ShuYoCookieJar.getCookieValue(ShuYoConstants.webVpnPortal, 'webvpn-token').trim();
      if (token.length > 0 && !new RegExp('[\\r\\n;]').test(token)) {
        const cookieValue = `webvpn-token=${token}; Path=/; Secure`;
        const targets: string[] = [
          ShuYoConstants.webVpnPortal,
          ShuYoConstants.aiAgentWebVpnBase,
          ShuYoConstants.dsWebVpnBase
        ];
        for (let i = 0; i < targets.length; i++) {
          webview.WebCookieManager.configCookieSync(targets[i], cookieValue, false, true);
        }
        wroteAny = true;
      }

      const aiAgentBase = useWebVpn ? ShuYoConstants.aiAgentWebVpnBase : ShuYoConstants.aiAgentDirectBase;
      const aiCookieHeader = ShuYoCookieJar.headerFor(aiAgentBase);
      if (aiCookieHeader.length > 0) {
        const pairs = aiCookieHeader.split(';');
        for (let i = 0; i < pairs.length; i++) {
          const kv = pairs[i].trim();
          if (kv.length === 0 || !kv.includes('=') || new RegExp('[\\r\\n]').test(kv)) {
            continue;
          }
          webview.WebCookieManager.configCookieSync(aiAgentBase, `${kv}; Path=/; Secure`, false, true);
          wroteAny = true;
        }
      }

      if (wroteAny) {
        await webview.WebCookieManager.saveCookieAsync();
      }
      return wroteAny;
    } catch (_err) {
      return false;
    }
  }

  /**
   * 静默校验/刷新 WebVPN 会话并同步 Cookie 至 ArkWeb（供定时保活与自动续期使用）。
   */
  static async refreshWebVpnKeepAlive(forceRefresh: boolean = false): Promise<boolean> {
    if (!ShuYoCookieJar.hasCookie(ShuYoConstants.ssoBaseUrl, 'SHU_OAUTH2')) {
      return false;
    }
    if (forceRefresh) {
      WebVpnAuthService.clearSession();
    }
    const vpnRes = await WebVpnAuthService.ensureSession();
    if (vpnRes.failure !== ShuYoWebVpnFailure.NONE) {
      return false;
    }
    return CampusAiService.syncWebVpnCookiesToArkWeb(true);
  }

  /**
   * 使用 aiagent.shu.edu.cn 真实的 OAuth client_id 与 redirect_uri 静默换取授权 code。
   */
  static async exchangeSsoCode(modelKey: ShuYoAiModelKey): Promise<ShuYoAiCodeResult> {
    if (!ShuYoCookieJar.hasCookie(ShuYoConstants.ssoBaseUrl, 'SHU_OAUTH2')) {
      return {
        code: '',
        failure: ShuYoAiFailure.LOGIN_REQUIRED,
        message: '使用校内大模型需要先登录统一身份认证'
      };
    }
    const expectedRedirect = CampusAiService.buildAiAgentRedirectUri(modelKey);
    const expectedPath = `/prod-api/oauth_redirect/${CampusAiService.getShareId(modelKey)}`;
    const authUrl =
      `${ShuYoConstants.ssoBaseUrl}/oauth/authorize?response_type=code` +
      `&client_id=${encodeURIComponent(ShuYoConstants.aiAgentOAuthClientId)}` +
      `&redirect_uri=${encodeURIComponent(expectedRedirect)}` +
      `&scope=1`;
    try {
      const resp = await HttpClientService.request(
        http.RequestMethod.GET,
        authUrl,
        { 'Accept': 'text/html,application/xhtml+xml,*/*' },
        undefined,
        12000
      );
      if (resp.statusCode === 0) {
        return {
          code: '',
          failure: ShuYoAiFailure.UNREACHABLE,
          message: '暂时无法连接统一身份认证服务，请检查网络后重试'
        };
      }
      const loc = resp.location.length > 0
        ? HttpClientService.resolveUrl(authUrl, resp.location)
        : '';
      if (loc.includes('/oauth2/login/')) {
        return {
          code: '',
          failure: ShuYoAiFailure.LOGIN_REQUIRED,
          message: '统一身份认证已失效，请重新登录校园账号'
        };
      }
      if (resp.statusCode < 300 || resp.statusCode >= 400 || loc.length === 0) {
        return {
          code: '',
          failure: ShuYoAiFailure.UNCERTAIN,
          message: `统一身份认证未返回授权跳转 (${resp.statusCode})，请稍后重试`
        };
      }
      const host = HttpClientService.extractHost(loc).toLowerCase();
      const path = HttpClientService.extractPath(loc);
      const code = AuthService.extractQueryParam(loc, 'code').trim();
      if (host !== ShuYoConstants.aiAgentDirectHost || path !== expectedPath || code.length === 0) {
        return {
          code: '',
          failure: ShuYoAiFailure.UNCERTAIN,
          message: '未获取到有效的校内大模型授权凭证，请重试'
        };
      }
      return {
        code: code,
        failure: ShuYoAiFailure.NONE,
        message: ''
      };
    } catch (_err) {
      return {
        code: '',
        failure: ShuYoAiFailure.UNREACHABLE,
        message: '请求统一身份认证异常，请检查网络连接后重试'
      };
    }
  }

  /**
   * 在原生 HTTP 层静默跟进 oauth_redirect -> open/share -> /chat/share 重定向链路，
   * 直接返回携带有效 accessToken/privatekey 的 /chat/share 地址，避免 WebView 内反复跳 SSO。
   */
  static async resolveShareChatUrl(
    modelKey: ShuYoAiModelKey,
    code: string,
    useWebVpn: boolean
  ): Promise<ShuYoAiLaunchResult> {
    let nextUrl = CampusAiService.buildModelEntryUrl(modelKey, code, useWebVpn);
    for (let hop = 0; hop < 6; hop++) {
      let resp = await HttpClientService.request(
        http.RequestMethod.GET,
        nextUrl,
        { 'Accept': 'text/html,application/xhtml+xml,*/*' },
        undefined,
        12000
      );
      if (resp.statusCode === 0) {
        return {
          ok: false,
          failure: ShuYoAiFailure.UNREACHABLE,
          message: '无法连接校内大模型服务，请切换 WebVPN / 直连后重试',
          targetUrl: '',
          useWebVpn: useWebVpn,
          userId: ''
        };
      }
      if (resp.statusCode >= 300 && resp.statusCode < 400 && resp.location.length > 0) {
        const resolved = HttpClientService.resolveUrl(nextUrl, resp.location);
        if (useWebVpn && CampusAiService.isWebVpnLoginRedirect(resolved)) {
          return {
            ok: false,
            failure: ShuYoAiFailure.WEBVPN_EXPIRED,
            message: 'WebVPN 会话已失效，请点击「刷新会话」重试',
            targetUrl: '',
            useWebVpn: useWebVpn,
            userId: ''
          };
        }
        if (CampusAiService.isSsoAuthorizeRedirect(resolved)) {
          return {
            ok: false,
            failure: ShuYoAiFailure.UNCERTAIN,
            message: '校内大模型授权未通过，请点击「刷新会话」重试',
            targetUrl: '',
            useWebVpn: useWebVpn,
            userId: ''
          };
        }
        const normalized = CampusAiService.normalizeAiAgentUrl(resolved, useWebVpn);
        if (normalized.length === 0) {
          return {
            ok: false,
            failure: ShuYoAiFailure.UNCERTAIN,
            message: '校内大模型返回了意外的跳转地址，请重试',
            targetUrl: '',
            useWebVpn: useWebVpn,
            userId: ''
          };
        }
        const nextPath = HttpClientService.extractPath(normalized);
        const tokenParam = AuthService.extractQueryParam(normalized, 'accessToken').trim();
        if (nextPath === '/prod-api/open/share' && (tokenParam.length === 0 || tokenParam.toLowerCase() === 'null')) {
          return {
            ok: false,
            failure: ShuYoAiFailure.UNCERTAIN,
            message: '未能兑换有效的访问令牌，请点击「刷新会话」重试',
            targetUrl: '',
            useWebVpn: useWebVpn,
            userId: ''
          };
        }
        if (nextPath === '/chat/share') {
          if (tokenParam.length === 0 || tokenParam.toLowerCase() === 'null') {
            return {
              ok: false,
              failure: ShuYoAiFailure.UNCERTAIN,
              message: '对话地址缺少有效令牌，请重试',
              targetUrl: '',
              useWebVpn: useWebVpn,
              userId: ''
            };
          }
          const userId = AuthService.extractQueryParam(normalized, 'userId').trim();
          return {
            ok: true,
            failure: ShuYoAiFailure.NONE,
            message: '',
            targetUrl: normalized,
            useWebVpn: useWebVpn,
            userId: userId
          };
        }
        nextUrl = normalized;
        continue;
      }
      break;
    }
    return {
      ok: false,
      failure: ShuYoAiFailure.UNCERTAIN,
      message: '未能直达校内大模型对话页，请点击「刷新会话」或切换通道重试',
      targetUrl: '',
      useWebVpn: useWebVpn,
      userId: ''
    };
  }

  /**
   * 一站式准备校内大模型会话：握手 WebVPN 并同步 Cookie -> 静默换码 -> 原生层换取 /chat/share 直达链接。
   */
  static async prepareLaunch(
    modelKey: ShuYoAiModelKey,
    useWebVpn: boolean,
    forceRefreshWebVpn: boolean = false
  ): Promise<ShuYoAiLaunchResult> {
    if (!ShuYoCookieJar.hasCookie(ShuYoConstants.ssoBaseUrl, 'SHU_OAUTH2')) {
      return {
        ok: false,
        failure: ShuYoAiFailure.LOGIN_REQUIRED,
        message: '使用校内大模型需要先登录统一身份认证',
        targetUrl: '',
        useWebVpn: useWebVpn,
        userId: ''
      };
    }

    if (useWebVpn) {
      if (forceRefreshWebVpn) {
        WebVpnAuthService.clearSession();
      }
      const vpnRes = await WebVpnAuthService.ensureSession();
      if (vpnRes.failure !== ShuYoWebVpnFailure.NONE) {
        const mappedFailure = vpnRes.failure === ShuYoWebVpnFailure.UNREACHABLE
          ? ShuYoAiFailure.UNREACHABLE
          : ShuYoAiFailure.WEBVPN_EXPIRED;
        return {
          ok: false,
          failure: mappedFailure,
          message: `${vpnRes.message}（若在校园网内可切换至「直连」）`,
          targetUrl: '',
          useWebVpn: useWebVpn,
          userId: ''
        };
      }
      await CampusAiService.syncWebVpnCookiesToArkWeb(true);
    }

    const codeRes = await CampusAiService.exchangeSsoCode(modelKey);
    if (codeRes.failure !== ShuYoAiFailure.NONE || codeRes.code.length === 0) {
      return {
        ok: false,
        failure: codeRes.failure,
        message: codeRes.message,
        targetUrl: '',
        useWebVpn: useWebVpn,
        userId: ''
      };
    }

    const launchRes = await CampusAiService.resolveShareChatUrl(modelKey, codeRes.code, useWebVpn);
    if (launchRes.ok) {
      await CampusAiService.syncWebVpnCookiesToArkWeb(useWebVpn);
    }
    return launchRes;
  }
}
