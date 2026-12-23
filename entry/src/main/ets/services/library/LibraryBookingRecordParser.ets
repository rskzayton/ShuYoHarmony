import { ShanghaiClock } from '../../core/ShanghaiClock';
import { ShuYoLibraryBookingRecord } from '../../models/ShuYoModels';
import { ChaoxingBookingService } from '../ChaoxingBookingService';
import { JsonHelpers } from '../JsonHelpers';

interface ShuYoNormalizedTimeField {
  day: string;
  dateTime: string;
  epochMs: number;
}

/**
 * 图书馆预约记录解析、历史脏时间戳清洗与展示时间段格式化工具。
 */
export class LibraryBookingRecordParser {
  static normalizeThereDateTime(raw: string): string {
    const trimmed = raw.trim().replace('T', ' ');
    const m = new RegExp('^(\\d{4}-\\d{2}-\\d{2} \\d{2}:\\d{2})(?::\\d{2})?$').exec(trimmed);
    if (m !== null) {
      return m[1];
    }
    return trimmed;
  }

  static parseShanghaiDateTimeEpochMs(value: string): number {
    const m = new RegExp('^(\\d{4}-\\d{2}-\\d{2})[ T](\\d{2}):(\\d{2})(?::\\d{2})?$').exec(value.trim());
    if (m === null) {
      return 0;
    }
    const ms = ShanghaiClock.epochMsForShanghaiTime(m[1], parseInt(m[2], 10), parseInt(m[3], 10));
    return Number.isFinite(ms) ? ms : 0;
  }

  private static normalizeLegacyTimeField(raw: string, fallbackDay: string): ShuYoNormalizedTimeField {
    const trimmed = raw.trim();
    if (trimmed.length === 0) {
      return { day: fallbackDay, dateTime: '', epochMs: 0 };
    }
    // 兼容旧版缓存中形如 "2026-12-22 1797733800000" 的错误拼接字符串
    const dirtyMatch = new RegExp('^\\d{4}-\\d{2}-\\d{2}\\s+(\\d{10,16})$').exec(trimmed);
    if (dirtyMatch !== null) {
      const parsedDirty = ChaoxingBookingService.parseEpochToShanghai(dirtyMatch[1]);
      if (parsedDirty !== undefined && parsedDirty.dateTime.length > 0) {
        return { day: parsedDirty.day, dateTime: parsedDirty.dateTime, epochMs: parsedDirty.epochMs };
      }
    }
    const parsed = ChaoxingBookingService.parseEpochToShanghai(trimmed);
    if (parsed !== undefined) {
      if (parsed.dateTime.length > 0) {
        return { day: parsed.day, dateTime: parsed.dateTime, epochMs: parsed.epochMs };
      }
      if (parsed.timeHM.length > 0 && fallbackDay.length === 10) {
        const dt = `${fallbackDay} ${parsed.timeHM}`;
        return {
          day: fallbackDay,
          dateTime: dt,
          epochMs: LibraryBookingRecordParser.parseShanghaiDateTimeEpochMs(dt)
        };
      }
    }
    return {
      day: fallbackDay,
      dateTime: LibraryBookingRecordParser.normalizeThereDateTime(trimmed),
      epochMs: 0
    };
  }

  /**
   * 清洗并修正历史缓存中的异常时间戳与过期误标“生效中”状态。
   */
  static normalizeBookingRecord(
    rec: ShuYoLibraryBookingRecord,
    nowMs: number = Date.now()
  ): ShuYoLibraryBookingRecord {
    const beginFixed = LibraryBookingRecordParser.normalizeLegacyTimeField(rec.beginTime, rec.day);
    const endFallbackDay = beginFixed.day.length === 10 ? beginFixed.day : rec.day;
    const endFixed = LibraryBookingRecordParser.normalizeLegacyTimeField(rec.endTime, endFallbackDay);
    const dayStr = beginFixed.day.length === 10
      ? beginFixed.day
      : (endFixed.day.length === 10 ? endFixed.day : rec.day);
    const beginTime = beginFixed.dateTime.length > 0 ? beginFixed.dateTime : rec.beginTime;
    const endTime = endFixed.dateTime.length > 0 ? endFixed.dateTime : rec.endTime;

    let status = rec.status.trim().toUpperCase();
    let statusLabel = rec.statusLabel;
    let canCancel = rec.canCancel;
    let canFinish = rec.canFinish;

    if (status === 'CANCEL') {
      if (statusLabel === undefined || statusLabel.length === 0) {
        statusLabel = '已取消';
      }
      canCancel = false;
      canFinish = false;
    } else if (status === 'FINISHED') {
      if (statusLabel === undefined || statusLabel.length === 0) {
        statusLabel = '已结束';
      }
      canCancel = false;
      canFinish = false;
    } else {
      const endEpochMs = endFixed.epochMs > 0
        ? endFixed.epochMs
        : LibraryBookingRecordParser.parseShanghaiDateTimeEpochMs(endTime);
      if (endEpochMs > 0 && endEpochMs <= nowMs && canFinish !== true) {
        status = 'FINISHED';
        statusLabel = '已结束';
        canCancel = false;
        canFinish = false;
      } else if (status === 'IN_USE') {
        if (statusLabel === undefined || statusLabel.length === 0) {
          statusLabel = '使用中';
        }
        canCancel = false;
        canFinish = canFinish === true;
      } else {
        status = 'BOOKING';
        if (statusLabel === undefined || statusLabel.length === 0) {
          statusLabel = '待签到';
        }
        canCancel = canCancel !== false;
        canFinish = false;
      }
    }

    return {
      id: rec.id,
      venueId: rec.venueId,
      venueName: rec.venueName,
      areaId: rec.areaId,
      areaName: rec.areaName,
      seatId: rec.seatId,
      seatLabel: rec.seatLabel,
      day: dayStr,
      beginTime: beginTime,
      endTime: endTime,
      status: status,
      statusLabel: statusLabel,
      canCancel: canCancel,
      canFinish: canFinish
    };
  }

  /**
   * 格式化预约时间段，同日显示 "YYYY-MM-DD HH:mm 至 HH:mm"，避免字段异常截断乱码。
   */
  static formatBookingTimeRange(beginTime: string, endTime: string): string {
    const cleanBegin = LibraryBookingRecordParser.normalizeLegacyTimeField(beginTime, '').dateTime || beginTime.trim();
    const beginDay = cleanBegin.length >= 10 ? cleanBegin.substring(0, 10) : '';
    const cleanEnd = LibraryBookingRecordParser.normalizeLegacyTimeField(endTime, beginDay).dateTime || endTime.trim();
    const dtPattern = new RegExp('^(\\d{4}-\\d{2}-\\d{2}) (\\d{2}:\\d{2})$');
    const bm = dtPattern.exec(cleanBegin);
    const em = dtPattern.exec(cleanEnd);
    if (bm !== null && em !== null) {
      if (bm[1] === em[1]) {
        return `${bm[1]} ${bm[2]} 至 ${em[2]}`;
      }
      return `${cleanBegin} 至 ${cleanEnd}`;
    }
    if (cleanBegin.length > 0 && cleanEnd.length > 0) {
      return `${cleanBegin} 至 ${cleanEnd}`;
    }
    return cleanBegin.length > 0 ? cleanBegin : (cleanEnd.length > 0 ? cleanEnd : '时间待确认');
  }

  /**
   * 解析单条 there.shu.edu.cn 预约记录（兼容平铺字段与嵌套 rooms/times 数组）。
   */
  static parseThereBookingItem(
    venueId: string,
    venueName: string,
    item: Record<string, Object>,
    nowMs: number = Date.now()
  ): ShuYoLibraryBookingRecord | undefined {
    const bookingId = JsonHelpers.str(item, 'id', '').trim();
    if (bookingId.length === 0) {
      return undefined;
    }
    const rooms = JsonHelpers.asArray(item['rooms']);
    const firstRoom = rooms.length > 0 ? JsonHelpers.asObject(rooms[0]) : undefined;
    const times = JsonHelpers.asArray(item['times']);
    const firstTime = times.length > 0 ? JsonHelpers.asObject(times[0]) : undefined;

    const rawBegin = JsonHelpers.str(item, 'beginTime', '').trim();
    const rawEnd = JsonHelpers.str(item, 'endTime', '').trim();
    let beginTime = LibraryBookingRecordParser.normalizeThereDateTime(rawBegin);
    let endTime = LibraryBookingRecordParser.normalizeThereDateTime(rawEnd);
    let dayStr = beginTime.length >= 10 ? beginTime.substring(0, 10) : '';

    if (beginTime.length === 0 && firstTime !== undefined) {
      const startDate = JsonHelpers.str(firstTime, 'startDate', ShanghaiClock.dateStrWithOffset(0)).trim();
      const startT = JsonHelpers.str(firstTime, 'startTime', '').trim();
      const endDate = JsonHelpers.str(firstTime, 'endDate', startDate).trim();
      const endT = JsonHelpers.str(firstTime, 'endTime', '').trim();
      dayStr = startDate;
      beginTime = LibraryBookingRecordParser.normalizeThereDateTime(`${startDate} ${startT}`);
      endTime = LibraryBookingRecordParser.normalizeThereDateTime(`${endDate} ${endT}`);
    }
    if (dayStr.length === 0) {
      dayStr = ShanghaiClock.dateStrWithOffset(0);
    }

    const areaId = JsonHelpers.str(item, 'officeAreaId', JsonHelpers.str(firstRoom, 'areaId', '')).trim();
    const areaName = JsonHelpers.str(
      item,
      'officeAreaName',
      JsonHelpers.str(firstRoom, 'areaName', venueName)
    ).trim();
    const seatId = JsonHelpers.str(item, 'roomId', JsonHelpers.str(firstRoom, 'id', '')).trim();
    const seatLabel = JsonHelpers.str(item, 'roomName', JsonHelpers.str(firstRoom, 'name', '')).trim();

    const rawStatus = JsonHelpers.str(item, 'status', '').trim().toUpperCase();
    const rawLabel = JsonHelpers.str(item, 'statusLabel', '').trim();
    const abilities = JsonHelpers.strList(item, 'abilities');
    const origEndAt = LibraryBookingRecordParser.normalizeThereDateTime(JsonHelpers.str(item, 'origEndAt', ''));
    const durationVal = JsonHelpers.num(item, 'duration', -1);
    const checkInAt = JsonHelpers.str(item, 'checkInAt', '').trim();
    const endEpochMs = LibraryBookingRecordParser.parseShanghaiDateTimeEpochMs(endTime);

    const finishedEarly = origEndAt.length > 0 && endTime.length > 0 &&
      endTime < origEndAt && durationVal === 0;
    const rawCanCancel = abilities.includes('cancel');
    const rawCanFinish = abilities.includes('close');

    let status = 'BOOKING';
    let statusLabel = rawLabel.length > 0 ? rawLabel : '待履约';
    let canCancel = rawCanCancel;
    let canFinish = rawCanFinish;

    if (finishedEarly) {
      status = 'FINISHED';
      statusLabel = '已结束';
      canCancel = false;
      canFinish = false;
    } else if (rawStatus.includes('CANCEL') || rawLabel.includes('取消')) {
      status = 'CANCEL';
      statusLabel = '已取消';
      canCancel = false;
      canFinish = false;
    } else if (rawStatus.includes('END') ||
      rawStatus.includes('FINISH') ||
      rawStatus.includes('RELEASE') ||
      rawStatus.includes('CLOSE')) {
      status = 'FINISHED';
      statusLabel = rawLabel.length > 0 ? rawLabel : '已结束';
      canCancel = false;
      canFinish = false;
    } else {
      const inUse = checkInAt.length > 0 ||
        rawLabel.includes('进行中') ||
        rawLabel.includes('已签到') ||
        rawLabel.includes('在座') ||
        rawCanFinish;
      if (inUse && (endEpochMs <= 0 || nowMs < endEpochMs || rawCanFinish)) {
        status = 'IN_USE';
        statusLabel = rawLabel.length > 0 ? rawLabel : '进行中';
        canCancel = false;
        canFinish = rawCanFinish;
      } else if (endEpochMs > 0 && nowMs >= endEpochMs && !rawCanCancel && !rawCanFinish) {
        status = 'FINISHED';
        statusLabel = '已结束';
        canCancel = false;
        canFinish = false;
      } else {
        status = 'BOOKING';
        statusLabel = rawLabel.length > 0 ? rawLabel : '待履约';
        canCancel = rawCanCancel;
        canFinish = false;
      }
    }

    return {
      id: bookingId,
      venueId: venueId,
      venueName: venueName,
      areaId: areaId,
      areaName: areaName.length > 0 ? areaName : venueName,
      seatId: seatId,
      seatLabel: seatLabel,
      day: dayStr,
      beginTime: beginTime,
      endTime: endTime,
      status: status,
      statusLabel: statusLabel,
      canCancel: canCancel,
      canFinish: canFinish
    };
  }
}
