import { http } from '@kit.NetworkKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { ShanghaiClock } from '../core/ShanghaiClock';
import { ShuYoConstants } from '../core/ShuYoConstants';
import {
  ShuYoLibraryArea,
  ShuYoLibraryBookingRecord,
  ShuYoLibrarySeat,
  ShuYoLibraryVenue
} from '../models/ShuYoModels';
import { ChaoxingBookingService } from './ChaoxingBookingService';
import { HttpClientService, ShuYoCookieJar } from './HttpClientService';
import { JsonHelpers } from './JsonHelpers';
import { RawFileService } from './RawFileService';
import { LibraryBookingDemoGenerator } from './library/LibraryBookingDemoGenerator';
import { LibraryBookingRecordParser } from './library/LibraryBookingRecordParser';
import { LibraryThereSessionClient, ShuYoThereFailure } from './library/LibraryThereSessionClient';

export { ShuYoThereFailure };

export interface ShuYoLibrarySlotQueryResult {
  areas: ShuYoLibraryArea[];
  activeArea: ShuYoLibraryArea | undefined;
  isLive: boolean;
  statusText: string;
  failure?: ShuYoThereFailure;
}

export interface ShuYoLibraryBookResult {
  ok: boolean;
  message: string;
  record?: ShuYoLibraryBookingRecord;
}

export interface ShuYoLibraryBookingsSyncResult {
  records: ShuYoLibraryBookingRecord[];
  syncedVenueIds: string[];
  failedVenueIds: string[];
  hasAnySuccess: boolean;
}

export class LibraryBookingService {
  static readonly venues: ShuYoLibraryVenue[] = [
    { id: 'studySpace', name: '宝山24H学习空间', campusName: '宝山校区', areaNames: ['A区', 'B区', 'C区'] },
    { id: 'library', name: '宝山校本部图书馆', campusName: '宝山校区', areaNames: ['二楼东侧', '二楼西侧', '三楼阅览室'] },
    { id: 'qianweichang', name: '钱伟长图书馆', campusName: '宝山校区', areaNames: ['四楼外圈', '四楼内圈', '五楼外圈', '五楼内圈'] },
    { id: 'scienceArt', name: '科艺中心共享空间', campusName: '宝山校区', areaNames: ['创作中心A', '创作中心B'] },
    { id: 'yanchang', name: '延长智能中心', campusName: '延长校区', areaNames: ['B区', 'C区'] },
    { id: 'wenhui', name: '延长文荟馆', campusName: '延长校区', areaNames: ['一楼自修区', '二楼自修区'] },
    { id: 'jiading', name: '嘉定联合馆', campusName: '嘉定校区', areaNames: ['一楼自修室', '二楼自修区'] }
  ];

  static readonly timeOptions: string[] = [
    '08:00', '08:30', '09:00', '09:30', '10:00', '10:30', '11:00', '11:30',
    '12:00', '12:30', '13:00', '13:30', '14:00', '14:30', '15:00', '15:30',
    '16:00', '16:30', '17:00', '17:30', '18:00', '18:30', '19:00', '19:30',
    '20:00', '20:30', '21:00', '21:30', '22:00'
  ];

  static readonly thereVenueIds: string[] = ['studySpace', 'library', 'yanchang', 'scienceArt'];
  static readonly chaoxingVenueIds: string[] = ['qianweichang', 'wenhui', 'jiading'];

  private static liveRawRooms: Map<string, Record<string, Object>> = new Map<string, Record<string, Object>>();

  static clearSession(): void {
    LibraryBookingService.liveRawRooms.clear();
    LibraryThereSessionClient.clearSession();
  }

  static getRulesMarkdown(): string {
    return RawFileService.readText('library_booking/rules.md');
  }

  static getQaMarkdown(): string {
    return RawFileService.readText('library_booking/qa.md');
  }

  static todayDateStr(): string {
    return ShanghaiClock.dateStrWithOffset(0);
  }

  static tomorrowDateStr(): string {
    return ShanghaiClock.dateStrWithOffset(1);
  }

  static isValidTimeSlot(startTime: string, endTime: string): boolean {
    return startTime < endTime;
  }

  static hasTimeOverlap(beginA: string, endA: string, beginB: string, endB: string): boolean {
    return LibraryBookingDemoGenerator.hasTimeOverlap(beginA, endA, beginB, endB);
  }

  static buildAreasForVenue(
    venue: ShuYoLibraryVenue,
    bookings: ShuYoLibraryBookingRecord[]
  ): ShuYoLibraryArea[] {
    return LibraryBookingDemoGenerator.buildAreasForVenue(venue, bookings);
  }

  static buildAreasForSlot(
    venue: ShuYoLibraryVenue,
    day: string,
    startTime: string,
    endTime: string,
    bookings: ShuYoLibraryBookingRecord[]
  ): ShuYoLibraryArea[] {
    return LibraryBookingDemoGenerator.buildAreasForSlot(venue, day, startTime, endTime, bookings);
  }

  static extractThereCsrfToken(rawCookieValue: string): string {
    return LibraryThereSessionClient.extractThereCsrfToken(rawCookieValue);
  }

  static normalizeBookingRecord(
    rec: ShuYoLibraryBookingRecord,
    nowMs: number = Date.now()
  ): ShuYoLibraryBookingRecord {
    return LibraryBookingRecordParser.normalizeBookingRecord(rec, nowMs);
  }

  static formatBookingTimeRange(beginTime: string, endTime: string): string {
    return LibraryBookingRecordParser.formatBookingTimeRange(beginTime, endTime);
  }

  static parseThereBookingItem(
    venueId: string,
    venueName: string,
    item: Record<string, Object>,
    nowMs: number = Date.now()
  ): ShuYoLibraryBookingRecord | undefined {
    return LibraryBookingRecordParser.parseThereBookingItem(venueId, venueName, item, nowMs);
  }

  private static parseThereRooms(
    venueId: string,
    areaId: string,
    rawRooms: Object[],
    day: string,
    startTime: string,
    endTime: string,
    bookings: ShuYoLibraryBookingRecord[]
  ): ShuYoLibrarySeat[] {
    const slotBegin = `${day} ${startTime}`;
    const slotEnd = `${day} ${endTime}`;
    const out: ShuYoLibrarySeat[] = [];

    for (let i = 0; i < rawRooms.length; i++) {
      const rObj = JsonHelpers.asObject(rawRooms[i]);
      if (rObj === undefined) {
        continue;
      }
      const id = JsonHelpers.str(rObj, 'id', '').trim();
      const name = JsonHelpers.str(rObj, 'name', id).trim();
      if (id.length === 0 && name.length === 0) {
        continue;
      }
      const seatId = id.length > 0 ? id : name;
      const seatLabel = name.length > 0 ? name : id;
      LibraryBookingService.liveRawRooms.set(`${venueId}|${areaId}|${seatId}`, rObj);

      const isDisabled = JsonHelpers.bool(rObj, 'disabled', false);
      const isBusyRemote = JsonHelpers.bool(rObj, 'isBusy', false);
      let isBooked = JsonHelpers.bool(rObj, 'isBooked', false);
      if (!isBooked) {
        for (let b = 0; b < bookings.length; b++) {
          const rec = bookings[b];
          if ((rec.status === 'BOOKING' || rec.status === 'IN_USE') &&
            rec.areaId === areaId &&
            (rec.seatId === seatId || rec.seatLabel === seatLabel) &&
            rec.day === day &&
            LibraryBookingDemoGenerator.hasTimeOverlap(rec.beginTime, rec.endTime, slotBegin, slotEnd)) {
            isBooked = true;
            break;
          }
        }
      }

      const abilities = JsonHelpers.strList(rObj, 'abilities');
      const canBook = abilities.length === 0 || abilities.includes('booking');
      const isBusy = isBusyRemote || (!isDisabled && !isBooked && !canBook);

      out.push({
        id: seatId,
        seatLabel: seatLabel,
        areaId: areaId,
        isBusy: isBusy,
        isDisabled: isDisabled,
        isBooked: isBooked
      });
    }

    return out;
  }

  private static async fetchThereSingleAreaSeats(
    venueId: string,
    sessionId: string,
    useWebVpn: boolean,
    targetArea: ShuYoLibraryArea,
    day: string,
    startTime: string,
    endTime: string,
    bookings: ShuYoLibraryBookingRecord[]
  ): Promise<ShuYoLibraryArea | undefined> {
    const beginParam = encodeURIComponent(`${day} ${startTime}`);
    const endParam = encodeURIComponent(`${day} ${endTime}`);
    const areaDetailJson = await LibraryThereSessionClient.thereApiGet(
      venueId,
      sessionId,
      useWebVpn,
      `/api/v3/booking-status/areas/${encodeURIComponent(targetArea.id)}?begin=${beginParam}&end=${endParam}`
    );
    if (areaDetailJson === undefined) {
      return undefined;
    }
    const detailData = JsonHelpers.asObject(areaDetailJson['data']);
    const rawRooms = JsonHelpers.asArray(detailData !== undefined ? detailData['rooms'] : undefined);
    const parsedSeats = LibraryBookingService.parseThereRooms(
      venueId,
      targetArea.id,
      rawRooms,
      day,
      startTime,
      endTime,
      bookings
    );
    if (parsedSeats.length === 0) {
      return undefined;
    }

    let liveFree = 0;
    for (let i = 0; i < parsedSeats.length; i++) {
      const s = parsedSeats[i];
      if (!s.isDisabled && !s.isBusy && !s.isBooked) {
        liveFree++;
      }
    }

    return {
      id: targetArea.id,
      name: targetArea.name,
      totalCount: parsedSeats.length,
      freeCount: liveFree,
      seats: parsedSeats
    };
  }

  static async fetchAreasAndSeatsForSlot(
    venue: ShuYoLibraryVenue,
    selectedAreaIdx: number,
    day: string,
    startTime: string,
    endTime: string,
    bookings: ShuYoLibraryBookingRecord[],
    isDemoMode: boolean,
    useWebVpn: boolean
  ): Promise<ShuYoLibrarySlotQueryResult> {
    const isOverview = venue.id === 'studySpace' && selectedAreaIdx < 0;
    const fallbackAreas = LibraryBookingDemoGenerator.buildAreasForSlot(venue, day, startTime, endTime, bookings);
    const safeIdx = Math.max(0, Math.min(selectedAreaIdx, Math.max(0, fallbackAreas.length - 1)));
    const fallbackActive = isOverview
      ? LibraryBookingDemoGenerator.mergeStudySpaceOverviewArea(fallbackAreas)
      : (fallbackAreas.length > 0 ? fallbackAreas[safeIdx] : undefined);

    const meta = LibraryThereSessionClient.getVenueMeta(venue.id);
    const defaultStatus = isDemoMode
      ? '演示模式 · 按所选时段模拟'
      : '未登录统一身份认证 · 显示模拟空位（登录后查询实时）';
    const fallbackResult: ShuYoLibrarySlotQueryResult = {
      areas: fallbackAreas,
      activeArea: fallbackActive,
      isLive: false,
      statusText: defaultStatus,
      failure: isDemoMode ? ShuYoThereFailure.NONE : ShuYoThereFailure.LOGIN_REQUIRED
    };

    if (isDemoMode || meta === undefined) {
      return fallbackResult;
    }
    if (!ShuYoCookieJar.hasCookie(ShuYoConstants.ssoBaseUrl, 'SHU_OAUTH2')) {
      return fallbackResult;
    }

    if (meta.isChaoxing) {
      if (day !== LibraryBookingService.todayDateStr()) {
        return {
          areas: fallbackAreas,
          activeArea: fallbackActive,
          isLive: false,
          statusText: `${venue.name}超星系统仅支持预约当天 · 当前展示模拟空位`
        };
      }
      try {
        const cxRes = await ChaoxingBookingService.fetchAreasAndSeats(
          venue,
          safeIdx,
          day,
          startTime,
          endTime,
          bookings
        );
        if (cxRes !== undefined) {
          return {
            areas: cxRes.areas,
            activeArea: cxRes.activeArea,
            isLive: true,
            statusText: cxRes.statusText
          };
        }
      } catch (_err) {
        return {
          areas: fallbackAreas,
          activeArea: fallbackActive,
          isLive: false,
          statusText: `${venue.name}超星系统查询异常 · 点击「刷新空位」重试`,
          failure: ShuYoThereFailure.UNCERTAIN
        };
      }
      return {
        areas: fallbackAreas,
        activeArea: fallbackActive,
        isLive: false,
        statusText: `${venue.name}超星系统未返回座位数据 · 请确认已登录校园账号`,
        failure: ShuYoThereFailure.LOGIN_REQUIRED
      };
    }

    if (!meta.isThere) {
      return fallbackResult;
    }

    try {
      const session = await LibraryThereSessionClient.ensureThereSession(venue.id, useWebVpn);
      if (session.failure !== ShuYoThereFailure.NONE) {
        return {
          areas: fallbackAreas,
          activeArea: fallbackActive,
          isLive: false,
          statusText: session.message,
          failure: session.failure
        };
      }
      const sessionId = session.sessionId;
      const areasJson = await LibraryThereSessionClient.thereApiGet(
        venue.id,
        sessionId,
        useWebVpn,
        `/api/v3/booking-status/areas?begin=${encodeURIComponent(day)}&end=${encodeURIComponent(day)}`
      );
      if (areasJson === undefined) {
        return {
          areas: fallbackAreas,
          activeArea: fallbackActive,
          isLive: false,
          statusText: '实时空位查询失败 · 点击「刷新空位」重试',
          failure: ShuYoThereFailure.UNCERTAIN
        };
      }
      const rawAreaList = JsonHelpers.asArray(areasJson['data']);
      if (rawAreaList.length === 0) {
        return {
          areas: fallbackAreas,
          activeArea: fallbackActive,
          isLive: false,
          statusText: `${venue.name}该时段暂无可预约分区`,
          failure: ShuYoThereFailure.NONE
        };
      }

      const liveAreas: ShuYoLibraryArea[] = [];
      for (let i = 0; i < rawAreaList.length; i++) {
        const aObj = JsonHelpers.asObject(rawAreaList[i]);
        if (aObj === undefined) {
          continue;
        }
        const aId = JsonHelpers.str(aObj, 'id', '').trim();
        const aName = JsonHelpers.str(aObj, 'name', '').trim();
        if (aId.length === 0 || aName.length === 0) {
          continue;
        }
        const totalCnt = JsonHelpers.num(aObj, 'totalResourceCount', 0);
        const freeCnt = JsonHelpers.num(aObj, 'freeResourceCount', totalCnt);
        liveAreas.push({
          id: aId,
          name: aName,
          totalCount: totalCnt,
          freeCount: freeCnt,
          seats: []
        });
      }

      if (liveAreas.length === 0) {
        return {
          areas: fallbackAreas,
          activeArea: fallbackActive,
          isLive: false,
          statusText: `${venue.name}实时分区数据为空 · 点击「刷新空位」重试`,
          failure: ShuYoThereFailure.UNCERTAIN
        };
      }

      if (isOverview) {
        const hydratedZones = await Promise.all(
          liveAreas.map((areaItem: ShuYoLibraryArea): Promise<ShuYoLibraryArea | undefined> =>
            LibraryBookingService.fetchThereSingleAreaSeats(
              venue.id,
              sessionId,
              useWebVpn,
              areaItem,
              day,
              startTime,
              endTime,
              bookings
            )
          )
        );
        const validZones: ShuYoLibraryArea[] = [];
        for (let i = 0; i < liveAreas.length; i++) {
          const hz = hydratedZones[i];
          if (hz !== undefined) {
            liveAreas[i] = hz;
            validZones.push(hz);
          }
        }
        if (validZones.length === 0) {
          return {
            areas: fallbackAreas,
            activeArea: fallbackActive,
            isLive: false,
            statusText: '实时座位数据为空 · 点击「刷新空位」重试',
            failure: ShuYoThereFailure.UNCERTAIN
          };
        }
        const overviewArea = LibraryBookingDemoGenerator.mergeStudySpaceOverviewArea(validZones);
        return {
          areas: liveAreas,
          activeArea: overviewArea,
          isLive: true,
          statusText: `实时空位 · 全馆总览（${startTime}-${endTime}）`
        };
      }

      const targetIdx = Math.max(0, Math.min(selectedAreaIdx, liveAreas.length - 1));
      const targetArea = liveAreas[targetIdx];
      const hydratedArea = await LibraryBookingService.fetchThereSingleAreaSeats(
        venue.id,
        sessionId,
        useWebVpn,
        targetArea,
        day,
        startTime,
        endTime,
        bookings
      );
      if (hydratedArea === undefined) {
        return {
          areas: liveAreas,
          activeArea: targetArea,
          isLive: false,
          statusText: `${targetArea.name}座位明细查询失败 · 点击「刷新空位」重试`,
          failure: ShuYoThereFailure.UNCERTAIN
        };
      }
      liveAreas[targetIdx] = hydratedArea;

      return {
        areas: liveAreas,
        activeArea: hydratedArea,
        isLive: true,
        statusText: `实时空位 · there.shu.edu.cn（${startTime}-${endTime}）`
      };
    } catch (_err) {
      hilog.info(0x5348, 'ShuYoThere', '%{public}s | %{public}s', 'slot/exception', `${venue.id}`);
      return {
        areas: fallbackAreas,
        activeArea: fallbackActive,
        isLive: false,
        statusText: '暂时无法连接预约系统 · 校外请开启 WebVPN 或连接校园网后重试',
        failure: ShuYoThereFailure.UNREACHABLE
      };
    }
  }

  static async createBooking(
    venue: ShuYoLibraryVenue,
    area: ShuYoLibraryArea,
    seat: ShuYoLibrarySeat,
    day: string,
    startTime: string,
    endTime: string,
    isLiveMode: boolean,
    useWebVpn: boolean,
    isDemoMode: boolean = false
  ): Promise<ShuYoLibraryBookResult> {
    if (seat.isDisabled || seat.isBusy || seat.isBooked) {
      return { ok: false, message: '该座位当前时段已被占用或不可用' };
    }

    if (!isLiveMode) {
      if (!isDemoMode) {
        return {
          ok: false,
          message: '当前未连接到图书馆实时系统，请连接校园网或开启 WebVPN 后刷新重试'
        };
      }
      const rec: ShuYoLibraryBookingRecord = {
        id: `bk-${Date.now()}`,
        venueId: venue.id,
        venueName: venue.name,
        areaId: area.id,
        areaName: area.name,
        seatId: seat.id,
        seatLabel: seat.seatLabel,
        day: day,
        beginTime: `${day} ${startTime}`,
        endTime: `${day} ${endTime}`,
        status: 'BOOKING',
        statusLabel: '待签到',
        canCancel: true,
        canFinish: false
      };
      return {
        ok: true,
        message: `演示预约成功：${venue.name} ${area.name} ${seat.seatLabel}号（${startTime}-${endTime}）`,
        record: rec
      };
    }

    const meta = LibraryThereSessionClient.getVenueMeta(venue.id);
    if (meta !== undefined && meta.isChaoxing) {
      const cxSubmit = await ChaoxingBookingService.submitBooking(venue, area, seat, day, startTime, endTime);
      if (!cxSubmit.ok) {
        return { ok: false, message: cxSubmit.message };
      }
      const rec: ShuYoLibraryBookingRecord = {
        id: cxSubmit.bookingId,
        venueId: venue.id,
        venueName: venue.name,
        areaId: area.id,
        areaName: area.name,
        seatId: seat.id,
        seatLabel: seat.seatLabel,
        day: day,
        beginTime: `${day} ${startTime}`,
        endTime: `${day} ${endTime}`,
        status: 'BOOKING',
        statusLabel: '待签到',
        canCancel: true,
        canFinish: false
      };
      return {
        ok: true,
        message: cxSubmit.message,
        record: rec
      };
    }

    try {
      let session = await LibraryThereSessionClient.ensureThereSession(venue.id, useWebVpn);
      if (session.failure !== ShuYoThereFailure.NONE) {
        return { ok: false, message: session.message };
      }
      let sessionId = session.sessionId;
      let profileJson = await LibraryThereSessionClient.thereApiGet(
        venue.id,
        sessionId,
        useWebVpn,
        '/api/v3/my/profile'
      );
      if (profileJson === undefined) {
        LibraryThereSessionClient.dropCachedSession(venue.id, useWebVpn);
        session = await LibraryThereSessionClient.ensureThereSession(venue.id, useWebVpn);
        if (session.failure !== ShuYoThereFailure.NONE) {
          return { ok: false, message: session.message };
        }
        sessionId = session.sessionId;
        profileJson = await LibraryThereSessionClient.thereApiGet(
          venue.id,
          sessionId,
          useWebVpn,
          '/api/v3/my/profile'
        );
      }
      const profileData = JsonHelpers.asObject(profileJson !== undefined ? profileJson['data'] : undefined);
      const userId = JsonHelpers.str(profileData, 'id', '').trim();
      const userName = JsonHelpers.str(profileData, 'name', 'SHUer').trim();
      const rawRoom = LibraryBookingService.liveRawRooms.get(`${venue.id}|${area.id}|${seat.id}`);
      if (userId.length === 0 || rawRoom === undefined) {
        return { ok: false, message: '未获取到完整用户信息或座位信息，请刷新后重试' };
      }

      const timeSlot: Record<string, Object> = {
        'startDate': day,
        'startTime': startTime,
        'endDate': day,
        'endTime': endTime
      };
      const roomsArr: Object[] = [rawRoom];
      const timesArr: Object[] = [timeSlot];
      const membersArr: Object[] = [userId];
      const payload: Record<string, Object> = {
        'rooms': roomsArr,
        'times': timesArr,
        'subject': userName,
        'meetingMembers': membersArr
      };
      const baseUrl = LibraryThereSessionClient.thereBase(useWebVpn);
      const bookingUrl = `${baseUrl}/api/v3/bookings`;
      const postResp = await HttpClientService.request(
        http.RequestMethod.POST,
        bookingUrl,
        LibraryThereSessionClient.withGatewayCookie(
          bookingUrl,
          LibraryThereSessionClient.buildThereHeaders(venue.id, sessionId, useWebVpn, http.RequestMethod.POST, bookingUrl)
        ),
        JSON.stringify(payload),
        12000
      );
      const postObj = JsonHelpers.parseObject(postResp.body);
      if (postResp.statusCode !== 200 || postObj === undefined || JsonHelpers.num(postObj, 'code', -1) !== 0) {
        const errMsg = JsonHelpers.str(
          postObj,
          'warnMessage',
          JsonHelpers.str(postObj, 'message', '预约失败，该座位可能刚刚被他人预约')
        );
        return { ok: false, message: errMsg };
      }

      const dataArr = JsonHelpers.asArray(postObj['data']);
      const createdObj = dataArr.length > 0 ? JsonHelpers.asObject(dataArr[0]) : undefined;
      const bookingId = JsonHelpers.str(createdObj, 'id', `live-${Date.now()}`);
      const rec: ShuYoLibraryBookingRecord = {
        id: bookingId,
        venueId: venue.id,
        venueName: venue.name,
        areaId: area.id,
        areaName: area.name,
        seatId: seat.id,
        seatLabel: seat.seatLabel,
        day: day,
        beginTime: `${day} ${startTime}`,
        endTime: `${day} ${endTime}`,
        status: 'BOOKING',
        statusLabel: '待签到',
        canCancel: true,
        canFinish: false
      };
      return {
        ok: true,
        message: `实时预约成功：${area.name} ${seat.seatLabel}号（${startTime}-${endTime}）`,
        record: rec
      };
    } catch (_err) {
      return { ok: false, message: '实时预约请求失败，请检查校园网或 WebVPN 连接' };
    }
  }

  private static async fetchThereBookingDetail(
    venueId: string,
    sessionId: string,
    useWebVpn: boolean,
    bookingId: string
  ): Promise<Record<string, Object> | undefined> {
    const showChecks = venueId === 'library' || venueId === 'studySpace';
    const path = `/api/v3/bookings/${encodeURIComponent(bookingId)}${showChecks ? '?showChecks=true' : ''}`;
    const detailJson = await LibraryThereSessionClient.thereApiGet(venueId, sessionId, useWebVpn, path);
    return detailJson !== undefined ? JsonHelpers.asObject(detailJson['data']) : undefined;
  }

  static async cancelBooking(
    rec: ShuYoLibraryBookingRecord,
    isDemoMode: boolean,
    useWebVpn: boolean
  ): Promise<ShuYoLibraryBookResult> {
    if (isDemoMode) {
      return { ok: true, message: '演示预约已取消' };
    }
    if (rec.id.startsWith('cx:')) {
      const parts = rec.id.split(':');
      const reserveId = parts.length >= 3 ? parts[2] : '';
      const cxRes = await ChaoxingBookingService.cancelBooking(reserveId);
      return { ok: cxRes.ok, message: cxRes.message };
    }
    if (rec.id.startsWith('bk-') || rec.id.startsWith('live-')) {
      return {
        ok: false,
        message: '该记录缺少服务端预约编号，请前往学校预约系统确认取消以免违约'
      };
    }
    try {
      let session = await LibraryThereSessionClient.ensureThereSession(rec.venueId, useWebVpn);
      if (session.failure !== ShuYoThereFailure.NONE) {
        return { ok: false, message: session.message };
      }
      let detail = await LibraryBookingService.fetchThereBookingDetail(
        rec.venueId,
        session.sessionId,
        useWebVpn,
        rec.id
      );
      if (detail === undefined) {
        LibraryThereSessionClient.dropCachedSession(rec.venueId, useWebVpn);
        session = await LibraryThereSessionClient.ensureThereSession(rec.venueId, useWebVpn);
        if (session.failure !== ShuYoThereFailure.NONE) {
          return { ok: false, message: session.message };
        }
        detail = await LibraryBookingService.fetchThereBookingDetail(
          rec.venueId,
          session.sessionId,
          useWebVpn,
          rec.id
        );
      }
      if (detail !== undefined) {
        const abilities = JsonHelpers.strList(detail, 'abilities');
        if (!abilities.includes('cancel')) {
          if (abilities.includes('close')) {
            return { ok: false, message: '该预约已签到使用中，请点击「退座」释放座位' };
          }
          return { ok: false, message: '当前预约不可取消（可能已结束或已取消），请刷新记录确认' };
        }
      }
      const baseUrl = LibraryThereSessionClient.thereBase(useWebVpn);
      const cancelUrl = `${baseUrl}/api/v3/bookings/${encodeURIComponent(rec.id)}/cancel`;
      const resp = await HttpClientService.request(
        http.RequestMethod.DELETE,
        cancelUrl,
        LibraryThereSessionClient.withGatewayCookie(
          cancelUrl,
          LibraryThereSessionClient.buildThereHeaders(rec.venueId, session.sessionId, useWebVpn, http.RequestMethod.DELETE, cancelUrl)
        ),
        undefined,
        12000
      );
      const obj = JsonHelpers.parseObject(resp.body);
      if (resp.statusCode === 200 && obj !== undefined && JsonHelpers.num(obj, 'code', -1) === 0) {
        return { ok: true, message: '已同步取消图书馆座位预约' };
      }
      const errMsg = JsonHelpers.str(
        obj,
        'warnMessage',
        JsonHelpers.str(
          obj,
          'message',
          JsonHelpers.str(obj, 'noticeMessage', `取消预约失败 (${resp.statusCode})，请前往学校预约系统确认`)
        )
      );
      return { ok: false, message: errMsg };
    } catch (_err) {
      return { ok: false, message: '取消预约请求失败，请检查校园网或 WebVPN 连接' };
    }
  }

  static async finishBooking(
    rec: ShuYoLibraryBookingRecord,
    isDemoMode: boolean,
    useWebVpn: boolean
  ): Promise<ShuYoLibraryBookResult> {
    if (isDemoMode) {
      return { ok: true, message: '演示预约已退座' };
    }
    if (rec.id.startsWith('cx:')) {
      const parts = rec.id.split(':');
      const reserveId = parts.length >= 3 ? parts[2] : '';
      const cxRes = await ChaoxingBookingService.finishBooking(reserveId);
      return { ok: cxRes.ok, message: cxRes.message };
    }
    if (rec.id.startsWith('bk-') || rec.id.startsWith('live-')) {
      return {
        ok: false,
        message: '该记录缺少服务端预约编号，请前往学校预约系统确认退座'
      };
    }
    try {
      let session = await LibraryThereSessionClient.ensureThereSession(rec.venueId, useWebVpn);
      if (session.failure !== ShuYoThereFailure.NONE) {
        return { ok: false, message: session.message };
      }
      let detail = await LibraryBookingService.fetchThereBookingDetail(
        rec.venueId,
        session.sessionId,
        useWebVpn,
        rec.id
      );
      if (detail === undefined) {
        LibraryThereSessionClient.dropCachedSession(rec.venueId, useWebVpn);
        session = await LibraryThereSessionClient.ensureThereSession(rec.venueId, useWebVpn);
        if (session.failure !== ShuYoThereFailure.NONE) {
          return { ok: false, message: session.message };
        }
        detail = await LibraryBookingService.fetchThereBookingDetail(
          rec.venueId,
          session.sessionId,
          useWebVpn,
          rec.id
        );
      }
      if (detail !== undefined) {
        const abilities = JsonHelpers.strList(detail, 'abilities');
        if (!abilities.includes('close')) {
          return { ok: false, message: '当前预约不可退座，请刷新记录确认' };
        }
      }
      const baseUrl = LibraryThereSessionClient.thereBase(useWebVpn);
      const finishUrl = `${baseUrl}/api/v3/bookings/${encodeURIComponent(rec.id)}/finish`;
      const resp = await HttpClientService.request(
        http.RequestMethod.PUT,
        finishUrl,
        LibraryThereSessionClient.withGatewayCookie(
          finishUrl,
          LibraryThereSessionClient.buildThereHeaders(rec.venueId, session.sessionId, useWebVpn, http.RequestMethod.PUT, finishUrl)
        ),
        undefined,
        12000
      );
      const obj = JsonHelpers.parseObject(resp.body);
      if (resp.statusCode === 200 && obj !== undefined && JsonHelpers.num(obj, 'code', -1) === 0) {
        return { ok: true, message: '已同步退座，座位已释放' };
      }
      const errMsg = JsonHelpers.str(
        obj,
        'warnMessage',
        JsonHelpers.str(
          obj,
          'message',
          JsonHelpers.str(obj, 'noticeMessage', `退座失败 (${resp.statusCode})，请前往学校预约系统确认`)
        )
      );
      return { ok: false, message: errMsg };
    } catch (_err) {
      return { ok: false, message: '退座请求失败，请检查校园网或 WebVPN 连接' };
    }
  }

  static async fetchMyBookingsWithMeta(useWebVpn: boolean): Promise<ShuYoLibraryBookingsSyncResult> {
    const out: ShuYoLibraryBookingRecord[] = [];
    const syncedVenueIds: string[] = [];
    const failedVenueIds: string[] = [];
    const seenIds = new Set<string>();
    const nowMs = Date.now();

    for (let v = 0; v < LibraryBookingService.thereVenueIds.length; v++) {
      const venueId = LibraryBookingService.thereVenueIds[v];
      try {
        const session = await LibraryThereSessionClient.ensureThereSession(venueId, useWebVpn);
        if (session.failure !== ShuYoThereFailure.NONE) {
          failedVenueIds.push(venueId);
          if (session.failure === ShuYoThereFailure.LOGIN_REQUIRED ||
            session.failure === ShuYoThereFailure.WEBVPN_EXPIRED ||
            session.failure === ShuYoThereFailure.UNREACHABLE) {
            for (let rest = v + 1; rest < LibraryBookingService.thereVenueIds.length; rest++) {
              failedVenueIds.push(LibraryBookingService.thereVenueIds[rest]);
            }
            break;
          }
          continue;
        }
        const respJson = await LibraryThereSessionClient.thereApiGet(
          venueId,
          session.sessionId,
          useWebVpn,
          '/api/v3/my/bookings/recent'
        );
        if (respJson === undefined) {
          failedVenueIds.push(venueId);
          continue;
        }
        syncedVenueIds.push(venueId);
        const dataVal: Object = respJson['data'];
        const dataObj = JsonHelpers.asObject(dataVal);
        const list: Object[] = Array.isArray(dataVal)
          ? (dataVal as Object[])
          : JsonHelpers.asArray(dataObj !== undefined ? dataObj['list'] : undefined);
        let venueName = '图书馆预约';
        for (let vi = 0; vi < LibraryBookingService.venues.length; vi++) {
          if (LibraryBookingService.venues[vi].id === venueId) {
            venueName = LibraryBookingService.venues[vi].name;
            break;
          }
        }
        for (let i = 0; i < list.length; i++) {
          const item = JsonHelpers.asObject(list[i]);
          if (item === undefined) {
            continue;
          }
          const parsed = LibraryBookingRecordParser.parseThereBookingItem(venueId, venueName, item, nowMs);
          if (parsed !== undefined && !seenIds.has(parsed.id)) {
            seenIds.add(parsed.id);
            out.push(parsed);
          }
        }
      } catch (_err) {
        failedVenueIds.push(venueId);
      }
    }

    try {
      const cxRes = await ChaoxingBookingService.fetchMyBookingsWithStatus();
      if (cxRes.ok) {
        for (let i = 0; i < LibraryBookingService.chaoxingVenueIds.length; i++) {
          syncedVenueIds.push(LibraryBookingService.chaoxingVenueIds[i]);
        }
        for (let i = 0; i < cxRes.records.length; i++) {
          const rec = cxRes.records[i];
          if (!seenIds.has(rec.id)) {
            seenIds.add(rec.id);
            out.push(rec);
          }
        }
      } else {
        for (let i = 0; i < LibraryBookingService.chaoxingVenueIds.length; i++) {
          failedVenueIds.push(LibraryBookingService.chaoxingVenueIds[i]);
        }
      }
    } catch (_err) {
      for (let i = 0; i < LibraryBookingService.chaoxingVenueIds.length; i++) {
        failedVenueIds.push(LibraryBookingService.chaoxingVenueIds[i]);
      }
    }
    return {
      records: out,
      syncedVenueIds: syncedVenueIds,
      failedVenueIds: failedVenueIds,
      hasAnySuccess: syncedVenueIds.length > 0
    };
  }

  static async fetchMyBookings(useWebVpn: boolean): Promise<ShuYoLibraryBookingRecord[]> {
    const res = await LibraryBookingService.fetchMyBookingsWithMeta(useWebVpn);
    return res.records;
  }
}
