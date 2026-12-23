import { webview } from '@kit.ArkWeb';
import { ShanghaiClock } from '../core/ShanghaiClock';
import { ShuYoConstants } from '../core/ShuYoConstants';
import { AuthService } from './AuthService';
import { HttpClientService, ShuYoCookieJar } from './HttpClientService';
import { SecureStorageService } from './SecureStorageService';
import { ShuYoWebVpnFailure, WebVpnAuthService } from './WebVpnAuthService';

export interface ShuYoRechargeAmountValidation {
  valid: boolean;
  normalized: string;
  amount: number;
  message: string;
}

/**
 * Beta 实验性功能（67级别）：校园卡自定义金额充值辅助与安全边界校验。
 * 声明：本模块为实验性功能且安全性未知，谨慎使用。
 * 严禁硬编码任何个人 code、token、学号或余额。
 */
export class BetaCampusRechargeService {
  static readonly epayHost: string = 'pay.shu.edu.cn';
  static readonly epayWebVpnHost: string = 'https-pay-shu-edu-cn-443.webvpn.shu.edu.cn';
  static readonly epayQueryUrlPrefix: string = 'https://pay.shu.edu.cn/EPAY/Home/Query';
  static readonly sppLoginUrl: string = 'https://pay.shu.edu.cn/SPPMain/Login/Home';
  static readonly weComCampusCardLink: string =
    'wxwork://jump?target=jump_to_third_app&businessid=5629500339709576';
  private static readonly savedLinkStorageKey: string = 'shuyo_beta_epay_url_v1';
  private static readonly maxCodeLength: number = 512;
  private static readonly maxRechargeAmount: number = 5000;
  private static readonly minRechargeAmount: number = 0.01;
  private static readonly allowedWebHostSuffixes: string[] = [
    'shu.edu.cn',
    'tenpay.com',
    'weixin.qq.com',
    'work.weixin.qq.com',
    'alipay.com',
    'alipayobjects.com',
    '95516.com'
  ];

  private static hostMatchesAllowlist(host: string, allowed: string): boolean {
    return host === allowed || host.endsWith(`.${allowed}`);
  }

  private static extractRawQueryParam(rawUrl: string, paramName: string): string {
    const qIdx = rawUrl.indexOf('?');
    if (qIdx < 0) {
      return '';
    }
    const query = rawUrl.substring(qIdx + 1);
    const pairs = query.split('&');
    for (let i = 0; i < pairs.length; i++) {
      const pair = pairs[i];
      const eqIdx = pair.indexOf('=');
      if (eqIdx <= 0) {
        continue;
      }
      const key = pair.substring(0, eqIdx).trim();
      if (key === paramName) {
        return pair.substring(eqIdx + 1);
      }
    }
    return '';
  }

  /**
   * 校验并规范化用户粘贴的个人 EPAY 充值查询链接。
   * 仅接受直连或 WebVPN 代理形式的 pay.shu.edu.cn/EPAY/Home/Query?code=... 且无 # 片段。
   */
  static validateAndNormalizeEpayUrl(rawUrl: string): string {
    const trimmed = rawUrl.trim();
    if (trimmed.length === 0 || trimmed.includes('#')) {
      return '';
    }
    if (new RegExp('[\\r\\n\\x00\\s]').test(trimmed)) {
      return '';
    }
    const upgraded = HttpClientService.upgradeShuHttpUrl(trimmed);
    if (!HttpClientService.isHttpsUrl(upgraded)) {
      return '';
    }
    const host = HttpClientService.extractHost(upgraded).toLowerCase();
    const path = HttpClientService.extractPath(upgraded).toLowerCase();
    const validHost = host === BetaCampusRechargeService.epayHost ||
      host === BetaCampusRechargeService.epayWebVpnHost;
    const validPath = path === '/epay/home/query' || path === '/epay/home/query/';
    if (!validHost || !validPath) {
      return '';
    }
    const rawCode = BetaCampusRechargeService.extractRawQueryParam(upgraded, 'code');
    if (rawCode.length === 0 || rawCode.length > BetaCampusRechargeService.maxCodeLength) {
      return '';
    }
    const decodedCode = AuthService.extractQueryParam(upgraded, 'code');
    if (decodedCode.length === 0 || decodedCode.length > BetaCampusRechargeService.maxCodeLength) {
      return '';
    }
    if (new RegExp('[\\r\\n\\x00]').test(decodedCode)) {
      return '';
    }
    return `${BetaCampusRechargeService.epayQueryUrlPrefix}?code=${encodeURIComponent(decodedCode)}`;
  }

  /**
   * 根据当前通道（直连 / WebVPN）解析 WebView 实际加载地址。
   */
  static resolveLoadUrl(canonicalUrl: string, useWebVpn: boolean): string {
    const trimmed = canonicalUrl.trim();
    if (trimmed.length === 0) {
      return '';
    }
    if (!useWebVpn) {
      return trimmed;
    }
    const host = HttpClientService.extractHost(trimmed).toLowerCase();
    if (host === 'shu.edu.cn' || host.endsWith('.shu.edu.cn')) {
      return HttpClientService.toWebVpnUrl(trimmed);
    }
    return trimmed;
  }

  /**
   * 同时识别直连与 WebVPN 代理形式的 pay.shu.edu.cn/EPAY 页面地址。
   */
  static isEpayPageUrl(rawUrl: string): boolean {
    const trimmed = rawUrl.trim();
    if (trimmed.length === 0) {
      return false;
    }
    const host = HttpClientService.extractHost(trimmed).toLowerCase();
    const path = HttpClientService.extractPath(trimmed).toLowerCase();
    const validHost = host === BetaCampusRechargeService.epayHost ||
      host === BetaCampusRechargeService.epayWebVpnHost ||
      host === 'http-pay-shu-edu-cn-80.webvpn.shu.edu.cn';
    return validHost && path.startsWith('/epay');
  }

  /**
   * WebVPN 通道加载前握手网关并将 webvpn-token 同步至 ArkWeb Cookie 存储。
   */
  static async prepareWebViewSession(useWebVpn: boolean): Promise<boolean> {
    if (!useWebVpn) {
      return true;
    }
    if (!ShuYoCookieJar.hasCookie(ShuYoConstants.ssoBaseUrl, 'SHU_OAUTH2')) {
      return false;
    }
    const vpnRes = await WebVpnAuthService.ensureSession();
    if (vpnRes.failure !== ShuYoWebVpnFailure.NONE) {
      return false;
    }
    try {
      const token = ShuYoCookieJar.getCookieValue(ShuYoConstants.webVpnPortal, 'webvpn-token').trim();
      if (token.length === 0 || new RegExp('[\\r\\n;]').test(token)) {
        return false;
      }
      const cookieValue = `webvpn-token=${token}; Path=/; Secure`;
      const targets: string[] = [
        ShuYoConstants.webVpnPortal,
        `https://${BetaCampusRechargeService.epayWebVpnHost}`,
        `https://${ShuYoConstants.webVpnNewssoProxyHost}`
      ];
      for (let i = 0; i < targets.length; i++) {
        webview.WebCookieManager.configCookieSync(targets[i], cookieValue, false, true);
      }
      await webview.WebCookieManager.saveCookieAsync();
      return true;
    } catch (_err) {
      return false;
    }
  }

  /**
   * 校验自定义充值金额（0.01 - 5000，最多 2 位小数）。
   */
  static validateCustomAmount(rawInput: string): ShuYoRechargeAmountValidation {
    const trimmed = rawInput.trim();
    if (trimmed.length === 0) {
      return {
        valid: false,
        normalized: '',
        amount: 0,
        message: '请输入充值金额'
      };
    }
    if (!new RegExp('^\\d+(\\.\\d{1,2})?$').test(trimmed)) {
      return {
        valid: false,
        normalized: '',
        amount: 0,
        message: '金额格式无效，仅支持正数且最多两位小数'
      };
    }
    const val = Number(trimmed);
    if (!Number.isFinite(val)) {
      return {
        valid: false,
        normalized: '',
        amount: 0,
        message: '金额数值无效'
      };
    }
    if (val < BetaCampusRechargeService.minRechargeAmount) {
      return {
        valid: false,
        normalized: '',
        amount: val,
        message: '充值金额需大于等于 0.01 元'
      };
    }
    if (val > BetaCampusRechargeService.maxRechargeAmount) {
      return {
        valid: false,
        normalized: '',
        amount: val,
        message: '单次充值金额不能超过 5000 元'
      };
    }
    const rounded = Math.round(val * 100) / 100;
    const isInteger = Math.abs(rounded - Math.round(rounded)) < 0.000001;
    const normalized = isInteger ? String(Math.round(rounded)) : rounded.toFixed(2);
    return {
      valid: true,
      normalized: normalized,
      amount: rounded,
      message: ''
    };
  }

  /**
   * 仅放行微信/支付宝/企业微信/云闪付支付拉起协议。
   */
  static isPaymentDeepLink(rawUrl: string): boolean {
    const trimmed = rawUrl.trim();
    if (trimmed.length === 0 || new RegExp('[\\r\\n\\x00]').test(trimmed)) {
      return false;
    }
    const lower = trimmed.toLowerCase();
    return lower.startsWith('weixin://') ||
      lower.startsWith('alipays://') ||
      lower.startsWith('alipay://') ||
      lower.startsWith('wxwork://') ||
      lower.startsWith('upwrp://');
  }

  /**
   * 仅允许实验性充值 WebView 加载 about:blank 与校方/主流支付收银台 HTTPS 域名。
   */
  static isAllowedWebViewUrl(rawUrl: string): boolean {
    const trimmed = rawUrl.trim();
    if (trimmed === 'about:blank') {
      return true;
    }
    if (!HttpClientService.isHttpsUrl(trimmed)) {
      return false;
    }
    const host = HttpClientService.extractHost(trimmed).toLowerCase();
    if (host.length === 0) {
      return false;
    }
    for (let i = 0; i < BetaCampusRechargeService.allowedWebHostSuffixes.length; i++) {
      if (BetaCampusRechargeService.hostMatchesAllowlist(host, BetaCampusRechargeService.allowedWebHostSuffixes[i])) {
        return true;
      }
    }
    return false;
  }

  /**
   * 判断当前是否位于校方一卡通每日清算暂停充值时段（上海时间 23:00 - 次日 01:00）。
   */
  static isSettlementWindowNow(nowMs: number = Date.now()): boolean {
    const hour = ShanghaiClock.nowParts(nowMs).hour;
    return hour === 23 || hour === 0;
  }

  /**
   * 构造调用官方 EPAY 页面 PlaceOrder 的注入脚本。
   * 金额经过严格数字白名单校验，消除脚本注入风险。
   */
  static buildInjectedCustomAmountScript(rawAmount: string): string {
    const check = BetaCampusRechargeService.validateCustomAmount(rawAmount);
    if (!check.valid || !new RegExp('^\\d+(\\.\\d{1,2})?$').test(check.normalized)) {
      return '';
    }
    const safeAmount = check.normalized;
    return `(function(){` +
      `try{` +
      `var h=window.location.hostname.toLowerCase();` +
      `var validHost=(h==='pay.shu.edu.cn'||h==='https-pay-shu-edu-cn-443.webvpn.shu.edu.cn');` +
      `if(!validHost||window.location.pathname.toLowerCase().indexOf('/epay/')!==0){return 'ERR:NOT_EPAY_PAGE';}` +
      `if(typeof window.PlaceOrder!=='function'){return 'ERR:NO_PLACE_ORDER';}` +
      `var cardEl=document.getElementById('card');` +
      `var tokenEl=document.getElementById('token');` +
      `if(!cardEl||!tokenEl||!cardEl.value||!tokenEl.value){return 'ERR:ACCOUNT_NOT_READY';}` +
      `var moneyEl=document.getElementById('txt_money');` +
      `if(!moneyEl){moneyEl=document.createElement('input');moneyEl.type='hidden';moneyEl.id='txt_money';document.body.appendChild(moneyEl);}` +
      `moneyEl.value='${safeAmount}';` +
      `window.PlaceOrder('${safeAmount}');` +
      `return 'OK:${safeAmount}';` +
      `}catch(e){return 'ERR:'+(e&&e.message?String(e.message):'SCRIPT_FAIL');}` +
      `})();`;
  }

  static loadSavedEpayUrl(): string {
    const raw = SecureStorageService.getString(BetaCampusRechargeService.savedLinkStorageKey, '');
    if (raw.length === 0) {
      return '';
    }
    const normalized = BetaCampusRechargeService.validateAndNormalizeEpayUrl(raw);
    if (normalized.length === 0) {
      BetaCampusRechargeService.clearSavedLink();
      return '';
    }
    return normalized;
  }

  static saveEpayUrl(rawUrl: string): boolean {
    const normalized = BetaCampusRechargeService.validateAndNormalizeEpayUrl(rawUrl);
    if (normalized.length === 0) {
      return false;
    }
    SecureStorageService.setString(BetaCampusRechargeService.savedLinkStorageKey, normalized);
    return true;
  }

  static clearSavedLink(): void {
    SecureStorageService.remove(BetaCampusRechargeService.savedLinkStorageKey);
  }
}
