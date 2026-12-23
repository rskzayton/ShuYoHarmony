import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { http } from '@kit.NetworkKit';
import { PerfTrace } from '../core/PerfTrace';
import { ShanghaiClock } from '../core/ShanghaiClock';
import { ShuYoConstants } from '../core/ShuYoConstants';
import {
  ShuYoCampusCardBill,
  ShuYoCampusCardInfo,
  ShuYoDailySpending
} from '../models/ShuYoModels';
import { AuthService } from './AuthService';
import { HttpClientService, ShuYoCookieJar } from './HttpClientService';
import { JsonHelpers } from './JsonHelpers';
import { SecureStorageService } from './SecureStorageService';

interface ShuYoDemoTxItem {
  daysAgo: number;
  hour: number;
  minute: number;
  name: string;
  amount: number;
}

interface ShuYoCardSession {
  token: string;
  studentId: string;
  initialCard?: ShuYoCampusCardInfo;
}

export interface ShuYoBillDateWindow {
  startDay: string;
  endDay: string;
}

export interface ShuYoBillSyncPlan {
  windows: ShuYoBillDateWindow[];
  requestedStartDay: string;
  nextCoveredStartDay: string;
  isIncremental: boolean;
  totalFetchDays: number;
}

export interface ShuYoCampusCardLiveResult {
  cardInfo: ShuYoCampusCardInfo;
  bills: ShuYoCampusCardBill[];
  coveredStartDay: string;
  isIncremental: boolean;
  fetchedDaysCount: number;
}

export class CampusCardService {
  private static readonly sessionStorageKey: string = 'shuyo_campus_card_session_v1';
  private static readonly authRequiredPrefix: string = 'AUTH_REQUIRED:';
  private static readonly tokenExpiredPrefix: string = 'TOKEN_EXPIRED:';
  private static readonly maxBillRangeDays: number = 90;
  private static readonly maxRetainDays: number = 365;
  private static readonly incrementalOverlapDays: number = 2;
  private static readonly dayMs: number = 86400000;

  private static readonly cardPath: string = '/api/Identity/SchoolCard/GetCardPersonInfo';
  private static readonly billsPath: string = '/api/Identity/SchoolCard/GetCardBillInfo';
  private static readonly loginPath: string = '/api/Identity/User/Login';
  private static readonly profilePath: string = '/api/Identity/User/GetUserInfo';

  private static readonly demoTx: ShuYoDemoTxItem[] = [
    { daysAgo: 0, hour: 12, minute: 15, name: '宝山校区第一食堂', amount: 13.50 },
    { daysAgo: 1, hour: 18, minute: 12, name: '宝山校区第一食堂', amount: 14.00 },
    { daysAgo: 1, hour: 12, minute: 6, name: '宝山校区第二食堂', amount: 11.80 },
    { daysAgo: 2, hour: 8, minute: 45, name: '校园卡充值', amount: -50.00 },
    { daysAgo: 3, hour: 12, minute: 25, name: '宝山校区第一食堂', amount: 14.20 },
    { daysAgo: 4, hour: 16, minute: 33, name: '校园超市', amount: 5.50 },
    { daysAgo: 5, hour: 18, minute: 7, name: '宝山校区第三食堂', amount: 16.50 },
    { daysAgo: 6, hour: 12, minute: 11, name: '宝山校区第二食堂', amount: 12.80 },
    { daysAgo: 9, hour: 13, minute: 1, name: '自助打印', amount: 3.00 },
    { daysAgo: 12, hour: 12, minute: 17, name: '宝山校区第一食堂', amount: 12.50 },
    { daysAgo: 17, hour: 18, minute: 22, name: '宝山校区第三食堂', amount: 15.90 },
    { daysAgo: 21, hour: 10, minute: 16, name: '校园卡充值', amount: -40.00 },
    { daysAgo: 25, hour: 12, minute: 8, name: '宝山校区第二食堂', amount: 10.80 }
  ];

  static isAuthRequiredError(msg: string): boolean {
    return msg.startsWith(CampusCardService.authRequiredPrefix);
  }

  static isTokenExpiredError(msg: string): boolean {
    return msg.startsWith(CampusCardService.tokenExpiredPrefix);
  }

  static stripErrorPrefix(msg: string): string {
    if (msg.startsWith(CampusCardService.authRequiredPrefix)) {
      return msg.substring(CampusCardService.authRequiredPrefix.length);
    }
    if (msg.startsWith(CampusCardService.tokenExpiredPrefix)) {
      return msg.substring(CampusCardService.tokenExpiredPrefix.length);
    }
    return msg;
  }

  static emptyCardInfo(studentId: string = ''): ShuYoCampusCardInfo {
    return {
      studentId: studentId,
      holderName: '',
      cardStatus: '未同步',
      balance: 0,
      validUntil: '',
      isLoaded: false
    };
  }

  static loadDemoCardInfo(): ShuYoCampusCardInfo {
    return {
      studentId: 'DEMO0001',
      holderName: '演示用户',
      cardStatus: '正常',
      balance: 87.60,
      validUntil: '',
      isLoaded: true
    };
  }

  static loadDemoBills(): ShuYoCampusCardBill[] {
    const now = new Date();
    const baseMs = Date.UTC(now.getFullYear(), now.getMonth(), now.getDate());
    const out: ShuYoCampusCardBill[] = [];
    for (let i = 0; i < CampusCardService.demoTx.length; i++) {
      const tx = CampusCardService.demoTx[i];
      now.setTime(baseMs - tx.daysAgo * CampusCardService.dayMs + (tx.hour * 60 + tx.minute) * 60000);
      const y = now.getUTCFullYear();
      const m = CampusCardService.pad2(now.getUTCMonth() + 1);
      const d = CampusCardService.pad2(now.getUTCDate());
      const hh = CampusCardService.pad2(now.getUTCHours());
      const mm = CampusCardService.pad2(now.getUTCMinutes());
      out.push({
        id: `demo-bill-${i}`,
        merchantName: tx.name,
        payTime: `${y}-${m}-${d} ${hh}:${mm}:00`,
        amount: tx.amount
      });
    }
    return out;
  }

  static summarizeDailySpending(bills: ShuYoCampusCardBill[]): ShuYoDailySpending[] {
    const dayMap = new Map<string, number>();
    for (let i = 0; i < bills.length; i++) {
      const b = bills[i];
      if (b.amount <= 0) {
        continue;
      }
      const trimmed = b.payTime.trim();
      // 使用完整 YYYY-MM-DD 作为排序键，防止跨年 1 月排在 12 月之前
      const dateKey = trimmed.length >= 10 ? trimmed.substring(0, 10) : trimmed;
      const prev = dayMap.get(dateKey) ?? 0;
      dayMap.set(dateKey, prev + b.amount);
    }
    const keys = Array.from(dayMap.keys());
    keys.sort();
    const recentKeys = keys.length > 7 ? keys.slice(keys.length - 7) : keys;
    const out: ShuYoDailySpending[] = [];
    for (let i = 0; i < recentKeys.length; i++) {
      const k = recentKeys[i];
      const val = dayMap.get(k) ?? 0;
      const displayLabel = k.length >= 10 ? k.substring(5, 10) : k;
      out.push({ dateLabel: displayLabel, totalAmount: Number(val.toFixed(2)) });
    }
    return out;
  }

  static computeRecentSpend(bills: ShuYoCampusCardBill[], days: number): number {
    const d = new Date();
    const todayUtcMs = Date.UTC(d.getFullYear(), d.getMonth(), d.getDate());
    const span = days > 1 ? days - 1 : 0;
    d.setTime(todayUtcMs - span * CampusCardService.dayMs);
    const cutoffStr = CampusCardService.formatUtcDay(d);
    let total = 0;
    for (let i = 0; i < bills.length; i++) {
      const b = bills[i];
      if (b.amount > 0) {
        const dayPart = b.payTime.trim().substring(0, 10);
        if (dayPart >= cutoffStr) {
          total += b.amount;
        }
      }
    }
    return total;
  }

  static clearSession(): void {
    SecureStorageService.remove(CampusCardService.sessionStorageKey);
  }

  private static saveSession(studentId: string, accessToken: string): void {
    const obj: Record<string, string> = {
      'studentId': studentId,
      'access_token': accessToken
    };
    SecureStorageService.setString(CampusCardService.sessionStorageKey, JSON.stringify(obj));
  }

  private static loadSavedSession(): ShuYoCardSession | undefined {
    const raw = SecureStorageService.getString(CampusCardService.sessionStorageKey, '');
    if (raw.length === 0) {
      return undefined;
    }
    const obj = JsonHelpers.parseObject(raw);
    if (obj === undefined) {
      CampusCardService.clearSession();
      return undefined;
    }
    const studentId = JsonHelpers.str(obj, 'studentId').trim();
    const token = JsonHelpers.str(obj, 'access_token').trim();
    if (studentId.length === 0 || token.length === 0) {
      CampusCardService.clearSession();
      return undefined;
    }
    return { token: token, studentId: studentId };
  }

  private static generateStateNonce(): string {
    const blob = cryptoFramework.createRandom().generateRandomSync(16);
    if (blob.data.length !== 16) {
      throw new Error('安全随机数生成器不可用');
    }
    let hex = '';
    for (let i = 0; i < blob.data.length; i++) {
      const part = blob.data[i].toString(16);
      hex += part.length === 1 ? `0${part}` : part;
    }
    return hex;
  }

  private static async authorizeCampusCardViaSso(): Promise<string> {
    if (!ShuYoCookieJar.hasCookie(ShuYoConstants.ssoBaseUrl, 'SHU_OAUTH2')) {
      throw new Error(`${CampusCardService.authRequiredPrefix}统一身份认证会话已过期，请重新登录后同步校园卡`);
    }
    const expectedState = CampusCardService.generateStateNonce();
    const authUrl =
      `${ShuYoConstants.ssoBaseUrl}/oauth/authorize?response_type=code` +
      `&client_id=${encodeURIComponent(ShuYoConstants.targetCampusCard.clientId)}` +
      `&redirect_uri=${encodeURIComponent(ShuYoConstants.targetCampusCard.redirectUri)}` +
      `&scope=${encodeURIComponent(ShuYoConstants.targetCampusCard.scope)}` +
      `&state=${encodeURIComponent(expectedState)}`;
    const resp = await HttpClientService.request(http.RequestMethod.GET, authUrl, {
      'Accept': 'application/json, text/plain, */*'
    });
    if (resp.statusCode < 300 || resp.statusCode >= 400 || resp.location.length === 0) {
      throw new Error(`SSO 未返回校园卡授权地址（HTTP ${resp.statusCode}）`);
    }
    if (resp.location.includes('/oauth2/login/')) {
      throw new Error(`${CampusCardService.authRequiredPrefix}统一身份认证会话已失效，请重新登录`);
    }
    const callbackUrl = HttpClientService.resolveUrl(authUrl, resp.location);
    const host = HttpClientService.extractHost(callbackUrl).toLowerCase();
    const path = HttpClientService.extractPath(callbackUrl);
    const returnedState = AuthService.extractQueryParam(callbackUrl, 'state').trim();
    if (!HttpClientService.isHttpsUrl(callbackUrl) ||
      host !== ShuYoConstants.eportalHost ||
      (path !== '/login' && path !== '/login/') ||
      returnedState !== expectedState ||
      AuthService.extractQueryParam(callbackUrl, 'error').length > 0) {
      throw new Error('校园卡授权回调无效，请重试');
    }
    const code = AuthService.extractQueryParam(callbackUrl, 'code').trim();
    if (code.length === 0) {
      throw new Error('校园卡授权回调缺少 code，请重试');
    }
    return code;
  }

  private static isAllowedPath(path: string): boolean {
    return path === CampusCardService.cardPath ||
      path === CampusCardService.billsPath ||
      path === CampusCardService.loginPath ||
      path === CampusCardService.profilePath;
  }

  private static async eportalRequest(
    method: http.RequestMethod,
    path: string,
    queryPairs: string[],
    useWebVpn: boolean = false
  ): Promise<Record<string, Object>> {
    if (!CampusCardService.isAllowedPath(path)) {
      throw new Error('校园卡请求地址无效');
    }
    const queryStr = queryPairs.length > 0 ? `?${queryPairs.join('&')}` : '';
    const base = HttpClientService.maybeWebVpnUrl(ShuYoConstants.eportalBaseUrl, useWebVpn);
    const url = `${base}${path}${queryStr}`;
    const headers: Record<string, string> = {
      'Accept': 'application/json'
    };
    const bodyArg: string | undefined = method === http.RequestMethod.POST ? '' : undefined;
    const resp = await HttpClientService.request(method, url, headers, bodyArg, 15000);
    if (resp.statusCode === 401 || resp.statusCode === 403) {
      throw new Error(`${CampusCardService.tokenExpiredPrefix}校园卡登录状态已失效`);
    }
    if (resp.statusCode !== 200) {
      throw new Error(`校园卡服务暂时不可用（HTTP ${resp.statusCode}）`);
    }
    const payload = JsonHelpers.parseObject(resp.body);
    if (payload === undefined) {
      throw new Error('校园卡数据格式异常，请稍后重试');
    }
    const resType = JsonHelpers.num(payload, 'type', -1);
    const errorCode = JsonHelpers.num(payload, 'errorcode', -1);
    const msg = JsonHelpers.str(payload, 'message').trim();
    if (resType === 3 && errorCode === 500 && msg === '登录失效') {
      throw new Error(`${CampusCardService.tokenExpiredPrefix}校园卡登录状态已失效`);
    }
    if (resType !== 1 || errorCode !== 0) {
      throw new Error(msg.length > 0 ? msg : '校方暂未返回校园卡数据，请稍后重试');
    }
    const data = JsonHelpers.asObject(payload['data']);
    if (data === undefined) {
      throw new Error('校园卡数据格式异常，请稍后重试');
    }
    return data;
  }

  private static parseCardFromData(data: Record<string, Object>, expectedStudentId: string): ShuYoCampusCardInfo {
    const schoolCard = JsonHelpers.asObject(data['schoolCard']);
    if (schoolCard === undefined) {
      throw new Error('校园卡返回资料缺失');
    }
    const studentId = JsonHelpers.str(schoolCard, 'PersonNumber').trim();
    const holderName = JsonHelpers.str(schoolCard, 'PersonName').trim();
    const cardStatus = JsonHelpers.str(schoolCard, 'CardStatus', '正常').trim();
    const balance = JsonHelpers.num(schoolCard, 'ZhangHYE', Number.NaN);
    const validUntil = JsonHelpers.str(schoolCard, 'YouXQ').trim();
    if (studentId.length === 0 || !Number.isFinite(balance)) {
      throw new Error('校园卡资料字段异常，请稍后重试');
    }
    if (expectedStudentId.length > 0 && studentId !== expectedStudentId) {
      CampusCardService.clearSession();
      throw new Error(`${CampusCardService.authRequiredPrefix}校园卡身份与当前校园账户不一致，请重新登录`);
    }
    return {
      studentId: studentId,
      holderName: holderName.length > 0 ? holderName : studentId,
      cardStatus: cardStatus.length > 0 ? cardStatus : '正常',
      balance: balance,
      validUntil: validUntil,
      isLoaded: true
    };
  }

  private static async readCardWithToken(
    token: string,
    expectedStudentId: string,
    useWebVpn: boolean = false
  ): Promise<ShuYoCampusCardInfo> {
    const data = await CampusCardService.eportalRequest(
      http.RequestMethod.GET,
      CampusCardService.cardPath,
      [`access_token=${encodeURIComponent(token)}`],
      useWebVpn
    );
    return CampusCardService.parseCardFromData(data, expectedStudentId);
  }

  private static authInFlight: Promise<ShuYoCardSession> | undefined = undefined;

  private static async ensureSession(
    expectedStudentId: string,
    forceReauth: boolean,
    useWebVpn: boolean = false
  ): Promise<ShuYoCardSession> {
    if (!forceReauth && CampusCardService.authInFlight !== undefined) {
      return CampusCardService.authInFlight;
    }
    const task = CampusCardService.ensureSessionInternal(expectedStudentId, forceReauth, useWebVpn);
    CampusCardService.authInFlight = task;
    try {
      return await task;
    } finally {
      if (CampusCardService.authInFlight === task) {
        CampusCardService.authInFlight = undefined;
      }
    }
  }

  private static async ensureSessionInternal(
    expectedStudentId: string,
    forceReauth: boolean,
    useWebVpn: boolean = false
  ): Promise<ShuYoCardSession> {
    const targetStudentId = expectedStudentId.trim();
    if (targetStudentId.length === 0) {
      throw new Error(`${CampusCardService.authRequiredPrefix}请先登录上海大学统一身份认证`);
    }

    if (!forceReauth) {
      const saved = CampusCardService.loadSavedSession();
      if (saved !== undefined && saved.studentId === targetStudentId) {
        try {
          const profile = await CampusCardService.eportalRequest(
            http.RequestMethod.POST,
            CampusCardService.profilePath,
            [`access_token=${encodeURIComponent(saved.token)}`],
            useWebVpn
          );
          const profileId = JsonHelpers.str(profile, 'userid').trim();
          if (profileId === targetStudentId) {
            return saved;
          }
          CampusCardService.clearSession();
        } catch (err) {
          const e = err as Error;
          if (!CampusCardService.isTokenExpiredError(e.message)) {
            throw e;
          }
          CampusCardService.clearSession();
        }
      } else if (saved !== undefined) {
        CampusCardService.clearSession();
      }
    } else {
      CampusCardService.clearSession();
    }

    const authCode = await CampusCardService.authorizeCampusCardViaSso();
    const loginData = await CampusCardService.eportalRequest(
      http.RequestMethod.POST,
      CampusCardService.loginPath,
      [`code=${encodeURIComponent(authCode)}`],
      useWebVpn
    );
    const token = JsonHelpers.str(loginData, 'access_token').trim();
    const userId = JsonHelpers.str(loginData, 'userid').trim();
    if (token.length === 0 || userId.length === 0) {
      throw new Error('校园卡授权响应格式异常');
    }
    if (userId !== targetStudentId) {
      throw new Error(`${CampusCardService.authRequiredPrefix}校园卡身份与当前账户不一致，请重新登录`);
    }
    const card = await CampusCardService.readCardWithToken(token, userId, useWebVpn);
    CampusCardService.saveSession(userId, token);
    return {
      token: token,
      studentId: userId,
      initialCard: card
    };
  }

  static parseUtcDayMs(dayStr: string): number {
    const trimmed = dayStr.trim();
    const match = new RegExp('^(\\d{4})-(\\d{2})-(\\d{2})$').exec(trimmed);
    if (match === null) {
      return Number.NaN;
    }
    const y = parseInt(match[1], 10);
    const m = parseInt(match[2], 10);
    const d = parseInt(match[3], 10);
    if (!Number.isFinite(y) || !Number.isFinite(m) || !Number.isFinite(d) || m < 1 || m > 12 || d < 1 || d > 31) {
      return Number.NaN;
    }
    return Date.UTC(y, m - 1, d);
  }

  static shiftUtcDay(dayStr: string, deltaDays: number): string {
    const ms = CampusCardService.parseUtcDayMs(dayStr);
    if (!Number.isFinite(ms)) {
      return dayStr;
    }
    const dt = new Date(ms + deltaDays * CampusCardService.dayMs);
    return CampusCardService.formatUtcDay(dt);
  }

  static countInclusiveDays(startDay: string, endDay: string): number {
    const sMs = CampusCardService.parseUtcDayMs(startDay);
    const eMs = CampusCardService.parseUtcDayMs(endDay);
    if (!Number.isFinite(sMs) || !Number.isFinite(eMs) || eMs < sMs) {
      return 0;
    }
    return Math.floor((eMs - sMs) / CampusCardService.dayMs) + 1;
  }

  static computeRangeStartDay(rangeDays: number, todayDay?: string): string {
    const safeDays = rangeDays > 0 ? rangeDays : 90;
    const base = todayDay !== undefined && todayDay.length >= 10
      ? todayDay.substring(0, 10)
      : ShanghaiClock.todayDateStr();
    return CampusCardService.shiftUtcDay(base, -(safeDays - 1));
  }

  static findLatestBillDay(bills: ShuYoCampusCardBill[]): string {
    let latest = '';
    for (let i = 0; i < bills.length; i++) {
      const trimmed = bills[i].payTime.trim();
      if (trimmed.length < 10) {
        continue;
      }
      const day = trimmed.substring(0, 10);
      if (Number.isFinite(CampusCardService.parseUtcDayMs(day)) && (latest.length === 0 || day > latest)) {
        latest = day;
      }
    }
    return latest;
  }

  /**
   * 规划增量账单同步窗口：
   * - 默认带 2 天重叠回拉尾部窗口（覆盖延迟入账/时区边界）。
   * - 扩大查询范围（如 90天 → 365天）时，仅额外补拉缺失的更早头部区间，跳过中间已缓存段。
   */
  static planBillFetchWindows(
    todayDay: string,
    requestedRangeDays: number,
    existingCoveredStartDay: string,
    existingLatestDay: string,
    forceFull: boolean = false
  ): ShuYoBillSyncPlan {
    const safeDays = requestedRangeDays > 0 ? requestedRangeDays : 90;
    const requestedStartDay = CampusCardService.computeRangeStartDay(safeDays, todayDay);
    const hasCovered = Number.isFinite(CampusCardService.parseUtcDayMs(existingCoveredStartDay));
    const hasLatest = Number.isFinite(CampusCardService.parseUtcDayMs(existingLatestDay));

    if (forceFull || !hasCovered || !hasLatest || existingLatestDay < requestedStartDay || existingCoveredStartDay > todayDay) {
      return {
        windows: [{ startDay: requestedStartDay, endDay: todayDay }],
        requestedStartDay: requestedStartDay,
        nextCoveredStartDay: requestedStartDay,
        isIncremental: false,
        totalFetchDays: safeDays
      };
    }

    const tailCandidate = CampusCardService.shiftUtcDay(existingLatestDay, -CampusCardService.incrementalOverlapDays);
    let tailStart = tailCandidate > requestedStartDay ? tailCandidate : requestedStartDay;
    if (tailStart > todayDay) {
      tailStart = todayDay;
    }

    const windows: ShuYoBillDateWindow[] = [{ startDay: tailStart, endDay: todayDay }];
    if (requestedStartDay < existingCoveredStartDay) {
      const dayBeforeTail = CampusCardService.shiftUtcDay(tailStart, -1);
      const headEnd = existingCoveredStartDay < dayBeforeTail ? existingCoveredStartDay : dayBeforeTail;
      if (requestedStartDay <= headEnd) {
        windows.push({ startDay: requestedStartDay, endDay: headEnd });
      }
    }

    const nextCoveredStartDay = requestedStartDay < existingCoveredStartDay ? requestedStartDay : existingCoveredStartDay;
    let totalFetchDays = 0;
    for (let i = 0; i < windows.length; i++) {
      totalFetchDays += CampusCardService.countInclusiveDays(windows[i].startDay, windows[i].endDay);
    }

    return {
      windows: windows,
      requestedStartDay: requestedStartDay,
      nextCoveredStartDay: nextCoveredStartDay,
      isIncremental: true,
      totalFetchDays: totalFetchDays
    };
  }

  private static isDayInsideAnyWindow(dayStr: string, windows: ShuYoBillDateWindow[]): boolean {
    for (let i = 0; i < windows.length; i++) {
      if (dayStr >= windows[i].startDay && dayStr <= windows[i].endDay) {
        return true;
      }
    }
    return false;
  }

  /**
   * 按窗口无损合并账单：对本次已拉取日期窗口内的本地旧记录整体替换（消除重叠去重且保留同秒真实重复消费）。
   */
  static mergeIncrementalBills(
    existingBills: ShuYoCampusCardBill[],
    fetchedBills: ShuYoCampusCardBill[],
    fetchedWindows: ShuYoBillDateWindow[],
    retainFromDay: string
  ): ShuYoCampusCardBill[] {
    const merged: ShuYoCampusCardBill[] = [];
    for (let i = 0; i < existingBills.length; i++) {
      const b = existingBills[i];
      const trimmed = b.payTime.trim();
      const day = trimmed.length >= 10 ? trimmed.substring(0, 10) : '';
      if (day.length < 10 || day < retainFromDay) {
        continue;
      }
      if (CampusCardService.isDayInsideAnyWindow(day, fetchedWindows)) {
        continue;
      }
      merged.push(b);
    }

    for (let i = 0; i < fetchedBills.length; i++) {
      const b = fetchedBills[i];
      const trimmed = b.payTime.trim();
      const day = trimmed.length >= 10 ? trimmed.substring(0, 10) : '';
      if (day.length >= 10 && day >= retainFromDay) {
        merged.push(b);
      }
    }

    merged.sort((a: ShuYoCampusCardBill, b: ShuYoCampusCardBill): number => {
      if (b.payTime > a.payTime) {
        return 1;
      }
      if (b.payTime < a.payTime) {
        return -1;
      }
      if (a.id > b.id) {
        return 1;
      }
      if (a.id < b.id) {
        return -1;
      }
      return 0;
    });
    return merged;
  }

  private static async fetchBillsForDateRange(
    token: string,
    startDay: string,
    endDay: string,
    useWebVpn: boolean = false
  ): Promise<ShuYoCampusCardBill[]> {
    const startUtcMs = CampusCardService.parseUtcDayMs(startDay);
    const endUtcMs = CampusCardService.parseUtcDayMs(endDay);
    if (!Number.isFinite(startUtcMs) || !Number.isFinite(endUtcMs) || endUtcMs < startUtcMs) {
      return [];
    }
    const d = new Date();
    const out: ShuYoCampusCardBill[] = [];
    const seenCounts = new Map<string, number>();
    let chunkEndMs = endUtcMs;

    while (chunkEndMs >= startUtcMs) {
      const limitMs = chunkEndMs - (CampusCardService.maxBillRangeDays - 1) * CampusCardService.dayMs;
      const chunkStartMs = limitMs > startUtcMs ? limitMs : startUtcMs;
      d.setTime(chunkStartMs);
      const startStr = CampusCardService.formatUtcDay(d);
      d.setTime(chunkEndMs);
      const endStr = CampusCardService.formatUtcDay(d);

      const data = await CampusCardService.eportalRequest(
        http.RequestMethod.GET,
        CampusCardService.billsPath,
        [
          `access_token=${encodeURIComponent(token)}`,
          `StartDate=${encodeURIComponent(startStr)}`,
          `EndDate=${encodeURIComponent(endStr)}`
        ],
        useWebVpn
      );
      const rawBills = JsonHelpers.asArray(data['bills']);
      for (let i = 0; i < rawBills.length; i++) {
        const bObj = JsonHelpers.asObject(rawBills[i]);
        if (bObj === undefined) {
          continue;
        }
        const merchant = JsonHelpers.str(bObj, 'billname').trim();
        const payTime = JsonHelpers.str(bObj, 'paytime').trim();
        const amount = JsonHelpers.num(bObj, 'amount', Number.NaN);
        if (merchant.length === 0 || payTime.length === 0 || !Number.isFinite(amount)) {
          continue;
        }
        const amtKey = amount.toFixed(2);
        const sig = `${payTime}|${merchant}|${amtKey}`;
        const occ = seenCounts.get(sig) ?? 0;
        seenCounts.set(sig, occ + 1);
        out.push({
          id: `bill:${payTime}:${merchant}:${amtKey}:${occ}`,
          merchantName: merchant,
          payTime: payTime,
          amount: amount
        });
      }
      chunkEndMs = chunkStartMs - CampusCardService.dayMs;
    }

    return out;
  }

  private static async executeIncrementalFetch(
    expectedStudentId: string,
    rangeDays: number,
    existingBills: ShuYoCampusCardBill[],
    existingCoveredStartDay: string,
    forceReauth: boolean,
    useWebVpn: boolean,
    forceFull: boolean
  ): Promise<ShuYoCampusCardLiveResult> {
    const todayDay = ShanghaiClock.todayDateStr();
    const latestDay = CampusCardService.findLatestBillDay(existingBills);
    const plan = CampusCardService.planBillFetchWindows(
      todayDay,
      rangeDays,
      existingCoveredStartDay,
      latestDay,
      forceFull
    );
    const session = await CampusCardService.ensureSession(expectedStudentId, forceReauth, useWebVpn);
    const cardInfo = session.initialCard !== undefined
      ? session.initialCard
      : await CampusCardService.readCardWithToken(session.token, session.studentId, useWebVpn);

    const fetchedBills: ShuYoCampusCardBill[] = [];
    for (let i = 0; i < plan.windows.length; i++) {
      const w = plan.windows[i];
      const part = await CampusCardService.fetchBillsForDateRange(session.token, w.startDay, w.endDay, useWebVpn);
      for (let j = 0; j < part.length; j++) {
        fetchedBills.push(part[j]);
      }
    }

    const maxRetainStart = CampusCardService.shiftUtcDay(todayDay, -(CampusCardService.maxRetainDays - 1));
    const retainFromDay = plan.nextCoveredStartDay > maxRetainStart ? plan.nextCoveredStartDay : maxRetainStart;
    const merged = CampusCardService.mergeIncrementalBills(
      plan.isIncremental ? existingBills : [],
      fetchedBills,
      plan.windows,
      retainFromDay
    );
    return {
      cardInfo: cardInfo,
      bills: merged,
      coveredStartDay: retainFromDay,
      isIncremental: plan.isIncremental,
      fetchedDaysCount: plan.totalFetchDays
    };
  }

  static async fetchLiveCardAndBillsIncremental(
    expectedStudentId: string,
    rangeDays: number = 90,
    existingBills: ShuYoCampusCardBill[] = [],
    existingCoveredStartDay: string = '',
    useWebVpn: boolean = false,
    forceFull: boolean = false
  ): Promise<ShuYoCampusCardLiveResult> {
    const syncTraceId = PerfTrace.startAsync(
      'ShuYo_CampusCard_Sync',
      'Network',
      `days=${rangeDays},force=${forceFull ? 1 : 0}`
    );
    try {
      try {
        const res = await CampusCardService.executeIncrementalFetch(
          expectedStudentId,
          rangeDays,
          existingBills,
          existingCoveredStartDay,
          false,
          useWebVpn,
          forceFull
        );
        PerfTrace.count('ShuYo_CampusCard_FetchedDays', res.fetchedDaysCount);
        return res;
      } catch (firstErr) {
        const fe = firstErr as Error;
        if (!CampusCardService.isTokenExpiredError(fe.message)) {
          throw fe;
        }
        try {
          CampusCardService.clearSession();
          const retryRes = await CampusCardService.executeIncrementalFetch(
            expectedStudentId,
            rangeDays,
            existingBills,
            existingCoveredStartDay,
            true,
            useWebVpn,
            forceFull
          );
          PerfTrace.count('ShuYo_CampusCard_FetchedDays', retryRes.fetchedDaysCount);
          return retryRes;
        } catch (retryErr) {
          const re = retryErr as Error;
          if (CampusCardService.isTokenExpiredError(re.message)) {
            throw new Error(`${CampusCardService.authRequiredPrefix}校园卡查询需要重新验证校园账户`);
          }
          throw re;
        }
      }
    } finally {
      PerfTrace.finishAsync('ShuYo_CampusCard_Sync', syncTraceId);
    }
  }

  static async fetchLiveCardAndBills(
    expectedStudentId: string,
    rangeDays: number = 90,
    useWebVpn: boolean = false
  ): Promise<ShuYoCampusCardLiveResult> {
    return CampusCardService.fetchLiveCardAndBillsIncremental(
      expectedStudentId,
      rangeDays,
      [],
      '',
      useWebVpn,
      true
    );
  }

  private static formatUtcDay(d: Date): string {
    const y = d.getUTCFullYear();
    const m = CampusCardService.pad2(d.getUTCMonth() + 1);
    const day = CampusCardService.pad2(d.getUTCDate());
    return `${y}-${m}-${day}`;
  }

  private static pad2(val: number): string {
    return val < 10 ? `0${val}` : `${val}`;
  }
}
