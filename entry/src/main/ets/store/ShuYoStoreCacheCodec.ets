import {
  ShuYoCampusCardBill,
  ShuYoCampusCardInfo,
  ShuYoHomeLayoutItem,
  ShuYoHomeModuleId,
  ShuYoLibraryBookingRecord,
  ShuYoProgressCourse,
  ShuYoProgressNode,
  ShuYoProgressSummary,
  ShuYoScheduleCollection
} from '../models/ShuYoModels';
import { JsonHelpers } from '../services/JsonHelpers';
import { LibraryBookingRecordParser } from '../services/library/LibraryBookingRecordParser';
import { ScheduleService } from '../services/ScheduleService';

export interface ShuYoCardCachePayload {
  studentId: string;
  cardInfo: ShuYoCampusCardInfo;
  bills: ShuYoCampusCardBill[];
  updatedAt: string;
  rangeDays: number;
  cachedAtMs?: number;
  coveredStartDay?: string;
}

export interface ShuYoParsedCardCache {
  cardInfo: ShuYoCampusCardInfo;
  bills: ShuYoCampusCardBill[];
  updatedAt: string;
  rangeDays: number;
  cachedAtMs: number;
  coveredStartDay: string;
}

export interface ShuYoProgressCachePayload {
  studentId: string;
  summary: ShuYoProgressSummary;
  updatedAt: string;
}

export interface ShuYoParsedProgressCache {
  summary: ShuYoProgressSummary;
  updatedAt: string;
}

export interface ShuYoBookingReconcileResult {
  records: ShuYoLibraryBookingRecord[];
  changed: boolean;
}

/**
 * 纯 ArkTS 的 Store 缓存序列化/反序列化、预约跨端对账与首页布局编解码模块。
 */
export class ShuYoStoreCacheCodec {
  static parseCollections(raw: string, isDemoMode: boolean): ShuYoScheduleCollection[] {
    if (raw.length === 0) {
      return [];
    }
    const arr = JsonHelpers.parseArray(raw);
    const loaded: ShuYoScheduleCollection[] = [];
    for (let i = 0; i < arr.length; i++) {
      const obj = JsonHelpers.asObject(arr[i]);
      if (obj === undefined) {
        continue;
      }
      const schedObj = JsonHelpers.asObject(obj['schedule']);
      const sched = schedObj !== undefined
        ? ScheduleService.parseScheduleObject(schedObj, true)
        : undefined;
      if (sched !== undefined) {
        if (!isDemoMode &&
          (sched.term.studentId === 'DEMO0001' || sched.term.studentName === '演示同学')) {
          continue;
        }
        loaded.push({
          id: JsonHelpers.str(obj, 'id', `col-${i}`),
          title: JsonHelpers.str(obj, 'title', '课表'),
          schedule: sched,
          isPrimary: JsonHelpers.bool(obj, 'isPrimary', i === 0),
          updatedAt: JsonHelpers.str(obj, 'updatedAt')
        });
      }
    }
    return loaded;
  }

  static parseCampusCardCache(raw: string, expectedStudentId: string): ShuYoParsedCardCache | undefined {
    if (raw.length === 0) {
      return undefined;
    }
    const obj = JsonHelpers.parseObject(raw);
    if (obj === undefined) {
      return undefined;
    }
    const savedId = JsonHelpers.str(obj, 'studentId').trim();
    if (savedId !== expectedStudentId || savedId === 'DEMO0001') {
      return undefined;
    }
    const cObj = JsonHelpers.asObject(obj['cardInfo']);
    const balance = JsonHelpers.num(cObj, 'balance', Number.NaN);
    const cardStu = JsonHelpers.str(cObj, 'studentId').trim();
    if (cObj === undefined || cardStu !== expectedStudentId || !Number.isFinite(balance)) {
      return undefined;
    }
    const cardInfo: ShuYoCampusCardInfo = {
      studentId: cardStu,
      holderName: JsonHelpers.str(cObj, 'holderName', cardStu),
      cardStatus: JsonHelpers.str(cObj, 'cardStatus', '正常'),
      balance: balance,
      validUntil: JsonHelpers.str(cObj, 'validUntil', ''),
      isLoaded: true
    };
    const rawBills = JsonHelpers.asArray(obj['bills']);
    const parsedBills: ShuYoCampusCardBill[] = [];
    for (let i = 0; i < rawBills.length; i++) {
      const bObj = JsonHelpers.asObject(rawBills[i]);
      if (bObj === undefined) {
        continue;
      }
      const merchant = JsonHelpers.str(bObj, 'merchantName').trim();
      const payTime = JsonHelpers.str(bObj, 'payTime').trim();
      const amount = JsonHelpers.num(bObj, 'amount', Number.NaN);
      if (merchant.length > 0 && payTime.length > 0 && Number.isFinite(amount)) {
        parsedBills.push({
          id: JsonHelpers.str(bObj, 'id', `cached-bill-${i}`),
          merchantName: merchant,
          payTime: payTime,
          amount: amount
        });
      }
    }
    const savedRange = JsonHelpers.num(obj, 'rangeDays', 90);
    return {
      cardInfo: cardInfo,
      bills: parsedBills,
      updatedAt: JsonHelpers.str(obj, 'updatedAt', ''),
      rangeDays: savedRange > 0 ? savedRange : 90,
      cachedAtMs: JsonHelpers.num(obj, 'cachedAtMs', 0),
      coveredStartDay: JsonHelpers.str(obj, 'coveredStartDay', '').trim()
    };
  }

  static serializeCampusCardCache(payload: ShuYoCardCachePayload): string {
    return JSON.stringify(payload);
  }

  static parseProgressCache(raw: string, expectedStudentId: string): ShuYoParsedProgressCache | undefined {
    if (raw.length === 0) {
      return undefined;
    }
    const obj = JsonHelpers.parseObject(raw);
    if (obj === undefined) {
      return undefined;
    }
    const savedId = JsonHelpers.str(obj, 'studentId').trim();
    if (savedId !== expectedStudentId || savedId === 'DEMO0001') {
      return undefined;
    }
    const sObj = JsonHelpers.asObject(obj['summary']);
    if (sObj === undefined || !JsonHelpers.bool(sObj, 'isLoaded', false)) {
      return undefined;
    }
    const rObj = JsonHelpers.asObject(sObj['ranking']);
    const rawNodes = JsonHelpers.asArray(sObj['nodes']);
    const nodes: ShuYoProgressNode[] = [];
    for (let i = 0; i < rawNodes.length; i++) {
      const nObj = JsonHelpers.asObject(rawNodes[i]);
      if (nObj === undefined) {
        continue;
      }
      const rawCourses = JsonHelpers.asArray(nObj['courses']);
      const courses: ShuYoProgressCourse[] = [];
      for (let j = 0; j < rawCourses.length; j++) {
        const cObj = JsonHelpers.asObject(rawCourses[j]);
        if (cObj === undefined) {
          continue;
        }
        courses.push({
          id: JsonHelpers.str(cObj, 'id', ''),
          code: JsonHelpers.str(cObj, 'code', ''),
          name: JsonHelpers.str(cObj, 'name', ''),
          status: JsonHelpers.str(cObj, 'status', '3'),
          statusLabel: JsonHelpers.str(cObj, 'statusLabel', '未修'),
          credits: JsonHelpers.str(cObj, 'credits', '0'),
          grade: JsonHelpers.str(cObj, 'grade', ''),
          gradePoint: JsonHelpers.str(cObj, 'gradePoint', ''),
          academicYear: JsonHelpers.str(cObj, 'academicYear', ''),
          term: JsonHelpers.str(cObj, 'term', ''),
          nature: JsonHelpers.str(cObj, 'nature', ''),
          hours: JsonHelpers.str(cObj, 'hours', '')
        });
      }
      nodes.push({
        id: JsonHelpers.str(nObj, 'id', `node-${i}`),
        parentId: JsonHelpers.str(nObj, 'parentId', ''),
        name: JsonHelpers.str(nObj, 'name', ''),
        requiredCredits: JsonHelpers.num(nObj, 'requiredCredits', 0),
        earnedCredits: JsonHelpers.num(nObj, 'earnedCredits', 0),
        passed: JsonHelpers.bool(nObj, 'passed', false),
        courseKind: JsonHelpers.str(nObj, 'courseKind', '1'),
        isLeaf: JsonHelpers.bool(nObj, 'isLeaf', true),
        courses: courses
      });
    }
    const summary: ShuYoProgressSummary = {
      studentId: JsonHelpers.str(sObj, 'studentId', expectedStudentId),
      gpa: JsonHelpers.str(sObj, 'gpa', '--'),
      plannedCourses: JsonHelpers.num(sObj, 'plannedCourses', 0),
      passedCourses: JsonHelpers.num(sObj, 'passedCourses', 0),
      ongoingCourses: JsonHelpers.num(sObj, 'ongoingCourses', 0),
      notTakenCourses: JsonHelpers.num(sObj, 'notTakenCourses', 0),
      nodes: nodes,
      ranking: {
        academicYear: JsonHelpers.str(rObj, 'academicYear', ''),
        term: JsonHelpers.str(rObj, 'term', ''),
        collegeName: JsonHelpers.str(rObj, 'collegeName', ''),
        majorName: JsonHelpers.str(rObj, 'majorName', ''),
        collegeRank: JsonHelpers.num(rObj, 'collegeRank', 0),
        collegeCount: JsonHelpers.num(rObj, 'collegeCount', 0),
        majorRank: JsonHelpers.num(rObj, 'majorRank', 0),
        majorCount: JsonHelpers.num(rObj, 'majorCount', 0)
      },
      isLoaded: true
    };
    return {
      summary: summary,
      updatedAt: JsonHelpers.str(obj, 'updatedAt', '')
    };
  }

  static serializeProgressCache(payload: ShuYoProgressCachePayload): string {
    return JSON.stringify(payload);
  }

  /**
   * 规范化预约去重键：将超星不同馆区前缀统一折叠为 cx:<reserveId>，避免本地与远端重复记录。
   */
  static bookingDedupeKey(id: string): string {
    if (id.startsWith('cx:')) {
      const parts = id.split(':');
      if (parts.length >= 3 && parts[2].length > 0) {
        return `cx:${parts[2]}`;
      }
    }
    return id;
  }

  static sortBookings(records: ShuYoLibraryBookingRecord[]): void {
    records.sort((a: ShuYoLibraryBookingRecord, b: ShuYoLibraryBookingRecord): number => {
      const aActive = (a.status === 'BOOKING' || a.status === 'IN_USE') ? 0 : 1;
      const bActive = (b.status === 'BOOKING' || b.status === 'IN_USE') ? 0 : 1;
      if (aActive !== bActive) {
        return aActive - bActive;
      }
      if (b.beginTime !== a.beginTime) {
        return b.beginTime > a.beginTime ? 1 : -1;
      }
      return 0;
    });
  }

  static parseBookings(raw: string, nowMs: number = Date.now()): ShuYoLibraryBookingRecord[] {
    if (raw.length === 0) {
      return [];
    }
    const arr = JsonHelpers.parseArray(raw);
    const out: ShuYoLibraryBookingRecord[] = [];
    for (let i = 0; i < arr.length; i++) {
      const obj = JsonHelpers.asObject(arr[i]);
      if (obj === undefined) {
        continue;
      }
      const rawStatusLabel = JsonHelpers.str(obj, 'statusLabel', '');
      const hasCanCancel = typeof obj['canCancel'] === 'boolean';
      const hasCanFinish = typeof obj['canFinish'] === 'boolean';
      const parsed: ShuYoLibraryBookingRecord = {
        id: JsonHelpers.str(obj, 'id'),
        venueId: JsonHelpers.str(obj, 'venueId'),
        venueName: JsonHelpers.str(obj, 'venueName'),
        areaId: JsonHelpers.str(obj, 'areaId'),
        areaName: JsonHelpers.str(obj, 'areaName'),
        seatId: JsonHelpers.str(obj, 'seatId'),
        seatLabel: JsonHelpers.str(obj, 'seatLabel'),
        day: JsonHelpers.str(obj, 'day'),
        beginTime: JsonHelpers.str(obj, 'beginTime'),
        endTime: JsonHelpers.str(obj, 'endTime'),
        status: JsonHelpers.str(obj, 'status', 'BOOKING'),
        statusLabel: rawStatusLabel.length > 0 ? rawStatusLabel : undefined,
        canCancel: hasCanCancel ? JsonHelpers.bool(obj, 'canCancel', false) : undefined,
        canFinish: hasCanFinish ? JsonHelpers.bool(obj, 'canFinish', false) : undefined
      };
      out.push(LibraryBookingRecordParser.normalizeBookingRecord(parsed, nowMs));
    }
    ShuYoStoreCacheCodec.sortBookings(out);
    return out;
  }

  private static snapshotBookings(records: ShuYoLibraryBookingRecord[]): string {
    return records
      .map((b: ShuYoLibraryBookingRecord): string =>
        `${b.id}|${b.status}|${b.statusLabel ?? ''}|${b.beginTime}|${b.endTime}|${b.canCancel === true ? 1 : 0}|${b.canFinish === true ? 1 : 0}`)
      .join('\n');
  }

  /**
   * 跨端预约状态对账合并（纯函数）：以远端同 ID 记录为准；
   * 对本次已成功同步的场馆中消失的非本地活跃记录，标记为已在其他端取消/退座。
   */
  static reconcileRemoteBookings(
    localBookings: ShuYoLibraryBookingRecord[],
    remoteRecords: ShuYoLibraryBookingRecord[],
    syncedVenueIds?: string[],
    nowMs: number = Date.now()
  ): ShuYoBookingReconcileResult {
    const prevSnapshot = ShuYoStoreCacheCodec.snapshotBookings(localBookings);
    const syncedSet = new Set<string>(syncedVenueIds ?? []);
    const merged: ShuYoLibraryBookingRecord[] = [];
    const seen = new Set<string>();

    for (let i = 0; i < remoteRecords.length; i++) {
      const r = LibraryBookingRecordParser.normalizeBookingRecord(remoteRecords[i], nowMs);
      const key = ShuYoStoreCacheCodec.bookingDedupeKey(r.id);
      if (!seen.has(key)) {
        seen.add(key);
        merged.push(r);
      }
    }
    for (let i = 0; i < localBookings.length; i++) {
      const local = LibraryBookingRecordParser.normalizeBookingRecord(localBookings[i], nowMs);
      const key = ShuYoStoreCacheCodec.bookingDedupeKey(local.id);
      if (seen.has(key)) {
        continue;
      }
      seen.add(key);
      const isActiveLocal = local.status === 'BOOKING' || local.status === 'IN_USE';
      const isRemoteTracked = !local.id.startsWith('bk-') && syncedSet.has(local.venueId);
      if (isActiveLocal && isRemoteTracked) {
        merged.push({
          id: local.id,
          venueId: local.venueId,
          venueName: local.venueName,
          areaId: local.areaId,
          areaName: local.areaName,
          seatId: local.seatId,
          seatLabel: local.seatLabel,
          day: local.day,
          beginTime: local.beginTime,
          endTime: local.endTime,
          status: local.status === 'IN_USE' ? 'FINISHED' : 'CANCEL',
          statusLabel: local.status === 'IN_USE' ? '已在其他端退座' : '已在其他端取消',
          canCancel: false,
          canFinish: false
        });
      } else {
        merged.push(local);
      }
    }

    ShuYoStoreCacheCodec.sortBookings(merged);
    const nextSnapshot = ShuYoStoreCacheCodec.snapshotBookings(merged);
    return {
      records: merged,
      changed: nextSnapshot !== prevSnapshot
    };
  }

  static parseHomeLayout(raw: string): ShuYoHomeLayoutItem[] {
    if (raw.length > 0) {
      const arr = JsonHelpers.parseArray(raw);
      const out: ShuYoHomeLayoutItem[] = [];
      for (let i = 0; i < arr.length; i++) {
        const obj = JsonHelpers.asObject(arr[i]);
        if (obj === undefined) {
          continue;
        }
        const idStr = JsonHelpers.str(obj, 'id');
        let modId: ShuYoHomeModuleId | undefined = undefined;
        if (idStr === ShuYoHomeModuleId.TODAY_COURSE) {
          modId = ShuYoHomeModuleId.TODAY_COURSE;
        } else if (idStr === ShuYoHomeModuleId.CAMPUS_CARD) {
          modId = ShuYoHomeModuleId.CAMPUS_CARD;
        } else if (idStr === ShuYoHomeModuleId.ANNOUNCEMENTS) {
          modId = ShuYoHomeModuleId.ANNOUNCEMENTS;
        } else if (idStr === ShuYoHomeModuleId.CAMPUS_TOOLS) {
          modId = ShuYoHomeModuleId.CAMPUS_TOOLS;
        }
        if (modId !== undefined) {
          out.push({
            id: modId,
            title: JsonHelpers.str(obj, 'title'),
            subtitle: JsonHelpers.str(obj, 'subtitle'),
            enabled: JsonHelpers.bool(obj, 'enabled', true)
          });
        }
      }
      if (out.length === 4) {
        return out;
      }
    }
    return ShuYoStoreCacheCodec.defaultHomeLayout();
  }

  static defaultHomeLayout(): ShuYoHomeLayoutItem[] {
    return [
      { id: ShuYoHomeModuleId.TODAY_COURSE, title: '今日课程', subtitle: '查看当日课程与上课时间', enabled: true },
      { id: ShuYoHomeModuleId.CAMPUS_CARD, title: '校园卡', subtitle: '余额展示与消费记录', enabled: true },
      { id: ShuYoHomeModuleId.ANNOUNCEMENTS, title: '通知公告', subtitle: '学校与教务重要通知', enabled: true },
      { id: ShuYoHomeModuleId.CAMPUS_TOOLS, title: '校园服务', subtitle: '课程录播 / 空教室 / 图书馆 / 校园地图 / 动态口令', enabled: true }
    ];
  }
}
