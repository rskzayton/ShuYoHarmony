import { ShuYoConstants } from '../../core/ShuYoConstants';
import { ShuYoGlass, ShuYoMotion } from '../../core/ShuYoMotionGlass';
import {
  ShuYoNextCourseTransitInfo,
  ShuYoRoomBadgeInfo,
  ShuYoSignageHelpers
} from '../../core/ShuYoSignageHelpers';
import { ShuYoThemes } from '../../core/ShuYoTheme';
import { ShuYoTrivia } from '../../core/ShuYoTrivia';
import {
  ShuYoAnnouncementItem,
  ShuYoCampusMapParam,
  ShuYoCampusSystem,
  ShuYoCourseSession,
  ShuYoHomeLayoutItem,
  ShuYoHomeModuleId,
  ShuYoLoginPageParam,
  ShuYoTabId
} from '../../models/ShuYoModels';
import { ShuYoAppStore } from '../../store/ShuYoAppStore';
import { CampusCardService } from '../../services/CampusCardService';
import { NativeSystemService } from '../../services/NativeSystemService';
import { ShuYoSectionHeader } from '../../components/ShuYoCommonViews';
import {
  ShuYoKineticArrow,
  ShuYoLineCircleBadge,
  ShuYoPeriodPill,
  ShuYoRoomBoxBadge,
  ShuYoTransitAlertBanner
} from '../../components/ShuYoSignageBadges';
import {
  ShuYoFlipCounter,
  ShuYoStationAmbientBar,
  ShuYoStatusPulseDot,
  ShuYoTickerMarquee
} from '../../components/ShuYoTransitMotion';
import { ShuYoTransitIcon } from '../../components/ShuYoTransitIcons';
import { ShuYoTrainArrivalBanner } from '../../components/ShuYoTrainArrivalBanner';
import { ShuYoTriviaSheetContent } from '../../components/ShuYoTriviaSheet';

interface ShuYoToolEntry {
  routeName: string;
  label: string;
  code: string;
  lineColor: string;
  lineCode: string;
  iconKind: string;
}

@ComponentV2
export struct HomeDashboardView {
  @Param navStack: NavPathStack = new NavPathStack();
  @Local lunarLabel: string = NativeSystemService.getTodayLunarLabel();
  @Local triviaIndex: number = ShuYoTrivia.pickRandomIndex();
  @Local showTriviaSheet: boolean = false;
  @Local nowMinutesOfDay: number = HomeDashboardView.computeNowMinutes();
  @Local trainReplayTrigger: number = 0;
  @Local homeReplayTrigger: number = 0;
  @Local spendTrackScaleX: number = 1;
  @Local heroLiftY: number = 0;
  @Local heroAlpha: number = 1;
  private store: ShuYoAppStore = ShuYoAppStore.instance();
  private clockTimerId: number = -1;
  private enterTimerId: number = -1;
  private isAlive: boolean = false;
  private readonly toolEntries: ShuYoToolEntry[] = [
    { routeName: 'CourseRecordingsPage', label: '课程录播', code: 'VOD PLAYBACK', lineColor: '#1A5FD0', lineCode: 'L1', iconKind: 'vod' },
    { routeName: 'EmptyClassroomPage', label: '空教室', code: 'ROOM MATRIX', lineColor: '#16A34A', lineCode: 'L2', iconKind: 'classroom' },
    { routeName: 'LibraryBookingPage', label: '图书馆预约', code: 'SEAT BOOKING', lineColor: '#7C3AED', lineCode: 'L3', iconKind: 'library' },
    { routeName: 'CampusMapPage', label: '校园地图', code: 'CAMPUS MAP', lineColor: '#FF6900', lineCode: 'L4', iconKind: 'map' },
    { routeName: 'OtpTokenPage', label: '动态口令', code: 'SECURITY TOTP', lineColor: '#E4002B', lineCode: 'L5', iconKind: 'otp' },
    { routeName: 'ExamSchedulePage', label: '考试查询', code: 'EXAM HALLS', lineColor: '#0D9488', lineCode: 'L6', iconKind: 'exam' }
  ];

  private static computeNowMinutes(): number {
    const now = new Date();
    return now.getHours() * 60 + now.getMinutes();
  }

  @Computed
  get isHomeActive(): boolean {
    const tabs = this.store.supportedTabs;
    const idx = this.store.activeTabIndex;
    const curTab = idx >= 0 && idx < tabs.length ? tabs[idx] : undefined;
    return this.store.isAppForeground && curTab === ShuYoTabId.HOME;
  }

  aboutToAppear(): void {
    this.isAlive = true;
    this.syncClockTimer();
    this.playSpendTrackOnly();
  }

  aboutToDisappear(): void {
    this.isAlive = false;
    this.stopClockTimer();
    if (this.enterTimerId !== -1) {
      clearTimeout(this.enterTimerId);
      this.enterTimerId = -1;
    }
  }

  @Monitor('isHomeActive')
  onHomeActiveChanged(): void {
    this.syncClockTimer();
    if (this.isAlive && this.isHomeActive) {
      this.playHomeEntranceMotion();
    }
  }

  private playSpendTrackOnly(): void {
    if (!this.isAlive || this.store.reducedMotion) {
      this.spendTrackScaleX = 1;
      return;
    }
    this.spendTrackScaleX = 0.08;
    if (this.enterTimerId !== -1) {
      clearTimeout(this.enterTimerId);
      this.enterTimerId = -1;
    }
    this.enterTimerId = setTimeout(() => {
      this.enterTimerId = -1;
      if (!this.isAlive) {
        return;
      }
      try {
        this.getUIContext().animateTo(
          { duration: 420, curve: Curve.FastOutSlowIn },
          () => {
            if (this.isAlive) {
              this.spendTrackScaleX = 1;
            }
          }
        );
      } catch (_err) {
        this.spendTrackScaleX = 1;
      }
    }, 30);
  }

  private playHomeEntranceMotion(): void {
    if (!this.isAlive) {
      return;
    }
    if (this.enterTimerId !== -1) {
      clearTimeout(this.enterTimerId);
      this.enterTimerId = -1;
    }
    if (this.store.reducedMotion) {
      this.heroLiftY = 0;
      this.heroAlpha = 1;
      this.spendTrackScaleX = 1;
      return;
    }
    this.trainReplayTrigger++;
    this.homeReplayTrigger++;
    this.heroLiftY = 10;
    this.heroAlpha = 0.4;
    this.spendTrackScaleX = 0.08;
    this.enterTimerId = setTimeout(() => {
      this.enterTimerId = -1;
      if (!this.isAlive) {
        return;
      }
      try {
        this.getUIContext().animateTo(
          { duration: 340, curve: ShuYoMotion.gentleSpring },
          () => {
            if (this.isAlive) {
              this.heroLiftY = 0;
              this.heroAlpha = 1;
            }
          }
        );
        this.getUIContext().animateTo(
          { duration: 460, curve: Curve.FastOutSlowIn },
          () => {
            if (this.isAlive) {
              this.spendTrackScaleX = 1;
            }
          }
        );
      } catch (_err) {
        this.heroLiftY = 0;
        this.heroAlpha = 1;
        this.spendTrackScaleX = 1;
      }
    }, 24);
  }

  private stopClockTimer(): void {
    if (this.clockTimerId !== -1) {
      clearInterval(this.clockTimerId);
      this.clockTimerId = -1;
    }
  }

  private syncClockTimer(): void {
    this.stopClockTimer();
    if (!this.isHomeActive) {
      return;
    }
    this.nowMinutesOfDay = HomeDashboardView.computeNowMinutes();
    this.clockTimerId = setInterval(() => {
      if (!this.isHomeActive) {
        this.stopClockTimer();
        return;
      }
      this.nowMinutesOfDay = HomeDashboardView.computeNowMinutes();
    }, 30000);
  }

  private getIdentitySubtitle(): string {
    const sysLabel = this.store.campusSystem === ShuYoCampusSystem.GRADUATE ? 'GRADUATE' : 'UNDERGRAD';
    if (this.store.isDemoMode) {
      return `DEMO · ${sysLabel} · ${this.lunarLabel}`;
    }
    const idPart = this.store.studentId.length > 0 ? this.store.studentId : 'GUEST';
    return `${idPart} · ${sysLabel}`;
  }

  private getGreetingText(): string {
    const h = new Date().getHours();
    if (h < 11) {
      return '早上好';
    }
    if (h < 14) {
      return '中午好';
    }
    if (h < 18) {
      return '下午好';
    }
    return '晚上好';
  }

  private getTodayWeekdayText(): string {
    const d = new Date().getDay();
    const idx = d === 0 ? 6 : d - 1;
    return ShuYoConstants.weekdayLabels[idx];
  }

  @Computed
  get recentMonthSpend(): number {
    const _rev = this.store.cardRevision;
    return CampusCardService.computeRecentSpend(this.store.cardBills, 30);
  }

  @Computed
  get recentMonthSpendText(): string {
    return `¥${this.recentMonthSpend.toFixed(2)}`;
  }

  private getSpendRatio(): number {
    const bal = this.store.cardInfo.isLoaded ? Math.max(0, this.store.cardInfo.balance) : 0;
    const denom = bal + Math.max(0, this.recentMonthSpend);
    if (denom <= 0) {
      return 0;
    }
    return Math.min(1, Math.max(0.06, bal / denom));
  }

  private getCardBalanceText(): string {
    if (this.store.cardInfo.isLoaded) {
      return `¥${this.store.cardInfo.balance.toFixed(2)}`;
    }
    if (this.store.isHydratingCampusCard) {
      return '读取中';
    }
    if (this.store.isSyncingCampusCard) {
      return '同步中';
    }
    return '¥--';
  }

  private getCardSubText(): string {
    if (this.store.cardInfo.isLoaded) {
      return `近30天累计消费 ${this.recentMonthSpendText}`;
    }
    if (this.store.isHydratingCampusCard) {
      return '正在读取本地一卡通缓存';
    }
    if (this.store.isSyncingCampusCard) {
      return '正在查询校内一卡通余额与账单';
    }
    if (this.store.campusCardError.length > 0) {
      return this.store.campusCardError;
    }
    return '点击进入查看余额、消费与充值';
  }

  private getCardBadgeText(): string {
    if (this.store.cardInfo.isLoaded) {
      return this.store.cardInfo.cardStatus;
    }
    if (this.store.isHydratingCampusCard) {
      return 'LOAD';
    }
    return this.store.isSyncingCampusCard ? 'SYNC' : 'OFFLINE';
  }

  @Computed
  get todaySessions(): ShuYoCourseSession[] {
    const _rev = this.store.scheduleRevision;
    const _wk = this.store.currentWeek;
    return this.store.sessionsForToday();
  }

  @Computed
  get nextCourseTransit(): ShuYoNextCourseTransitInfo {
    const _rev = this.store.scheduleRevision;
    const _wk = this.store.currentWeek;
    const _min = this.nowMinutesOfDay;
    return ShuYoSignageHelpers.computeNextCourseTransit(this.todaySessions, _min);
  }

  @Computed
  get nextCourseBadge(): ShuYoRoomBadgeInfo | undefined {
    const target = this.nextCourseTransit.session;
    if (target === undefined) {
      return undefined;
    }
    return ShuYoSignageHelpers.parseRoomBadge(target.location, target.campus);
  }

  @Computed
  get stationMarqueeText(): string {
    const _rev = this.store.scheduleRevision;
    const _min = this.nowMinutesOfDay;
    const _t = this.triviaIndex;
    return ShuYoSignageHelpers.buildStationMarqueeText(
      this.todaySessions,
      this.nextCourseTransit,
      ShuYoTrivia.getItem(_t).teaser
    );
  }

  @Computed
  get previewAnnouncements(): ShuYoAnnouncementItem[] {
    const _rev = this.store.announcementsRevision;
    return this.store.announcements.slice(0, 3);
  }

  @Computed
  get enabledModules(): ShuYoHomeLayoutItem[] {
    const _rev = this.store.homeLayoutRevision;
    const list: ShuYoHomeLayoutItem[] = [];
    for (let i = 0; i < this.store.homeLayout.length; i++) {
      if (this.store.homeLayout[i].enabled) {
        list.push(this.store.homeLayout[i]);
      }
    }
    return list;
  }

  private openLogin(): void {
    const param: ShuYoLoginPageParam = { sourceLabel: 'home' };
    this.navStack.pushDestination({ name: 'NativeLoginPage', param: param });
  }

  private openMapForLocation(location: string, campusHint: string): void {
    const param: ShuYoCampusMapParam = {
      queryLocation: location,
      campusHint: campusHint
    };
    this.navStack.pushDestination({ name: 'CampusMapPage', param: param });
  }

  private badgeOf(session: ShuYoCourseSession): ShuYoRoomBadgeInfo {
    return ShuYoSignageHelpers.parseRoomBadge(session.location, session.campus);
  }

  @Builder
  private triviaSheetBuilder() {
    ShuYoTriviaSheetContent({ initialIndex: this.triviaIndex })
  }

  @Builder
  private renderTransitProgressTrack(transit: ShuYoNextCourseTransitInfo) {
    Row({ space: 4 }) {
      ForEach(this.todaySessions, (s: ShuYoCourseSession, idx: number) => {
        Row({ space: 4 }) {
          if (idx > 0) {
            Row()
              .layoutWeight(1)
              .height(2.5)
              .borderRadius(1)
              .backgroundColor(
                idx <= transit.completedCount
                  ? this.store.colors.transitTeal
                  : this.store.colors.gridLine
              )
          }
          Circle()
            .width(idx === transit.activeIndex ? 10 : 7)
            .height(idx === transit.activeIndex ? 10 : 7)
            .fill(
              idx < transit.completedCount
                ? this.store.colors.textMuted
                : (idx === transit.activeIndex
                  ? (transit.isUrgent ? this.store.colors.alertBannerBg : this.store.colors.transitTeal)
                  : Color.Transparent)
            )
            .stroke(
              idx === transit.activeIndex
                ? this.store.colors.signageBoxBg
                : (idx < transit.completedCount ? this.store.colors.textMuted : this.store.colors.borderStrong)
            )
            .strokeWidth(idx === transit.activeIndex ? 2 : 1.2)
            .flexShrink(0)
        }
        .layoutWeight(idx > 0 ? 1 : 0)
        .alignItems(VerticalAlign.Center)
      }, (s: ShuYoCourseSession, idx: number): string => `trk-${s.id}-${idx}`)
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }

  /**
   * 核心区：SHU 数字车站主灯箱（莫斯科灯箱骨架 + 大阪 Z 轴三层 + Marquee 字幕轨）
   */
  @Builder
  private renderHeroStationBoard() {
    Column({ space: 0 }) {
      ShuYoStationAmbientBar({ barHeight: 3.5, active: this.isHomeActive })

      Column({ space: 12 }) {
        // 顶部站牌标识栏
        Row({ space: 8 }) {
          ShuYoStatusPulseDot({
            dotColor: this.nextCourseTransit.isUrgent
              ? this.store.colors.alertBannerBg
              : this.store.colors.transitTeal,
            dotSize: 7,
            active: this.isHomeActive && (this.nextCourseTransit.state === 'ongoing' || this.nextCourseTransit.state === 'upcoming')
          })
          Text(this.nextCourseTransit.state === 'ongoing'
            ? 'IN SESSION · 正在上课'
            : (this.nextCourseTransit.state === 'upcoming'
              ? 'NEXT STOP · 下一节导视'
              : 'SHU DIGITAL STATION'))
            .fontSize(10)
            .fontWeight(FontWeight.Bold)
            .letterSpacing(0.9)
            .fontColor(this.store.colors.textTertiary)
            .layoutWeight(1)
            .maxLines(1)
          if (this.nextCourseTransit.state === 'ongoing' || this.nextCourseTransit.state === 'upcoming') {
            Button('进站播报')
              .height(22)
              .fontSize(9.5)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.store.colors.signageBoxText)
              .backgroundColor(this.store.colors.signageBoxBg)
              .borderRadius(5)
              .padding({ left: 7, right: 7 })
              .flexShrink(0)
              .clickEffect(ShuYoMotion.snappyClick)
              .onClick(() => {
                this.trainReplayTrigger++;
              })
          }
          Text(this.getTodayWeekdayText())
            .fontSize(10)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.store.colors.textMuted)
            .fontFeature('"tnum" 1')
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        if (this.nextCourseTransit.session !== undefined &&
          (this.nextCourseTransit.state === 'ongoing' || this.nextCourseTransit.state === 'upcoming')) {
          Column({ space: 10 }) {
            ShuYoTrainArrivalBanner({
              mode: ShuYoSignageHelpers.classifyTrainArrivalMode(this.nextCourseTransit),
              courseName: this.nextCourseTransit.session.courseName,
              roomCode: this.nextCourseBadge !== undefined ? this.nextCourseBadge.code : '待定',
              buildingColor: this.nextCourseBadge !== undefined ? this.nextCourseBadge.buildingColor : this.store.colors.accent,
              campusLineCode: ShuYoSignageHelpers.campusTransitMeta(
                this.nextCourseBadge !== undefined ? this.nextCourseBadge.campusId : 'baoshan'
              ).lineCode,
              campusLineColor: this.nextCourseBadge !== undefined ? this.nextCourseBadge.campusColor : this.store.colors.accent,
              teacherName: this.nextCourseTransit.session.teacherName,
              periodText: ShuYoConstants.getPeriodTimeText(
                this.nextCourseTransit.session.startSection,
                this.nextCourseTransit.session.endSection
              ),
              countdownMinutes: this.nextCourseTransit.countdownMinutes,
              replayTrigger: this.trainReplayTrigger,
              active: this.isHomeActive,
              onLocateTap: () => {
                const target = this.nextCourseTransit.session;
                if (target !== undefined) {
                  this.openMapForLocation(target.location, target.campus);
                }
              }
            })

            // 今日多节点站序进度轴
            this.renderTransitProgressTrack(this.nextCourseTransit)
          }
          .width('100%')
        } else {
          // 莫斯科数字车站圆柱屏迎宾态
          Row({ space: 12 }) {
            ShuYoLineCircleBadge({
              label: this.nextCourseTransit.state === 'finished' ? '✓' : 'SH',
              badgeColor: this.store.colors.transitTeal,
              diameter: 34
            })
            Column({ space: 3 }) {
              Text(this.nextCourseTransit.state === 'finished' ? '今日行程全部完成' : '欢迎来到 SHU 数字校园站')
                .fontSize(15.5)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.store.colors.textPrimary)
              Text(this.nextCourseTransit.statusLabel)
                .fontSize(11.5)
                .fontColor(this.store.colors.textSecondary)
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
            ShuYoKineticArrow({
              arrowColor: this.store.colors.accent,
              arrowSize: 22,
              variant: 'diagonal'
            })
          }
          .width('100%')
          .padding(10)
          .borderRadius(8)
          .linearGradient({
            angle: 115,
            colors: ShuYoGlass.stationWelcomeGradient(this.store.colors)
          })
          .alignItems(VerticalAlign.Center)
          .onClick(() => {
            this.navStack.pushDestination({ name: 'EmptyClassroomPage' });
          })
        }
      }
      .width('100%')
      .padding({ left: 14, right: 14, top: 12, bottom: 12 })

      // 底部大阪环状线流动字幕槽
      ShuYoTickerMarquee({
        tagText: 'NEXT',
        tagColor: this.store.colors.transitTeal,
        text: this.stationMarqueeText,
        active: this.isHomeActive,
        onTickerTap: () => {
          this.showTriviaSheet = true;
        }
      })
    }
    .width('100%')
    .borderRadius(12)
    .backgroundColor(this.store.colors.surface)
    .border({ width: 1, color: this.store.colors.gridLine })
    .clip(true)
    .translate({ x: 0, y: this.heroLiftY })
    .opacity(this.heroAlpha)
  }

  /**
   * 地铁纵轨今日时刻表卡
   */
  @Builder
  private renderTodayCourseCard() {
    Column({ space: 12 }) {
      this.renderHeroStationBoard()

      if (!this.store.isDemoMode &&
        this.store.isHydratingSchedule &&
        this.todaySessions.length === 0) {
        Row({ space: 10 }) {
          LoadingProgress().width(18).height(18).color(this.store.colors.accent)
          Text('正在读取本地课表缓存...')
            .fontSize(13)
            .fontColor(this.store.colors.textTertiary)
        }
        .width('100%')
        .padding({ left: 12, right: 12, top: 8, bottom: 8 })
        .borderRadius(10)
        .backgroundColor(this.store.colors.surface)
        .border({ width: 1, color: this.store.colors.gridLine })
      } else if (this.todaySessions.length > 0) {
        Column({ space: 10 }) {
          ShuYoSectionHeader({
            sectionTitle: '今日时刻表',
            sectionCode: 'TIMETABLE',
            lineColor: '#1A5FD0',
            actionLabel: '完整课表',
            onActionTap: () => {
              this.store.switchToScheduleTab();
            }
          })

          Column({ space: 0 }) {
            ForEach(this.todaySessions, (session: ShuYoCourseSession, idx: number) => {
              Row({ space: 10 }) {
                // 左：固定等宽时间列
                Column({ space: 2 }) {
                  Text(ShuYoConstants.classPeriods[Math.max(0, Math.min(11, session.startSection - 1))].startTime)
                    .fontSize(12)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(this.store.colors.textPrimary)
                    .fontFeature('"tnum" 1')
                  Text(`${session.startSection}-${session.endSection}节`)
                    .fontSize(9.5)
                    .fontColor(this.store.colors.textMuted)
                    .fontFeature('"tnum" 1')
                }
                .width(42)
                .alignItems(HorizontalAlign.End)
                .flexShrink(0)

                // 中左：地铁纵向连接轨节点
                Column({ space: 0 }) {
                  Row()
                    .width(2.5)
                    .height(10)
                    .backgroundColor(idx === 0 ? Color.Transparent : this.store.colors.gridLine)
                  Circle()
                    .width(idx === this.nextCourseTransit.activeIndex ? 11 : 9)
                    .height(idx === this.nextCourseTransit.activeIndex ? 11 : 9)
                    .fill(idx < this.nextCourseTransit.completedCount
                      ? this.store.colors.surface
                      : this.badgeOf(session).buildingColor)
                    .stroke(idx < this.nextCourseTransit.completedCount
                      ? this.badgeOf(session).buildingColor
                      : this.store.colors.surface)
                    .strokeWidth(idx < this.nextCourseTransit.completedCount
                      ? 2
                      : (idx === this.nextCourseTransit.activeIndex ? 2 : 1.5))
                  Row()
                    .width(2.5)
                    .height(22)
                    .backgroundColor(idx === this.todaySessions.length - 1 ? Color.Transparent : this.store.colors.gridLine)
                }
                .width(14)
                .alignItems(HorizontalAlign.Center)
                .flexShrink(0)

                // 中右：课程主标题 + 教师
                Column({ space: 2 }) {
                  Text(session.courseName)
                    .fontSize(14.5)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(this.store.colors.textPrimary)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text(session.teacherName.length > 0 ? session.teacherName : '授课教师待公布')
                    .fontSize(11)
                    .fontColor(this.store.colors.textTertiary)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)

                // 右：高对比黑盒教室牌（点击直达校园地图）
                Row() {
                  ShuYoRoomBoxBadge({
                    text: this.badgeOf(session).code,
                    sizeMode: 'compact',
                    accentStripeColor: this.badgeOf(session).buildingColor
                  })
                }
                .padding({ top: 4, bottom: 4, left: 4 })
                .clickEffect(ShuYoMotion.snappyClick)
                .onClick(() => {
                  this.openMapForLocation(session.location, session.campus);
                })
              }
              .width('100%')
              .padding({ left: 10, right: 12, top: 6, bottom: 6 })
              .border({ width: { bottom: idx === this.todaySessions.length - 1 ? 0 : 0.6 }, color: this.store.colors.gridLine })
              .alignItems(VerticalAlign.Center)
              .clickEffect(ShuYoMotion.lightClick)
              .transition(ShuYoMotion.staggeredLayerTransition(3 + idx, this.store.reducedMotion))
              .onClick(() => {
                this.store.switchToScheduleTab();
              })
            }, (session: ShuYoCourseSession, idx: number): string => `${session.id}-${idx}`)
          }
          .width('100%')
          .borderRadius(10)
          .backgroundColor(this.store.colors.surfaceAlt)
          .border({ width: 0.8, color: this.store.colors.gridLine })
        }
        .width('100%')
        .padding(14)
        .borderRadius(12)
        .backgroundColor(this.store.colors.surface)
        .border({ width: 1, color: this.store.colors.gridLine })
      }
    }
    .width('100%')
  }

  /**
   * SHU Metro Card 实体交通卡票面风格一卡通摘要
   */
  @Builder
  private renderCampusCardSummary() {
    Column({ space: 0 }) {
      ShuYoStationAmbientBar({
        barHeight: 3,
        primaryColor: '#D0312D',
        secondaryColor: '#F5C400',
        active: this.isHomeActive
      })

      Column({ space: 10 }) {
        Row({ space: 8 }) {
          ShuYoLineCircleBadge({ label: 'L5', badgeColor: '#D0312D', diameter: 20 })
          Text('SHU CARD · 校园一卡通')
            .fontSize(11)
            .fontWeight(FontWeight.Bold)
            .letterSpacing(0.8)
            .fontColor(this.store.colors.textSecondary)
            .layoutWeight(1)
          ShuYoRoomBoxBadge({
            text: this.getCardBadgeText(),
            sizeMode: 'compact',
            accentStripeColor: this.store.cardInfo.isLoaded
              ? this.store.colors.success
              : this.store.colors.textMuted
          })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        Row({ space: 10 }) {
          ShuYoFlipCounter({
            valueText: this.getCardBalanceText(),
            fontSize: 30,
            fontColor: this.store.colors.textPrimary,
            replayTrigger: this.homeReplayTrigger
          })
          Blank()
          Row({ space: 4 }) {
            Text('账单明细')
              .fontSize(11.5)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.store.colors.accent)
            ShuYoKineticArrow({
              arrowColor: this.store.colors.accent,
              arrowSize: 18,
              variant: 'straight',
              active: this.isHomeActive
            })
          }
          .alignItems(VerticalAlign.Center)
        }
        .width('100%')
        .alignItems(VerticalAlign.Bottom)

        // 余额 / 消费对比细轨道条
        Row({ space: 0 }) {
          Row()
            .width(`${Math.round(this.getSpendRatio() * 100)}%`)
            .height(4)
            .backgroundColor(this.store.colors.transitTeal)
          Row()
            .layoutWeight(1)
            .height(4)
            .backgroundColor(this.store.colors.gridLine)
        }
        .width('100%')
        .height(4)
        .borderRadius(2)
        .clip(true)
        .scale({ x: this.spendTrackScaleX, y: 1, centerX: '0%', centerY: '50%' })

        Text(this.getCardSubText())
          .fontSize(11)
          .fontColor(this.store.colors.textTertiary)
          .fontFeature('"tnum" 1')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
      }
      .width('100%')
      .padding(14)
    }
    .width('100%')
    .borderRadius(12)
    .backgroundColor(this.store.colors.surface)
    .border({ width: 1, color: this.store.colors.gridLine })
    .clip(true)
    .clickEffect(ShuYoMotion.lightClick)
    .onClick(() => {
      this.navStack.pushDestination({ name: 'CampusCardPage' });
    })
  }

  /**
   * 通知公告站台信息板
   */
  @Builder
  private renderAnnouncementsCard() {
    Column({ space: 10 }) {
      ShuYoSectionHeader({
        sectionTitle: '通知公告',
        sectionCode: 'BULLETIN',
        lineColor: '#D97706',
        actionLabel: '全部',
        onActionTap: () => {
          this.navStack.pushDestination({ name: 'AnnouncementsPage' });
        }
      })

      if (this.store.announcements.length === 0) {
        if (this.store.isSyncingAnnouncements) {
          Row({ space: 10 }) {
            LoadingProgress().width(18).height(18).color(this.store.colors.accent)
            Text('正在获取校内最新通知公告...')
              .fontSize(13)
              .fontColor(this.store.colors.textTertiary)
          }
          .width('100%')
          .padding({ top: 6, bottom: 6 })
        } else {
          Row({ space: 10 }) {
            ShuYoRoomBoxBadge({ text: 'EMPTY', sizeMode: 'compact' })
            Text(this.store.announcementsError.length > 0 ? this.store.announcementsError : '暂无通知公告，点击查看全部')
              .fontSize(12.5)
              .fontColor(this.store.colors.textTertiary)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
          }
          .width('100%')
          .padding(10)
          .borderRadius(8)
          .backgroundColor(this.store.colors.surfaceAlt)
          .clickEffect(ShuYoMotion.lightClick)
          .onClick(() => {
            this.navStack.pushDestination({ name: 'AnnouncementsPage' });
          })
        }
      } else {
        Column({ space: 0 }) {
          ForEach(this.previewAnnouncements, (item: ShuYoAnnouncementItem, idx: number) => {
            Row({ space: 10 }) {
              ShuYoRoomBoxBadge({
                text: `0${idx + 1}`,
                sizeMode: 'compact',
                accentStripeColor: '#D97706'
              })
              Column({ space: 2 }) {
                Text(item.title)
                  .fontSize(13.5)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.store.colors.textPrimary)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                Text(`${item.sourceName} · ${item.dateText}`)
                  .fontSize(10.5)
                  .fontColor(this.store.colors.textTertiary)
                  .fontFeature('"tnum" 1')
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)
            }
            .width('100%')
            .padding({ left: 10, right: 10, top: 9, bottom: 9 })
            .border({ width: { bottom: idx === this.previewAnnouncements.length - 1 ? 0 : 0.6 }, color: this.store.colors.gridLine })
            .clickEffect(ShuYoMotion.lightClick)
            .transition(ShuYoMotion.staggeredLayerTransition(3 + idx, this.store.reducedMotion))
            .onClick(() => {
              this.navStack.pushDestination({ name: 'AnnouncementsPage' });
            })
          }, (item: ShuYoAnnouncementItem, idx: number): string => `${item.id}-${idx}`)
        }
        .width('100%')
        .borderRadius(10)
        .backgroundColor(this.store.colors.surfaceAlt)
        .border({ width: 0.8, color: this.store.colors.gridLine })
      }
    }
    .width('100%')
    .padding(14)
    .borderRadius(12)
    .backgroundColor(this.store.colors.surface)
    .border({ width: 1, color: this.store.colors.gridLine })
  }

  /**
   * 莫斯科换乘总览矩阵（Transfer Hub）
   */
  @Builder
  private renderCampusToolsCard() {
    Column({ space: 12 }) {
      ShuYoSectionHeader({
        sectionTitle: '校园换乘枢纽',
        sectionCode: 'TRANSFER HUB',
        lineColor: this.store.colors.transitTeal,
        actionLabel: '',
        onActionTap: () => {}
      })

      // 上大 AI 数字站迎宾通栏
      Column({ space: 0 }) {
        ShuYoStationAmbientBar({ barHeight: 2.5, active: this.isHomeActive })
        Row({ space: 12 }) {
          Column() {
            ShuYoTransitIcon({
              kind: 'ai',
              iconSize: 36,
              accentColor: this.store.colors.transitTeal
            })
          }
          .width(48)
          .height(48)
          .borderRadius(11)
          .backgroundColor(this.store.colors.surface)
          .border({ width: 0.9, color: this.store.colors.gridLine })
          .justifyContent(FlexAlign.Center)
          .alignItems(HorizontalAlign.Center)
          .flexShrink(0)

          Column({ space: 2 }) {
            Row({ space: 6 }) {
              Text('上大 AI · DeepSeek')
                .fontSize(14)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.store.colors.textPrimary)
              ShuYoStatusPulseDot({
                dotColor: this.store.colors.transitTeal,
                dotSize: 6,
                active: this.isHomeActive
              })
            }
            .alignItems(VerticalAlign.Center)

            Text('R1 / V3 · WEBVPN KEEP-ALIVE')
              .fontSize(9.5)
              .fontWeight(FontWeight.Bold)
              .letterSpacing(0.8)
              .fontColor(this.store.colors.textTertiary)
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)

          ShuYoKineticArrow({
            arrowColor: this.store.colors.textPrimary,
            arrowSize: 22,
            variant: 'diagonal'
          })
        }
        .width('100%')
        .padding(12)
        .linearGradient({
          angle: 120,
          colors: ShuYoGlass.stationWelcomeGradient(this.store.colors)
        })
        .alignItems(VerticalAlign.Center)
      }
      .width('100%')
      .borderRadius(10)
      .border({ width: 0.9, color: this.store.colors.gridLine })
      .clip(true)
      .clickEffect(ShuYoMotion.lightClick)
      .onClick(() => {
        this.navStack.pushDestination({ name: 'CampusAiPage' });
      })

      // 2x3 机场/地铁双色线条导视换乘入口
      Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.SpaceBetween }) {
        ForEach(this.toolEntries, (tool: ShuYoToolEntry, idx: number) => {
          Column({ space: 8 }) {
            Row() {
              ShuYoTransitIcon({
                kind: tool.iconKind,
                iconSize: 38,
                accentColor: tool.lineColor
              })
              Blank()
              ShuYoLineCircleBadge({
                label: tool.lineCode,
                badgeColor: tool.lineColor,
                diameter: 22
              })
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)

            Column({ space: 1.5 }) {
              Text(tool.label)
                .fontSize(13.5)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.store.colors.textPrimary)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
              Text(tool.code)
                .fontSize(8.5)
                .fontWeight(FontWeight.Bold)
                .letterSpacing(0.6)
                .fontColor(this.store.colors.textMuted)
                .maxLines(1)
            }
            .alignItems(HorizontalAlign.Start)
            .width('100%')
          }
          .width('48.5%')
          .padding(12)
          .margin({ bottom: 8 })
          .borderRadius(10)
          .backgroundColor(this.store.colors.surfaceAlt)
          .border({ width: 0.8, color: this.store.colors.gridLine })
          .alignItems(HorizontalAlign.Start)
          .clickEffect(ShuYoMotion.lightClick)
          .onClick(() => {
            this.navStack.pushDestination({ name: tool.routeName });
          })
        }, (tool: ShuYoToolEntry, idx: number): string => `${tool.routeName}-${idx}`)
      }
      .width('100%')
    }
    .width('100%')
    .padding(14)
    .borderRadius(12)
    .backgroundColor(this.store.colors.surface)
    .border({ width: 1, color: this.store.colors.gridLine })
  }

  build() {
    Scroll() {
      Column({ space: 12 }) {
        // 顶栏站务控制条
        Row({ space: 10 }) {
          if (this.store.customAvatarUri.length > 0) {
            Image(this.store.customAvatarUri)
              .width(38)
              .height(38)
              .sourceSize({ width: 120, height: 120 })
              .borderRadius(10)
              .objectFit(ImageFit.Cover)
              .border({ width: 1, color: this.store.colors.gridLine })
              .onClick(() => {
                this.navStack.pushDestination({ name: 'AvatarCropPage' });
              })
          } else {
            Image($rawfile('images/icon.png'))
              .width(38)
              .height(38)
              .sourceSize({ width: 120, height: 120 })
              .borderRadius(9)
              .onClick(() => {
                this.navStack.pushDestination({ name: 'AvatarCropPage' });
              })
          }
          Column({ space: 1 }) {
            Row({ space: 6 }) {
              Text(`${this.getGreetingText()}，${this.store.displayName}`)
                .fontSize(17.5)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.store.colors.textPrimary)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
              ShuYoRoomBoxBadge({
                text: ShuYoSignageHelpers.formatWeekCode(this.store.currentWeek),
                sizeMode: 'compact',
                accentStripeColor: this.store.colors.transitTeal
              })
            }
            .alignItems(VerticalAlign.Center)

            Text(this.getIdentitySubtitle())
              .fontSize(9.5)
              .fontWeight(FontWeight.Bold)
              .letterSpacing(0.8)
              .fontColor(this.store.colors.textTertiary)
              .fontFeature('"tnum" 1')
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)

          Button({ type: ButtonType.Normal }) {
            SymbolGlyph($r('sys.symbol.slider_horizontal_2'))
              .fontSize(17)
              .minFontScale(1)
              .constraintSize({ minWidth: 17, minHeight: 17 })
              .fontColor([this.store.colors.textPrimary])
          }
          .width(34)
          .height(34)
          .borderRadius(8)
          .backgroundColor(this.store.colors.surface)
          .border({ width: 0.8, color: this.store.colors.gridLine })
          .clickEffect(ShuYoMotion.snappyClick)
          .onClick(() => {
            this.navStack.pushDestination({ name: 'HomeLayoutPage' });
          })

          Button({ type: ButtonType.Normal }) {
            SymbolGlyph($r('sys.symbol.gearshape'))
              .fontSize(17)
              .minFontScale(1)
              .constraintSize({ minWidth: 17, minHeight: 17 })
              .fontColor([this.store.colors.textPrimary])
          }
          .width(34)
          .height(34)
          .borderRadius(8)
          .backgroundColor(this.store.colors.surface)
          .border({ width: 0.8, color: this.store.colors.gridLine })
          .clickEffect(ShuYoMotion.snappyClick)
          .onClick(() => {
            this.navStack.pushDestination({ name: 'SettingsPage' });
          })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        if (this.store.isDemoMode) {
          ShuYoTransitAlertBanner({
            title: 'DEMO MODE · 当前为演示模式',
            subtitle: '部分课表与一卡通数据为本地示例',
            actionLabel: '去登录',
            onActionTap: () => {
              this.openLogin();
            }
          })
        }

        if (ShuYoSignageHelpers.shouldShowShowerPressureAlert(
          this.store.showerLowBalanceAlertEnabled,
          this.store.cardInfo.isLoaded,
          this.store.cardInfo.balance
        )) {
          ShuYoTransitAlertBanner({
            title: '水箱压力过低，无法淋浴',
            subtitle: `当前一卡通余额 ¥${this.store.cardInfo.balance.toFixed(2)}（低于 ¥10.00 淋浴门槛）`,
            actionLabel: '一卡通',
            dismissible: true,
            onActionTap: () => {
              this.navStack.pushDestination({ name: 'CampusCardPage' });
            },
            onDismiss: () => {
              this.store.setShowerLowBalanceAlertEnabled(false);
              try {
                this.getUIContext().getPromptAction().showToast({
                  message: '已关闭淋浴余额警告，可在设置页重新开启'
                });
              } catch (_err) {
                // 忽略提示异常
              }
            }
          })
        }

        ForEach(this.enabledModules, (mod: ShuYoHomeLayoutItem, idx: number) => {
          Column() {
            if (mod.id === ShuYoHomeModuleId.TODAY_COURSE) {
              this.renderTodayCourseCard()
            } else if (mod.id === ShuYoHomeModuleId.CAMPUS_CARD) {
              this.renderCampusCardSummary()
            } else if (mod.id === ShuYoHomeModuleId.ANNOUNCEMENTS) {
              this.renderAnnouncementsCard()
            } else if (mod.id === ShuYoHomeModuleId.CAMPUS_TOOLS) {
              this.renderCampusToolsCard()
            }
          }
          .width('100%')
          .transition(ShuYoMotion.staggeredLayerTransition(idx, this.store.reducedMotion))
        }, (mod: ShuYoHomeLayoutItem): string => mod.id)

        // 底部校史冷知识导视灯箱
        Column({ space: 6 }) {
          Row({ space: 6 }) {
            ShuYoRoomBoxBadge({ text: 'SHU 史', sizeMode: 'compact', accentStripeColor: this.store.colors.accent })
            Text('上大冷知识')
              .fontSize(12)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.store.colors.textSecondary)
              .layoutWeight(1)
            Text('换一条')
              .fontSize(11)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.store.colors.textSecondary)
              .padding({ left: 8, right: 8, top: 2, bottom: 2 })
              .borderRadius(4)
              .backgroundColor(this.store.colors.surfaceAlt)
              .onClick(() => {
                this.triviaIndex = ShuYoTrivia.randomDifferentIndex(this.triviaIndex);
              })
            Text(`全部 ${ShuYoTrivia.items.length}`)
              .fontSize(11)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.store.colors.onAccentSoft)
              .fontFeature('"tnum" 1')
              .padding({ left: 8, right: 8, top: 2, bottom: 2 })
              .borderRadius(4)
              .backgroundColor(this.store.colors.accentSoft)
              .onClick(() => {
                this.showTriviaSheet = true;
              })
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          Text(ShuYoTrivia.getItem(this.triviaIndex).teaser)
            .fontSize(12)
            .lineHeight(18)
            .fontColor(this.store.colors.textSecondary)
            .width('100%')
            .transition(ShuYoMotion.anchorContentTransition(this.store.reducedMotion))
            .onClick(() => {
              this.triviaIndex = ShuYoTrivia.randomDifferentIndex(this.triviaIndex);
            })
        }
        .width('100%')
        .padding(12)
        .borderRadius(10)
        .backgroundColor(this.store.colors.surface)
        .border({ width: 0.8, color: this.store.colors.gridLine })
        .bindSheet($$this.showTriviaSheet, this.triviaSheetBuilder(), {
          height: SheetSize.LARGE,
          dragBar: true,
          showClose: true
        })
      }
      .width('100%')
      .padding({ left: 14, right: 14, top: 12, bottom: 96 })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Color.Transparent)
    .scrollBar(BarState.Off)
  }
}
