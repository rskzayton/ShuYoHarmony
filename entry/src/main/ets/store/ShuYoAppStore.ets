import { AppStorageV2 } from '@kit.ArkUI';
import { common, ConfigurationConstant } from '@kit.AbilityKit';
import { fileIo, fileUri } from '@kit.CoreFileKit';
import { PerfTrace } from '../core/PerfTrace';
import { ShuYoPrivacyPolicy } from '../core/ShuYoPrivacyPolicy';
import { ShuYoColorPalette, ShuYoThemeSpec, ShuYoThemes } from '../core/ShuYoTheme';
import {
  ShuYoAnnouncementItem,
  ShuYoCampusCardBill,
  ShuYoCampusCardInfo,
  ShuYoCampusSystem,
  ShuYoCourseSession,
  ShuYoHomeLayoutItem,
  ShuYoLibraryBookingRecord,
  ShuYoProgressSummary,
  ShuYoRateHomeData,
  ShuYoScheduleCollection,
  ShuYoScheduleData,
  ShuYoTabId
} from '../models/ShuYoModels';
import { AcademicProgressService } from '../services/AcademicProgressService';
import { AnnouncementService } from '../services/AnnouncementService';
import lazy { AuthService } from '../services/AuthService';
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
import {
  ShuYoCardCachePayload,
  ShuYoProgressCachePayload,
  ShuYoStoreCacheCodec
} from './ShuYoStoreCacheCodec';

@ObservedV2
export class ShuYoAppStore {
  private static readonly keyInitialized: string = 'shuyo_onboarding_done';
  private static readonly keyPrivacyAcceptedVersion: string = 'shuyo_privacy_accepted_version_v1';
  private static readonly keyDemoMode: string = 'shuyo_demo_mode';
  private static readonly keyStudentId: string = 'shuyo_student_id';
  private static readonly keyCampusSystem: string = 'shuyo_campus_system';
  private static readonly keyThemeId: string = 'shuyo_theme_id';
  private static readonly keyFollowSystem: string = 'shuyo_follow_system';
  private static readonly keyReducedMotion: string = 'shuyo_reduced_motion';
  private static readonly keyShowerLowBalanceAlert: string = 'shuyo_shower_low_balance_alert';
  private static readonly keySeenThemeNoticeV092: string = 'shuyo_seen_theme_notice_v092';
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
  private static readonly campusCardSoftTtlMs: number = 180000;

  @Trace isInitialized: boolean = false;
  @Trace hasCompletedOnboarding: boolean = false;
  @Trace privacyPolicyAccepted: boolean = false;
  @Trace privacyAcceptedVersion: string = '';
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
  @Trace hasSeenV092ThemeNotice: boolean = false;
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
    const initTrace = PerfTrace.startSync('ShuYo_Store_InitIfNeeded');
    try {
      this.themeId = PreferencesService.getString(ShuYoAppStore.keyThemeId, ShuYoThemes.defaultId);
      this.followSystemTheme = PreferencesService.getBoolean(ShuYoAppStore.keyFollowSystem, false);
      this.reducedMotion = PreferencesService.getBoolean(ShuYoAppStore.keyReducedMotion, false);
      this.showerLowBalanceAlertEnabled = PreferencesService.getBoolean(ShuYoAppStore.keyShowerLowBalanceAlert, true);
      this.hasSeenV092ThemeNotice = PreferencesService.getBoolean(ShuYoAppStore.keySeenThemeNoticeV092, false);
      this.useWebVpn = PreferencesService.getBoolean(ShuYoAppStore.keyUseWebVpn, false);
      const sysRaw = PreferencesService.getString(ShuYoAppStore.keyCampusSystem, ShuYoCampusSystem.UNDERGRADUATE);
      this.campusSystem = sysRaw === ShuYoCampusSystem.GRADUATE
        ? ShuYoCampusSystem.GRADUATE
        : ShuYoCampusSystem.UNDERGRADUATE;

      this.hasCompletedOnboarding = PreferencesService.getBoolean(ShuYoAppStore.keyInitialized, false);
      const savedPrivacyVer = PreferencesService.getString(ShuYoAppStore.keyPrivacyAcceptedVersion, '').trim();
      if (ShuYoPrivacyPolicy.isAcceptedVersionValid(savedPrivacyVer)) {
        this.privacyAcceptedVersion = savedPrivacyVer;
        this.privacyPolicyAccepted = true;
      } else {
        this.privacyAcceptedVersion = savedPrivacyVer;
        this.privacyPolicyAccepted = false;
      }
      this.isDemoMode = PreferencesService.getBoolean(ShuYoAppStore.keyDemoMode, false);
      this.studentId = PreferencesService.getString(ShuYoAppStore.keyStudentId, '');
      this.customTermStartDate = PreferencesService.getString(ShuYoAppStore.keyCustomTermStartDate, '');
    } catch (_err) {
      this.themeId = ShuYoThemes.defaultId;
      this.campusSystem = ShuYoCampusSystem.UNDERGRADUATE;
      this.hasCompletedOnboarding = false;
      this.privacyAcceptedVersion = '';
      this.privacyPolicyAccepted = false;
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
      PerfTrace.finishSync(initTrace);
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
    PerfTrace.finishSync(initTrace);
  }

  private async hydrateColdStartRealDataAsync(epoch: number): Promise<void> {
    const hydrateTraceId = PerfTrace.startAsync('ShuYo_ColdStart_Hydrate', 'Startup');
    try {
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
    } finally {
      PerfTrace.finishAsync('ShuYo_ColdStart_Hydrate', hydrateTraceId);
    }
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

  acceptPrivacyPolicy(): void {
    this.privacyAcceptedVersion = ShuYoPrivacyPolicy.policyVersion;
    this.privacyPolicyAccepted = true;
    PreferencesService.setString(ShuYoAppStore.keyPrivacyAcceptedVersion, ShuYoPrivacyPolicy.policyVersion);
  }

  revokePrivacyConsent(): void {
    this.privacyAcceptedVersion = '';
    this.privacyPolicyAccepted = false;
    PreferencesService.remove(ShuYoAppStore.keyPrivacyAcceptedVersion);
    this.logout();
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

  markV092ThemeNoticeSeen(): void {
    this.hasSeenV092ThemeNotice = true;
    PreferencesService.setBoolean(ShuYoAppStore.keySeenThemeNoticeV092, true);
  }

  setUseWebVpn(enabled: boolean): void {
    this.useWebVpn = enabled;
    PreferencesService.setBoolean(ShuYoAppStore.keyUseWebVpn, enabled);
    if (enabled && this.isLoggedIn && !this.isDemoMode) {
      // 开启 WebVPN 后后台预热网关会话，降低首个请求的等待时间
      WebVpnAuthService.ensureSession().catch(() => {});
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
    return ShuYoStoreCacheCodec.bookingDedupeKey(id);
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
    const result = ShuYoStoreCacheCodec.reconcileRemoteBookings(
      this.libraryBookings,
      remoteRecords,
      syncedVenueIds,
      nowMs
    );
    this.libraryBookings = result.records;
    SecureStorageService.setLargeStringAsync(ShuYoAppStore.keyBookings, JSON.stringify(result.records)).catch(() => {});
    this.bookingsRevision++;
    return result.changed;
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
    const loaded = ShuYoStoreCacheCodec.parseCollections(raw, this.isDemoMode);
    if (loaded.length > 0) {
      this.scheduleCollections = loaded;
      this.activeCollectionId = loaded[0].id;
      this.scheduleData = loaded[0].schedule;
      return true;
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
    const parsed = ShuYoStoreCacheCodec.parseCampusCardCache(raw, this.studentId);
    if (parsed === undefined) {
      this.cardInfo = CampusCardService.emptyCardInfo(this.studentId);
      this.cardBills = [];
      this.campusCardUpdatedAt = '';
      return;
    }
    this.cardInfo = parsed.cardInfo;
    this.cardBills = parsed.bills;
    this.campusCardUpdatedAt = parsed.updatedAt;
    this.campusCardCachedAtMs = parsed.cachedAtMs;
    this.campusCardCoveredStartDay = parsed.coveredStartDay;
    if (parsed.rangeDays > 0) {
      this.campusCardRangeDays = parsed.rangeDays;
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
    SecureStorageService.setLargeStringAsync(
      ShuYoAppStore.keyCampusCardCache,
      ShuYoStoreCacheCodec.serializeCampusCardCache(payload)
    ).catch(() => {});
  }

  private parseAndApplyProgressCache(raw: string): void {
    const parsed = ShuYoStoreCacheCodec.parseProgressCache(raw, this.studentId);
    if (parsed === undefined) {
      this.progressSummary = AcademicProgressService.emptyProgress(this.studentId);
      this.progressUpdatedAt = '';
      return;
    }
    this.progressSummary = parsed.summary;
    this.progressUpdatedAt = parsed.updatedAt;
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
    SecureStorageService.setLargeStringAsync(
      ShuYoAppStore.keyProgressCache,
      ShuYoStoreCacheCodec.serializeProgressCache(payload)
    ).catch(() => {});
  }

  private persistCollections(): void {
    SecureStorageService.setLargeStringAsync(ShuYoAppStore.keyCollections, JSON.stringify(this.scheduleCollections)).catch(() => {});
  }

  private parseAndApplyBookings(raw: string): void {
    this.libraryBookings = ShuYoStoreCacheCodec.parseBookings(raw, Date.now());
  }

  private loadHomeLayout(): void {
    const raw = PreferencesService.getString(ShuYoAppStore.keyHomeLayout, '');
    this.homeLayout = ShuYoStoreCacheCodec.parseHomeLayout(raw);
  }

  static defaultHomeLayout(): ShuYoHomeLayoutItem[] {
    return ShuYoStoreCacheCodec.defaultHomeLayout();
  }
}
