/**
 * 统一的上海东八区（Asia/Shanghai, UTC+8）时钟、校历推算与安全错误提取工具。
 * 避免不同服务混用设备本地时区与固定偏移导致出境或跨年时日期错乱。
 */
export interface ShuYoShanghaiParts {
  year: number;
  month: number; // 1..12
  day: number; // 1..31
  weekday: number; // 1=周一 .. 7=周日
  hour: number; // 0..23
  minute: number; // 0..59
  dateStr: string; // YYYY-MM-DD
  timeHM: string; // HH:mm
}

export interface ShuYoInferredTermPreset {
  id: string;
  label: string;
  startDate: string;
  maxWeek: number;
}

export class ShanghaiClock {
  static readonly offsetMs: number = 8 * 3600 * 1000;
  static readonly dayMs: number = 86400 * 1000;

  static pad2(val: number): string {
    return val < 10 ? `0${val}` : `${val}`;
  }

  static nowParts(nowMs: number = Date.now()): ShuYoShanghaiParts {
    const shifted = new Date(nowMs + ShanghaiClock.offsetMs);
    const year = shifted.getUTCFullYear();
    const month = shifted.getUTCMonth() + 1;
    const day = shifted.getUTCDate();
    const jsDay = shifted.getUTCDay();
    const weekday = jsDay === 0 ? 7 : jsDay;
    const hour = shifted.getUTCHours();
    const minute = shifted.getUTCMinutes();
    const dateStr = `${year}-${ShanghaiClock.pad2(month)}-${ShanghaiClock.pad2(day)}`;
    const timeHM = `${ShanghaiClock.pad2(hour)}:${ShanghaiClock.pad2(minute)}`;
    return {
      year: year,
      month: month,
      day: day,
      weekday: weekday,
      hour: hour,
      minute: minute,
      dateStr: dateStr,
      timeHM: timeHM
    };
  }

  static todayDateStr(nowMs: number = Date.now()): string {
    return ShanghaiClock.nowParts(nowMs).dateStr;
  }

  static dateStrWithOffset(offsetDays: number, nowMs: number = Date.now()): string {
    return ShanghaiClock.nowParts(nowMs + offsetDays * ShanghaiClock.dayMs).dateStr;
  }

  /**
   * 将 YYYY-MM-DD 解析为上海东八区当天零点对应的 UTC 毫秒时间戳。
   */
  static dayStartEpochMs(dateStr: string): number {
    const parts = dateStr.trim().split('-');
    if (parts.length !== 3) {
      return Number.NaN;
    }
    const y = parseInt(parts[0], 10);
    const m = parseInt(parts[1], 10);
    const d = parseInt(parts[2], 10);
    if (!Number.isFinite(y) || !Number.isFinite(m) || !Number.isFinite(d)) {
      return Number.NaN;
    }
    return Date.UTC(y, m - 1, d, 0, 0, 0) - ShanghaiClock.offsetMs;
  }

  /**
   * 将东八区指定日期与时分转换为精确的 UTC 毫秒时间戳（供系统定时提醒使用）。
   */
  static epochMsForShanghaiTime(dateStr: string, hour: number, minute: number): number {
    const baseMs = ShanghaiClock.dayStartEpochMs(dateStr);
    if (!Number.isFinite(baseMs)) {
      return Number.NaN;
    }
    return baseMs + hour * 3600 * 1000 + minute * 60 * 1000;
  }

  /**
   * 查找某年某月第一个周一的 YYYY-MM-DD 日期字符串。
   */
  private static firstMondayOfMonth(year: number, month: number, weekOffset: number = 0): string {
    const first = new Date(Date.UTC(year, month - 1, 1));
    const jsDay = first.getUTCDay(); // 0=周日, 1=周一
    const diffToMon = jsDay === 1 ? 0 : (jsDay === 0 ? 1 : 8 - jsDay);
    const targetDay = 1 + diffToMon + weekOffset * 7;
    const target = new Date(Date.UTC(year, month - 1, targetDay));
    return `${target.getUTCFullYear()}-${ShanghaiClock.pad2(target.getUTCMonth() + 1)}-${ShanghaiClock.pad2(target.getUTCDate())}`;
  }

  /**
   * 当日期超出预设校历表（例如 2028 年及以后）时，按上海大学四季学期规律自动推算兜底校历。
   */
  static inferFallbackPreset(todayStr: string): ShuYoInferredTermPreset {
    const parts = todayStr.trim().split('-');
    const year = parts.length === 3 ? parseInt(parts[0], 10) : ShanghaiClock.nowParts().year;
    const month = parts.length === 3 ? parseInt(parts[1], 10) : ShanghaiClock.nowParts().month;
    const safeYear = Number.isFinite(year) ? year : 2026;
    const safeMonth = Number.isFinite(month) ? month : 9;

    if (safeMonth >= 9 && safeMonth <= 11) {
      return {
        id: `auto-${safeYear}-autumn`,
        label: `${safeYear}-${safeYear + 1} 学年秋季`,
        startDate: ShanghaiClock.firstMondayOfMonth(safeYear, 9, 1),
        maxWeek: 12
      };
    }
    if (safeMonth === 12 || safeMonth <= 2) {
      const startYear = safeMonth === 12 ? safeYear : safeYear - 1;
      return {
        id: `auto-${startYear}-winter`,
        label: `${startYear}-${startYear + 1} 学年冬季`,
        startDate: ShanghaiClock.firstMondayOfMonth(startYear, 12, 0),
        maxWeek: 12
      };
    }
    if (safeMonth >= 3 && safeMonth <= 5) {
      return {
        id: `auto-${safeYear - 1}-spring`,
        label: `${safeYear - 1}-${safeYear} 学年春季`,
        startDate: ShanghaiClock.firstMondayOfMonth(safeYear, 3, 2),
        maxWeek: 12
      };
    }
    return {
      id: `auto-${safeYear - 1}-summer`,
      label: `${safeYear - 1}-${safeYear} 学年夏季`,
      startDate: ShanghaiClock.firstMondayOfMonth(safeYear, 6, 2),
      maxWeek: 4
    };
  }

  /**
   * 安全提取任意抛出的异常文本，避免非 Error 对象触发二次 TypeError。
   */
  static errorMessage(err: Object | undefined | null, fallback: string = '请求失败，请稍后重试'): string {
    if (err instanceof Error && err.message.length > 0) {
      return err.message;
    }
    if (typeof err === 'string' && err.trim().length > 0) {
      return err.trim();
    }
    return fallback;
  }
}
