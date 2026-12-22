import { rcp } from '@kit.RemoteCommunicationKit';
import { http } from '@kit.NetworkKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { util } from '@kit.ArkTS';
import { ShuYoConstants } from '../core/ShuYoConstants';
import { SecureStorageService } from './SecureStorageService';
import { JsonHelpers } from './JsonHelpers';

export interface ShuYoHttpResult {
  statusCode: number;
  body: string;
  headers: Record<string, string>;
  location: string;
}

export interface ShuYoStoredCookie {
  name: string;
  value: string;
  domain: string;
  path: string;
  expiresAt?: number;
  secure?: boolean;
}

export class ShuYoCookieJar {
  private static readonly storageKey: string = 'shuyo_cookie_jar_v1';
  private static entries: ShuYoStoredCookie[] = [];
  private static loaded: boolean = false;
  private static persistTimerId: number = -1;

  static ensureLoaded(): void {
    if (ShuYoCookieJar.loaded) {
      return;
    }
    ShuYoCookieJar.loaded = true;
    const raw = SecureStorageService.getString(ShuYoCookieJar.storageKey, '');
    if (raw.length === 0) {
      return;
    }
    const nowMs = Date.now();
    const list = JsonHelpers.parseArray(raw);
    const out: ShuYoStoredCookie[] = [];
    for (let i = 0; i < list.length; i++) {
      const obj = JsonHelpers.asObject(list[i]);
      if (obj === undefined) {
        continue;
      }
      const name = JsonHelpers.str(obj, 'name');
      const val = JsonHelpers.str(obj, 'value');
      const domain = JsonHelpers.str(obj, 'domain');
      const path = JsonHelpers.str(obj, 'path', '/');
      const exp = JsonHelpers.num(obj, 'expiresAt', 0);
      const secureFlag = JsonHelpers.bool(obj, 'secure', false);
      if (exp > 0 && exp <= nowMs) {
        continue;
      }
      if (name.length > 0 && domain.length > 0 && val.length > 0 &&
        HttpClientService.isValidCookieDomain(domain) &&
        !ShuYoCookieJar.hasControlOrSeparator(name, true) &&
        !ShuYoCookieJar.hasControlOrSeparator(val, false)) {
        const entry: ShuYoStoredCookie = exp > 0
          ? { name: name, value: val, domain: domain, path: path, expiresAt: exp, secure: secureFlag }
          : { name: name, value: val, domain: domain, path: path, secure: secureFlag };
        out.push(entry);
      }
    }
    ShuYoCookieJar.entries = out;
  }

  private static cancelPersistTimer(): void {
    if (ShuYoCookieJar.persistTimerId !== -1) {
      clearTimeout(ShuYoCookieJar.persistTimerId);
      ShuYoCookieJar.persistTimerId = -1;
    }
  }

  /**
   * 立即同步持久化 CookieJar（用于登出或域名清理）。
   */
  static persist(): void {
    ShuYoCookieJar.cancelPersistTimer();
    SecureStorageService.setString(ShuYoCookieJar.storageKey, JSON.stringify(ShuYoCookieJar.entries));
  }

  /**
   * 防抖 250ms 合并刷盘，异步写入 AssetStore，避免多跳重定向期间阻塞主线程。
   */
  private static schedulePersist(): void {
    ShuYoCookieJar.cancelPersistTimer();
    ShuYoCookieJar.persistTimerId = setTimeout(() => {
      ShuYoCookieJar.persistTimerId = -1;
      SecureStorageService.setStringAsync(
        ShuYoCookieJar.storageKey,
        JSON.stringify(ShuYoCookieJar.entries)
      ).catch(() => {});
    }, 250);
  }

  static clearAll(): void {
    ShuYoCookieJar.cancelPersistTimer();
    ShuYoCookieJar.entries = [];
    ShuYoCookieJar.loaded = true;
    SecureStorageService.remove(ShuYoCookieJar.storageKey);
  }

  static clearDomain(domain: string): void {
    ShuYoCookieJar.ensureLoaded();
    const target = domain.toLowerCase();
    const next: ShuYoStoredCookie[] = [];
    for (let i = 0; i < ShuYoCookieJar.entries.length; i++) {
      const item = ShuYoCookieJar.entries[i];
      if (!ShuYoCookieJar.domainMatches(target, item.domain)) {
        next.push(item);
      }
    }
    ShuYoCookieJar.entries = next;
    ShuYoCookieJar.persist();
  }

  private static upsertCookieInMemory(cookie: ShuYoStoredCookie, expired: boolean): void {
    const next: ShuYoStoredCookie[] = [];
    for (let i = 0; i < ShuYoCookieJar.entries.length; i++) {
      const item = ShuYoCookieJar.entries[i];
      if (item.name === cookie.name && item.domain === cookie.domain && item.path === cookie.path) {
        continue;
      }
      next.push(item);
    }
    if (!expired && cookie.value.length > 0 && cookie.value !== 'deleteMe') {
      next.push(cookie);
    }
    ShuYoCookieJar.entries = next;
  }

  static setCookie(cookie: ShuYoStoredCookie): void {
    ShuYoCookieJar.ensureLoaded();
    ShuYoCookieJar.upsertCookieInMemory(cookie, false);
    ShuYoCookieJar.persist();
  }

  private static isSensitiveCookieName(name: string): boolean {
    const lower = name.toLowerCase();
    return lower === 'shu_oauth2' ||
      lower === 'webvpn-token' ||
      lower === 'gs_sessionid' ||
      lower === 'jsessionid';
  }

  private static hasControlOrSeparator(value: string, isName: boolean): boolean {
    if (new RegExp('[\\r\\n\\x00;]').test(value)) {
      return true;
    }
    if (isName && new RegExp('[=\\s]').test(value)) {
      return true;
    }
    return false;
  }

  static saveFromRcpCookies(url: string, cookies: rcp.ResponseCookie[]): void {
    const host = HttpClientService.extractHost(url).toLowerCase();
    if (host.length === 0 || cookies.length === 0) {
      return;
    }
    const isHttpsReq = HttpClientService.isHttpsUrl(url);
    ShuYoCookieJar.ensureLoaded();
    const fallbackPath = host === ShuYoConstants.yjsHost
      ? HttpClientService.defaultCookiePath(url)
      : '/';

    for (let i = 0; i < cookies.length; i++) {
      const rc = cookies[i];
      const name = rc.name.trim();
      if (name.length === 0 || ShuYoCookieJar.hasControlOrSeparator(name, true)) {
        continue;
      }
      let domain = rc.domain !== undefined ? rc.domain.trim().toLowerCase() : '';
      if (domain.startsWith('.')) {
        domain = domain.substring(1);
      }
      const colonIdx = domain.indexOf(':');
      if (colonIdx >= 0) {
        domain = domain.substring(0, colonIdx);
      }
      if (domain.length === 0) {
        domain = host;
      } else if (!HttpClientService.isValidCookieDomain(domain)) {
        continue;
      } else if (!ShuYoCookieJar.domainMatches(host, domain)) {
        const remapped = ShuYoCookieJar.remapWebVpnCookieDomain(host, domain);
        if (remapped.length > 0 && HttpClientService.isValidCookieDomain(remapped)) {
          domain = remapped;
        } else {
          continue;
        }
      }
      const rawPath = rc.path !== undefined ? rc.path.trim() : '';
      const path = rawPath.startsWith('/') ? rawPath : fallbackPath;
      const val = rc.value !== undefined ? rc.value : '';
      if (ShuYoCookieJar.hasControlOrSeparator(val, false)) {
        continue;
      }
      const isSecure = (rc.isSecure === true) ||
        (isHttpsReq && ShuYoCookieJar.isSensitiveCookieName(name));
      if (!isHttpsReq && isSecure) {
        continue;
      }
      let expiresAt: number | undefined = undefined;
      let expired = val.length === 0 || val === 'deleteMe';
      if (rc.maxAge !== undefined) {
        if (rc.maxAge <= 0) {
          expired = true;
        } else {
          expiresAt = Date.now() + rc.maxAge * 1000;
        }
      } else if (rc.expires !== undefined && rc.expires.trim().length > 0) {
        const parsedExp = Date.parse(rc.expires.trim());
        if (Number.isFinite(parsedExp)) {
          if (parsedExp <= Date.now()) {
            expired = true;
          } else {
            expiresAt = parsedExp;
          }
        }
      }
      const entry: ShuYoStoredCookie = expiresAt !== undefined
        ? { name: name, value: val, domain: domain, path: path, expiresAt: expiresAt, secure: isSecure }
        : { name: name, value: val, domain: domain, path: path, secure: isSecure };
      ShuYoCookieJar.upsertCookieInMemory(entry, expired);
    }
    ShuYoCookieJar.schedulePersist();
  }

  static saveFromSetCookieHeaders(url: string, setCookies: string[]): void {
    const host = HttpClientService.extractHost(url).toLowerCase();
    if (host.length === 0 || setCookies.length === 0) {
      return;
    }
    const isHttpsReq = HttpClientService.isHttpsUrl(url);
    ShuYoCookieJar.ensureLoaded();
    const fallbackPath = host === ShuYoConstants.yjsHost
      ? HttpClientService.defaultCookiePath(url)
      : '/';

    for (let i = 0; i < setCookies.length; i++) {
      const line = setCookies[i];
      if (new RegExp('[\\r\\n\\x00]').test(line)) {
        continue;
      }
      const parts = line.split(';');
      if (parts.length === 0) {
        continue;
      }
      const pair = parts[0].trim();
      const eqIdx = pair.indexOf('=');
      if (eqIdx <= 0) {
        continue;
      }
      const name = pair.substring(0, eqIdx).trim();
      const val = pair.substring(eqIdx + 1).trim();
      if (name.length === 0 ||
        ShuYoCookieJar.hasControlOrSeparator(name, true) ||
        ShuYoCookieJar.hasControlOrSeparator(val, false)) {
        continue;
      }
      let domain = host;
      let path = fallbackPath;
      let expired = val.length === 0 || val === 'deleteMe';
      let expiresAt: number | undefined = undefined;
      let domainValid = true;
      let isSecure = isHttpsReq && ShuYoCookieJar.isSensitiveCookieName(name);

      for (let j = 1; j < parts.length; j++) {
        const attr = parts[j].trim();
        const attrLower = attr.toLowerCase();
        if (attrLower === 'secure') {
          isSecure = true;
        } else if (attrLower.startsWith('domain=')) {
          let d = attr.substring(7).trim().toLowerCase();
          if (d.startsWith('.')) {
            d = d.substring(1);
          }
          if (d.length > 0) {
            if (!HttpClientService.isValidCookieDomain(d)) {
              domainValid = false;
            } else if (ShuYoCookieJar.domainMatches(host, d)) {
              domain = d;
              domainValid = true;
            } else {
              const remapped = ShuYoCookieJar.remapWebVpnCookieDomain(host, d);
              if (remapped.length > 0 && HttpClientService.isValidCookieDomain(remapped)) {
                domain = remapped;
                domainValid = true;
              } else {
                domainValid = false;
              }
            }
          }
        } else if (attrLower.startsWith('path=')) {
          const p = attr.substring(5).trim();
          if (p.startsWith('/')) {
            path = p;
          }
        } else if (attrLower.startsWith('max-age=')) {
          const maxAgeNum = parseInt(attr.substring(8).trim(), 10);
          if (Number.isFinite(maxAgeNum)) {
            if (maxAgeNum <= 0) {
              expired = true;
            } else {
              expiresAt = Date.now() + maxAgeNum * 1000;
            }
          }
        } else if (attrLower.startsWith('expires=') && expiresAt === undefined) {
          const parsedExp = Date.parse(attr.substring(8).trim());
          if (Number.isFinite(parsedExp)) {
            if (parsedExp <= Date.now()) {
              expired = true;
            } else {
              expiresAt = parsedExp;
            }
          }
        }
      }

      if (!domainValid || (!isHttpsReq && isSecure)) {
        continue;
      }
      const entry: ShuYoStoredCookie = expiresAt !== undefined
        ? { name: name, value: val, domain: domain, path: path, expiresAt: expiresAt, secure: isSecure }
        : { name: name, value: val, domain: domain, path: path, secure: isSecure };
      ShuYoCookieJar.upsertCookieInMemory(entry, expired);
    }
    ShuYoCookieJar.schedulePersist();
  }

  private static matchingCookies(url: string): ShuYoStoredCookie[] {
    ShuYoCookieJar.ensureLoaded();
    const nowMs = Date.now();
    const host = HttpClientService.extractHost(url).toLowerCase();
    if (host.length === 0) {
      return [];
    }
    const isHttpsReq = HttpClientService.isHttpsUrl(url);
    const path = HttpClientService.extractPath(url);
    const matched: ShuYoStoredCookie[] = [];
    for (let i = 0; i < ShuYoCookieJar.entries.length; i++) {
      const c = ShuYoCookieJar.entries[i];
      if (c.expiresAt !== undefined && c.expiresAt <= nowMs) {
        continue;
      }
      if ((c.secure === true || ShuYoCookieJar.isSensitiveCookieName(c.name)) && !isHttpsReq) {
        continue;
      }
      if (ShuYoCookieJar.domainMatches(host, c.domain) && ShuYoCookieJar.pathMatches(path, c.path)) {
        matched.push(c);
      }
    }
    matched.sort((a: ShuYoStoredCookie, b: ShuYoStoredCookie): number => {
      if (b.path.length !== a.path.length) {
        return b.path.length - a.path.length;
      }
      return b.domain.length - a.domain.length;
    });
    return matched;
  }

  static hasCookie(url: string, name: string): boolean {
    return ShuYoCookieJar.getCookieValue(url, name).length > 0;
  }

  static getCookieValue(url: string, name: string): string {
    const matched = ShuYoCookieJar.matchingCookies(url);
    for (let i = 0; i < matched.length; i++) {
      if (matched[i].name === name && matched[i].value.length > 0) {
        return matched[i].value;
      }
    }
    return '';
  }

  /**
   * 仅匹配严格等于 exactHost 的 host-only Cookie（忽略 .shu.edu.cn 等父域通配 Cookie）。
   */
  static getExactHostCookieValue(exactHost: string, requestPath: string, cookieName: string): string {
    ShuYoCookieJar.ensureLoaded();
    const targetHost = exactHost.trim().toLowerCase();
    const targetName = cookieName.trim().toLowerCase();
    if (targetHost.length === 0 || targetName.length === 0) {
      return '';
    }
    const nowMs = Date.now();
    const reqPath = requestPath.length > 0 ? requestPath : '/';
    let bestPathLen = -1;
    let bestValue = '';
    for (let i = 0; i < ShuYoCookieJar.entries.length; i++) {
      const c = ShuYoCookieJar.entries[i];
      if (c.expiresAt !== undefined && c.expiresAt <= nowMs) {
        continue;
      }
      if (c.domain.toLowerCase() === targetHost &&
        c.name.toLowerCase() === targetName &&
        c.value.length > 0 &&
        ShuYoCookieJar.pathMatches(reqPath, c.path) &&
        c.path.length > bestPathLen) {
        bestPathLen = c.path.length;
        bestValue = c.value;
      }
    }
    return bestValue;
  }

  static headerFor(url: string): string {
    const matched = ShuYoCookieJar.matchingCookies(url);
    const seen = new Set<string>();
    const pairs: string[] = [];
    for (let i = 0; i < matched.length; i++) {
      const c = matched[i];
      if (!seen.has(c.name) && c.value.length > 0) {
        seen.add(c.name);
        pairs.push(`${c.name}=${c.value}`);
      }
    }
    return pairs.join('; ');
  }

  private static domainMatches(host: string, cookieDomain: string): boolean {
    const d = cookieDomain.toLowerCase();
    return host === d || host.endsWith('.' + d);
  }

  private static remapWebVpnCookieDomain(requestHost: string, cookieDomain: string): string {
    const hostLower = requestHost.trim().toLowerCase();
    const webVpnSuffix = '.webvpn.shu.edu.cn';
    if (!hostLower.endsWith(webVpnSuffix)) {
      return '';
    }
    let dashedProxy = hostLower.substring(0, hostLower.length - webVpnSuffix.length);
    if (dashedProxy.startsWith('https-')) {
      dashedProxy = dashedProxy.substring(6);
    } else if (dashedProxy.startsWith('http-')) {
      dashedProxy = dashedProxy.substring(5);
    }
    dashedProxy = dashedProxy.replace(new RegExp('-\\d+$'), '');
    let cleanCookie = cookieDomain.trim().toLowerCase();
    if (cleanCookie.startsWith('.')) {
      cleanCookie = cleanCookie.substring(1);
    }
    if (cleanCookie.length === 0 || dashedProxy.length === 0) {
      return '';
    }
    const dashedCookie = cleanCookie.replace(new RegExp('\\.', 'g'), '-');
    if (dashedProxy === dashedCookie || dashedProxy.endsWith(`-${dashedCookie}`)) {
      return hostLower;
    }
    return '';
  }

  private static pathMatches(requestPath: string, cookiePath: string): boolean {
    const reqP = requestPath.length > 0 ? requestPath : '/';
    const cp = cookiePath.length > 0 ? cookiePath : '/';
    if (cp === '/' || reqP === cp) {
      return true;
    }
    const prefix = cp.endsWith('/') ? cp : cp + '/';
    return reqP.startsWith(prefix);
  }
}

export type WebVpnBootstrapFn = () => Promise<boolean>;

export class HttpClientService {
  private static webVpnBootstrapper: WebVpnBootstrapFn | undefined = undefined;

  /**
   * 注册 WebVPN 会话引导回调，避免与 WebVpnAuthService 产生循环依赖。
   */
  static registerWebVpnBootstrapper(fn: WebVpnBootstrapFn): void {
    HttpClientService.webVpnBootstrapper = fn;
  }

  private static runWebVpnBootstrapper(): Promise<boolean> {
    const fn = HttpClientService.webVpnBootstrapper;
    if (fn === undefined) {
      return Promise.resolve(false);
    }
    return fn();
  }

  static sanitizeHeaderValue(value: string): string {
    return value.replace(new RegExp('[\\r\\n\\x00]+', 'g'), '').trim();
  }

  private static isValidHeaderName(name: string): boolean {
    return new RegExp("^[!#$%&'*+\\-.^_`|~0-9a-zA-Z]+$").test(name);
  }

  private static extractRawAuthority(url: string): string {
    const trimmed = url.trim();
    if (!new RegExp('^[a-zA-Z][a-zA-Z0-9+.-]*:\\/\\/').test(trimmed)) {
      return '';
    }
    const schemeIdx = trimmed.indexOf('://');
    if (schemeIdx < 0) {
      return '';
    }
    const rest = trimmed.substring(schemeIdx + 3);
    let endIdx = rest.length;
    for (let i = 0; i < rest.length; i++) {
      const ch = rest.charAt(i);
      if (ch === '/' || ch === '?' || ch === '#' || ch === '\\') {
        endIdx = i;
        break;
      }
    }
    const authority = rest.substring(0, endIdx);
    if (authority.length === 0 || authority.includes('@') || new RegExp('[\\s\\x00-\\x1f]').test(authority)) {
      return '';
    }
    return authority;
  }

  static extractPort(url: string): number {
    const trimmed = url.trim();
    if (!HttpClientService.isHttpOrHttpsUrl(trimmed)) {
      return 0;
    }
    const schemeIdx = trimmed.indexOf('://');
    const scheme = trimmed.substring(0, schemeIdx).toLowerCase();
    const defaultPort = scheme === 'http' ? 80 : 443;
    const authority = HttpClientService.extractRawAuthority(trimmed);
    if (authority.length === 0) {
      return 0;
    }
    const colonIdx = authority.indexOf(':');
    if (colonIdx < 0) {
      return defaultPort;
    }
    const portStr = authority.substring(colonIdx + 1);
    if (!new RegExp('^\\d{1,5}$').test(portStr)) {
      return 0;
    }
    const parsed = parseInt(portStr, 10);
    return Number.isFinite(parsed) && parsed >= 1 && parsed <= 65535 ? parsed : 0;
  }

  static isWebVpnProxiedHost(host: string): boolean {
    return host.trim().toLowerCase().endsWith('.webvpn.shu.edu.cn');
  }

  /**
   * 判断跳转目标是否为 WebVPN 网关登录页（用于识别网关令牌失效）。
   */
  static isWebVpnGatewayLoginUrl(rawUrl: string): boolean {
    const host = HttpClientService.extractHost(rawUrl).toLowerCase();
    if (host !== 'webvpn.shu.edu.cn') {
      return false;
    }
    const path = HttpClientService.extractPath(rawUrl).toLowerCase();
    if (path.startsWith('/callback/oauth2') || path.includes('/api/')) {
      return false;
    }
    return path === '/' || path.includes('/login') || path.includes('/auth');
  }

  /**
   * 将校内直连 URL 转换为 WebVPN 代理域名 URL（保留显式端口如 40443 / 32001）。
   */
  static toWebVpnUrl(rawUrl: string): string {
    const upgraded = HttpClientService.upgradeShuHttpUrl(rawUrl);
    const host = HttpClientService.extractHost(upgraded).toLowerCase();
    if (host.length === 0 ||
      !HttpClientService.isShuHost(host) ||
      host === 'newsso.shu.edu.cn' ||
      host === 'oauth.shu.edu.cn' ||
      host === 'webvpn.shu.edu.cn' ||
      HttpClientService.isWebVpnProxiedHost(host)) {
      return upgraded;
    }
    const port = HttpClientService.extractPort(upgraded);
    const origin = HttpClientService.extractOrigin(upgraded);
    if (port <= 0 || origin.length === 0) {
      return upgraded;
    }
    const suffix = upgraded.substring(origin.length);
    const dashedHost = host.replace(new RegExp('\\.', 'g'), '-');
    return `https://https-${dashedHost}-${port}.webvpn.shu.edu.cn${suffix}`;
  }

  static maybeWebVpnUrl(rawUrl: string, useWebVpn: boolean): string {
    return useWebVpn ? HttpClientService.toWebVpnUrl(rawUrl) : HttpClientService.upgradeShuHttpUrl(rawUrl);
  }

  /**
   * 规范化 WebVPN 跳转地址：SSO 认证域名统一走直连以便携带 SHU_OAUTH2，其余校内域名按开关转换。
   */
  static normalizeRedirectForWebVpn(nextUrl: string, useWebVpn: boolean): string {
    const upgraded = HttpClientService.upgradeShuHttpUrl(nextUrl);
    const host = HttpClientService.extractHost(upgraded).toLowerCase();
    const path = HttpClientService.extractPath(upgraded);
    if ((host === ShuYoConstants.webVpnNewssoProxyHost || host === 'oauth.shu.edu.cn') &&
      path.startsWith('/oauth')) {
      const origin = HttpClientService.extractOrigin(upgraded);
      return `${ShuYoConstants.ssoBaseUrl}${upgraded.substring(origin.length)}`;
    }
    return useWebVpn ? HttpClientService.toWebVpnUrl(upgraded) : upgraded;
  }

  static extractHost(url: string): string {
    const authority = HttpClientService.extractRawAuthority(url);
    if (authority.length === 0 || authority.startsWith('[')) {
      return '';
    }
    const colonIdx = authority.indexOf(':');
    let hostPart = authority;
    if (colonIdx >= 0) {
      const portStr = authority.substring(colonIdx + 1);
      if (!new RegExp('^\\d{1,5}$').test(portStr)) {
        return '';
      }
      const portNum = parseInt(portStr, 10);
      if (!Number.isFinite(portNum) || portNum < 1 || portNum > 65535) {
        return '';
      }
      hostPart = authority.substring(0, colonIdx);
    }
    const lowerHost = hostPart.toLowerCase();
    if (lowerHost.length === 0 ||
      lowerHost.startsWith('.') ||
      lowerHost.endsWith('.') ||
      lowerHost.includes('..') ||
      !new RegExp('^[a-z0-9.-]+$').test(lowerHost)) {
      return '';
    }
    return lowerHost;
  }

  static extractPath(url: string): string {
    const trimmed = url.trim();
    const schemeIdx = trimmed.indexOf('://');
    if (schemeIdx < 0) {
      return '/';
    }
    const rest = trimmed.substring(schemeIdx + 3);
    let authEnd = rest.length;
    for (let i = 0; i < rest.length; i++) {
      const ch = rest.charAt(i);
      if (ch === '/' || ch === '?' || ch === '#' || ch === '\\') {
        authEnd = i;
        break;
      }
    }
    if (authEnd >= rest.length) {
      return '/';
    }
    const delim = rest.charAt(authEnd);
    if (delim === '?' || delim === '#') {
      return '/';
    }
    if (delim === '\\') {
      return '';
    }
    const pathQuery = rest.substring(authEnd);
    let endIdx = pathQuery.length;
    for (let i = 0; i < pathQuery.length; i++) {
      const ch = pathQuery.charAt(i);
      if (ch === '?' || ch === '#' || ch === '\\') {
        endIdx = i;
        break;
      }
    }
    const path = pathQuery.substring(0, endIdx);
    return path.length > 0 ? path : '/';
  }

  static extractOrigin(url: string): string {
    const trimmed = url.trim();
    if (!HttpClientService.isHttpOrHttpsUrl(trimmed)) {
      return '';
    }
    const schemeIdx = trimmed.indexOf('://');
    const scheme = trimmed.substring(0, schemeIdx).toLowerCase();
    const host = HttpClientService.extractHost(trimmed);
    if (host.length === 0) {
      return '';
    }
    const authority = HttpClientService.extractRawAuthority(trimmed);
    const colonIdx = authority.indexOf(':');
    if (colonIdx >= 0) {
      const portStr = authority.substring(colonIdx + 1);
      const portNum = parseInt(portStr, 10);
      const defaultPort = scheme === 'http' ? 80 : 443;
      if (portNum !== defaultPort) {
        return `${scheme}://${host}:${portNum}`;
      }
    }
    return `${scheme}://${host}`;
  }

  static defaultCookiePath(url: string): string {
    const path = HttpClientService.extractPath(url);
    const lastSlash = path.lastIndexOf('/');
    return lastSlash > 0 ? path.substring(0, lastSlash) : '/';
  }

  static isHttpOrHttpsUrl(url: string): boolean {
    const trimmed = url.trim();
    const lower = trimmed.toLowerCase();
    if (!lower.startsWith('http://') && !lower.startsWith('https://')) {
      return false;
    }
    return HttpClientService.extractHost(trimmed).length > 0;
  }

  static isHttpsUrl(url: string): boolean {
    const trimmed = url.trim();
    if (!trimmed.toLowerCase().startsWith('https://')) {
      return false;
    }
    return HttpClientService.extractHost(trimmed).length > 0;
  }

  static isShuHost(host: string): boolean {
    const normalized = host.toLowerCase();
    return normalized === 'shu.edu.cn' || normalized.endsWith('.shu.edu.cn');
  }

  static isHttpsShuUrl(url: string): boolean {
    return HttpClientService.isHttpsUrl(url) &&
      HttpClientService.isShuHost(HttpClientService.extractHost(url));
  }

  static isValidCookieDomain(domain: string): boolean {
    let normalized = domain.trim().toLowerCase();
    if (normalized.startsWith('.')) {
      normalized = normalized.substring(1);
    }
    if (normalized.length === 0 ||
      normalized.startsWith('.') ||
      normalized.endsWith('.') ||
      normalized.includes('..') ||
      !new RegExp('^[a-z0-9.-]+$').test(normalized)) {
      return false;
    }
    const labels = normalized.split('.');
    if (labels.length < 2) {
      return false;
    }
    const tld = labels[labels.length - 1];
    if (tld === 'cn' && labels.length === 2) {
      const sld = labels[0];
      if (sld === 'edu' || sld === 'com' || sld === 'net' ||
        sld === 'org' || sld === 'gov' || sld === 'ac' || sld === 'mil') {
        return false;
      }
    }
    return true;
  }

  static upgradeShuHttpUrl(rawUrl: string): string {
    const trimmed = rawUrl.trim();
    if (!trimmed.toLowerCase().startsWith('http://')) {
      return trimmed;
    }
    const host = HttpClientService.extractHost(trimmed);
    if (HttpClientService.isShuHost(host)) {
      return 'https://' + trimmed.substring(7);
    }
    return trimmed;
  }

  private static normalizePathWithSuffix(rawPathWithSuffix: string): string {
    const qIdx = rawPathWithSuffix.indexOf('?');
    const hashIdx = rawPathWithSuffix.indexOf('#');
    let splitIdx = rawPathWithSuffix.length;
    if (qIdx >= 0 && qIdx < splitIdx) {
      splitIdx = qIdx;
    }
    if (hashIdx >= 0 && hashIdx < splitIdx) {
      splitIdx = hashIdx;
    }
    const pathPart = rawPathWithSuffix.substring(0, splitIdx);
    const suffix = rawPathWithSuffix.substring(splitIdx);
    const hasTrailingSlash = pathPart.endsWith('/');
    const rawSegments = pathPart.split('/');
    const stack: string[] = [];
    for (let i = 0; i < rawSegments.length; i++) {
      const seg = rawSegments[i];
      if (seg.length === 0 || seg === '.') {
        continue;
      }
      if (seg === '..') {
        if (stack.length > 0) {
          stack.pop();
        }
      } else {
        stack.push(seg);
      }
    }
    let normalizedPath = '/' + stack.join('/');
    if (hasTrailingSlash && stack.length > 0 && !normalizedPath.endsWith('/')) {
      normalizedPath += '/';
    }
    return normalizedPath + suffix;
  }

  static resolveUrl(baseUrl: string, relativeOrAbs: string): string {
    const trimmed = relativeOrAbs.trim();
    if (trimmed.length === 0) {
      return '';
    }
    if (new RegExp('^[a-zA-Z][a-zA-Z0-9+.-]*:').test(trimmed)) {
      if (HttpClientService.isHttpOrHttpsUrl(trimmed)) {
        return HttpClientService.upgradeShuHttpUrl(trimmed);
      }
      return '';
    }
    const origin = HttpClientService.extractOrigin(baseUrl);
    if (origin.length === 0) {
      return '';
    }
    const baseScheme = baseUrl.trim().toLowerCase().startsWith('http://') &&
      !HttpClientService.isShuHost(HttpClientService.extractHost(baseUrl))
      ? 'http'
      : 'https';
    if (trimmed.startsWith('//')) {
      const joined = `${baseScheme}:${trimmed}`;
      return HttpClientService.isHttpOrHttpsUrl(joined)
        ? HttpClientService.upgradeShuHttpUrl(joined)
        : '';
    }
    if (trimmed.startsWith('/')) {
      const normRootPath = HttpClientService.normalizePathWithSuffix(trimmed);
      return HttpClientService.upgradeShuHttpUrl(origin + normRootPath);
    }
    if (trimmed.startsWith('?')) {
      const cleanBase = baseUrl.trim();
      const qIdx = cleanBase.indexOf('?');
      const hashIdx = cleanBase.indexOf('#');
      let cut = cleanBase.length;
      if (qIdx >= 0 && qIdx < cut) {
        cut = qIdx;
      }
      if (hashIdx >= 0 && hashIdx < cut) {
        cut = hashIdx;
      }
      return HttpClientService.upgradeShuHttpUrl(cleanBase.substring(0, cut) + trimmed);
    }
    if (trimmed.startsWith('#')) {
      return '';
    }
    const basePath = HttpClientService.extractPath(baseUrl);
    const lastSlash = basePath.lastIndexOf('/');
    const baseDir = lastSlash >= 0 ? basePath.substring(0, lastSlash + 1) : '/';
    const normJoined = HttpClientService.normalizePathWithSuffix(`${baseDir}${trimmed}`);
    return HttpClientService.upgradeShuHttpUrl(`${origin}${normJoined}`);
  }

  private static toRcpMethod(method: http.RequestMethod): rcp.HttpMethod {
    if (method === http.RequestMethod.POST) {
      return 'POST';
    }
    if (method === http.RequestMethod.PUT) {
      return 'PUT';
    }
    if (method === http.RequestMethod.DELETE) {
      return 'DELETE';
    }
    if (method === http.RequestMethod.HEAD) {
      return 'HEAD';
    }
    if (method === http.RequestMethod.OPTIONS) {
      return 'OPTIONS';
    }
    return 'GET';
  }

  private static decodeResponseBody(resp: rcp.Response): string {
    const str = resp.toString();
    if (str !== null) {
      return str;
    }
    if (resp.body !== undefined) {
      try {
        const decoder = util.TextDecoder.create('utf-8');
        return decoder.decodeToString(new Uint8Array(resp.body));
      } catch (_err) {
        return '';
      }
    }
    return '';
  }

  private static attachWebVpnGatewayCookie(targetUrl: string, headerMap: Record<string, string | string[] | undefined>): void {
    const portalToken = ShuYoCookieJar.getCookieValue(ShuYoConstants.webVpnPortal, 'webvpn-token');
    if (portalToken.length === 0) {
      return;
    }
    const existing = headerMap['cookie'];
    const existingStr = typeof existing === 'string' ? existing : '';
    if (existingStr.includes('webvpn-token=')) {
      return;
    }
    headerMap['cookie'] = existingStr.length > 0
      ? `webvpn-token=${portalToken}; ${existingStr}`
      : `webvpn-token=${portalToken}`;
  }

  private static sharedSession: rcp.Session | undefined = undefined;

  private static getOrCreateSession(): rcp.Session {
    if (HttpClientService.sharedSession === undefined) {
      const defaultCfg: rcp.SessionConfiguration = {
        requestConfiguration: {
          security: {
            remoteValidation: 'system'
          },
          transfer: {
            autoRedirect: false,
            timeout: {
              connectMs: 15000,
              transferMs: 15000
            }
          }
        }
      };
      HttpClientService.sharedSession = rcp.createSession(defaultCfg);
    }
    return HttpClientService.sharedSession;
  }

  /**
   * 仅当底层会话内部损坏或已被销毁时才丢弃共享引用，避免单次超时/断网关闭全局会话影响并发请求。
   */
  private static shouldResetSessionOnError(err: Object): boolean {
    const bErr = err as BusinessError;
    if (typeof bErr.code === 'number' && bErr.code === 1007900999) {
      return true;
    }
    const msg = (err instanceof Error ? err.message : '').toLowerCase();
    return msg.includes('session') && (msg.includes('close') || msg.includes('destroy'));
  }

  private static extractRawSetCookieHeaders(rawHdrs: Record<string, string | string[] | undefined>): string[] {
    const out: string[] = [];
    const hKeys = Object.keys(rawHdrs);
    for (let i = 0; i < hKeys.length; i++) {
      const hk = hKeys[i];
      if (hk.toLowerCase() !== 'set-cookie') {
        continue;
      }
      const hv = rawHdrs[hk];
      if (Array.isArray(hv)) {
        for (let j = 0; j < hv.length; j++) {
          if (typeof hv[j] === 'string' && hv[j].length > 0) {
            out.push(hv[j]);
          }
        }
      } else if (typeof hv === 'string' && hv.length > 0) {
        out.push(hv);
      }
    }
    return out;
  }

  private static async executeRequestOnce(
    method: http.RequestMethod,
    targetUrl: string,
    extraHeaders?: Record<string, string>,
    body?: string,
    timeoutMs: number = 15000
  ): Promise<ShuYoHttpResult> {
    const headerMap: Record<string, string | string[] | undefined> = {};
    headerMap['user-agent'] = ShuYoConstants.userAgent;
    const cookieStr = ShuYoCookieJar.headerFor(targetUrl);
    if (cookieStr.length > 0) {
      headerMap['cookie'] = cookieStr;
    }
    if (extraHeaders !== undefined) {
      const keys = Object.keys(extraHeaders);
      for (let i = 0; i < keys.length; i++) {
        const k = keys[i].trim();
        if (!HttpClientService.isValidHeaderName(k)) {
          continue;
        }
        headerMap[k.toLowerCase()] = HttpClientService.sanitizeHeaderValue(extraHeaders[k]);
      }
    }
    const targetHost = HttpClientService.extractHost(targetUrl).toLowerCase();
    if (HttpClientService.isWebVpnProxiedHost(targetHost) &&
      targetHost !== ShuYoConstants.webVpnNewssoProxyHost) {
      HttpClientService.attachWebVpnGatewayCookie(targetUrl, headerMap);
    }
    const reqHeaders = headerMap as rcp.RequestHeaders;
    const reqContent: string | undefined = body !== undefined
      ? body
      : (method === http.RequestMethod.POST ? '' : undefined);
    const req = new rcp.Request(targetUrl, HttpClientService.toRcpMethod(method), reqHeaders, reqContent);
    if (timeoutMs !== 15000) {
      req.configuration = {
        security: {
          remoteValidation: 'system'
        },
        transfer: {
          autoRedirect: false,
          timeout: {
            connectMs: timeoutMs,
            transferMs: timeoutMs
          }
        }
      };
    }

    let resp: rcp.Response;
    try {
      resp = await HttpClientService.getOrCreateSession().fetch(req);
    } catch (fetchErr) {
      // 仅在底层会话确实损坏或关闭时重建引用，不主动 close() 避免误杀并发在途请求
      if (HttpClientService.shouldResetSessionOnError(fetchErr as Object)) {
        HttpClientService.sharedSession = undefined;
      }
      throw fetchErr as Error;
    }

    const rawHdrs = resp.headers as Record<string, string | string[] | undefined>;
    const rawSetCookies = HttpClientService.extractRawSetCookieHeaders(rawHdrs);
    const rcpCount = resp.cookies !== undefined ? resp.cookies.length : 0;
    if (rawSetCookies.length > 0 && rawSetCookies.length >= rcpCount) {
      ShuYoCookieJar.saveFromSetCookieHeaders(targetUrl, rawSetCookies);
    } else if (resp.cookies !== undefined && resp.cookies.length > 0) {
      ShuYoCookieJar.saveFromRcpCookies(targetUrl, resp.cookies);
    }

    const normalizedHeaders: Record<string, string> = {};
    let location = '';
    const hKeys = Object.keys(rawHdrs);
    for (let i = 0; i < hKeys.length; i++) {
      const hk = hKeys[i];
      const hv = rawHdrs[hk];
      const lowerK = hk.toLowerCase();
      if (lowerK === 'set-cookie') {
        continue;
      }
      if (typeof hv === 'string') {
        normalizedHeaders[lowerK] = hv;
        if (lowerK === 'location') {
          location = hv;
        }
      } else if (Array.isArray(hv) && hv.length > 0) {
        normalizedHeaders[lowerK] = hv.join(', ');
        if (lowerK === 'location') {
          location = hv[0];
        }
      }
    }

    const bodyStr = HttpClientService.decodeResponseBody(resp);
    return {
      statusCode: resp.statusCode,
      body: bodyStr,
      headers: normalizedHeaders,
      location: location
    };
  }

  static async request(
    method: http.RequestMethod,
    url: string,
    extraHeaders?: Record<string, string>,
    body?: string,
    timeoutMs: number = 15000,
    skipWebVpnBootstrap: boolean = false
  ): Promise<ShuYoHttpResult> {
    const targetUrl = HttpClientService.upgradeShuHttpUrl(url);
    const targetHost = HttpClientService.extractHost(targetUrl).toLowerCase();
    const needsGateway = !skipWebVpnBootstrap &&
      HttpClientService.isWebVpnProxiedHost(targetHost) &&
      targetHost !== ShuYoConstants.webVpnNewssoProxyHost;

    // 首次访问 WebVPN 代理域名且本地尚无网关令牌时，自动触发握手换取 webvpn-token
    if (needsGateway &&
      ShuYoCookieJar.getCookieValue(ShuYoConstants.webVpnPortal, 'webvpn-token').length === 0 &&
      ShuYoCookieJar.hasCookie(ShuYoConstants.ssoBaseUrl, 'SHU_OAUTH2') &&
      HttpClientService.webVpnBootstrapper !== undefined) {
      await HttpClientService.runWebVpnBootstrapper();
    }

    const firstResp = await HttpClientService.executeRequestOnce(
      method,
      targetUrl,
      extraHeaders,
      body,
      timeoutMs
    );

    // 网关令牌失效导致跳回 WebVPN 登录页时，清理网关域并自动重握手重试一次
    if (needsGateway &&
      firstResp.statusCode >= 300 &&
      firstResp.statusCode < 400 &&
      firstResp.location.length > 0 &&
      HttpClientService.webVpnBootstrapper !== undefined) {
      const resolvedLoc = HttpClientService.resolveUrl(targetUrl, firstResp.location);
      if (HttpClientService.isWebVpnGatewayLoginUrl(resolvedLoc)) {
        ShuYoCookieJar.clearDomain('webvpn.shu.edu.cn');
        const ok = await HttpClientService.runWebVpnBootstrapper();
        if (ok) {
          return HttpClientService.executeRequestOnce(
            method,
            targetUrl,
            extraHeaders,
            body,
            timeoutMs
          );
        }
      }
    }

    return firstResp;
  }

  /**
   * 发起匿名 HTTPS GET 请求：不附带本地 Cookie/Authorization、不触发 WebVPN 代理、不写入 CookieJar。
   */
  static async requestAnonymousGet(
    url: string,
    extraHeaders?: Record<string, string>,
    timeoutMs: number = 10000
  ): Promise<ShuYoHttpResult> {
    const targetUrl = url.trim();
    if (!HttpClientService.isHttpsUrl(targetUrl)) {
      throw new Error('仅允许使用 HTTPS 发起匿名请求');
    }

    const headerMap: Record<string, string | string[] | undefined> = {};
    headerMap['user-agent'] = ShuYoConstants.userAgent;
    if (extraHeaders !== undefined) {
      const keys = Object.keys(extraHeaders);
      for (let i = 0; i < keys.length; i++) {
        const k = keys[i].trim();
        if (!HttpClientService.isValidHeaderName(k)) {
          continue;
        }
        const lowerK = k.toLowerCase();
        if (lowerK === 'cookie' || lowerK === 'authorization') {
          continue;
        }
        headerMap[lowerK] = HttpClientService.sanitizeHeaderValue(extraHeaders[k]);
      }
    }

    const reqHeaders = headerMap as rcp.RequestHeaders;
    const req = new rcp.Request(targetUrl, 'GET', reqHeaders, undefined);
    req.configuration = {
      security: {
        remoteValidation: 'system'
      },
      transfer: {
        autoRedirect: false,
        timeout: {
          connectMs: timeoutMs,
          transferMs: timeoutMs
        }
      }
    };

    let resp: rcp.Response;
    try {
      resp = await HttpClientService.getOrCreateSession().fetch(req);
    } catch (fetchErr) {
      if (HttpClientService.shouldResetSessionOnError(fetchErr as Object)) {
        HttpClientService.sharedSession = undefined;
      }
      throw fetchErr as Error;
    }

    const rawHdrs = resp.headers as Record<string, string | string[] | undefined>;
    const normalizedHeaders: Record<string, string> = {};
    let location = '';
    const hKeys = Object.keys(rawHdrs);
    for (let i = 0; i < hKeys.length; i++) {
      const hk = hKeys[i];
      const hv = rawHdrs[hk];
      const lowerK = hk.toLowerCase();
      if (lowerK === 'set-cookie') {
        continue;
      }
      if (typeof hv === 'string') {
        normalizedHeaders[lowerK] = hv;
        if (lowerK === 'location') {
          location = hv;
        }
      } else if (Array.isArray(hv) && hv.length > 0) {
        normalizedHeaders[lowerK] = hv.join(', ');
        if (lowerK === 'location') {
          location = hv[0];
        }
      }
    }

    const bodyStr = HttpClientService.decodeResponseBody(resp);
    return {
      statusCode: resp.statusCode,
      body: bodyStr,
      headers: normalizedHeaders,
      location: location
    };
  }

  static async getWithRedirects(
    url: string,
    maxRedirects: number = 12,
    extraHeaders?: Record<string, string>,
    allowedRedirect?: (nextUrl: string) => boolean
  ): Promise<ShuYoHttpResult> {
    let current = HttpClientService.upgradeShuHttpUrl(url);
    const startedOnShu = HttpClientService.isShuHost(HttpClientService.extractHost(current));
    const startedOnWebVpn = HttpClientService.isWebVpnProxiedHost(HttpClientService.extractHost(current));
    let lastResult: ShuYoHttpResult = {
      statusCode: 0,
      body: '',
      headers: {},
      location: current
    };
    for (let i = 0; i <= maxRedirects; i++) {
      lastResult = await HttpClientService.request(http.RequestMethod.GET, current, extraHeaders);
      if (lastResult.statusCode >= 300 && lastResult.statusCode < 400 && lastResult.location.length > 0) {
        const rawNext = HttpClientService.resolveUrl(current, lastResult.location);
        if (rawNext.length === 0 || !HttpClientService.isHttpOrHttpsUrl(rawNext)) {
          lastResult.location = current;
          return lastResult;
        }
        const nextUrl = HttpClientService.normalizeRedirectForWebVpn(rawNext, startedOnWebVpn);
        if (HttpClientService.isHttpsUrl(current) && !HttpClientService.isHttpsUrl(nextUrl)) {
          throw new Error('已拦截不安全的协议降级重定向');
        }
        if (allowedRedirect !== undefined) {
          if (!allowedRedirect(nextUrl)) {
            throw new Error('已拦截非受信任的重定向目标');
          }
        } else if (startedOnShu && !HttpClientService.isHttpsShuUrl(nextUrl)) {
          throw new Error('已拦截跨域重定向请求');
        }
        current = nextUrl;
      } else {
        lastResult.location = current;
        return lastResult;
      }
    }
    lastResult.location = current;
    return lastResult;
  }
}
