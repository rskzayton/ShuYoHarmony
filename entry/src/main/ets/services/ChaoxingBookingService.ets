import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { http } from '@kit.NetworkKit';
import { util } from '@kit.ArkTS';
import { ShanghaiClock } from '../core/ShanghaiClock';
import { ShuYoConstants } from '../core/ShuYoConstants';
import {
  ShuYoLibraryArea,
  ShuYoLibraryBookingRecord,
  ShuYoLibrarySeat,
  ShuYoLibraryVenue
} from '../models/ShuYoModels';
import { HttpClientService, ShuYoCookieJar, ShuYoHttpResult } from './HttpClientService';
import { JsonHelpers } from './JsonHelpers';

export interface ChaoxingFetchResult {
  areas: ShuYoLibraryArea[];
  activeArea: ShuYoLibraryArea | undefined;
  statusText: string;
}

export interface ChaoxingSubmitResult {
  ok: boolean;
  message: string;
  bookingId: string;
}

export interface ChaoxingCancelResult {
  ok: boolean;
  message: string;
}

export interface ChaoxingMyBookingsResult {
  ok: boolean;
  records: ShuYoLibraryBookingRecord[];
  message: string;
}

export interface ChaoxingParsedTime {
  day: string;
  timeHM: string;
  dateTime: string;
  epochMs: number;
}

/**
 * Chaoxing (`office.chaoxing.com`) library seat client for
 * Qianweichang Library, Jiading Library, and Yanchang Wenhui Library.
 */
export class ChaoxingBookingService {
  private static readonly indexPath: string = '/front/third/apps/seat/index';
  private static readonly selectPath: string = '/front/third/apps/seat/select';
  private static readonly oauthRedirectHost: string = 'zhstsg-jx.5read.com';
  private static verifiedUid: string = '';

  static clearSession(): void {
    ChaoxingBookingService.verifiedUid = '';
    ShuYoCookieJar.clearDomain('chaoxing.com');
    ShuYoCookieJar.clearDomain('office.chaoxing.com');
    ShuYoCookieJar.clearDomain(ChaoxingBookingService.oauthRedirectHost);
  }

  private static getIndexUrl(): string {
    return `${ShuYoConstants.chaoxingBaseUrl}${ChaoxingBookingService.indexPath}?fidEnc=${encodeURIComponent(ShuYoConstants.chaoxingFidEnc)}`;
  }

  static todayDateStr(): string {
    return ShanghaiClock.todayDateStr();
  }

  private static encodeForm(fields: Record<string, string>): string {
    const keys = Object.keys(fields);
    const parts: string[] = [];
    for (let i = 0; i < keys.length; i++) {
      const k = keys[i];
      parts.push(`${encodeURIComponent(k)}=${encodeURIComponent(fields[k])}`);
    }
    return parts.join('&');
  }

  private static secureExchangeRedirect(rawUrl: string): string {
    const trimmed = rawUrl.trim();
    if (!trimmed.toLowerCase().startsWith('http://')) {
      return trimmed;
    }
    const host = HttpClientService.extractHost(trimmed).toLowerCase();
    const knownHost = host === ChaoxingBookingService.oauthRedirectHost ||
      host === 'chaoxing.com' ||
      host.endsWith('.chaoxing.com');
    if (!knownHost) {
      return trimmed;
    }
    const rest = trimmed.substring(7);
    const slashIdx = rest.indexOf('/');
    const authority = slashIdx >= 0 ? rest.substring(0, slashIdx) : rest;
    const tail = slashIdx >= 0 ? rest.substring(slashIdx) : '';
    if (authority.includes('@')) {
      return trimmed;
    }
    const colonIdx = authority.indexOf(':');
    if (colonIdx >= 0 && authority.substring(colonIdx + 1) !== '80') {
      return trimmed;
    }
    return `https://${host}${tail}`;
  }

  private static isChaoxingHost(host: string): boolean {
    const h = host.toLowerCase();
    return h === 'chaoxing.com' || h.endsWith('.chaoxing.com');
  }

  private static isAllowedExchangeUrl(url: string): boolean {
    if (!url.toLowerCase().startsWith('https://')) {
      return false;
    }
    const host = HttpClientService.extractHost(url).toLowerCase();
    return host === ChaoxingBookingService.oauthRedirectHost || ChaoxingBookingService.isChaoxingHost(host);
  }

  private static buildHeaders(isAjax: boolean, refererUrl: string, hasForm: boolean): Record<string, string> {
    const hdrs: Record<string, string> = {
      'Accept': isAjax
        ? 'application/json, text/javascript, */*; q=0.01'
        : 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8'
    };
    if (isAjax) {
      hdrs['X-Requested-With'] = 'XMLHttpRequest';
    }
    if (refererUrl.length > 0) {
      hdrs['Referer'] = refererUrl;
    }
    if (hasForm) {
      hdrs['Origin'] = ShuYoConstants.chaoxingBaseUrl;
      hdrs['Content-Type'] = 'application/x-www-form-urlencoded; charset=UTF-8';
    }
    return hdrs;
  }

  private static async getFollowChaoxingRedirects(
    url: string,
    refererUrl: string
  ): Promise<ShuYoHttpResult> {
    let current = url;
    for (let hop = 0; hop < 8; hop++) {
      const resp = await HttpClientService.request(
        http.RequestMethod.GET,
        current,
        ChaoxingBookingService.buildHeaders(false, refererUrl, false),
        undefined,
        12000
      );
      if (resp.statusCode >= 300 && resp.statusCode < 400 && resp.location.length > 0) {
        const nextUrl = HttpClientService.resolveUrl(current, resp.location);
        const nextHost = HttpClientService.extractHost(nextUrl).toLowerCase();
        if (nextHost !== 'office.chaoxing.com' || !nextUrl.toLowerCase().startsWith('https://')) {
          return resp;
        }
        current = nextUrl;
        continue;
      }
      resp.location = current;
      return resp;
    }
    return {
      statusCode: 0,
      body: '',
      headers: {},
      location: current
    };
  }

  private static extractVerifiedUid(html: string): string {
    const m = new RegExp('userLoginInfo\\s*=\\s*(\\{[\\s\\S]*?\\})\\s*\\|\\|\\s*\\{\\}').exec(html);
    if (m === null) {
      return '';
    }
    const infoObj = JsonHelpers.parseObject(m[1]);
    const userInfo = JsonHelpers.asObject(infoObj !== undefined ? infoObj['userInfo'] : undefined);
    return JsonHelpers.str(userInfo, 'uid', '').trim();
  }

  private static async verifyOfficeSession(): Promise<boolean> {
    const resp = await ChaoxingBookingService.getFollowChaoxingRedirects(
      ChaoxingBookingService.getIndexUrl(),
      ChaoxingBookingService.getIndexUrl()
    );
    if (resp.statusCode !== 200) {
      ChaoxingBookingService.verifiedUid = '';
      return false;
    }
    const uid = ChaoxingBookingService.extractVerifiedUid(resp.body);
    ChaoxingBookingService.verifiedUid = uid;
    return uid.length > 0;
  }

  private static generateRandomState(): string {
    const blob = cryptoFramework.createRandom().generateRandomSync(16);
    if (blob.data.length !== 16) {
      throw new Error('安全随机数生成器不可用');
    }
    return ChaoxingBookingService.bytesToHex(blob.data);
  }

  private static extractQueryParam(url: string, name: string): string {
    const qIdx = url.indexOf('?');
    if (qIdx < 0) {
      return '';
    }
    const hashIdx = url.indexOf('#', qIdx);
    const query = hashIdx >= 0 ? url.substring(qIdx + 1, hashIdx) : url.substring(qIdx + 1);
    const pairs = query.split('&');
    for (let i = 0; i < pairs.length; i++) {
      const eq = pairs[i].indexOf('=');
      if (eq <= 0) {
        continue;
      }
      if (pairs[i].substring(0, eq) === name) {
        try {
          return decodeURIComponent(pairs[i].substring(eq + 1));
        } catch (_err) {
          return pairs[i].substring(eq + 1);
        }
      }
    }
    return '';
  }

  private static async exchangeSso(): Promise<boolean> {
    if (!ShuYoCookieJar.hasCookie(ShuYoConstants.ssoBaseUrl, 'SHU_OAUTH2')) {
      return false;
    }
    const expectedState = ChaoxingBookingService.generateRandomState();
    const authUrl =
      `${ShuYoConstants.ssoBaseUrl}/oauth/authorize` +
      `?client_id=${encodeURIComponent(ShuYoConstants.targetChaoxing.clientId)}` +
      `&response_type=code` +
      `&scope=${encodeURIComponent(ShuYoConstants.targetChaoxing.scope)}` +
      `&redirect_uri=${encodeURIComponent(ShuYoConstants.targetChaoxing.redirectUri)}` +
      `&state=${encodeURIComponent(expectedState)}`;

    const ssoResp = await HttpClientService.request(
      http.RequestMethod.GET,
      authUrl,
      ChaoxingBookingService.buildHeaders(false, '', false),
      undefined,
      12000
    );
    if (ssoResp.statusCode < 300 || ssoResp.statusCode >= 400 || ssoResp.location.length === 0) {
      return false;
    }
    const initialNext = HttpClientService.resolveUrl(authUrl, ssoResp.location);
    const returnedState = ChaoxingBookingService.extractQueryParam(initialNext, 'state');
    if (initialNext.length === 0 ||
      !HttpClientService.isHttpsUrl(initialNext) ||
      HttpClientService.extractHost(initialNext).toLowerCase() !== ChaoxingBookingService.oauthRedirectHost ||
      ChaoxingBookingService.extractQueryParam(initialNext, 'code').trim().length === 0 ||
      returnedState !== expectedState) {
      return false;
    }

    let nextUrl = initialNext;
    for (let hop = 0; hop < 10; hop++) {
      const target = ChaoxingBookingService.secureExchangeRedirect(nextUrl);
      if (!ChaoxingBookingService.isAllowedExchangeUrl(target)) {
        return false;
      }
      const hopResp = await HttpClientService.request(
        http.RequestMethod.GET,
        target,
        ChaoxingBookingService.buildHeaders(false, '', false),
        undefined,
        12000
      );
      if (hopResp.statusCode >= 300 && hopResp.statusCode < 400 && hopResp.location.length > 0) {
        nextUrl = HttpClientService.resolveUrl(target, hopResp.location);
        continue;
      }
      const finalHost = HttpClientService.extractHost(target).toLowerCase();
      return hopResp.statusCode === 200 && ChaoxingBookingService.isChaoxingHost(finalHost);
    }
    return false;
  }

  static async ensureSession(): Promise<boolean> {
    if (ChaoxingBookingService.verifiedUid.length > 0 ||
      ShuYoCookieJar.headerFor(ChaoxingBookingService.getIndexUrl()).length > 0) {
      if (await ChaoxingBookingService.verifyOfficeSession()) {
        return true;
      }
    }
    const exchanged = await ChaoxingBookingService.exchangeSso();
    if (!exchanged) {
      return false;
    }
    return await ChaoxingBookingService.verifyOfficeSession();
  }

  private static matchesVenue(venueId: string, roomObj: Record<string, Object>): boolean {
    const label = `${JsonHelpers.str(roomObj, 'secondLevelName', '')} ${JsonHelpers.str(roomObj, 'thirdLevelName', '')}`;
    if (venueId === 'qianweichang') {
      return label.includes('钱伟长');
    }
    if (venueId === 'jiading') {
      return label.includes('嘉定');
    }
    if (venueId === 'wenhui') {
      return label.includes('延长') || label.includes('文荟');
    }
    return false;
  }

  private static normalizeSeatNum(raw: string): string {
    const num = parseInt(raw.trim(), 10);
    if (!Number.isFinite(num) || num <= 0) {
      return raw.trim();
    }
    let out = `${num}`;
    while (out.length < 3) {
      out = `0${out}`;
    }
    return out;
  }

  private static hasLocalBookingOverlap(
    bookings: ShuYoLibraryBookingRecord[],
    areaId: string,
    seatLabel: string,
    day: string,
    startTime: string,
    endTime: string
  ): boolean {
    const slotBegin = `${day} ${startTime}`;
    const slotEnd = `${day} ${endTime}`;
    for (let i = 0; i < bookings.length; i++) {
      const rec = bookings[i];
      if (rec.status !== 'BOOKING' && rec.status !== 'IN_USE') {
        continue;
      }
      const matchSeat = rec.areaId === areaId &&
        (rec.seatId === seatLabel || rec.seatLabel === seatLabel);
      if (matchSeat && rec.day === day && rec.beginTime < slotEnd && rec.endTime > slotBegin) {
        return true;
      }
    }
    return false;
  }

  static async fetchAreasAndSeats(
    venue: ShuYoLibraryVenue,
    selectedAreaIdx: number,
    day: string,
    startTime: string,
    endTime: string,
    bookings: ShuYoLibraryBookingRecord[]
  ): Promise<ChaoxingFetchResult | undefined> {
    if (day !== ChaoxingBookingService.todayDateStr()) {
      return undefined;
    }
    const ok = await ChaoxingBookingService.ensureSession();
    if (!ok) {
      return undefined;
    }

    const indexUrl = ChaoxingBookingService.getIndexUrl();
    const roomListUrl =
      `${ShuYoConstants.chaoxingBaseUrl}/data/apps/seat/room/list` +
      `?time=&cpage=1&pageSize=100&firstLevelName=&secondLevelName=&thirdLevelName=` +
      `&day=${encodeURIComponent(day)}&deptIdEnc=${encodeURIComponent(ShuYoConstants.chaoxingFidEnc)}`;
    const listResp = await HttpClientService.request(
      http.RequestMethod.GET,
      roomListUrl,
      ChaoxingBookingService.buildHeaders(true, indexUrl, false),
      undefined,
      12000
    );
    if (listResp.statusCode !== 200) {
      return undefined;
    }
    const listEnvelope = JsonHelpers.parseObject(listResp.body);
    if (listEnvelope === undefined || !JsonHelpers.bool(listEnvelope, 'success', false)) {
      return undefined;
    }
    const listData = JsonHelpers.asObject(listEnvelope['data']);
    const rawRooms = JsonHelpers.asArray(listData !== undefined ? listData['seatRoomList'] : undefined);

    const areas: ShuYoLibraryArea[] = [];
    for (let i = 0; i < rawRooms.length; i++) {
      const rObj = JsonHelpers.asObject(rawRooms[i]);
      if (rObj === undefined || !ChaoxingBookingService.matchesVenue(venue.id, rObj)) {
        continue;
      }
      const roomId = JsonHelpers.str(rObj, 'id', '').trim();
      const areaName = JsonHelpers.str(rObj, 'thirdLevelName', '阅览室').trim();
      if (roomId.length === 0) {
        continue;
      }
      const capacity = Math.min(2000, Math.max(0, JsonHelpers.num(rObj, 'capacity', 0)));
      areas.push({
        id: roomId,
        name: areaName,
        totalCount: capacity,
        freeCount: capacity,
        seats: []
      });
    }
    if (areas.length === 0) {
      return undefined;
    }

    const safeIdx = Math.max(0, Math.min(selectedAreaIdx, areas.length - 1));
    const targetArea = areas[safeIdx];

    const infoBody = ChaoxingBookingService.encodeForm({
      'id': targetArea.id,
      'toDay': day,
      'fidEnc': ShuYoConstants.chaoxingFidEnc,
      'queryReserve': 'true'
    });
    const usedBody = ChaoxingBookingService.encodeForm({
      'roomId': targetArea.id,
      'startTime': startTime,
      'endTime': endTime,
      'day': day,
      'fidEnc': ShuYoConstants.chaoxingFidEnc
    });

    const pairRes = await Promise.all([
      HttpClientService.request(
        http.RequestMethod.POST,
        `${ShuYoConstants.chaoxingBaseUrl}/data/apps/seat/room/info`,
        ChaoxingBookingService.buildHeaders(true, indexUrl, true),
        infoBody,
        12000
      ),
      HttpClientService.request(
        http.RequestMethod.POST,
        `${ShuYoConstants.chaoxingBaseUrl}/data/apps/seat/getusedseatnums`,
        ChaoxingBookingService.buildHeaders(true, indexUrl, true),
        usedBody,
        12000
      )
    ]);

    const infoResp = pairRes[0];
    const usedResp = pairRes[1];
    if (infoResp.statusCode !== 200 || usedResp.statusCode !== 200) {
      return undefined;
    }
    const infoEnv = JsonHelpers.parseObject(infoResp.body);
    const usedEnv = JsonHelpers.parseObject(usedResp.body);
    if (infoEnv === undefined || !JsonHelpers.bool(infoEnv, 'success', false) ||
      usedEnv === undefined || !JsonHelpers.bool(usedEnv, 'success', false)) {
      return undefined;
    }

    const infoData = JsonHelpers.asObject(infoEnv['data']);
    const seatRoom = JsonHelpers.asObject(infoData !== undefined ? infoData['seatRoom'] : undefined);
    const capacity = Math.min(2000, Math.max(0, JsonHelpers.num(seatRoom, 'capacity', targetArea.totalCount)));
    const startNum = Math.max(1, JsonHelpers.num(seatRoom, 'startSeatNum', 1));
    if (capacity <= 0) {
      return undefined;
    }

    const usedData = JsonHelpers.asObject(usedEnv['data']);
    const seatReserves = JsonHelpers.asArray(usedData !== undefined ? usedData['seatReserves'] : undefined);
    const usedSet = new Set<string>();
    for (let i = 0; i < seatReserves.length; i++) {
      const resObj = JsonHelpers.asObject(seatReserves[i]);
      const rawSeatNum = JsonHelpers.str(resObj, 'seatNum', '').trim();
      if (rawSeatNum.length > 0) {
        usedSet.add(ChaoxingBookingService.normalizeSeatNum(rawSeatNum));
      }
    }

    const seats: ShuYoLibrarySeat[] = [];
    let freeCount = 0;
    for (let n = startNum; n < startNum + capacity; n++) {
      const code = ChaoxingBookingService.normalizeSeatNum(`${n}`);
      const isBooked = ChaoxingBookingService.hasLocalBookingOverlap(
        bookings,
        targetArea.id,
        code,
        day,
        startTime,
        endTime
      );
      const isBusy = usedSet.has(code);
      if (!isBusy && !isBooked) {
        freeCount++;
      }
      seats.push({
        id: code,
        seatLabel: code,
        areaId: targetArea.id,
        isBusy: isBusy,
        isDisabled: false,
        isBooked: isBooked
      });
    }

    const hydrated: ShuYoLibraryArea = {
      id: targetArea.id,
      name: targetArea.name,
      totalCount: seats.length,
      freeCount: freeCount,
      seats: seats
    };
    areas[safeIdx] = hydrated;

    return {
      areas: areas,
      activeArea: hydrated,
      statusText: `实时空位 · 超星图书馆（${startTime}-${endTime}）`
    };
  }

  static async submitBooking(
    venue: ShuYoLibraryVenue,
    area: ShuYoLibraryArea,
    seat: ShuYoLibrarySeat,
    day: string,
    startTime: string,
    endTime: string
  ): Promise<ChaoxingSubmitResult> {
    if (day !== ChaoxingBookingService.todayDateStr()) {
      return { ok: false, message: `${venue.name}超星系统仅支持预约当天时段`, bookingId: '' };
    }
    const ok = await ChaoxingBookingService.ensureSession();
    if (!ok) {
      return { ok: false, message: '超星图书馆会话已失效，请重新登录校园账号', bookingId: '' };
    }

    const indexUrl = ChaoxingBookingService.getIndexUrl();
    const selectUrl =
      `${ShuYoConstants.chaoxingBaseUrl}${ChaoxingBookingService.selectPath}` +
      `?deptIdEnc=${encodeURIComponent(ShuYoConstants.chaoxingFidEnc)}` +
      `&id=${encodeURIComponent(area.id)}` +
      `&day=${encodeURIComponent(day)}` +
      `&backLevel=2` +
      `&fidEnc=${encodeURIComponent(ShuYoConstants.chaoxingFidEnc)}`;

    const selectResp = await ChaoxingBookingService.getFollowChaoxingRedirects(selectUrl, indexUrl);
    if (selectResp.statusCode !== 200) {
      return { ok: false, message: '无法打开超星选座页面，请稍后重试', bookingId: '' };
    }
    if (selectResp.location.includes('/front/apps/reserve/error')) {
      return { ok: false, message: '当前区域暂时不可预约', bookingId: '' };
    }

    const saltMatch = new RegExp('id=["\']submit_enc["\']\\s+value=["\']([^"\']+)["\']', 'i').exec(selectResp.body);
    const salt = saltMatch !== null ? saltMatch[1].trim() : '';
    if (salt.length === 0) {
      return { ok: false, message: '未获取到选座校验参数，请刷新后重试', bookingId: '' };
    }

    const seatNum = ChaoxingBookingService.normalizeSeatNum(seat.seatLabel);
    const plain =
      `[captcha=]` +
      `[day=${day}]` +
      `[deptIdEnc=${ShuYoConstants.chaoxingFidEnc}]` +
      `[endTime=${endTime}]` +
      `[roomId=${area.id}]` +
      `[seatNum=${seatNum}]` +
      `[startTime=${startTime}]` +
      `[wyToken=]` +
      `[${salt}]`;
    const enc = ChaoxingBookingService.md5Hex(plain);

    const formBody = ChaoxingBookingService.encodeForm({
      'captcha': '',
      'day': day,
      'deptIdEnc': ShuYoConstants.chaoxingFidEnc,
      'endTime': endTime,
      'roomId': area.id,
      'seatNum': seatNum,
      'startTime': startTime,
      'wyToken': '',
      'enc': enc
    });

    const submitResp = await HttpClientService.request(
      http.RequestMethod.POST,
      `${ShuYoConstants.chaoxingBaseUrl}/data/apps/seat/submit`,
      ChaoxingBookingService.buildHeaders(true, selectUrl, true),
      formBody,
      15000
    );
    if (submitResp.statusCode !== 200) {
      return { ok: false, message: `预约提交失败 (${submitResp.statusCode})`, bookingId: '' };
    }
    const env = JsonHelpers.parseObject(submitResp.body);
    if (env === undefined) {
      return { ok: false, message: '超星预约返回格式异常，请查看我的预约确认', bookingId: '' };
    }
    if (!JsonHelpers.bool(env, 'success', false)) {
      const errMsg = JsonHelpers.str(
        env,
        'msg',
        JsonHelpers.str(env, 'message', '该座位已被预约或当前不可约')
      );
      return { ok: false, message: errMsg, bookingId: '' };
    }
    const resData = JsonHelpers.asObject(env['data']);
    const seatReserve = JsonHelpers.asObject(resData !== undefined ? resData['seatReserve'] : undefined);
    const reserveId = JsonHelpers.str(seatReserve, 'id', `cx-${Date.now()}`);
    return {
      ok: true,
      message: `实时预约成功：${venue.name} ${area.name} ${seatNum}号（${startTime}-${endTime}）`,
      bookingId: `cx:${venue.id}:${reserveId}`
    };
  }

  /**
   * 将超星毫秒/秒时间戳或日期时间字符串统一解析为东八区（UTC+8）格式。
   */
  static parseEpochToShanghai(rawVal: Object | undefined): ChaoxingParsedTime | undefined {
    if (rawVal === undefined || rawVal === null) {
      return undefined;
    }
    if (typeof rawVal === 'number') {
      if (!Number.isFinite(rawVal) || rawVal <= 0) {
        return undefined;
      }
      const epochMs = rawVal < 1e12 ? rawVal * 1000 : rawVal;
      const parts = ShanghaiClock.nowParts(epochMs);
      return {
        day: parts.dateStr,
        timeHM: parts.timeHM,
        dateTime: `${parts.dateStr} ${parts.timeHM}`,
        epochMs: epochMs
      };
    }
    if (typeof rawVal !== 'string') {
      return undefined;
    }
    const trimmed = rawVal.trim();
    if (trimmed.length === 0) {
      return undefined;
    }
    if (new RegExp('^\\d{10,16}$').test(trimmed)) {
      const n = Number(trimmed);
      if (Number.isFinite(n) && n > 0) {
        const epochMs = trimmed.length === 10 ? n * 1000 : n;
        const parts = ShanghaiClock.nowParts(epochMs);
        return {
          day: parts.dateStr,
          timeHM: parts.timeHM,
          dateTime: `${parts.dateStr} ${parts.timeHM}`,
          epochMs: epochMs
        };
      }
    }
    const dtMatch = new RegExp('^(\\d{4}-\\d{2}-\\d{2})[ T](\\d{2}:\\d{2})(?::\\d{2})?$').exec(trimmed);
    if (dtMatch !== null) {
      const dayPart = dtMatch[1];
      const hmPart = dtMatch[2];
      const hmSplit = hmPart.split(':');
      const hh = parseInt(hmSplit[0], 10);
      const mm = parseInt(hmSplit[1], 10);
      const epochMs = ShanghaiClock.epochMsForShanghaiTime(dayPart, hh, mm);
      return {
        day: dayPart,
        timeHM: hmPart,
        dateTime: `${dayPart} ${hmPart}`,
        epochMs: Number.isFinite(epochMs) ? epochMs : 0
      };
    }
    const hmOnly = new RegExp('^(\\d{2}:\\d{2})(?::\\d{2})?$').exec(trimmed);
    if (hmOnly !== null) {
      return {
        day: '',
        timeHM: hmOnly[1],
        dateTime: '',
        epochMs: 0
      };
    }
    return undefined;
  }

  private static fallbackChaoxingVenueName(venueId: string): string {
    if (venueId === 'jiading') {
      return '嘉定联合馆';
    }
    if (venueId === 'wenhui') {
      return '延长文荟馆';
    }
    return '钱伟长图书馆';
  }

  /**
   * 解析单条超星预约记录（兼容 curReserves / nearReserves / reservelist 返回结构）。
   */
  static parseChaoxingBookingItem(
    obj: Record<string, Object>,
    isCurrent: boolean,
    nowMs: number = Date.now()
  ): ShuYoLibraryBookingRecord | undefined {
    const rawId = JsonHelpers.str(obj, 'id', '').trim();
    if (rawId.length === 0) {
      return undefined;
    }
    const firstLevel = JsonHelpers.str(obj, 'firstLevelName', '').trim();
    const secondLevel = JsonHelpers.str(obj, 'secondLevelName', '').trim();
    const thirdLevel = JsonHelpers.str(obj, 'thirdLevelName', '阅览室').trim();
    const combinedVenueText = `${firstLevel} ${secondLevel} ${thirdLevel}`;
    let matchedVenueId = 'qianweichang';
    if (combinedVenueText.includes('嘉定')) {
      matchedVenueId = 'jiading';
    } else if (combinedVenueText.includes('文荟') || combinedVenueText.includes('延长')) {
      matchedVenueId = 'wenhui';
    }
    const venueName = secondLevel.length > 0
      ? secondLevel
      : ChaoxingBookingService.fallbackChaoxingVenueName(matchedVenueId);

    const seatLabel = ChaoxingBookingService.normalizeSeatNum(JsonHelpers.str(obj, 'seatNum', ''));
    const rawDay = JsonHelpers.str(obj, 'day', '').trim();
    const startParsed = ChaoxingBookingService.parseEpochToShanghai(obj['startTime']);
    const endParsed = ChaoxingBookingService.parseEpochToShanghai(obj['endTime']);

    let dayStr = rawDay.length >= 10
      ? rawDay.substring(0, 10)
      : (startParsed !== undefined && startParsed.day.length > 0
        ? startParsed.day
        : (endParsed !== undefined && endParsed.day.length > 0
          ? endParsed.day
          : ChaoxingBookingService.todayDateStr()));

    const beginTime = startParsed !== undefined && startParsed.dateTime.length > 0
      ? startParsed.dateTime
      : (startParsed !== undefined && startParsed.timeHM.length > 0
        ? `${dayStr} ${startParsed.timeHM}`
        : `${dayStr} `);
    let endEpochMs = endParsed !== undefined ? endParsed.epochMs : 0;
    let endTime = endParsed !== undefined && endParsed.dateTime.length > 0
      ? endParsed.dateTime
      : (endParsed !== undefined && endParsed.timeHM.length > 0
        ? `${dayStr} ${endParsed.timeHM}`
        : `${dayStr} `);
    if (endEpochMs <= 0 && endParsed !== undefined && endParsed.timeHM.length === 5 && dayStr.length === 10) {
      const hm = endParsed.timeHM.split(':');
      const calcMs = ShanghaiClock.epochMsForShanghaiTime(dayStr, parseInt(hm[0], 10), parseInt(hm[1], 10));
      if (Number.isFinite(calcMs)) {
        endEpochMs = calcMs;
      }
    }

    const rawStatus = JsonHelpers.str(obj, 'status', '').trim();
    const rawStatusText = `${JsonHelpers.str(obj, 'statusName', '')} ${JsonHelpers.str(obj, 'statusLabel', '')}`;
    const explicitCancel = JsonHelpers.bool(obj, 'canCancel', false) ||
      JsonHelpers.strList(obj, 'abilities').includes('cancel');

    let mappedStatus = 'FINISHED';
    let mappedLabel = '已结束';
    let canCancel = false;
    let canFinish = false;

    if (rawStatus === '2') {
      // 超星状态 2 为已退座（已正常履约完成）
      mappedStatus = 'FINISHED';
      mappedLabel = '已退座';
    } else if (rawStatus === '7') {
      mappedStatus = 'FINISHED';
      mappedLabel = '已结束';
    } else if (rawStatus === '4' ||
      rawStatusText.includes('取消') ||
      rawStatusText.includes('违约') ||
      rawStatusText.includes('爽约')) {
      mappedStatus = 'CANCEL';
      mappedLabel = rawStatusText.includes('违约') || rawStatusText.includes('爽约') ? '已违约/失效' : '已取消';
    } else if (rawStatus === '1') {
      if (isCurrent || (endEpochMs > 0 && endEpochMs > nowMs)) {
        mappedStatus = 'IN_USE';
        mappedLabel = '在座';
        canFinish = isCurrent;
      } else {
        mappedStatus = 'FINISHED';
        mappedLabel = '已结束';
      }
    } else if (rawStatus === '3') {
      if (isCurrent || (endEpochMs > 0 && endEpochMs > nowMs)) {
        mappedStatus = 'IN_USE';
        mappedLabel = '暂离';
        canFinish = isCurrent;
      } else {
        mappedStatus = 'FINISHED';
        mappedLabel = '已结束';
      }
    } else if (rawStatus === '0') {
      if (!isCurrent && endEpochMs > 0 && endEpochMs <= nowMs) {
        mappedStatus = 'FINISHED';
        mappedLabel = '已结束';
      } else {
        mappedStatus = 'BOOKING';
        mappedLabel = '待签到';
        canCancel = isCurrent || explicitCancel;
      }
    } else {
      mappedStatus = 'FINISHED';
      mappedLabel = rawStatus.length > 0 ? `状态 ${rawStatus}` : '已结束';
    }

    return {
      id: `cx:${matchedVenueId}:${rawId}`,
      venueId: matchedVenueId,
      venueName: venueName,
      areaId: JsonHelpers.str(obj, 'roomId', ''),
      areaName: thirdLevel.length > 0 ? thirdLevel : '阅览室',
      seatId: seatLabel,
      seatLabel: seatLabel,
      day: dayStr,
      beginTime: beginTime,
      endTime: endTime,
      status: mappedStatus,
      statusLabel: mappedLabel,
      canCancel: canCancel,
      canFinish: canFinish
    };
  }

  /**
   * 取消超星图书馆待签到预约（官方协议为 GET /data/apps/seat/cancel?id=xxx）。
   */
  static async cancelBooking(reserveId: string): Promise<ChaoxingCancelResult> {
    const cleanId = reserveId.trim();
    if (!new RegExp('^\\d+$').test(cleanId)) {
      return { ok: false, message: '预约编号无效，无法取消' };
    }
    const ok = await ChaoxingBookingService.ensureSession();
    if (!ok) {
      return { ok: false, message: '超星图书馆会话已失效，请重新登录校园账号' };
    }
    try {
      const indexUrl = ChaoxingBookingService.getIndexUrl();
      const cancelUrl = `${ShuYoConstants.chaoxingBaseUrl}/data/apps/seat/cancel?id=${encodeURIComponent(cleanId)}`;
      const resp = await HttpClientService.request(
        http.RequestMethod.GET,
        cancelUrl,
        ChaoxingBookingService.buildHeaders(true, indexUrl, false),
        undefined,
        12000
      );
      if (resp.statusCode !== 200) {
        return { ok: false, message: `取消预约请求失败 (${resp.statusCode})` };
      }
      const env = JsonHelpers.parseObject(resp.body);
      if (env === undefined) {
        return { ok: false, message: '超星取消接口返回异常，请前往预约系统确认' };
      }
      if (JsonHelpers.bool(env, 'success', false)) {
        return { ok: true, message: '已同步取消超星图书馆预约' };
      }
      const errMsg = JsonHelpers.str(env, 'msg', JsonHelpers.str(env, 'message', '取消预约失败'));
      if (errMsg.includes('已取消') || errMsg.includes('已结束') || errMsg.includes('不存在')) {
        return { ok: true, message: errMsg };
      }
      return { ok: false, message: errMsg };
    } catch (_err) {
      return { ok: false, message: '网络异常，未能取消超星图书馆预约' };
    }
  }

  /**
   * 超星图书馆提前退座（POST /data/apps/seat/signback，适用于在座/暂离状态）。
   */
  static async finishBooking(reserveId: string): Promise<ChaoxingCancelResult> {
    const cleanId = reserveId.trim();
    if (!new RegExp('^\\d+$').test(cleanId)) {
      return { ok: false, message: '预约编号无效，无法退座' };
    }
    const ok = await ChaoxingBookingService.ensureSession();
    if (!ok) {
      return { ok: false, message: '超星图书馆会话已失效，请重新登录校园账号' };
    }
    try {
      const indexUrl = ChaoxingBookingService.getIndexUrl();
      const body = ChaoxingBookingService.encodeForm({
        'id': cleanId
      });
      const resp = await HttpClientService.request(
        http.RequestMethod.POST,
        `${ShuYoConstants.chaoxingBaseUrl}/data/apps/seat/signback`,
        ChaoxingBookingService.buildHeaders(true, indexUrl, true),
        body,
        12000
      );
      if (resp.statusCode !== 200) {
        return { ok: false, message: `退座请求失败 (${resp.statusCode})` };
      }
      const env = JsonHelpers.parseObject(resp.body);
      if (env === undefined) {
        return { ok: false, message: '超星退座接口返回异常，请前往预约系统确认' };
      }
      if (JsonHelpers.bool(env, 'success', false)) {
        return { ok: true, message: '已同步退座，座位已释放' };
      }
      const errMsg = JsonHelpers.str(env, 'msg', JsonHelpers.str(env, 'message', '退座失败'));
      return { ok: false, message: errMsg };
    } catch (_err) {
      return { ok: false, message: '网络异常，未能完成超星图书馆退座' };
    }
  }

  /**
   * 拉取超星图书馆我的预约列表并附带同步成功状态：
   * 先读取首页区分 curReserves 与 nearReserves，再始终补拉 reservelist 以获取其他端取消/退座的终态记录。
   */
  static async fetchMyBookingsWithStatus(): Promise<ChaoxingMyBookingsResult> {
    const ok = await ChaoxingBookingService.ensureSession();
    if (!ok) {
      return { ok: false, records: [], message: '超星图书馆会话未就绪' };
    }
    const indexUrl = ChaoxingBookingService.getIndexUrl();
    const out: ShuYoLibraryBookingRecord[] = [];
    const seenIds = new Set<string>();
    const nowMs = Date.now();
    let homeOk = false;
    let listOk = false;

    try {
      const homeUrl =
        `${ShuYoConstants.chaoxingBaseUrl}/data/apps/seat/index` +
        `?fidEnc=${encodeURIComponent(ShuYoConstants.chaoxingFidEnc)}&r=${nowMs * 1000}`;
      const resp = await HttpClientService.request(
        http.RequestMethod.GET,
        homeUrl,
        ChaoxingBookingService.buildHeaders(true, indexUrl, false),
        undefined,
        12000
      );
      if (resp.statusCode === 200) {
        const env = JsonHelpers.parseObject(resp.body);
        if (env !== undefined && JsonHelpers.bool(env, 'success', false)) {
          homeOk = true;
          const data = JsonHelpers.asObject(env['data']);
          const curList = JsonHelpers.asArray(data !== undefined ? data['curReserves'] : undefined);
          for (let i = 0; i < curList.length; i++) {
            const obj = JsonHelpers.asObject(curList[i]);
            if (obj === undefined) {
              continue;
            }
            const parsed = ChaoxingBookingService.parseChaoxingBookingItem(obj, true, nowMs);
            if (parsed !== undefined && !seenIds.has(parsed.id)) {
              seenIds.add(parsed.id);
              out.push(parsed);
            }
          }
          const nearList = JsonHelpers.asArray(data !== undefined ? data['nearReserves'] : undefined);
          for (let i = 0; i < nearList.length; i++) {
            const obj = JsonHelpers.asObject(nearList[i]);
            if (obj === undefined) {
              continue;
            }
            const parsed = ChaoxingBookingService.parseChaoxingBookingItem(obj, false, nowMs);
            if (parsed !== undefined && !seenIds.has(parsed.id)) {
              seenIds.add(parsed.id);
              out.push(parsed);
            }
          }
        }
      }
    } catch (_err) {
      // 首页接口异常时继续尝试 reservelist
    }

    try {
      const url = `${ShuYoConstants.chaoxingBaseUrl}/data/apps/seat/reservelist?indexId=0&pageSize=20&type=-1`;
      const resp = await HttpClientService.request(
        http.RequestMethod.GET,
        url,
        ChaoxingBookingService.buildHeaders(true, indexUrl, false),
        undefined,
        12000
      );
      if (resp.statusCode === 200) {
        const env = JsonHelpers.parseObject(resp.body);
        if (env !== undefined && JsonHelpers.bool(env, 'success', false)) {
          listOk = true;
          const data = JsonHelpers.asObject(env['data']);
          const list = JsonHelpers.asArray(data !== undefined ? data['reserveList'] : undefined);
          for (let i = 0; i < list.length; i++) {
            const obj = JsonHelpers.asObject(list[i]);
            if (obj === undefined) {
              continue;
            }
            const parsed = ChaoxingBookingService.parseChaoxingBookingItem(obj, false, nowMs);
            if (parsed !== undefined && !seenIds.has(parsed.id)) {
              seenIds.add(parsed.id);
              out.push(parsed);
            }
          }
        }
      }
    } catch (_err) {
      // reservelist 异常时保留首页结果
    }

    if (homeOk || listOk) {
      return { ok: true, records: out, message: '' };
    }
    return { ok: false, records: [], message: '超星图书馆预约记录拉取失败' };
  }

  /**
   * 拉取超星图书馆我的预约列表：兼容旧调用方直接返回记录数组。
   */
  static async fetchMyBookings(): Promise<ShuYoLibraryBookingRecord[]> {
    const res = await ChaoxingBookingService.fetchMyBookingsWithStatus();
    return res.records;
  }

  private static bytesToHex(bytes: Uint8Array): string {
    const hexChars = '0123456789abcdef';
    let out = '';
    for (let i = 0; i < bytes.length; i++) {
      const b = bytes[i];
      out += hexChars.charAt((b >> 4) & 0x0f) + hexChars.charAt(b & 0x0f);
    }
    return out;
  }

  private static md5Hex(plain: string): string {
    const encoder = new util.TextEncoder();
    const bytes = encoder.encodeInto(plain);
    try {
      const md = cryptoFramework.createMd('MD5');
      md.updateSync({ data: bytes });
      const digest = md.digestSync();
      return ChaoxingBookingService.bytesToHex(digest.data);
    } catch (_err) {
      return ChaoxingBookingService.pureMd5Hex(bytes);
    }
  }

  private static pureMd5Hex(input: Uint8Array): string {
    const k: number[] = [
      0xd76aa478, 0xe8c7b756, 0x242070db, 0xc1bdceee, 0xf57c0faf, 0x4787c62a, 0xa8304613, 0xfd469501,
      0x698098d8, 0x8b44f7af, 0xffff5bb1, 0x895cd7be, 0x6b901122, 0xfd987193, 0xa679438e, 0x49b40821,
      0xf61e2562, 0xc040b340, 0x265e5a51, 0xe9b6c7aa, 0xd62f105d, 0x02441453, 0xd8a1e681, 0xe7d3fbc8,
      0x21e1cde6, 0xc33707d6, 0xf4d50d87, 0x455a14ed, 0xa9e3e905, 0xfcefa3f8, 0x676f02d9, 0x8d2a4c8a,
      0xfffa3942, 0x8771f681, 0x6d9d6122, 0xfde5380c, 0xa4beea44, 0x4bdecfa9, 0xf6bb4b60, 0xbebfbc70,
      0x289b7ec6, 0xeaa127fa, 0xd4ef3085, 0x04881d05, 0xd9d4d039, 0xe6db99e5, 0x1fa27cf8, 0xc4ac5665,
      0xf4292244, 0x432aff97, 0xab9423a7, 0xfc93a039, 0x655b59c3, 0x8f0ccc92, 0xffeff47d, 0x85845dd1,
      0x6fa87e4f, 0xfe2ce6e0, 0xa3014314, 0x4e0811a1, 0xf7537e82, 0xbd3af235, 0x2ad7d2bb, 0xeb86d391
    ];
    const s: number[] = [
      7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22,
      5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20,
      4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23,
      6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21
    ];

    const bitLen = input.length * 8;
    const padLen = ((input.length + 8) >> 6) * 64 + 64;
    const padded = new Uint8Array(padLen);
    padded.set(input);
    padded[input.length] = 0x80;
    padded[padLen - 8] = bitLen & 0xff;
    padded[padLen - 7] = (bitLen >>> 8) & 0xff;
    padded[padLen - 6] = (bitLen >>> 16) & 0xff;
    padded[padLen - 5] = (bitLen >>> 24) & 0xff;
    const hiBits = Math.floor(bitLen / 4294967296);
    padded[padLen - 4] = hiBits & 0xff;
    padded[padLen - 3] = (hiBits >>> 8) & 0xff;
    padded[padLen - 2] = (hiBits >>> 16) & 0xff;
    padded[padLen - 1] = (hiBits >>> 24) & 0xff;

    let a0 = 0x67452301;
    let b0 = 0xefcdab89;
    let c0 = 0x98badcfe;
    let d0 = 0x10325476;

    for (let offset = 0; offset < padLen; offset += 64) {
      const m: number[] = [];
      for (let j = 0; j < 16; j++) {
        const idx = offset + j * 4;
        m.push(
          padded[idx] |
          (padded[idx + 1] << 8) |
          (padded[idx + 2] << 16) |
          (padded[idx + 3] << 24)
        );
      }

      let a = a0;
      let b = b0;
      let c = c0;
      let d = d0;

      for (let i = 0; i < 64; i++) {
        let f = 0;
        let g = 0;
        if (i < 16) {
          f = (b & c) | ((~b) & d);
          g = i;
        } else if (i < 32) {
          f = (d & b) | ((~d) & c);
          g = (5 * i + 1) % 16;
        } else if (i < 48) {
          f = b ^ c ^ d;
          g = (3 * i + 5) % 16;
        } else {
          f = c ^ (b | (~d));
          g = (7 * i) % 16;
        }
        const temp = d;
        d = c;
        c = b;
        const sum = (a + f + k[i] + m[g]) | 0;
        const shift = s[i];
        const rot = (sum << shift) | (sum >>> (32 - shift));
        b = (b + rot) | 0;
        a = temp;
      }

      a0 = (a0 + a) | 0;
      b0 = (b0 + b) | 0;
      c0 = (c0 + c) | 0;
      d0 = (d0 + d) | 0;
    }

    const words: number[] = [a0, b0, c0, d0];
    const out = new Uint8Array(16);
    for (let i = 0; i < 4; i++) {
      out[i * 4] = words[i] & 0xff;
      out[i * 4 + 1] = (words[i] >>> 8) & 0xff;
      out[i * 4 + 2] = (words[i] >>> 16) & 0xff;
      out[i * 4 + 3] = (words[i] >>> 24) & 0xff;
    }
    return ChaoxingBookingService.bytesToHex(out);
  }
}
