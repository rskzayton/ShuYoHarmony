import { AppStorageV2 } from '@kit.ArkUI';
import { common, ConfigurationConstant } from '@kit.AbilityKit';
import { fileIo, fileUri } from '@kit.CoreFileKit';
import { ShuYoColorPalette, ShuYoThemeSpec, ShuYoThemes } from '../core/ShuYoTheme';
import {
  ShuYoAnnouncementItem,
  ShuYoCampusCardBill,
  ShuYoCampusCardInfo,
  ShuYoCampusSystem,
  ShuYoCourseSession,
  ShuYoHomeLayoutItem,
  ShuYoHomeModuleId,
  ShuYoLibraryBookingRecord,
  ShuYoProgressCourse,
  ShuYoProgressNode,
  ShuYoProgressSummary,
  ShuYoRateHomeData,
  ShuYoScheduleCollection,
  ShuYoScheduleData,
  ShuYoTabId
} from '../models/ShuYoModels';
import { AcademicProgressService } from '../services/AcademicProgressService';
import { AnnouncementService } from '../services/AnnouncementService';
import lazy { AuthService } from '../services/AuthService';
import lazy { BetaCampusRechargeService } from '../services/BetaCampusRechargeService';
import { CampusCardService } from '../services/CampusCardService';
import lazy { ChaoxingBookingService } from '../services/ChaoxingBookingService';
import { ClassReminderService } from '../services/ClassReminderService';
import lazy { CourseRecordingService } from '../services/CourseRecordingService';
import { CourseReviewService } from '../services/CourseReviewService';
import lazy { ExamQueryService } from '../services/ExamQueryService';
import { ShuYoCookieJar } from '../services/HttpClientService';
import lazy { LibraryBookingService } from '../services/LibraryBookingService';
import { NativeSystemService } from '../services/NativeSystemService';
import { PreferencesService } from '../services/PreferencesService';
import { SecureStorageService } from '../services/SecureStorageService';
import { ScheduleService, ShuYoCalendarPreset } from '../services/ScheduleService';
import { ScheduleWidgetService } from '../services/ScheduleWidgetService';
import { WebVpnAuthService } from '../services/WebVpnAuthService';
import { JsonHelpers } from '../services/JsonHelpers';

interface ShuYoCardCachePayload {
  studentId: string;
  cardInfo: ShuYoCampusCardInfo;
  bills: ShuYoCampusCardBill[];
  updatedAt: string;
  rangeDays: number;
  cachedAtMs?: number;
  coveredStartDay?: string;
}

interface ShuYoProgressCachePayload {
  studentId: string;
  summary: ShuYoProgressSummary;
  updatedAt: string;
}

@ObservedV2
export class ShuYoAppStore {
  private static readonly keyInitialized: string = 'shuyo_onboarding_done';
  private static readonly keyDemoMode: string = 'shuyo_demo_mode';
  private static readonly keyStudentId: string = 'shuyo_student_id';
  private static readonly keyCampusSystem: string = 'shuyo_campus_system';
  private static readonly keyThemeId: string = 'shuyo_theme_id';
  private static readonly keyFollowSystem: string = 'shuyo_follow_system';
  private static readonly keyReducedMotion: string = 'shuyo_reduced_motion';
  private static readonly keyShowerLowBalanceAlert: string = 'shuyo_shower_low_balance_alert';
  private static readonly keyUseWebVpn: string = 'shuyo_use_webvpn';
  private static readonly keyHomeLayout: string = 'shuyo_home_layout_v1';
  private static readonly keyCollections: string = 'shuyo_schedule_collections_v1';
  private static readonly keyBookings: string = 'shuyo_library_bookings_v1';
  private static readonly keyCampusCardCache: string = 'shuyo_campus_card_cache_v1';
  private static readonly keyProgressCache: string = 'shuyo_academic_progress_cache_v1';
  private static readonly keyCustomTermStartDate: string = 'shuyo_schedule_custom_start_date_v1';
  private static readonly keySelectedTermOverride: string = 'shuyo_selected_term_override_v1';
  private static readonly keyCustomNickname: string = 'shuyo_custom_nickname_v1';
  private static readonly keyCustomAvatarUri: string = 'shuyo_custom_avatar_uri_v1';
  private static readonly keyBetaLabEnabled: string = 'shuyo_beta_lab_enabled_v1';
  private static readonly campusCardSoftTtlMs: number = 180000;

  @Trace isInitialized: boolean = false;
  @Trace hasCompletedOnboarding: boolean = false;
  @Trace isDemoMode: boolean = false;
  @Trace isLoggedIn: boolean = false;
  @Trace studentId: string = '';
  @Trace studentName: string = '';
  @Trace customNickname: string = '';
  @Trace customAvatarUri: string = '';
  @Trace campusSystem: ShuYoCampusSystem = ShuYoCampusSystem.UNDERGRADUATE;
  @Trace themeId: string = ShuYoThemes.defaultId;
  @Trace followSystemTheme: boolean = false;
  @Trace reducedMotion: boolean = false;
  @Trace showerLowBalanceAlertEnabled: boolean = true;
  @Trace systemIsDark: boolean = false;
  @Trace isAppForeground: boolean = NativeSystemService.isAppForeground();
  private hasRegisteredForegroundListener: boolean = false;
  @Trace useWebVpn: boolean = false;
  @Trace activeTabIndex: number = 0;
  @Trace currentWeek: number = 1;
  @Trace customTermStartDate: string = '';
  @Trace selectedTermYearCode: string = '';
  @Trace selectedTermCode: string = '';
  @Trace selectedGraduateTermCode: string = '';
  @Trace dataRevision: number = 0;
  @Trace scheduleRevision: number = 0;
  @Trace cardRevision: number = 0;
  @Trace progressRevision: number = 0;
  @Trace rateRevision: number = 0;
  @Trace announcementsRevision: number = 0;
  @Trace homeLayoutRevision: number = 0;
  @Trace bookingsRevision: number = 0;

  private storeSessionEpoch: number = 0;
  private bookingsCacheLoaded: boolean = false;
  private progressCacheLoaded: boolean = false;
  private bookingsLoadPromise: Promise<void> | undefined = undefined;
  private progressLoadPromise: Promise<void> | undefined = undefined;
  private coldStartHydratePromise: Promise<void> | undefined = undefined;

  private bumpAllDomainRevisions(): void {
    this.scheduleRevision++;
    this.cardRevision++;
    this.progressRevision++;
    this.rateRevision++;
    this.announcementsRevision++;
    this.homeLayoutRevision++;
    this.bookingsRevision++;
    this.dataRevision++;
  }

  @Trace scheduleCollections: ShuYoScheduleCollection[] = [];
  @Trace activeCollectionId: string = 'col-primary';
  @Trace scheduleData: ShuYoScheduleData = ScheduleService.emptySchedule();
  @Trace isHydratingSchedule: boolean = false;
  @Trace isHydratingCampusCard: boolean = false;
  @Trace progressSummary: ShuYoProgressSummary = AcademicProgressService.emptyProgress();
  @Trace isSyncingProgress: boolean = false;
  @Trace progressError: string = '';
  @Trace progressAuthRequired: boolean = false;
  @Trace progressUpdatedAt: string = '';
  @Trace announcements: ShuYoAnnouncementItem[] = [];
  @Trace isSyncingAnnouncements: boolean = false;
  @Trace announcementsError: string = '';
  @Trace cardInfo: ShuYoCampusCardInfo = CampusCardService.emptyCardInfo();
  @Trace cardBills: ShuYoCampusCardBill[] = [];
  @Trace isSyncingCampusCard: boolean = false;
  @Trace campusCardError: string = '';
  @Trace campusCardAuthRequired: boolean = false;
  @Trace campusCardUpdatedAt: string = '';
  @Trace campusCardCachedAtMs: number = 0;
  @Trace campusCardCoveredStartDay: string = '';
  @Trace campusCardRangeDays: number = 90;
  @Trace homeLayout: ShuYoHomeLayoutItem[] = [];
  @Trace rateHome: ShuYoRateHomeData = CourseReviewService.emptyHome();
  @Trace isSyncingRate: boolean = false;
  @Trace rateError: string = '';
  @Trace libraryBookings: ShuYoLibraryBookingRecord[] = [];
  @Trace isSyncingSchedule: boolean = false;
  @Trace statusBanner: string = '';
  @Trace reminderEnabled: boolean = false;
  @Trace reminderLeadMinutes: number = 15;
  @Trace reminderStatusText: string = '';
  @Trace betaLabEnabled: boolean = false;
  private isApplyingColorMode: boolean = false;
  private lastAppliedColorMode: ConfigurationConstant.ColorMode | undefined = undefined;

  static instance(): ShuYoAppStore {
    return AppStorageV2.connect(ShuYoAppStore, 'ShuYoAppStore', () => new ShuYoAppStore())!;
  }

  private getEffectiveThemeId(): string {
    if (!this.followSystemTheme) {
      return this.themeId;
    }
    const baseSpec = ShuYoThemes.byId(this.themeId);
    if (this.systemIsDark) {
      if (baseSpec.colors.isDark) {
        return this.themeId;
      }
      if (this.themeId.includes('material3')) {
        return 'material3_dark';
      }
      if (this.themeId === 'metro_day') {
        return 'metro_night';
      }
      return ShuYoThemes.systemDarkId;
    }
    if (!baseSpec.colors.isDark) {
      return this.themeId;
    }
    if (this.themeId.includes('material3')) {
      return 'material3_light';
    }
    if (this.themeId === 'metro_night') {
      return 'metro_day';
    }
    return ShuYoThemes.defaultId;
  }

  get colors(): ShuYoColorPalette {
    return ShuYoThemes.byId(this.getEffectiveThemeId()).colors;
  }

  /**
   * 全站常驻动画/扫光/呼吸点/跑马灯统一总闸：退后台或开启减弱动效时立即休眠。
   */
  get canRunAmbientMotion(): boolean {
    return this.isAppForeground && !this.reducedMotion;
  }

  get themeSpec(): ShuYoThemeSpec {
    return ShuYoThemes.byId(this.getEffectiveThemeId());
  }

  /**
   * 仅记录系统当前深浅色配置，不在冷启动加载持久化主题前覆盖 App 颜色模式。
   */
  recordSystemColorMode(colorMode: ConfigurationConstant.ColorMode | undefined): void {
    if (colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK) {
      this.systemIsDark = true;
    } else if (colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT) {
      this.systemIsDark = false;
    }
  }

  /**
   * 同步系统深浅色配置，并确保原生控件（DatePicker/弹窗关闭按钮等）色温与 App 主题一致。
   * 内置重入锁与幂等去重，防止 setColorMode 同步触发 onConfigurationUpdate 导致栈溢出。
   */
  syncSystemColorMode(
    colorMode: ConfigurationConstant.ColorMode | undefined,
    appCtx?: common.ApplicationContext
  ): void {
    this.recordSystemColorMode(colorMode);
    if (this.isApplyingColorMode) {
      return;
    }
    const ctx = appCtx ?? NativeSystemService.getContext()?.getApplicationContext();
    if (ctx === undefined) {
      return;
    }
    const targetMode: ConfigurationConstant.ColorMode = this.followSystemTheme
      ? ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET
      : (this.colors.isDark
        ? ConfigurationConstant.ColorMode.COLOR_MODE_DARK
        : ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT);
    if (this.lastAppliedColorMode === targetMode) {
      return;
    }
    const prevMode = this.lastAppliedColorMode;
    this.isApplyingColorMode = true;
    this.lastAppliedColorMode = targetMode;
    try {
      ctx.setColorMode(targetMode);
    } catch (_err) {
      this.lastAppliedColorMode = prevMode;
      // 忽略不支持环境的颜色模式切换异常
    } finally {
      this.isApplyingColorMode = false;
    }
  }

  get displayName(): string {
    const nick = this.customNickname.trim();
    return nick.length > 0 ? nick : this.studentName;
  }

  setCustomNickname(name: string): void {
    const trimmed = name.trim();
    const capped = trimmed.length > 20 ? trimmed.substring(0, 20) : trimmed;
    this.customNickname = capped;
    if (capped.length > 0) {
      PreferencesService.setString(ShuYoAppStore.keyCustomNickname, capped);
    } else {
      PreferencesService.remove(ShuYoAppStore.keyCustomNickname);
    }
  }

  setCustomAvatarUri(uri: string): void {
    const trimmed = uri.trim();
    this.customAvatarUri = trimmed;
    if (trimmed.length > 0) {
      PreferencesService.setString(ShuYoAppStore.keyCustomAvatarUri, trimmed);
    } else {
      PreferencesService.remove(ShuYoAppStore.keyCustomAvatarUri);
    }
  }

  clearCustomAvatar(): void {
    const prev = this.customAvatarUri;
    if (prev.startsWith('file://')) {
      try {
        const localPath = new fileUri.FileUri(prev).path;
        if (localPath.length > 0) {
          fileIo.unlinkSync(localPath);
        }
      } catch (_err) {
        // Ignore missing or locked file cleanup failure
      }
    }
    this.customAvatarUri = '';
    PreferencesService.remove(ShuYoAppStore.keyCustomAvatarUri);
  }

  get supportedTabs(): ShuYoTabId[] {
    if (this.campusSystem === ShuYoCampusSystem.GRADUATE) {
      return [ShuYoTabId.HOME, ShuYoTabId.SCHEDULE];
    }
    return [ShuYoTabId.HOME, ShuYoTabId.RATE, ShuYoTabId.PROGRESS, ShuYoTabId.SCHEDULE];
  }

  ensureSafeFallbackInitialized(): void {
    try {
      if (this.themeId.length === 0) {
        this.themeId = ShuYoThemes.defaultId;
      }
      if (this.homeLayout.length === 0) {
        this.homeLayout = ShuYoAppStore.defaultHomeLayout();
      }
      if (this.scheduleData.term.academicYearName.length === 0) {
        this.scheduleData = ScheduleService.emptySchedule(this.studentId);
      }
      if (this.currentWeek < 1) {
        this.currentWeek = 1;
      }
    } catch (_err) {
      // Keep existing field defaults
    }
    this.isHydratingSchedule = false;
    this.isHydratingCampusCard = false;
    this.isInitialized = true;
    this.bumpAllDomainRevisions();
  }

  initIfNeeded(): void {
    if (!this.hasRegisteredForegroundListener) {
      this.hasRegisteredForegroundListener = true;
      NativeSystemService.addForegroundListener((inForeground: boolean) => {
        this.isAppForeground = inForeground;
      });
    }
    this.isAppForeground = NativeSystemService.isAppForeground();
    // 提前向 HttpClientService 注册 WebVPN 自动握手引导器
    try {
      WebVpnAuthService.installBootstrapper();
    } catch (_err) {
      // Ignore bootstrapper registration failure
    }
    if (this.isInitialized) {
      return;
    }
    try {
      this.themeId = PreferencesService.getString(ShuYoAppStore.keyThemeId, ShuYoThemes.defaultId);
      this.followSystemTheme = PreferencesService.getBoolean(ShuYoAppStore.keyFollowSystem, false);
      this.reducedMotion = PreferencesService.getBoolean(ShuYoAppStore.keyReducedMotion, false);
      this.showerLowBalanceAlertEnabled = PreferencesService.getBoolean(ShuYoAppStore.keyShowerLowBalanceAlert, true);
      this.useWebVpn = PreferencesService.getBoolean(ShuYoAppStore.keyUseWebVpn, false);
      this.betaLabEnabled = PreferencesService.getBoolean(ShuYoAppStore.keyBetaLabEnabled, false);
      const sysRaw = PreferencesService.getString(ShuYoAppStore.keyCampusSystem, ShuYoCampusSystem.UNDERGRADUATE);
      this.campusSystem = sysRaw === ShuYoCampusSystem.GRADUATE
        ? ShuYoCampusSystem.GRADUATE
        : ShuYoCampusSystem.UNDERGRADUATE;

      this.hasCompletedOnboarding = PreferencesService.getBoolean(ShuYoAppStore.keyInitialized, false);
      this.isDemoMode = PreferencesService.getBoolean(ShuYoAppStore.keyDemoMode, false);
      this.studentId = PreferencesService.getString(ShuYoAppStore.keyStudentId, '');
      this.customTermStartDate = PreferencesService.getString(ShuYoAppStore.keyCustomTermStartDate, '');
    } catch (_err) {
      this.themeId = ShuYoThemes.defaultId;
      this.campusSystem = ShuYoCampusSystem.UNDERGRADUATE;
      this.hasCompletedOnboarding = false;
      this.isDemoMode = false;
      this.studentId = '';
    }
    try {
      const savedTermRaw = PreferencesService.getString(ShuYoAppStore.keySelectedTermOverride, '');
      if (savedTermRaw.length > 0) {
        const savedTermObj = JsonHelpers.parseObject(savedTermRaw);
        if (savedTermObj !== undefined) {
          this.selectedTermYearCode = JsonHelpers.str(savedTermObj, 'yearCode', '').trim();
          this.selectedTermCode = JsonHelpers.str(savedTermObj, 'termCode', '').trim();
          this.selectedGraduateTermCode = JsonHelpers.str(savedTermObj, 'graduateTermCode', '').trim();
        }
      }
    } catch (_err) {
      this.selectedTermYearCode = '';
      this.selectedTermCode = '';
      this.selectedGraduateTermCode = '';
    }
    try {
      this.customNickname = PreferencesService.getString(ShuYoAppStore.keyCustomNickname, '').trim();
      const savedAvatar = PreferencesService.getString(ShuYoAppStore.keyCustomAvatarUri, '').trim();
      this.customAvatarUri = savedAvatar;
      if (savedAvatar.startsWith('file://')) {
        const avatarEpoch = this.storeSessionEpoch;
        try {
          const localPath = new fileUri.FileUri(savedAvatar).path;
          fileIo.access(localPath).then((exists: boolean) => {
            if (!exists && this.storeSessionEpoch === avatarEpoch && this.customAvatarUri === savedAvatar) {
              this.customAvatarUri = '';
              PreferencesService.remove(ShuYoAppStore.keyCustomAvatarUri);
            }
          }).catch(() => {
            if (this.storeSessionEpoch === avatarEpoch && this.customAvatarUri === savedAvatar) {
              this.customAvatarUri = '';
              PreferencesService.remove(ShuYoAppStore.keyCustomAvatarUri);
            }
          });
        } catch (_err) {
          this.customAvatarUri = '';
          PreferencesService.remove(ShuYoAppStore.keyCustomAvatarUri);
        }
      }
    } catch (_err) {
      this.customNickname = '';
      this.customAvatarUri = '';
    }
    this.isLoggedIn = this.studentId.length > 0 && !this.isDemoMode;
    this.studentName = this.isDemoMode
      ? '演示同学'
      : (this.isLoggedIn ? this.studentId : '未登录');

    try {
      this.reminderEnabled = ClassReminderService.isEnabled();
      this.reminderLeadMinutes = ClassReminderService.getLeadMinutes();
      this.reminderStatusText = this.reminderEnabled ? `已开启（提前 ${this.reminderLeadMinutes} 分钟）` : '未开启';
    } catch (_err) {
      this.reminderEnabled = false;
      this.reminderLeadMinutes = 15;
      this.reminderStatusText = '未开启';
    }

    try {
      this.loadHomeLayout();
    } catch (_err) {
      this.homeLayout = ShuYoAppStore.defaultHomeLayout();
    }
    this.homeLayoutRevision++;
    if (this.isDemoMode) {
      this.loadCollections();
      this.loadDataForCurrentMode();
      this.bookingsCacheLoaded = true;
      this.progressCacheLoaded = true;
      this.isHydratingSchedule = false;
      this.isHydratingCampusCard = false;
      this.currentWeek = this.computeActualCurrentWeek();
      this.isInitialized = true;
      try {
        this.syncSystemColorMode(undefined);
      } catch (_err) {
        // Ignore color mode sync failure
      }
      this.refreshScheduleWidgets(false).catch(() => {});
      this.bumpAllDomainRevisions();
      return;
    }

    // 真实模式：首帧前仅完成轻量 Preferences 读取，避免阻塞主线程执行硬件 ASSET / 大文件 IO
    this.announcements = [];
    this.rateHome = CourseReviewService.emptyHome();
    this.scheduleCollections = [];
    this.activeCollectionId = 'col-primary';
    this.scheduleData = ScheduleService.emptySchedule(this.studentId);
    this.cardInfo = CampusCardService.emptyCardInfo(this.studentId);
    this.cardBills = [];
    this.campusCardCachedAtMs = 0;
    this.campusCardCoveredStartDay = '';
    this.progressSummary = AcademicProgressService.emptyProgress(this.studentId);
    this.bookingsCacheLoaded = false;
    this.progressCacheLoaded = false;
    this.isHydratingSchedule = true;
    this.isHydratingCampusCard = this.isLoggedIn && this.studentId.length > 0;
    this.currentWeek = this.computeActualCurrentWeek();
    this.isInitialized = true;
    try {
      this.syncSystemColorMode(undefined);
    } catch (_err) {
      // Ignore color mode sync failure
    }
    const launchEpoch = this.storeSessionEpoch;
    const hydrateTask = this.hydrateColdStartRealDataAsync(launchEpoch);
    this.coldStartHydratePromise = hydrateTask;
    hydrateTask.catch(() => {}).finally(() => {
      if (this.coldStartHydratePromise === hydrateTask) {
        this.coldStartHydratePromise = undefined;
      }
    });
  }

  private async hydrateColdStartRealDataAsync(epoch: number): Promise<void> {
    const schedTask = this.loadCollectionsAsync(epoch).finally(() => {
      if (this.storeSessionEpoch === epoch) {
        this.isHydratingSchedule = false;
        this.scheduleRevision++;
      }
    });
    const cardTask = this.loadCampusCardCacheAsync(epoch).finally(() => {
      if (this.storeSessionEpoch === epoch) {
        this.isHydratingCampusCard = false;
        this.cardRevision++;
      }
    });
    await Promise.all([schedTask, cardTask]);
    if (this.storeSessionEpoch !== epoch || this.isDemoMode) {
      return;
    }
    this.currentWeek = this.computeActualCurrentWeek();
    if (this.scheduleData.term.studentName.length > 0 &&
      this.scheduleData.term.studentId !== 'DEMO0001') {
      this.studentName = this.scheduleData.term.studentName;
    }
    // 让出首帧渲染窗口后再触发桌面卡片、提醒与首页可见模块增量同步
    setTimeout(() => {
      if (this.storeSessionEpoch !== epoch || this.isDemoMode) {
        return;
      }
      this.refreshScheduleWidgets(false).catch(() => {});
      this.refreshClassReminders(false).catch(() => {});
      this.syncAnnouncements();
      if (this.isLoggedIn) {
        this.syncCampusCardIfNeeded().catch(() => {});
      }
    }, 80);
  }

  waitForColdStartHydration(): Promise<void> {
    const pending = this.coldStartHydratePromise;
    if (pending === undefined) {
      return Promise.resolve();
    }
    return pending.catch((): void => {});
  }

  async ensureBookingsLoadedAsync(): Promise<void> {
    if (this.isDemoMode || this.bookingsCacheLoaded) {
      return;
    }
    const existing = this.bookingsLoadPromise;
    if (existing !== undefined) {
      return existing;
    }
    const epoch = this.storeSessionEpoch;
    const task = (async () => {
      const raw = await SecureStorageService.getLargeStringAsync(ShuYoAppStore.keyBookings, '');
      if (this.storeSessionEpoch !== epoch || this.isDemoMode) {
        return;
      }
      this.parseAndApplyBookings(raw);
      this.bookingsCacheLoaded = true;
      this.bookingsRevision++;
    })();
    this.bookingsLoadPromise = task;
    try {
      await task;
    } finally {
      if (this.bookingsLoadPromise === task) {
        this.bookingsLoadPromise = undefined;
      }
    }
  }

  async ensureProgressCacheLoadedAsync(): Promise<void> {
    if (this.isDemoMode || !this.isLoggedIn || this.studentId.length === 0 || this.progressCacheLoaded) {
      return;
    }
    const existing = this.progressLoadPromise;
    if (existing !== undefined) {
      return existing;
    }
    const epoch = this.storeSessionEpoch;
    const targetStudentId = this.studentId;
    const task = (async () => {
      const raw = await SecureStorageService.getLargeStringAsync(ShuYoAppStore.keyProgressCache, '');
      if (this.storeSessionEpoch !== epoch || this.isDemoMode || this.studentId !== targetStudentId) {
        return;
      }
      if (!this.progressSummary.isLoaded) {
        this.parseAndApplyProgressCache(raw);
      }
      this.progressCacheLoaded = true;
      this.progressRevision++;
    })();
    this.progressLoadPromise = task;
    try {
      await task;
    } finally {
      if (this.progressLoadPromise === task) {
        this.progressLoadPromise = undefined;
      }
    }
  }

  enterDemoMode(systemChoice?: ShuYoCampusSystem): void {
    this.storeSessionEpoch++;
    if (systemChoice !== undefined) {
      this.campusSystem = systemChoice;
      PreferencesService.setString(ShuYoAppStore.keyCampusSystem, systemChoice);
    }
    this.isDemoMode = true;
    this.isLoggedIn = false;
    this.studentId = 'DEMO0001';
    this.studentName = '演示同学';
    this.hasCompletedOnboarding = true;
    this.activeTabIndex = 0;
    this.campusCardError = '';
    this.campusCardAuthRequired = false;
    this.campusCardUpdatedAt = '演示数据';
    this.campusCardCachedAtMs = Date.now();
    this.campusCardCoveredStartDay = '';
    this.isHydratingSchedule = false;
    this.isHydratingCampusCard = false;
    this.progressError = '';
    this.progressAuthRequired = false;
    this.progressUpdatedAt = '演示数据';
    this.announcementsError = '';
    this.rateError = '';

    PreferencesService.setBoolean(ShuYoAppStore.keyInitialized, true);
    PreferencesService.setBoolean(ShuYoAppStore.keyDemoMode, true);
    PreferencesService.setString(ShuYoAppStore.keyStudentId, 'DEMO0001');

    this.scheduleCollections = [];
    SecureStorageService.removeLargeAsync(ShuYoAppStore.keyCollections).catch(() => {});
    this.loadCollections();
    this.loadDataForCurrentMode();
    this.bookingsCacheLoaded = true;
    this.progressCacheLoaded = true;
    this.currentWeek = this.computeActualCurrentWeek();
    this.refreshNativeIntegrations();
    this.bumpAllDomainRevisions();
  }

  async completeRealLogin(studentId: string, systemChoice: ShuYoCampusSystem): Promise<string> {
    this.storeSessionEpoch++;
    this.campusSystem = systemChoice;
    this.isDemoMode = false;
    this.isLoggedIn = true;
    this.studentId = studentId;
    this.studentName = studentId;
    this.hasCompletedOnboarding = true;
    this.activeTabIndex = 0;
    this.statusBanner = '';

    this.scheduleCollections = [];
    this.activeCollectionId = 'col-primary';
    this.scheduleData = ScheduleService.emptySchedule(studentId);
    SecureStorageService.removeLargeAsync(ShuYoAppStore.keyCollections).catch(() => {});

    CampusCardService.clearSession();
    CourseRecordingService.clearSession();
    CourseReviewService.clearStudentToken();
    LibraryBookingService.clearSession();
    ChaoxingBookingService.clearSession();
    WebVpnAuthService.clearSession();
    SecureStorageService.removeLargeAsync(ShuYoAppStore.keyCampusCardCache).catch(() => {});
    SecureStorageService.removeLargeAsync(ShuYoAppStore.keyProgressCache).catch(() => {});
    this.cardInfo = CampusCardService.emptyCardInfo(studentId);
    this.cardBills = [];
    this.campusCardError = '';
    this.campusCardAuthRequired = false;
    this.campusCardUpdatedAt = '';
    this.campusCardCachedAtMs = 0;
    this.campusCardCoveredStartDay = '';
    this.campusCardRangeDays = 90;
    this.isHydratingSchedule = false;
    this.isHydratingCampusCard = false;

    this.progressSummary = AcademicProgressService.emptyProgress(studentId);
    this.progressError = '';
    this.progressAuthRequired = false;
    this.progressUpdatedAt = '';
    this.announcementsError = '';
    this.rateError = '';

    PreferencesService.setBoolean(ShuYoAppStore.keyInitialized, true);
    PreferencesService.setBoolean(ShuYoAppStore.keyDemoMode, false);
    PreferencesService.setString(ShuYoAppStore.keyStudentId, studentId);
    PreferencesService.setString(ShuYoAppStore.keyCampusSystem, systemChoice);

    this.loadDataForCurrentMode();
    this.bookingsCacheLoaded = true;
    this.progressCacheLoaded = true;
    const syncMsg = await this.syncSchedule();
    this.currentWeek = this.computeActualCurrentWeek();
    this.refreshNativeIntegrations();
    this.refreshSecondaryLiveData();
    this.bumpAllDomainRevisions();
    return syncMsg;
  }

  /**
   * 仅清理业务缓存（一卡通、学业进度、公告缓存），保留登录态、课表合集与引导完成状态。
   */
  clearBusinessCaches(): void {
    AnnouncementService.clearCache();
    ExamQueryService.clearCache();
    SecureStorageService.removeLargeAsync(ShuYoAppStore.keyCampusCardCache).catch(() => {});
    SecureStorageService.removeLargeAsync(ShuYoAppStore.keyProgressCache).catch(() => {});
    this.announcements = [];
    this.announcementsError = '';
    this.cardInfo = CampusCardService.emptyCardInfo(this.studentId);
    this.cardBills = [];
    this.campusCardUpdatedAt = '';
    this.campusCardCachedAtMs = 0;
    this.campusCardCoveredStartDay = '';
    this.campusCardError = '';
    this.progressSummary = AcademicProgressService.emptyProgress(this.studentId);
    this.progressUpdatedAt = '';
    this.progressError = '';
    this.announcementsRevision++;
    this.cardRevision++;
    this.progressRevision++;
  }

  logout(): void {
    this.storeSessionEpoch++;
    this.bookingsCacheLoaded = false;
    this.progressCacheLoaded = false;
    AuthService.clearPendingChallenge();
    ShuYoCookieJar.clearAll();
    AnnouncementService.clearCache();
    ExamQueryService.clearCache();
    CampusCardService.clearSession();
    CourseRecordingService.clearSession();
    CourseReviewService.clearStudentToken();
    CourseReviewService.setIdentityConsent(false);
    LibraryBookingService.clearSession();
    ChaoxingBookingService.clearSession();
    WebVpnAuthService.clearSession();
    WebVpnAuthService.clearDeviceId();
    this.clearCustomAvatar();
    this.setCustomNickname('');
    this.isLoggedIn = false;
    this.isDemoMode = false;
    this.studentId = '';
    this.studentName = '未登录';
    this.hasCompletedOnboarding = false;
    this.activeTabIndex = 0;
    this.customTermStartDate = '';
    this.selectedTermYearCode = '';
    this.selectedTermCode = '';
    this.selectedGraduateTermCode = '';
    this.currentWeek = this.computeActualCurrentWeek();
    this.statusBanner = '';
    this.scheduleCollections = [];
    this.activeCollectionId = 'col-primary';
    this.scheduleData = ScheduleService.emptySchedule('');
    this.isHydratingSchedule = false;
    this.isHydratingCampusCard = false;
    this.progressSummary = AcademicProgressService.emptyProgress('');
    this.isSyncingProgress = false;
    this.progressError = '';
    this.progressAuthRequired = false;
    this.progressUpdatedAt = '';
    this.announcements = [];
    this.announcementsError = '';
    this.rateHome = CourseReviewService.emptyHome();
    this.rateError = '';
    this.cardInfo = CampusCardService.emptyCardInfo('');
    this.cardBills = [];
    this.isSyncingCampusCard = false;
    this.campusCardError = '';
    this.campusCardAuthRequired = false;
    this.campusCardUpdatedAt = '';
    this.campusCardCachedAtMs = 0;
    this.campusCardCoveredStartDay = '';
    this.libraryBookings = [];
    this.reminderEnabled = false;
    this.reminderStatusText = '未开启';
    this.betaLabEnabled = false;
    PreferencesService.remove(ShuYoAppStore.keyBetaLabEnabled);
    BetaCampusRechargeService.clearSavedLink();
    ClassReminderService.disableAll().catch(() => {});
    PreferencesService.setBoolean(ShuYoAppStore.keyInitialized, false);
    PreferencesService.setBoolean(ShuYoAppStore.keyDemoMode, false);
    PreferencesService.remove(ShuYoAppStore.keyStudentId);
    SecureStorageService.removeLargeAsync(ShuYoAppStore.keyCollections).catch(() => {});
    SecureStorageService.removeLargeAsync(ShuYoAppStore.keyBookings).catch(() => {});
    SecureStorageService.removeLargeAsync(ShuYoAppStore.keyCampusCardCache).catch(() => {});
    SecureStorageService.removeLargeAsync(ShuYoAppStore.keyProgressCache).catch(() => {});
    PreferencesService.remove(ShuYoAppStore.keyCustomTermStartDate);
    PreferencesService.remove(ShuYoAppStore.keySelectedTermOverride);
    ScheduleWidgetService.resetPersistMemo();
    this.refreshScheduleWidgets(true).catch(() => {});
    this.bumpAllDomainRevisions();
  }

  setTheme(themeId: string): void {
    this.themeId = themeId;
    PreferencesService.setString(ShuYoAppStore.keyThemeId, themeId);
    this.syncSystemColorMode(undefined);
    this.refreshScheduleWidgets(false).catch(() => {});
  }

  setFollowSystemTheme(enabled: boolean): void {
    this.followSystemTheme = enabled;
    PreferencesService.setBoolean(ShuYoAppStore.keyFollowSystem, enabled);
    this.syncSystemColorMode(undefined);
    this.refreshScheduleWidgets(false).catch(() => {});
  }

  setReducedMotion(enabled: boolean): void {
    this.reducedMotion = enabled;
    PreferencesService.setBoolean(ShuYoAppStore.keyReducedMotion, enabled);
  }

  setShowerLowBalanceAlertEnabled(enabled: boolean): void {
    this.showerLowBalanceAlertEnabled = enabled;
    PreferencesService.setBoolean(ShuYoAppStore.keyShowerLowBalanceAlert, enabled);
  }

  setUseWebVpn(enabled: boolean): void {
    this.useWebVpn = enabled;
    PreferencesService.setBoolean(ShuYoAppStore.keyUseWebVpn, enabled);
    if (enabled && this.isLoggedIn && !this.isDemoMode) {
      // 开启 WebVPN 后后台预热网关会话，降低首个请求的等待时间
      WebVpnAuthService.ensureSession().catch(() => {});
    }
  }

  setBetaLabEnabled(enabled: boolean): void {
    this.betaLabEnabled = enabled;
    PreferencesService.setBoolean(ShuYoAppStore.keyBetaLabEnabled, enabled);
    if (!enabled) {
      BetaCampusRechargeService.clearSavedLink();
    }
  }

  setCampusSystem(sys: ShuYoCampusSystem): void {
    this.campusSystem = sys;
    this.activeTabIndex = 0;
    PreferencesService.setString(ShuYoAppStore.keyCampusSystem, sys);
  }

  getEffectiveTermStartDate(): string {
    if (this.customTermStartDate.length > 0) {
      return ScheduleService.alignToMonday(this.customTermStartDate);
    }
    return ScheduleService.resolveDefaultCalendarPreset(this.scheduleData.term).startDate;
  }

  getEffectiveTermLabel(): string {
    if (this.customTermStartDate.length > 0) {
      return `自定义起始周（第1周周一 ${this.getEffectiveTermStartDate()}）`;
    }
    const preset = ScheduleService.resolveDefaultCalendarPreset(this.scheduleData.term);
    return `默认校历 · ${preset.label}（${preset.startDate}）`;
  }

  getEffectiveMaxWeek(): number {
    if (this.customTermStartDate.length > 0) {
      return Math.max(this.scheduleData.maxWeek, 18);
    }
    const preset = ScheduleService.resolveDefaultCalendarPreset(this.scheduleData.term);
    return Math.max(this.scheduleData.maxWeek, preset.maxWeek);
  }

  getRawActualWeek(): number {
    const startDate = this.getEffectiveTermStartDate();
    const todayStr = ScheduleService.getTodayDateStr();
    return ScheduleService.computeWeekFromStart(startDate, todayStr);
  }

  computeActualCurrentWeek(): number {
    const raw = this.getRawActualWeek();
    const maxW = this.getEffectiveMaxWeek();
    if (raw < 1) {
      return 1;
    }
    if (raw > maxW) {
      return maxW;
    }
    return raw;
  }

  setCustomTermStartDate(dateStr: string): void {
    const aligned = ScheduleService.alignToMonday(dateStr);
    this.customTermStartDate = aligned;
    PreferencesService.setString(ShuYoAppStore.keyCustomTermStartDate, aligned);
    this.currentWeek = this.computeActualCurrentWeek();
    this.refreshNativeIntegrations();
    this.scheduleRevision++;
  }

  setActualWeekNumber(weekNum: number): void {
    const clamped = Math.max(1, Math.min(20, weekNum));
    const todayStr = ScheduleService.getTodayDateStr();
    const startMonday = ScheduleService.computeStartMondayForActualWeek(clamped, todayStr);
    this.setCustomTermStartDate(startMonday);
  }

  resetTermStartDateToDefault(): void {
    this.customTermStartDate = '';
    this.selectedTermYearCode = '';
    this.selectedTermCode = '';
    this.selectedGraduateTermCode = '';
    PreferencesService.remove(ShuYoAppStore.keyCustomTermStartDate);
    PreferencesService.remove(ShuYoAppStore.keySelectedTermOverride);
    this.currentWeek = this.computeActualCurrentWeek();
    this.refreshNativeIntegrations();
    this.scheduleRevision++;
  }

  /**
   * 切换校历预设并同步对应学期的真实课表（已登录态下自动按学年/学期码重新拉取）。
   */
  async switchToCalendarPreset(preset: ShuYoCalendarPreset): Promise<string> {
    this.selectedTermYearCode = preset.yearCode;
    this.selectedTermCode = preset.termCode;
    this.selectedGraduateTermCode = preset.graduateTermCode;
    const termOverridePayload: Record<string, string> = {
      'yearCode': preset.yearCode,
      'termCode': preset.termCode,
      'graduateTermCode': preset.graduateTermCode
    };
    PreferencesService.setString(ShuYoAppStore.keySelectedTermOverride, JSON.stringify(termOverridePayload));
    this.setCustomTermStartDate(preset.startDate);

    if (this.isDemoMode) {
      const nextTerm: ShuYoScheduleData = {
        term: {
          yearCode: preset.yearCode,
          termCode: preset.termCode,
          academicYearName: preset.academicYearName,
          termName: preset.termName,
          studentName: this.scheduleData.term.studentName,
          studentId: this.scheduleData.term.studentId,
          className: this.scheduleData.term.className
        },
        sessions: this.scheduleData.sessions,
        untimedCourses: this.scheduleData.untimedCourses,
        fetchedAt: new Date().toISOString(),
        maxWeek: Math.max(this.scheduleData.maxWeek, preset.maxWeek)
      };
      this.replacePrimarySchedule(nextTerm);
      return `已切换至 ${preset.label}（演示模式）`;
    }

    if (this.isLoggedIn && this.studentId.length > 0) {
      const syncMsg = await this.syncSchedule();
      if (this.statusBanner.length > 0) {
        return `已应用 ${preset.label} 起始周，但${syncMsg}`;
      }
      if (this.scheduleData.sessions.length === 0) {
        return `已切换至 ${preset.label}（当前暂无排课）`;
      }
      return `已切换至 ${preset.label}：${syncMsg}`;
    }

    return `已应用 ${preset.label} 起始周，登录后可同步该学期课表`;
  }

  /**
   * 恢复默认校历并在已登录态下同步教务系统默认当前学期课表。
   */
  async restoreDefaultCalendarAndSync(): Promise<string> {
    this.resetTermStartDateToDefault();
    if (this.isLoggedIn && !this.isDemoMode && this.studentId.length > 0) {
      const syncMsg = await this.syncSchedule();
      if (this.statusBanner.length > 0) {
        return `已恢复默认校历，但${syncMsg}`;
      }
      return `已恢复默认校历并同步（${this.getEffectiveTermStartDate()} 起）`;
    }
    return `已恢复默认校历（${this.getEffectiveTermStartDate()} 起）`;
  }

  async setReminderEnabled(enabled: boolean, context?: common.UIAbilityContext): Promise<string> {
    const ctx = context ?? NativeSystemService.getContext();
    if (!enabled) {
      this.reminderEnabled = false;
      const msg = await ClassReminderService.disableAll();
      this.reminderStatusText = msg;
      return msg;
    }
    const msg = await ClassReminderService.syncReminders(
      ctx,
      this.scheduleData,
      this.getEffectiveTermStartDate(),
      this.getEffectiveMaxWeek(),
      true,
      true
    );
    this.reminderEnabled = ClassReminderService.isEnabled();
    this.reminderStatusText = msg;
    return msg;
  }

  async setReminderLeadMinutes(mins: number, context?: common.UIAbilityContext): Promise<string> {
    ClassReminderService.setLeadMinutes(mins);
    this.reminderLeadMinutes = ClassReminderService.getLeadMinutes();
    if (!this.reminderEnabled) {
      this.reminderStatusText = `提前 ${this.reminderLeadMinutes} 分钟（未开启）`;
      return this.reminderStatusText;
    }
    const ctx = context ?? NativeSystemService.getContext();
    const msg = await ClassReminderService.syncReminders(
      ctx,
      this.scheduleData,
      this.getEffectiveTermStartDate(),
      this.getEffectiveMaxWeek(),
      false,
      true
    );
    this.reminderStatusText = msg;
    return msg;
  }

  async refreshScheduleWidgets(
    forceReload: boolean = false,
    context?: common.UIAbilityContext
  ): Promise<number> {
    const startDate = this.getEffectiveTermStartDate();
    const maxW = this.getEffectiveMaxWeek();
    const changed = ScheduleWidgetService.persistSnapshot(
      this.scheduleData,
      startDate,
      maxW,
      this.colors,
      this.isDemoMode
    );
    const ctx = context ?? NativeSystemService.getContext();
    if (ctx === undefined || (!changed && !forceReload)) {
      return 0;
    }
    return ScheduleWidgetService.reloadWidgets(ctx);
  }

  async refreshClassReminders(
    forceResync: boolean = false,
    context?: common.UIAbilityContext
  ): Promise<string> {
    if (!this.reminderEnabled) {
      return '课前提醒未开启';
    }
    const ctx = context ?? NativeSystemService.getContext();
    const startDate = this.getEffectiveTermStartDate();
    const maxW = this.getEffectiveMaxWeek();
    const msg = await ClassReminderService.syncReminders(
      ctx,
      this.scheduleData,
      startDate,
      maxW,
      false,
      forceResync
    );
    this.reminderStatusText = msg;
    return msg;
  }

  refreshNativeIntegrations(): void {
    this.refreshScheduleWidgets(false).catch(() => {});
    this.refreshClassReminders(false).catch(() => {});
  }

  setCurrentWeek(week: number): void {
    const maxW = this.getEffectiveMaxWeek();
    if (week >= 1 && week <= maxW) {
      this.currentWeek = week;
    }
  }

  setActiveTabIndex(idx: number): void {
    const tabs = this.supportedTabs;
    if (idx >= 0 && idx < tabs.length) {
      this.activeTabIndex = idx;
    }
  }

  switchToScheduleTab(): void {
    const tabs = this.supportedTabs;
    for (let i = 0; i < tabs.length; i++) {
      if (tabs[i] === ShuYoTabId.SCHEDULE) {
        this.activeTabIndex = i;
        return;
      }
    }
  }

  loadDataForCurrentMode(): void {
    if (this.isDemoMode) {
      this.announcements = AnnouncementService.loadDemoAnnouncements();
      this.announcementsError = '';
      this.progressSummary = AcademicProgressService.loadDemoProgress();
      this.progressError = '';
      this.progressAuthRequired = false;
      this.progressUpdatedAt = '演示数据';
      this.cardInfo = CampusCardService.loadDemoCardInfo();
      this.cardBills = CampusCardService.loadDemoBills();
      this.campusCardUpdatedAt = '演示数据';
      this.campusCardError = '';
      this.campusCardAuthRequired = false;
      this.rateHome = CourseReviewService.buildDemoHome(this.scheduleData);
      this.rateError = '';
      return;
    }
    this.announcements = [];
    this.rateHome = CourseReviewService.emptyHome();
    this.cardInfo = CampusCardService.emptyCardInfo(this.studentId);
    this.cardBills = [];
    this.campusCardUpdatedAt = '';
    this.progressSummary = AcademicProgressService.emptyProgress(this.studentId);
    this.progressUpdatedAt = '';
  }

  async refreshSecondaryLiveData(): Promise<void> {
    if (this.isDemoMode) {
      return;
    }
    await Promise.all([
      this.syncCampusCard(),
      this.syncAnnouncements(),
      this.syncRateHome(),
      this.campusSystem === ShuYoCampusSystem.UNDERGRADUATE
        ? this.syncAcademicProgress()
        : Promise.resolve('')
    ]);
  }

  async syncAnnouncements(): Promise<string> {
    if (this.isDemoMode) {
      this.announcements = AnnouncementService.loadDemoAnnouncements();
      this.announcementsError = '';
      this.announcementsRevision++;
      return '演示公告已刷新';
    }
    if (this.isSyncingAnnouncements) {
      return '正在加载公告...';
    }
    this.isSyncingAnnouncements = true;
    this.announcementsError = '';
    try {
      const liveAnnouncements = await AnnouncementService.fetchLiveAnnouncements('全部', this.useWebVpn);
      this.announcements = liveAnnouncements;
      this.announcementsError = '';
      this.announcementsRevision++;
      return `已同步 ${liveAnnouncements.length} 条通知公告`;
    } catch (err) {
      const e = err as Error;
      const msg = e.message.length > 0 ? e.message : '无法加载通知公告';
      this.announcementsError = msg;
      return msg;
    } finally {
      this.isSyncingAnnouncements = false;
    }
  }

  async syncAcademicProgress(): Promise<string> {
    if (this.isDemoMode) {
      this.progressSummary = AcademicProgressService.loadDemoProgress();
      this.progressError = '';
      this.progressAuthRequired = false;
      this.progressUpdatedAt = '演示数据';
      this.progressRevision++;
      return '演示学业数据已刷新';
    }
    if (this.isSyncingProgress) {
      return '正在同步学业修读数据...';
    }
    if (!this.isLoggedIn || this.studentId.length === 0) {
      this.progressAuthRequired = true;
      this.progressError = '请先登录上海大学统一身份认证账号';
      return this.progressError;
    }
    if (this.campusSystem !== ShuYoCampusSystem.UNDERGRADUATE) {
      this.progressError = '研究生系统暂不支持培养方案修读明细查询';
      return this.progressError;
    }
    this.isSyncingProgress = true;
    this.progressError = '';
    this.progressAuthRequired = false;
    try {
      const liveProgress = await AcademicProgressService.fetchLiveProgress(this.studentId, this.useWebVpn);
      this.progressSummary = liveProgress;
      this.progressError = '';
      this.progressAuthRequired = false;
      const now = new Date();
      const hh = now.getHours() < 10 ? `0${now.getHours()}` : `${now.getHours()}`;
      const mm = now.getMinutes() < 10 ? `0${now.getMinutes()}` : `${now.getMinutes()}`;
      this.progressUpdatedAt = `${hh}:${mm}`;
      this.persistProgressCache();
      this.progressRevision++;
      return `学业同步成功，GPA ${liveProgress.gpa}`;
    } catch (err) {
      const e = err as Error;
      const rawMsg = e.message.length > 0 ? e.message : '学业修读同步失败，请稍后重试';
      this.progressAuthRequired = AcademicProgressService.isAuthRequiredError(rawMsg);
      const cleanMsg = AcademicProgressService.stripErrorPrefix(rawMsg);
      this.progressError = cleanMsg;
      return cleanMsg;
    } finally {
      this.isSyncingProgress = false;
    }
  }

  async syncRateHome(): Promise<string> {
    if (this.isDemoMode) {
      this.rateHome = CourseReviewService.buildDemoHome(this.scheduleData);
      this.rateError = '';
      this.rateRevision++;
      return '演示评课数据已刷新';
    }
    if (this.isSyncingRate) {
      return '正在加载课程评价...';
    }
    this.isSyncingRate = true;
    this.rateError = '';
    try {
      const liveRate = await CourseReviewService.fetchLiveHome();
      this.rateHome = liveRate;
      this.rateError = '';
      this.rateRevision++;
      return `已加载 ${liveRate.recent.length} 条近期评价`;
    } catch (err) {
      const e = err as Error;
      const msg = e.message.length > 0 ? e.message : '课程评价加载失败，请稍后重试';
      this.rateError = msg;
      return msg;
    } finally {
      this.isSyncingRate = false;
    }
  }

  async syncCampusCardIfNeeded(rangeDays?: number): Promise<string> {
    await this.waitForColdStartHydration();
    if (rangeDays !== undefined && rangeDays > 0) {
      this.campusCardRangeDays = rangeDays;
      this.cardRevision++;
    }
    if (this.isDemoMode) {
      return '演示校园卡已加载';
    }
    if (!this.isLoggedIn || this.studentId.length === 0) {
      return '请先登录上海大学统一身份认证账号';
    }
    const reqStartDay = CampusCardService.computeRangeStartDay(this.campusCardRangeDays);
    const isCovered = this.campusCardCoveredStartDay.length >= 10 &&
      this.campusCardCoveredStartDay <= reqStartDay;
    const isFresh = this.campusCardCachedAtMs > 0 &&
      Date.now() - this.campusCardCachedAtMs < ShuYoAppStore.campusCardSoftTtlMs;
    if (this.cardInfo.isLoaded && isCovered && isFresh) {
      return '校园卡缓存有效';
    }
    return this.syncCampusCard(this.campusCardRangeDays, false);
  }

  async syncCampusCard(rangeDays?: number, forceFull: boolean = false): Promise<string> {
    await this.waitForColdStartHydration();
    if (rangeDays !== undefined && rangeDays > 0) {
      this.campusCardRangeDays = rangeDays;
      this.cardRevision++;
    }
    if (this.isDemoMode) {
      this.cardInfo = CampusCardService.loadDemoCardInfo();
      this.cardBills = CampusCardService.loadDemoBills();
      this.campusCardError = '';
      this.campusCardAuthRequired = false;
      this.campusCardUpdatedAt = '演示数据';
      this.campusCardCachedAtMs = Date.now();
      this.cardRevision++;
      return '演示校园卡已刷新';
    }
    if (this.isSyncingCampusCard) {
      return '正在同步校园卡...';
    }
    if (!this.isLoggedIn || this.studentId.length === 0) {
      this.campusCardAuthRequired = true;
      this.campusCardError = '请先登录上海大学统一身份认证账号';
      return this.campusCardError;
    }

    const epoch = this.storeSessionEpoch;
    const targetStudentId = this.studentId;
    this.isSyncingCampusCard = true;
    this.campusCardError = '';
    this.campusCardAuthRequired = false;
    try {
      const res = await CampusCardService.fetchLiveCardAndBillsIncremental(
        targetStudentId,
        this.campusCardRangeDays,
        this.cardBills,
        this.campusCardCoveredStartDay,
        this.useWebVpn,
        forceFull
      );
      if (this.storeSessionEpoch !== epoch || this.isDemoMode || this.studentId !== targetStudentId) {
        return '校园卡同步已取消';
      }
      this.cardInfo = res.cardInfo;
      this.cardBills = res.bills;
      this.campusCardCoveredStartDay = res.coveredStartDay;
      this.campusCardError = '';
      this.campusCardAuthRequired = false;
      const now = new Date();
      const hh = now.getHours() < 10 ? `0${now.getHours()}` : `${now.getHours()}`;
      const mm = now.getMinutes() < 10 ? `0${now.getMinutes()}` : `${now.getMinutes()}`;
      this.campusCardUpdatedAt = `${hh}:${mm}`;
      this.campusCardCachedAtMs = now.getTime();
      this.persistCampusCardCache();
      this.cardRevision++;
      return res.isIncremental
        ? `校园卡已增量更新（${res.fetchedDaysCount}天），余额 ¥${res.cardInfo.balance.toFixed(2)}`
        : `校园卡同步成功，余额 ¥${res.cardInfo.balance.toFixed(2)}`;
    } catch (err) {
      if (this.storeSessionEpoch !== epoch || this.isDemoMode || this.studentId !== targetStudentId) {
        return '校园卡同步已取消';
      }
      const e = err as Error;
      const rawMsg = e.message.length > 0 ? e.message : '校园卡查询失败，请稍后重试';
      this.campusCardAuthRequired = CampusCardService.isAuthRequiredError(rawMsg);
      const cleanMsg = CampusCardService.stripErrorPrefix(rawMsg);
      this.campusCardError = cleanMsg;
      return cleanMsg;
    } finally {
      if (this.storeSessionEpoch === epoch) {
        this.isSyncingCampusCard = false;
      }
    }
  }

  async syncSchedule(): Promise<string> {
    if (this.isDemoMode) {
      const demo = ScheduleService.loadDemoSchedule();
      this.replacePrimarySchedule(demo);
      this.statusBanner = '';
      return '演示课表已刷新';
    }
    this.isSyncingSchedule = true;
    this.statusBanner = '';
    try {
      const live = this.campusSystem === ShuYoCampusSystem.GRADUATE
        ? await ScheduleService.fetchGraduateLiveSchedule(
            this.studentId,
            this.useWebVpn,
            this.selectedGraduateTermCode
          )
        : await ScheduleService.fetchLiveSchedule(
            this.useWebVpn,
            this.selectedTermYearCode,
            this.selectedTermCode
          );
      this.replacePrimarySchedule(live);
      this.statusBanner = '';
      return `已同步 ${live.sessions.length} 节课程安排`;
    } catch (err) {
      const e = err as Error;
      const msg = e.message.length > 0 ? e.message : '课表同步失败';
      this.statusBanner = msg;
      return `课表同步失败：${msg}`;
    } finally {
      this.isSyncingSchedule = false;
    }
  }

  replacePrimarySchedule(nextSchedule: ShuYoScheduleData): void {
    this.isHydratingSchedule = false;
    this.scheduleData = nextSchedule;
    if (nextSchedule.term.studentName.length > 0 &&
      (this.isDemoMode || nextSchedule.term.studentId !== 'DEMO0001')) {
      this.studentName = nextSchedule.term.studentName;
    }
    const nowIso = new Date().toISOString();
    const updatedCols: ShuYoScheduleCollection[] = [];
    let found = false;
    for (let i = 0; i < this.scheduleCollections.length; i++) {
      const col = this.scheduleCollections[i];
      if (col.id === this.activeCollectionId) {
        updatedCols.push({
          id: col.id,
          title: `${nextSchedule.term.academicYearName} ${nextSchedule.term.termName}`.trim(),
          schedule: nextSchedule,
          isPrimary: col.isPrimary,
          updatedAt: nowIso
        });
        found = true;
      } else {
        updatedCols.push(col);
      }
    }
    if (!found) {
      updatedCols.push({
        id: 'col-primary',
        title: `${nextSchedule.term.academicYearName} ${nextSchedule.term.termName}`.trim(),
        schedule: nextSchedule,
        isPrimary: true,
        updatedAt: nowIso
      });
      this.activeCollectionId = 'col-primary';
    }
    this.scheduleCollections = updatedCols;
    this.persistCollections();
    if (this.isDemoMode) {
      this.rateHome = CourseReviewService.buildDemoHome(this.scheduleData);
      this.rateRevision++;
    }
    this.refreshNativeIntegrations();
    this.scheduleRevision++;
  }

  upsertCourseSession(session: ShuYoCourseSession): void {
    const nextSessions: ShuYoCourseSession[] = [];
    let replaced = false;
    for (let i = 0; i < this.scheduleData.sessions.length; i++) {
      const s = this.scheduleData.sessions[i];
      if (s.id === session.id) {
        nextSessions.push(session);
        replaced = true;
      } else {
        nextSessions.push(s);
      }
    }
    if (!replaced) {
      nextSessions.push(session);
    }
    const nextData: ShuYoScheduleData = {
      term: this.scheduleData.term,
      sessions: nextSessions,
      untimedCourses: this.scheduleData.untimedCourses,
      fetchedAt: new Date().toISOString(),
      maxWeek: this.scheduleData.maxWeek
    };
    this.replacePrimarySchedule(nextData);
  }

  deleteCourseSession(sessionId: string): void {
    const nextSessions: ShuYoCourseSession[] = [];
    for (let i = 0; i < this.scheduleData.sessions.length; i++) {
      if (this.scheduleData.sessions[i].id !== sessionId) {
        nextSessions.push(this.scheduleData.sessions[i]);
      }
    }
    const nextData: ShuYoScheduleData = {
      term: this.scheduleData.term,
      sessions: nextSessions,
      untimedCourses: this.scheduleData.untimedCourses,
      fetchedAt: new Date().toISOString(),
      maxWeek: this.scheduleData.maxWeek
    };
    this.replacePrimarySchedule(nextData);
  }

  switchCollection(collectionId: string): void {
    for (let i = 0; i < this.scheduleCollections.length; i++) {
      if (this.scheduleCollections[i].id === collectionId) {
        this.activeCollectionId = collectionId;
        this.scheduleData = this.scheduleCollections[i].schedule;
        this.currentWeek = this.computeActualCurrentWeek();
        this.refreshNativeIntegrations();
        this.scheduleRevision++;
        return;
      }
    }
  }

  addImportedCollection(title: string, schedule: ShuYoScheduleData): void {
    const id = `col-${Date.now()}`;
    const next: ShuYoScheduleCollection[] = [...this.scheduleCollections];
    next.push({
      id: id,
      title: title,
      schedule: schedule,
      isPrimary: false,
      updatedAt: new Date().toISOString()
    });
    this.scheduleCollections = next;
    this.activeCollectionId = id;
    this.scheduleData = schedule;
    this.persistCollections();
    this.refreshNativeIntegrations();
    this.scheduleRevision++;
  }

  deleteCollection(collectionId: string): void {
    if (this.scheduleCollections.length <= 1) {
      return;
    }
    const next: ShuYoScheduleCollection[] = [];
    for (let i = 0; i < this.scheduleCollections.length; i++) {
      if (this.scheduleCollections[i].id !== collectionId) {
        next.push(this.scheduleCollections[i]);
      }
    }
    this.scheduleCollections = next;
    if (this.activeCollectionId === collectionId && next.length > 0) {
      this.activeCollectionId = next[0].id;
      this.scheduleData = next[0].schedule;
    }
    this.persistCollections();
    this.refreshNativeIntegrations();
    this.scheduleRevision++;
  }

  updateHomeLayout(items: ShuYoHomeLayoutItem[]): void {
    this.homeLayout = [...items];
    PreferencesService.setString(ShuYoAppStore.keyHomeLayout, JSON.stringify(items));
    this.homeLayoutRevision++;
  }

  resetHomeLayout(): void {
    this.homeLayout = ShuYoAppStore.defaultHomeLayout();
    PreferencesService.setString(ShuYoAppStore.keyHomeLayout, JSON.stringify(this.homeLayout));
    this.homeLayoutRevision++;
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

  addLibraryBooking(rec: ShuYoLibraryBookingRecord): void {
    const targetKey = ShuYoAppStore.bookingDedupeKey(rec.id);
    const next: ShuYoLibraryBookingRecord[] = [rec];
    for (let i = 0; i < this.libraryBookings.length; i++) {
      const existing = this.libraryBookings[i];
      if (ShuYoAppStore.bookingDedupeKey(existing.id) !== targetKey) {
        next.push(existing);
      }
    }
    this.libraryBookings = next;
    SecureStorageService.setLargeStringAsync(ShuYoAppStore.keyBookings, JSON.stringify(next)).catch(() => {});
    this.bookingsRevision++;
  }

  cancelLibraryBooking(bookingId: string): void {
    const targetKey = ShuYoAppStore.bookingDedupeKey(bookingId);
    const next: ShuYoLibraryBookingRecord[] = [];
    for (let i = 0; i < this.libraryBookings.length; i++) {
      const b = this.libraryBookings[i];
      if (ShuYoAppStore.bookingDedupeKey(b.id) === targetKey) {
        next.push({
          id: b.id,
          venueId: b.venueId,
          venueName: b.venueName,
          areaId: b.areaId,
          areaName: b.areaName,
          seatId: b.seatId,
          seatLabel: b.seatLabel,
          day: b.day,
          beginTime: b.beginTime,
          endTime: b.endTime,
          status: 'CANCEL',
          statusLabel: '已取消',
          canCancel: false,
          canFinish: false
        });
      } else {
        next.push(b);
      }
    }
    this.libraryBookings = next;
    SecureStorageService.setLargeStringAsync(ShuYoAppStore.keyBookings, JSON.stringify(next)).catch(() => {});
    this.bookingsRevision++;
  }

  finishLibraryBooking(bookingId: string): void {
    const targetKey = ShuYoAppStore.bookingDedupeKey(bookingId);
    const next: ShuYoLibraryBookingRecord[] = [];
    for (let i = 0; i < this.libraryBookings.length; i++) {
      const b = this.libraryBookings[i];
      if (ShuYoAppStore.bookingDedupeKey(b.id) === targetKey) {
        next.push({
          id: b.id,
          venueId: b.venueId,
          venueName: b.venueName,
          areaId: b.areaId,
          areaName: b.areaName,
          seatId: b.seatId,
          seatLabel: b.seatLabel,
          day: b.day,
          beginTime: b.beginTime,
          endTime: b.endTime,
          status: 'FINISHED',
          statusLabel: '已退座',
          canCancel: false,
          canFinish: false
        });
      } else {
        next.push(b);
      }
    }
    this.libraryBookings = next;
    SecureStorageService.setLargeStringAsync(ShuYoAppStore.keyBookings, JSON.stringify(next)).catch(() => {});
    this.bookingsRevision++;
  }

  /**
   * 合并远端拉取的预约记录与本地记录（以远端同 ID 记录为准），对本次已成功同步的场馆执行跨端状态对账，
   * 并统一清洗时间戳与过期状态后排序。返回合并后预约列表状态是否发生变化。
   */
  mergeRemoteLibraryBookings(
    remoteRecords: ShuYoLibraryBookingRecord[],
    syncedVenueIds?: string[],
    nowMs: number = Date.now()
  ): boolean {
    const prevSnapshot = this.libraryBookings
      .map((b: ShuYoLibraryBookingRecord): string =>
        `${b.id}|${b.status}|${b.statusLabel ?? ''}|${b.beginTime}|${b.endTime}|${b.canCancel === true ? 1 : 0}|${b.canFinish === true ? 1 : 0}`)
      .join('\n');
    const syncedSet = new Set<string>(syncedVenueIds ?? []);
    const merged: ShuYoLibraryBookingRecord[] = [];
    const seen = new Set<string>();
    for (let i = 0; i < remoteRecords.length; i++) {
      const r = LibraryBookingService.normalizeBookingRecord(remoteRecords[i], nowMs);
      const key = ShuYoAppStore.bookingDedupeKey(r.id);
      if (!seen.has(key)) {
        seen.add(key);
        merged.push(r);
      }
    }
    for (let i = 0; i < this.libraryBookings.length; i++) {
      const local = LibraryBookingService.normalizeBookingRecord(this.libraryBookings[i], nowMs);
      const key = ShuYoAppStore.bookingDedupeKey(local.id);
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
    merged.sort((a: ShuYoLibraryBookingRecord, b: ShuYoLibraryBookingRecord): number => {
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
    const nextSnapshot = merged
      .map((b: ShuYoLibraryBookingRecord): string =>
        `${b.id}|${b.status}|${b.statusLabel ?? ''}|${b.beginTime}|${b.endTime}|${b.canCancel === true ? 1 : 0}|${b.canFinish === true ? 1 : 0}`)
      .join('\n');
    this.libraryBookings = merged;
    SecureStorageService.setLargeStringAsync(ShuYoAppStore.keyBookings, JSON.stringify(merged)).catch(() => {});
    this.bookingsRevision++;
    return nextSnapshot !== prevSnapshot;
  }

  sessionsForToday(): ShuYoCourseSession[] {
    const rawWeek = this.getRawActualWeek();
    const maxW = this.getEffectiveMaxWeek();
    if (!this.isDemoMode && (rawWeek < 1 || rawWeek > maxW)) {
      return [];
    }
    const targetWeek = rawWeek >= 1 && rawWeek <= maxW ? rawWeek : this.currentWeek;
    const jsDay = new Date().getDay(); // 0=Sun, 1=Mon..6=Sat
    const weekday = jsDay === 0 ? 7 : jsDay;
    const out: ShuYoCourseSession[] = [];
    for (let i = 0; i < this.scheduleData.sessions.length; i++) {
      const s = this.scheduleData.sessions[i];
      if (s.weekday === weekday && (s.weeks.length === 0 || s.weeks.includes(targetWeek))) {
        out.push(s);
      }
    }
    out.sort((a: ShuYoCourseSession, b: ShuYoCourseSession): number => a.startSection - b.startSection);
    return out;
  }

  private parseAndApplyCollections(raw: string): boolean {
    if (raw.length > 0) {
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
          if (!this.isDemoMode &&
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
      if (loaded.length > 0) {
        this.scheduleCollections = loaded;
        this.activeCollectionId = loaded[0].id;
        this.scheduleData = loaded[0].schedule;
        return true;
      }
    }
    return false;
  }

  private async loadCollectionsAsync(epoch: number): Promise<void> {
    try {
      const raw = await SecureStorageService.getLargeStringAsync(ShuYoAppStore.keyCollections, '');
      if (this.storeSessionEpoch !== epoch || this.isDemoMode) {
        return;
      }
      if (this.scheduleCollections.length > 0) {
        return;
      }
      this.parseAndApplyCollections(raw);
    } catch (_err) {
      // 忽略本地加密课表读取异常，确保加载态可正常结束
    }
  }

  private loadCollections(): void {
    if (this.isDemoMode) {
      const demo = ScheduleService.loadDemoSchedule();
      this.scheduleCollections = ScheduleService.createDefaultCollections(demo);
      this.activeCollectionId = this.scheduleCollections[0].id;
      this.scheduleData = demo;
      return;
    }
    this.scheduleCollections = [];
    this.activeCollectionId = 'col-primary';
    this.scheduleData = ScheduleService.emptySchedule(this.studentId);
  }

  private async loadCampusCardCacheAsync(epoch: number): Promise<void> {
    if (this.isDemoMode || !this.isLoggedIn || this.studentId.length === 0) {
      return;
    }
    const targetStudentId = this.studentId;
    try {
      const raw = await SecureStorageService.getLargeStringAsync(ShuYoAppStore.keyCampusCardCache, '');
      if (this.storeSessionEpoch !== epoch || this.isDemoMode || this.studentId !== targetStudentId) {
        return;
      }
      if (this.cardInfo.isLoaded) {
        return;
      }
      this.parseAndApplyCampusCardCache(raw);
    } catch (_err) {
      // 忽略本地一卡通缓存读取异常，确保加载态可正常结束
    }
  }

  private parseAndApplyCampusCardCache(raw: string): void {
    if (raw.length === 0) {
      this.cardInfo = CampusCardService.emptyCardInfo(this.studentId);
      this.cardBills = [];
      this.campusCardUpdatedAt = '';
      return;
    }
    const obj = JsonHelpers.parseObject(raw);
    if (obj === undefined) {
      this.cardInfo = CampusCardService.emptyCardInfo(this.studentId);
      this.cardBills = [];
      this.campusCardUpdatedAt = '';
      return;
    }
    const savedId = JsonHelpers.str(obj, 'studentId').trim();
    if (savedId !== this.studentId || savedId === 'DEMO0001') {
      this.cardInfo = CampusCardService.emptyCardInfo(this.studentId);
      this.cardBills = [];
      this.campusCardUpdatedAt = '';
      return;
    }
    const cObj = JsonHelpers.asObject(obj['cardInfo']);
    const balance = JsonHelpers.num(cObj, 'balance', Number.NaN);
    const cardStu = JsonHelpers.str(cObj, 'studentId').trim();
    if (cObj === undefined || cardStu !== this.studentId || !Number.isFinite(balance)) {
      this.cardInfo = CampusCardService.emptyCardInfo(this.studentId);
      this.cardBills = [];
      this.campusCardUpdatedAt = '';
      return;
    }
    this.cardInfo = {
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
    this.cardBills = parsedBills;
    this.campusCardUpdatedAt = JsonHelpers.str(obj, 'updatedAt', '');
    this.campusCardCachedAtMs = JsonHelpers.num(obj, 'cachedAtMs', 0);
    this.campusCardCoveredStartDay = JsonHelpers.str(obj, 'coveredStartDay', '').trim();
    const savedRange = JsonHelpers.num(obj, 'rangeDays', 90);
    if (savedRange > 0) {
      this.campusCardRangeDays = savedRange;
    }
  }

  private persistCampusCardCache(): void {
    if (this.isDemoMode || !this.cardInfo.isLoaded || this.studentId.length === 0) {
      return;
    }
    const payload: ShuYoCardCachePayload = {
      studentId: this.studentId,
      cardInfo: this.cardInfo,
      bills: this.cardBills,
      updatedAt: this.campusCardUpdatedAt,
      rangeDays: this.campusCardRangeDays,
      cachedAtMs: this.campusCardCachedAtMs,
      coveredStartDay: this.campusCardCoveredStartDay
    };
    SecureStorageService.setLargeStringAsync(ShuYoAppStore.keyCampusCardCache, JSON.stringify(payload)).catch(() => {});
  }

  private parseAndApplyProgressCache(raw: string): void {
    if (raw.length === 0) {
      this.progressSummary = AcademicProgressService.emptyProgress(this.studentId);
      this.progressUpdatedAt = '';
      return;
    }
    const obj = JsonHelpers.parseObject(raw);
    if (obj === undefined) {
      this.progressSummary = AcademicProgressService.emptyProgress(this.studentId);
      this.progressUpdatedAt = '';
      return;
    }
    const savedStu = JsonHelpers.str(obj, 'studentId', '').trim();
    if (savedStu !== this.studentId || savedStu === 'DEMO0001') {
      this.progressSummary = AcademicProgressService.emptyProgress(this.studentId);
      this.progressUpdatedAt = '';
      return;
    }
    const sumObj = JsonHelpers.asObject(obj['summary']);
    if (sumObj === undefined || !JsonHelpers.bool(sumObj, 'isLoaded', false)) {
      this.progressSummary = AcademicProgressService.emptyProgress(this.studentId);
      this.progressUpdatedAt = '';
      return;
    }
    const rObj = JsonHelpers.asObject(sumObj['ranking']);
    const rawNodes = JsonHelpers.asArray(sumObj['nodes']);
    const parsedNodes: ShuYoProgressNode[] = [];
    for (let i = 0; i < rawNodes.length; i++) {
      const nObj = JsonHelpers.asObject(rawNodes[i]);
      if (nObj === undefined) {
        continue;
      }
      const rawCourses = JsonHelpers.asArray(nObj['courses']);
      const parsedCourses: ShuYoProgressCourse[] = [];
      for (let j = 0; j < rawCourses.length; j++) {
        const cObj = JsonHelpers.asObject(rawCourses[j]);
        if (cObj === undefined) {
          continue;
        }
        parsedCourses.push({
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
      parsedNodes.push({
        id: JsonHelpers.str(nObj, 'id', `node-${i}`),
        parentId: JsonHelpers.str(nObj, 'parentId', ''),
        name: JsonHelpers.str(nObj, 'name', ''),
        requiredCredits: JsonHelpers.num(nObj, 'requiredCredits', 0),
        earnedCredits: JsonHelpers.num(nObj, 'earnedCredits', 0),
        passed: JsonHelpers.bool(nObj, 'passed', false),
        courseKind: JsonHelpers.str(nObj, 'courseKind', '1'),
        isLeaf: JsonHelpers.bool(nObj, 'isLeaf', true),
        courses: parsedCourses
      });
    }
    this.progressSummary = {
      studentId: JsonHelpers.str(sumObj, 'studentId', this.studentId),
      gpa: JsonHelpers.str(sumObj, 'gpa', '--'),
      plannedCourses: JsonHelpers.num(sumObj, 'plannedCourses', 0),
      passedCourses: JsonHelpers.num(sumObj, 'passedCourses', 0),
      ongoingCourses: JsonHelpers.num(sumObj, 'ongoingCourses', 0),
      notTakenCourses: JsonHelpers.num(sumObj, 'notTakenCourses', 0),
      nodes: parsedNodes,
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
    this.progressUpdatedAt = JsonHelpers.str(obj, 'updatedAt', '');
  }

  private persistProgressCache(): void {
    if (this.isDemoMode || !this.progressSummary.isLoaded || this.studentId.length === 0) {
      return;
    }
    const payload: ShuYoProgressCachePayload = {
      studentId: this.studentId,
      summary: this.progressSummary,
      updatedAt: this.progressUpdatedAt
    };
    SecureStorageService.setLargeStringAsync(ShuYoAppStore.keyProgressCache, JSON.stringify(payload)).catch(() => {});
  }

  private persistCollections(): void {
    SecureStorageService.setLargeStringAsync(ShuYoAppStore.keyCollections, JSON.stringify(this.scheduleCollections)).catch(() => {});
  }

  private parseAndApplyBookings(raw: string): void {
    if (raw.length === 0) {
      this.libraryBookings = [];
      return;
    }
    const arr = JsonHelpers.parseArray(raw);
    const out: ShuYoLibraryBookingRecord[] = [];
    const nowMs = Date.now();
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
      out.push(LibraryBookingService.normalizeBookingRecord(parsed, nowMs));
    }
    out.sort((a: ShuYoLibraryBookingRecord, b: ShuYoLibraryBookingRecord): number => {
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
    this.libraryBookings = out;
  }

  private loadHomeLayout(): void {
    const raw = PreferencesService.getString(ShuYoAppStore.keyHomeLayout, '');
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
        this.homeLayout = out;
        return;
      }
    }
    this.homeLayout = ShuYoAppStore.defaultHomeLayout();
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
