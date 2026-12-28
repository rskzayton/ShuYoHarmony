import { preferences } from '@kit.ArkData';
import { formBindingData, formProvider } from '@kit.FormKit';
import { common } from '@kit.AbilityKit';
import { PerfTrace } from '../core/PerfTrace';
import { ShanghaiClock } from '../core/ShanghaiClock';
import { ShuYoConstants } from '../core/ShuYoConstants';
import { ShuYoSignageHelpers } from '../core/ShuYoSignageHelpers';
import { ShuYoColorPalette, ShuYoThemes } from '../core/ShuYoTheme';
import { ShuYoCourseSession, ShuYoScheduleData } from '../models/ShuYoModels';
import { JsonHelpers } from './JsonHelpers';
import { PreferencesService } from './PreferencesService';
import { ScheduleService } from './ScheduleService';

interface ShuYoWidgetCourseRaw {
  courseName: string;
  location: string;
  weekday: number;
  startSection: number;
  endSection: number;
  weeks: number[];
}

interface ShuYoWidgetPayload {
  termStartDate: string;
  maxWeek: number;
  isDemoMode: boolean;
  accentColor: string;
  bgColor: string;
  subBgColor: string;
  textColor: string;
  subTextColor: string;
  boxBgColor: string;
  boxTextColor: string;
  sessions: ShuYoWidgetCourseRaw[];
}

export interface ShuYoWidgetSnapshot {
  headerTitle: string;
  dateLabel: string;
  summaryText: string;
  moreCountText: string;
  updatedAt: string;
  cardAccentColor: string;
  cardBgColor: string;
  cardSubBgColor: string;
  cardTextColor: string;
  cardSubTextColor: string;
  cardBoxBgColor: string;
  cardBoxTextColor: string;
  isCompact: boolean;
  hasCourse1: boolean;
  course1Name: string;
  course1Meta: string;
  course1Room: string;
  course1Time: string;
  course1Color: string;
  hasCourse2: boolean;
  course2Name: string;
  course2Meta: string;
  course2Room: string;
  course2Time: string;
  course2Color: string;
  hasCourse3: boolean;
  course3Name: string;
  course3Meta: string;
  course3Room: string;
  course3Time: string;
  course3Color: string;
}

/**
 * 协调 Form Kit 桌面卡片载荷持久化、跨天实时计算与卡片尺寸管理。
 */
export class ScheduleWidgetService {
  private static readonly payloadKey: string = 'shuyo_widget_payload_v2';
  private static readonly snapshotKey: string = 'shuyo_widget_snapshot_v1';
  private static readonly dimsKey: string = 'shuyo_widget_dimensions_v1';
  // 卡片尺寸元数据仅由扩展进程独占读写，避免与主进程共享 shuyo_prefs 导致覆盖丢失
  private static readonly widgetDimsStoreName: string = 'shuyo_widget_dims_prefs';
  private static lastPersistedPayloadJson: string = '';

  private static getDimsStore(context: common.Context): preferences.Preferences | undefined {
    try {
      return preferences.getPreferencesSync(context, {
        name: ScheduleWidgetService.widgetDimsStoreName
      });
    } catch (_err) {
      return undefined;
    }
  }

  static saveFormDimension(context: common.Context, formId: string, dimension: number): void {
    const cleanId = formId.trim();
    if (cleanId.length === 0) {
      return;
    }
    const store = ScheduleWidgetService.getDimsStore(context);
    if (store === undefined) {
      return;
    }
    const map = ScheduleWidgetService.readDimensionsMap(store);
    map[cleanId] = dimension;
    try {
      store.putSync(ScheduleWidgetService.dimsKey, JSON.stringify(map));
      store.flushSync();
    } catch (_err) {
      // 忽略卡片尺寸写入异常
    }
  }

  static removeFormDimension(context: common.Context, formId: string): void {
    const cleanId = formId.trim();
    if (cleanId.length === 0) {
      return;
    }
    const store = ScheduleWidgetService.getDimsStore(context);
    if (store === undefined) {
      return;
    }
    const map = ScheduleWidgetService.readDimensionsMap(store);
    const next: Record<string, number> = {};
    const keys = Object.keys(map);
    for (let i = 0; i < keys.length; i++) {
      if (keys[i] !== cleanId) {
        next[keys[i]] = map[keys[i]];
      }
    }
    try {
      store.putSync(ScheduleWidgetService.dimsKey, JSON.stringify(next));
      store.flushSync();
    } catch (_err) {
      // 忽略卡片尺寸清理异常
    }
  }

  static getFormDimension(context: common.Context, formId: string, fallback: number = 3): number {
    const cleanId = formId.trim();
    if (cleanId.length === 0) {
      return fallback;
    }
    const store = ScheduleWidgetService.getDimsStore(context);
    if (store === undefined) {
      return fallback;
    }
    const map = ScheduleWidgetService.readDimensionsMap(store);
    const val = map[cleanId];
    return typeof val === 'number' && Number.isFinite(val) ? val : fallback;
  }

  private static readDimensionsMap(store: preferences.Preferences): Record<string, number> {
    let raw = '';
    try {
      const val = store.getSync(ScheduleWidgetService.dimsKey, '');
      raw = typeof val === 'string' ? val : '';
    } catch (_err) {
      return {};
    }
    if (raw.length === 0) {
      return {};
    }
    const obj = JsonHelpers.parseObject(raw);
    if (obj === undefined) {
      return {};
    }
    const out: Record<string, number> = {};
    const keys = Object.keys(obj);
    for (let i = 0; i < keys.length; i++) {
      const k = keys[i];
      const v = JsonHelpers.num(obj, k, 3);
      out[k] = v;
    }
    return out;
  }

  private static buildSnapshotFromPayload(payload: ShuYoWidgetPayload, dimension: number): ShuYoWidgetSnapshot {
    const isCompact = dimension === 2;
    const now = ShanghaiClock.nowParts();
    const rawWeek = ScheduleService.computeWeekFromStart(payload.termStartDate, now.dateStr);
    const weekday = now.weekday;
    const weekdayLabel = ShuYoConstants.weekdayLabels[weekday - 1];
    const weekLabel = rawWeek >= 1 && rawWeek <= payload.maxWeek
      ? `第${rawWeek}周`
      : (rawWeek < 1 ? '未开学' : '假期中');
    const dateLabel = `${now.month}月${now.day}日 ${weekdayLabel} · ${weekLabel}`;
    const updatedAt = now.timeHM;

    const todaySessions: ShuYoWidgetCourseRaw[] = [];
    if (payload.isDemoMode || (rawWeek >= 1 && rawWeek <= payload.maxWeek)) {
      const targetWeek = rawWeek >= 1 && rawWeek <= payload.maxWeek ? rawWeek : 1;
      for (let i = 0; i < payload.sessions.length; i++) {
        const s = payload.sessions[i];
        if (s.weekday === weekday && (s.weeks.length === 0 || s.weeks.includes(targetWeek))) {
          todaySessions.push(s);
        }
      }
      todaySessions.sort((a: ShuYoWidgetCourseRaw, b: ShuYoWidgetCourseRaw): number => a.startSection - b.startSection);
    }

    let summaryText = '';
    if (payload.sessions.length === 0) {
      summaryText = '打开 SHU友 同步课表后自动显示';
    } else if (!payload.isDemoMode && (rawWeek < 1 || rawWeek > payload.maxWeek)) {
      summaryText = rawWeek < 1 ? '本学期尚未开始，注意休息' : '当前不在教学周内';
    } else if (todaySessions.length === 0) {
      summaryText = '今日无排课，享受自由时光';
    } else {
      summaryText = `今日共 ${todaySessions.length} 节课程`;
    }

    const maxVisible = isCompact ? 2 : 3;
    const moreCountText = todaySessions.length > maxVisible
      ? `还有 ${todaySessions.length - maxVisible} 节课程`
      : (todaySessions.length > 0 ? `今日共 ${todaySessions.length} 节` : '点击查看周课表');

    const formatMeta = (s: ShuYoWidgetCourseRaw): string => {
      const timeRange = ShuYoConstants.getPeriodTimeText(s.startSection, s.endSection);
      const room = s.location.length > 0 ? s.location : '待定教室';
      return timeRange.length > 0 ? `${timeRange} · ${room}` : `第${s.startSection}-${s.endSection}节 · ${room}`;
    };

    const formatRoomCode = (s: ShuYoWidgetCourseRaw): string => {
      return ShuYoSignageHelpers.parseRoomBadge(s.location, '').code;
    };

    const formatTime = (s: ShuYoWidgetCourseRaw): string => {
      const t = ShuYoConstants.getPeriodTimeText(s.startSection, s.endSection);
      return t.length > 0 ? t : `第${s.startSection}-${s.endSection}节`;
    };

    const s1 = todaySessions.length > 0 ? todaySessions[0] : undefined;
    const s2 = todaySessions.length > 1 ? todaySessions[1] : undefined;
    const s3 = !isCompact && todaySessions.length > 2 ? todaySessions[2] : undefined;

    return {
      headerTitle: payload.isDemoMode ? 'SHU友 · 演示课表' : 'SHU友 今日课表',
      dateLabel: dateLabel,
      summaryText: summaryText,
      moreCountText: moreCountText,
      updatedAt: updatedAt,
      cardAccentColor: payload.accentColor,
      cardBgColor: payload.bgColor,
      cardSubBgColor: payload.subBgColor,
      cardTextColor: payload.textColor,
      cardSubTextColor: payload.subTextColor,
      cardBoxBgColor: payload.boxBgColor,
      cardBoxTextColor: payload.boxTextColor,
      isCompact: isCompact,
      hasCourse1: s1 !== undefined,
      course1Name: s1 !== undefined ? s1.courseName : '',
      course1Meta: s1 !== undefined ? formatMeta(s1) : '',
      course1Room: s1 !== undefined ? formatRoomCode(s1) : '',
      course1Time: s1 !== undefined ? formatTime(s1) : '',
      course1Color: s1 !== undefined ? ShuYoThemes.courseColorFor(s1.courseName) : payload.accentColor,
      hasCourse2: s2 !== undefined,
      course2Name: s2 !== undefined ? s2.courseName : '',
      course2Meta: s2 !== undefined ? formatMeta(s2) : '',
      course2Room: s2 !== undefined ? formatRoomCode(s2) : '',
      course2Time: s2 !== undefined ? formatTime(s2) : '',
      course2Color: s2 !== undefined ? ShuYoThemes.courseColorFor(s2.courseName) : payload.accentColor,
      hasCourse3: s3 !== undefined,
      course3Name: s3 !== undefined ? s3.courseName : '',
      course3Meta: s3 !== undefined ? formatMeta(s3) : '',
      course3Room: s3 !== undefined ? formatRoomCode(s3) : '',
      course3Time: s3 !== undefined ? formatTime(s3) : '',
      course3Color: s3 !== undefined ? ShuYoThemes.courseColorFor(s3.courseName) : payload.accentColor
    };
  }

  static buildSnapshot(
    schedule: ShuYoScheduleData,
    termStartDate: string,
    maxWeek: number,
    colors: ShuYoColorPalette,
    isDemoMode: boolean,
    dimension: number = 3
  ): ShuYoWidgetSnapshot {
    const rawSessions: ShuYoWidgetCourseRaw[] = [];
    for (let i = 0; i < schedule.sessions.length; i++) {
      const s: ShuYoCourseSession = schedule.sessions[i];
      rawSessions.push({
        courseName: s.courseName,
        location: s.location,
        weekday: s.weekday,
        startSection: s.startSection,
        endSection: s.endSection,
        weeks: s.weeks
      });
    }
    const payload: ShuYoWidgetPayload = {
      termStartDate: termStartDate,
      maxWeek: maxWeek,
      isDemoMode: isDemoMode,
      accentColor: colors.accent,
      bgColor: colors.surface,
      subBgColor: colors.surfaceAlt,
      textColor: colors.textPrimary,
      subTextColor: colors.textTertiary,
      boxBgColor: colors.signageBoxBg,
      boxTextColor: colors.signageBoxText,
      sessions: rawSessions
    };
    return ScheduleWidgetService.buildSnapshotFromPayload(payload, dimension);
  }

  static resetPersistMemo(): void {
    ScheduleWidgetService.lastPersistedPayloadJson = '';
  }

  /**
   * 持久化原始精简课表载荷，以便桌面卡片跨零点后按当前东八区时间实时重算。
   * 返回 true 表示载荷发生变更并已写入持久化存储，返回 false 表示内容未变化可跳过 IPC 刷新。
   */
  static persistSnapshot(
    schedule: ShuYoScheduleData,
    termStartDate: string,
    maxWeek: number,
    colors: ShuYoColorPalette,
    isDemoMode: boolean
  ): boolean {
    const rawSessions: ShuYoWidgetCourseRaw[] = [];
    for (let i = 0; i < schedule.sessions.length; i++) {
      const s: ShuYoCourseSession = schedule.sessions[i];
      rawSessions.push({
        courseName: s.courseName,
        location: s.location,
        weekday: s.weekday,
        startSection: s.startSection,
        endSection: s.endSection,
        weeks: s.weeks
      });
    }
    const payload: ShuYoWidgetPayload = {
      termStartDate: termStartDate,
      maxWeek: maxWeek,
      isDemoMode: isDemoMode,
      accentColor: colors.accent,
      bgColor: colors.surface,
      subBgColor: colors.surfaceAlt,
      textColor: colors.textPrimary,
      subTextColor: colors.textTertiary,
      boxBgColor: colors.signageBoxBg,
      boxTextColor: colors.signageBoxText,
      sessions: rawSessions
    };
    const payloadJson = JSON.stringify(payload);
    if (ScheduleWidgetService.lastPersistedPayloadJson.length === 0) {
      ScheduleWidgetService.lastPersistedPayloadJson = PreferencesService.getString(ScheduleWidgetService.payloadKey, '');
    }
    const existingSnap = PreferencesService.getString(ScheduleWidgetService.snapshotKey, '');
    if (payloadJson === ScheduleWidgetService.lastPersistedPayloadJson &&
      (existingSnap.length > 0 || !PreferencesService.isInitialized())) {
      return false;
    }
    ScheduleWidgetService.lastPersistedPayloadJson = payloadJson;
    PreferencesService.setString(ScheduleWidgetService.payloadKey, payloadJson);
    const snap = ScheduleWidgetService.buildSnapshotFromPayload(payload, 3);
    PreferencesService.setString(ScheduleWidgetService.snapshotKey, JSON.stringify(snap));
    return true;
  }

  private static readPayload(): ShuYoWidgetPayload | undefined {
    const raw = PreferencesService.getString(ScheduleWidgetService.payloadKey, '');
    if (raw.length === 0) {
      return undefined;
    }
    const obj = JsonHelpers.parseObject(raw);
    if (obj === undefined) {
      return undefined;
    }
    const fallbackColors = ShuYoThemes.byId(ShuYoThemes.defaultId).colors;
    const rawSessions = JsonHelpers.asArray(obj['sessions']);
    const sessions: ShuYoWidgetCourseRaw[] = [];
    for (let i = 0; i < rawSessions.length; i++) {
      const sObj = JsonHelpers.asObject(rawSessions[i]);
      if (sObj === undefined) {
        continue;
      }
      const rawWeeks = JsonHelpers.asArray(sObj['weeks']);
      const weeks: number[] = [];
      for (let w = 0; w < rawWeeks.length; w++) {
        const wk = Number(rawWeeks[w]);
        if (Number.isFinite(wk) && wk >= 1 && wk <= 35) {
          weeks.push(Math.floor(wk));
        }
      }
      sessions.push({
        courseName: JsonHelpers.str(sObj, 'courseName', ''),
        location: JsonHelpers.str(sObj, 'location', ''),
        weekday: JsonHelpers.num(sObj, 'weekday', 1),
        startSection: JsonHelpers.num(sObj, 'startSection', 1),
        endSection: JsonHelpers.num(sObj, 'endSection', 2),
        weeks: weeks
      });
    }
    const todayStr = ShanghaiClock.todayDateStr();
    const inferred = ShanghaiClock.inferFallbackPreset(todayStr);
    return {
      termStartDate: JsonHelpers.str(obj, 'termStartDate', inferred.startDate),
      maxWeek: JsonHelpers.num(obj, 'maxWeek', inferred.maxWeek),
      isDemoMode: JsonHelpers.bool(obj, 'isDemoMode', false),
      accentColor: JsonHelpers.str(obj, 'accentColor', fallbackColors.accent),
      bgColor: JsonHelpers.str(obj, 'bgColor', fallbackColors.surface),
      subBgColor: JsonHelpers.str(obj, 'subBgColor', fallbackColors.surfaceAlt),
      textColor: JsonHelpers.str(obj, 'textColor', fallbackColors.textPrimary),
      subTextColor: JsonHelpers.str(obj, 'subTextColor', fallbackColors.textTertiary),
      boxBgColor: JsonHelpers.str(obj, 'boxBgColor', fallbackColors.signageBoxBg),
      boxTextColor: JsonHelpers.str(obj, 'boxTextColor', fallbackColors.signageBoxText),
      sessions: sessions
    };
  }

  private static readSnapshotOrFallback(dimension: number): ShuYoWidgetSnapshot {
    const payload = ScheduleWidgetService.readPayload();
    if (payload !== undefined) {
      return ScheduleWidgetService.buildSnapshotFromPayload(payload, dimension);
    }

    const fallbackColors = ShuYoThemes.byId(ShuYoThemes.defaultId).colors;
    const raw = PreferencesService.getString(ScheduleWidgetService.snapshotKey, '');
    if (raw.length > 0) {
      const obj = JsonHelpers.parseObject(raw);
      if (obj !== undefined) {
        return {
          headerTitle: JsonHelpers.str(obj, 'headerTitle', 'SHU友 今日课表'),
          dateLabel: JsonHelpers.str(obj, 'dateLabel', '今日课程'),
          summaryText: JsonHelpers.str(obj, 'summaryText', '打开应用查看完整课表'),
          moreCountText: JsonHelpers.str(obj, 'moreCountText', '点击查看周课表'),
          updatedAt: JsonHelpers.str(obj, 'updatedAt', '--:--'),
          cardAccentColor: JsonHelpers.str(obj, 'cardAccentColor', fallbackColors.accent),
          cardBgColor: JsonHelpers.str(obj, 'cardBgColor', fallbackColors.surface),
          cardSubBgColor: JsonHelpers.str(obj, 'cardSubBgColor', fallbackColors.surfaceAlt),
          cardTextColor: JsonHelpers.str(obj, 'cardTextColor', fallbackColors.textPrimary),
          cardSubTextColor: JsonHelpers.str(obj, 'cardSubTextColor', fallbackColors.textTertiary),
          cardBoxBgColor: JsonHelpers.str(obj, 'cardBoxBgColor', fallbackColors.signageBoxBg),
          cardBoxTextColor: JsonHelpers.str(obj, 'cardBoxTextColor', fallbackColors.signageBoxText),
          isCompact: dimension === 2,
          hasCourse1: JsonHelpers.bool(obj, 'hasCourse1', false),
          course1Name: JsonHelpers.str(obj, 'course1Name', ''),
          course1Meta: JsonHelpers.str(obj, 'course1Meta', ''),
          course1Room: JsonHelpers.str(obj, 'course1Room', ''),
          course1Time: JsonHelpers.str(obj, 'course1Time', ''),
          course1Color: JsonHelpers.str(obj, 'course1Color', fallbackColors.accent),
          hasCourse2: JsonHelpers.bool(obj, 'hasCourse2', false),
          course2Name: JsonHelpers.str(obj, 'course2Name', ''),
          course2Meta: JsonHelpers.str(obj, 'course2Meta', ''),
          course2Room: JsonHelpers.str(obj, 'course2Room', ''),
          course2Time: JsonHelpers.str(obj, 'course2Time', ''),
          course2Color: JsonHelpers.str(obj, 'course2Color', fallbackColors.accent),
          hasCourse3: dimension !== 2 && JsonHelpers.bool(obj, 'hasCourse3', false),
          course3Name: JsonHelpers.str(obj, 'course3Name', ''),
          course3Meta: JsonHelpers.str(obj, 'course3Meta', ''),
          course3Room: JsonHelpers.str(obj, 'course3Room', ''),
          course3Time: JsonHelpers.str(obj, 'course3Time', ''),
          course3Color: JsonHelpers.str(obj, 'course3Color', fallbackColors.accent)
        };
      }
    }

    const inferred = ShanghaiClock.inferFallbackPreset(ShanghaiClock.todayDateStr());
    return ScheduleWidgetService.buildSnapshot(
      ScheduleService.emptySchedule(''),
      inferred.startDate,
      inferred.maxWeek,
      fallbackColors,
      false,
      dimension
    );
  }

  static buildFormBindingDataFromPrefs(dimension: number = 3): formBindingData.FormBindingData {
    const snap = ScheduleWidgetService.readSnapshotOrFallback(dimension);
    const record: Record<string, Object> = {
      'headerTitle': snap.headerTitle,
      'dateLabel': snap.dateLabel,
      'summaryText': snap.summaryText,
      'moreCountText': snap.moreCountText,
      'updatedAt': snap.updatedAt,
      'cardAccentColor': snap.cardAccentColor,
      'cardBgColor': snap.cardBgColor,
      'cardSubBgColor': snap.cardSubBgColor,
      'cardTextColor': snap.cardTextColor,
      'cardSubTextColor': snap.cardSubTextColor,
      'cardBoxBgColor': snap.cardBoxBgColor,
      'cardBoxTextColor': snap.cardBoxTextColor,
      'isCompact': snap.isCompact,
      'hasCourse1': snap.hasCourse1,
      'course1Name': snap.course1Name,
      'course1Meta': snap.course1Meta,
      'course1Room': snap.course1Room,
      'course1Time': snap.course1Time,
      'course1Color': snap.course1Color,
      'hasCourse2': snap.hasCourse2,
      'course2Name': snap.course2Name,
      'course2Meta': snap.course2Meta,
      'course2Room': snap.course2Room,
      'course2Time': snap.course2Time,
      'course2Color': snap.course2Color,
      'hasCourse3': snap.hasCourse3,
      'course3Name': snap.course3Name,
      'course3Meta': snap.course3Meta,
      'course3Room': snap.course3Room,
      'course3Time': snap.course3Time,
      'course3Color': snap.course3Color
    };
    return formBindingData.createFormBindingData(record);
  }

  static async reloadWidgets(context: common.UIAbilityContext | undefined): Promise<number> {
    if (context === undefined) {
      return 0;
    }
    const reloadTraceId = PerfTrace.startAsync('ShuYo_Widget_Reload', 'IPC');
    try {
      await PreferencesService.flushAsync();
      return await formProvider.reloadForms(context, 'entry', 'EntryFormAbility', 'schedule_widget');
    } catch (_err) {
      return 0;
    } finally {
      PerfTrace.finishAsync('ShuYo_Widget_Reload', reloadTraceId);
    }
  }
}
