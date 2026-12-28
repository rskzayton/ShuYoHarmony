import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  ShuYoCampusSystem,
  ShuYoLoginPageParam,
  ShuYoTabId
} from '../models/ShuYoModels';
import { ShuYoGlass, ShuYoMotion } from '../core/ShuYoMotionGlass';
import { ShuYoPrivacyPolicy } from '../core/ShuYoPrivacyPolicy';
import { ShuYoWindowState } from '../core/WindowAdaptiveState';
import { ShuYoLineCircleBadge, ShuYoRoomBoxBadge } from '../components/ShuYoSignageBadges';
import { ShuYoStationAmbientBar } from '../components/ShuYoTransitMotion';
import { NativeSystemService } from '../services/NativeSystemService';
import { ShuYoAppStore } from '../store/ShuYoAppStore';
import { HomeDashboardView } from './tabs/HomeDashboardView';
import lazy { RateHomeView } from './tabs/RateHomeView';
import lazy { AcademicProgressView } from './tabs/AcademicProgressView';
import lazy { AcademicScheduleView } from './tabs/AcademicScheduleView';

@Entry
@ComponentV2
struct Index {
  @Local navStack: NavPathStack = new NavPathStack();
  @Local selectedSystemOnboard: ShuYoCampusSystem = ShuYoCampusSystem.UNDERGRADUATE;
  @Local onboardPrivacyChecked: boolean = false;
  @Local showV092ThemeNotice: boolean = false;
  @Local mountedHome: boolean = true;
  @Local mountedRate: boolean = false;
  @Local mountedProgress: boolean = false;
  @Local mountedSchedule: boolean = false;
  @Local dockInnerWidth: number = 0;
  @Local tabBounceHome: number = -1;
  @Local tabBounceRate: number = -1;
  @Local tabBounceProgress: number = -1;
  @Local tabBounceSchedule: number = -1;
  private store: ShuYoAppStore = ShuYoAppStore.instance();
  private win: ShuYoWindowState = ShuYoWindowState.instance();
  private tabsController: TabsController = new TabsController();
  private readonly tabBounceEffect: BounceSymbolEffect = new BounceSymbolEffect(EffectScope.WHOLE, EffectDirection.UP);

  aboutToAppear(): void {
    try {
      this.store.initIfNeeded();
      if (NativeSystemService.consumePendingLaunchTab() === 'schedule') {
        this.store.switchToScheduleTab();
      }
      this.markTabMounted(this.getActiveTabId());
      if (!this.store.hasSeenV092ThemeNotice) {
        this.showV092ThemeNotice = true;
      }
    } catch (err) {
      hilog.error(0x5348, 'ShuYo', 'Index aboutToAppear error: %{public}s', JSON.stringify(err));
      this.store.ensureSafeFallbackInitialized();
    }
  }

  private markTabMounted(tabId: ShuYoTabId): void {
    if (tabId === ShuYoTabId.HOME) {
      this.mountedHome = true;
    } else if (tabId === ShuYoTabId.RATE) {
      this.mountedRate = true;
    } else if (tabId === ShuYoTabId.PROGRESS) {
      this.mountedProgress = true;
    } else if (tabId === ShuYoTabId.SCHEDULE) {
      this.mountedSchedule = true;
    }
  }

  private bumpTabBounce(tabId: ShuYoTabId): void {
    if (this.store.reducedMotion) {
      return;
    }
    if (tabId === ShuYoTabId.HOME) {
      this.tabBounceHome++;
    } else if (tabId === ShuYoTabId.RATE) {
      this.tabBounceRate++;
    } else if (tabId === ShuYoTabId.PROGRESS) {
      this.tabBounceProgress++;
    } else {
      this.tabBounceSchedule++;
    }
  }

  private getTabBounce(tabId: ShuYoTabId): number {
    if (tabId === ShuYoTabId.HOME) {
      return this.tabBounceHome;
    }
    if (tabId === ShuYoTabId.RATE) {
      return this.tabBounceRate;
    }
    if (tabId === ShuYoTabId.PROGRESS) {
      return this.tabBounceProgress;
    }
    return this.tabBounceSchedule;
  }

  private switchTabWithMotion(idx: number): void {
    const tabs = this.store.supportedTabs;
    if (idx < 0 || idx >= tabs.length) {
      return;
    }
    const targetTab = tabs[idx];
    this.markTabMounted(targetTab);
    this.bumpTabBounce(targetTab);
    this.store.setActiveTabIndex(idx);
    this.tabsController.changeIndex(idx);
  }

  private getActiveDockPillWidth(): number {
    const count = this.store.supportedTabs.length;
    if (this.dockInnerWidth <= 0 || count <= 0) {
      return 0;
    }
    return this.dockInnerWidth / count;
  }

  private getActiveDockPillOffset(): number {
    const pillW = this.getActiveDockPillWidth();
    if (pillW <= 0) {
      return 0;
    }
    const maxIdx = Math.max(0, this.store.supportedTabs.length - 1);
    const clampedIdx = Math.max(0, Math.min(this.store.activeTabIndex, maxIdx));
    return pillW * clampedIdx;
  }

  private getTabLineColor(tabId: ShuYoTabId): string {
    if (tabId === ShuYoTabId.HOME) {
      return '#1A5FD0';
    }
    if (tabId === ShuYoTabId.RATE) {
      return '#D97706';
    }
    if (tabId === ShuYoTabId.PROGRESS) {
      return '#15803D';
    }
    return '#0D9488';
  }

  private getActiveLineColor(): string {
    return this.getTabLineColor(this.getActiveTabId());
  }

  private getTabLabel(tabId: ShuYoTabId): string {
    if (tabId === ShuYoTabId.HOME) {
      return '01 首页';
    }
    if (tabId === ShuYoTabId.RATE) {
      return '02 课评';
    }
    if (tabId === ShuYoTabId.PROGRESS) {
      return '03 学业';
    }
    return '04 日程';
  }

  private getTabColor(idx: number): string {
    const tabs = this.store.supportedTabs;
    if (this.store.activeTabIndex === idx && idx >= 0 && idx < tabs.length) {
      return this.store.colors.navSelected;
    }
    return this.store.colors.navUnselected;
  }

  private getSystemBtnBg(sys: ShuYoCampusSystem): string {
    return this.selectedSystemOnboard === sys
      ? this.store.colors.signageBoxBg
      : this.store.colors.surfaceAlt;
  }

  private getSystemBtnText(sys: ShuYoCampusSystem): string {
    return this.selectedSystemOnboard === sys
      ? this.store.colors.signageBoxText
      : this.store.colors.textSecondary;
  }

  private getActiveTabId(): ShuYoTabId {
    const tabs = this.store.supportedTabs;
    if (this.store.activeTabIndex >= 0 && this.store.activeTabIndex < tabs.length) {
      return tabs[this.store.activeTabIndex];
    }
    return ShuYoTabId.HOME;
  }

  private ensurePrivacyAcceptedOnboard(): boolean {
    if (this.onboardPrivacyChecked || this.store.privacyPolicyAccepted) {
      this.store.acceptPrivacyPolicy();
      return true;
    }
    this.getUIContext().showAlertDialog({
      title: '请先阅读并同意隐私政策',
      message: `${ShuYoPrivacyPolicy.personalPortNotice}\n\n勾选同意《隐私政策》后，即可继续登录或进入演示模式。`,
      autoCancel: true,
      alignment: DialogAlignment.Center,
      primaryButton: {
        value: '查看隐私政策',
        action: () => {
          this.navStack.pushDestination({ name: 'PrivacyPolicyPage' }).catch(() => {});
        }
      },
      secondaryButton: {
        value: '同意并继续',
        fontColor: this.store.colors.accent,
        action: () => {
          this.onboardPrivacyChecked = true;
          this.store.acceptPrivacyPolicy();
        }
      }
    });
    return false;
  }

  private openLoginFromOnboard(): void {
    if (!this.ensurePrivacyAcceptedOnboard()) {
      return;
    }
    this.store.setCampusSystem(this.selectedSystemOnboard);
    const param: ShuYoLoginPageParam = { sourceLabel: 'onboarding' };
    this.navStack.pushDestination({ name: 'NativeLoginPage', param: param }).catch(() => {});
  }

  private getTabSymbolResource(tabId: ShuYoTabId, active: boolean): Resource {
    if (tabId === ShuYoTabId.HOME) {
      return $r(active ? 'sys.symbol.house_fill' : 'sys.symbol.house');
    }
    if (tabId === ShuYoTabId.RATE) {
      return $r(active ? 'sys.symbol.star_fill' : 'sys.symbol.star');
    }
    if (tabId === ShuYoTabId.PROGRESS) {
      return $r('sys.symbol.doc_text');
    }
    return $r(active ? 'sys.symbol.calendar_fill' : 'sys.symbol.calendar');
  }

  @Builder
  private renderOnboardBrandSection() {
    Column({ space: this.win.isSmallSquareScreen ? 10 : 16 }) {
      Column({ space: this.win.isSmallSquareScreen ? 6 : 10 }) {
        Row({ space: 6 }) {
          ShuYoLineCircleBadge({ label: '1', badgeColor: '#1A5FD0', diameter: 18 })
          ShuYoLineCircleBadge({ label: '2', badgeColor: '#14B8A6', diameter: 18 })
          ShuYoLineCircleBadge({ label: '3', badgeColor: '#D97706', diameter: 18 })
          ShuYoLineCircleBadge({ label: '4', badgeColor: '#15803D', diameter: 18 })
          ShuYoRoomBoxBadge({
            text: 'SHU TRANSIT OS',
            sizeMode: 'compact',
            accentStripeColor: this.store.colors.transitTeal
          })
        }
        .alignItems(VerticalAlign.Center)

        Image($rawfile('images/icon.png'))
          .width(this.win.isSmallSquareScreen ? 56 : 78)
          .height(this.win.isSmallSquareScreen ? 56 : 78)
          .borderRadius(this.win.isSmallSquareScreen ? 14 : 16)
          .border({ width: 1.5, color: this.store.colors.gridLine })

        Text('SHU友')
          .fontSize(this.win.isSmallSquareScreen ? 24 : 30)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.store.colors.textPrimary)

        Text('鸿蒙个人移植版 · 非学校官方，非原项目完全复刻')
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.store.colors.accent)
          .textAlign(TextAlign.Center)

        Text('上海大学校园数字导视与一站式服务终端')
          .fontSize(this.win.isSmallSquareScreen ? 12 : 13.5)
          .fontColor(this.store.colors.textTertiary)
          .textAlign(TextAlign.Center)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Center)

      // 莫斯科瑞士栅格能力卡
      Column({ space: 0 }) {
        this.featureRow('01', '#1A5FD0', '实时课表与站台导视', '下一站黑盒教室牌、翻牌倒计时与校园地图直达')
        this.featureRow('02', '#D97706', '课程评价与学业仪表', '评分黑盒铭牌、GPA 翻牌与培养方案轨道条')
        this.featureRow('03', '#0D9488', '校园综合换乘枢纽', '空教室 1-12 节矩阵、图书馆预约轴与安全闸口令')
      }
      .width('100%')
      .borderRadius(12)
      .backgroundColor(this.store.colors.surface)
      .border({ width: 1, color: this.store.colors.gridLine })
      .clip(true)
    }
    .width('100%')
  }

  @Builder
  private renderOnboardActionsSection() {
    Column({ space: this.win.isSmallSquareScreen ? 10 : 16 }) {
      // 学籍系统黑盒选择
      Column({ space: 8 }) {
        Text('选择您的学籍身份 · SYSTEM')
          .fontSize(11)
          .fontWeight(FontWeight.Bold)
          .letterSpacing(0.8)
          .fontColor(this.store.colors.textTertiary)
        Row({ space: 10 }) {
          Button('本科生系统')
            .layoutWeight(1)
            .height(42)
            .fontSize(14)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.getSystemBtnText(ShuYoCampusSystem.UNDERGRADUATE))
            .backgroundColor(this.getSystemBtnBg(ShuYoCampusSystem.UNDERGRADUATE))
            .borderRadius(8)
            .border({ width: 1, color: this.store.colors.gridLine })
            .clickEffect(ShuYoMotion.lightClick)
            .onClick(() => {
              this.selectedSystemOnboard = ShuYoCampusSystem.UNDERGRADUATE;
            })
          Button('研究生系统')
            .layoutWeight(1)
            .height(42)
            .fontSize(14)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.getSystemBtnText(ShuYoCampusSystem.GRADUATE))
            .backgroundColor(this.getSystemBtnBg(ShuYoCampusSystem.GRADUATE))
            .borderRadius(8)
            .border({ width: 1, color: this.store.colors.gridLine })
            .clickEffect(ShuYoMotion.lightClick)
            .onClick(() => {
              this.selectedSystemOnboard = ShuYoCampusSystem.GRADUATE;
            })
        }
        .width('100%')
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)

      // Privacy consent checkbox
      Row({ space: 8 }) {
        Checkbox({ name: 'onboard_privacy_agree' })
          .select(this.onboardPrivacyChecked || this.store.privacyPolicyAccepted)
          .selectedColor(this.store.colors.accent)
          .onChange((checked: boolean) => {
            this.onboardPrivacyChecked = checked;
            if (checked) {
              this.store.acceptPrivacyPolicy();
            }
          })
        Text() {
          Span('我已阅读并同意 ')
            .fontSize(12)
            .fontColor(this.store.colors.textSecondary)
          Span('《SHU友 隐私政策》')
            .fontSize(12)
            .fontColor(this.store.colors.accent)
            .onClick(() => {
              this.navStack.pushDestination({ name: 'PrivacyPolicyPage' }).catch(() => {});
            })
          Span('（个人移植版，发布真实课评需单独授权）')
            .fontSize(12)
            .fontColor(this.store.colors.textTertiary)
        }
        .layoutWeight(1)
        .lineHeight(18)
      }
      .width('100%')
      .padding({ left: 4, right: 4 })
      .alignItems(VerticalAlign.Center)

      Column({ space: 10 }) {
        Button('登录上海大学统一身份认证')
          .width('100%')
          .height(48)
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.store.colors.signageBoxText)
          .backgroundColor(this.store.colors.signageBoxBg)
          .borderRadius(9)
          .clickEffect(ShuYoMotion.lightClick)
          .onClick(() => {
            this.openLoginFromOnboard();
          })

        Button('先体验一下（演示模式）')
          .width('100%')
          .height(46)
          .fontSize(14.5)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.store.colors.textPrimary)
          .backgroundColor(this.store.colors.surface)
          .border({ width: 1, color: this.store.colors.borderStrong })
          .borderRadius(9)
          .clickEffect(ShuYoMotion.lightClick)
          .onClick(() => {
            if (!this.ensurePrivacyAcceptedOnboard()) {
              return;
            }
            this.store.enterDemoMode(this.selectedSystemOnboard);
          })
      }
      .width('100%')
      .margin({ top: 4 })
    }
    .width('100%')
  }

  @Builder
  private renderOnboarding() {
    Column({ space: 0 }) {
      ShuYoStationAmbientBar({ barHeight: 4 })

      Scroll() {
        Column() {
          if (this.win.isLargeScreen) {
            Row({ space: 28 }) {
              Column() {
                this.renderOnboardBrandSection()
              }
              .layoutWeight(1)

              Column() {
                this.renderOnboardActionsSection()
              }
              .layoutWeight(1)
              .justifyContent(FlexAlign.Center)
            }
            .width('100%')
            .constraintSize({ maxWidth: 880 })
            .alignItems(VerticalAlign.Center)
            .padding({ top: 32, bottom: 32 })
          } else {
            Column({ space: this.win.isSmallSquareScreen ? 12 : 20 }) {
              this.renderOnboardBrandSection()
              this.renderOnboardActionsSection()
            }
            .width('100%')
            .constraintSize({ maxWidth: this.win.isWideScreen ? 520 : undefined })
            .padding({
              top: this.win.isSmallSquareScreen ? 12 : 28,
              bottom: this.win.isSmallSquareScreen ? 20 : 32
            })
          }
        }
        .width('100%')
        .padding({ left: this.win.pagePaddingH + 6, right: this.win.pagePaddingH + 6 })
        .alignItems(HorizontalAlign.Center)
      }
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.store.colors.background)
  }

  @Builder
  private featureRow(codeText: string, lineColor: string, titleText: string, descText: string) {
    Row({ space: 12 }) {
      ShuYoLineCircleBadge({
        label: codeText,
        badgeColor: lineColor,
        diameter: 26
      })
      Column({ space: 2 }) {
        Text(titleText)
          .fontSize(14)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.store.colors.textPrimary)
        Text(descText)
          .fontSize(11.5)
          .fontColor(this.store.colors.textTertiary)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 13, bottom: 13 })
    .border({ width: { bottom: 0.7 }, color: this.store.colors.gridLine })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  private renderSideNavRail() {
    Column({ space: 8 }) {
      Image($rawfile('images/icon.png'))
        .width(34)
        .height(34)
        .borderRadius(9)
        .border({ width: 0.8, color: this.store.colors.gridLine })
        .margin({ bottom: 8 })

      ForEach(this.store.supportedTabs, (tabId: ShuYoTabId, idx: number) => {
        Column({ space: 3 }) {
          Row()
            .width('64%')
            .height(2.5)
            .borderRadius(1.5)
            .backgroundColor(this.store.activeTabIndex === idx ? this.getTabLineColor(tabId) : Color.Transparent)
            .margin({ bottom: 2 })
          SymbolGlyph(this.getTabSymbolResource(tabId, this.store.activeTabIndex === idx))
            .fontSize(this.win.navIconSize)
            .minFontScale(1)
            .constraintSize({ minWidth: this.win.navIconSize, minHeight: this.win.navIconSize })
            .fontColor([this.store.activeTabIndex === idx
              ? this.getTabLineColor(tabId)
              : this.getTabColor(idx)])
            .symbolEffect(
              this.tabBounceEffect,
              this.getTabBounce(tabId)
            )
          Text(this.getTabLabel(tabId))
            .fontSize(9.5)
            .fontWeight(this.store.activeTabIndex === idx ? FontWeight.Bold : FontWeight.Medium)
            .fontColor(this.getTabColor(idx))
            .fontFeature('"tnum" 1')
            .maxLines(1)
        }
        .width(58)
        .height(64)
        .layoutWeight(0)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
        .borderRadius(10)
        .backgroundColor(this.store.activeTabIndex === idx
          ? (this.store.colors.isDark ? '#24FFFFFF' : '#EBF1F8')
          : Color.Transparent)
        .border({
          width: this.store.activeTabIndex === idx ? 0.7 : 0,
          color: this.store.colors.isDark ? '#2EFFFFFF' : '#CFD8E6'
        })
        .hoverEffect(HoverEffect.Highlight)
        .clickEffect(ShuYoMotion.snappyClick)
        .onClick(() => {
          this.switchTabWithMotion(idx);
        })
      }, (tabId: ShuYoTabId): string => `rail-${tabId}`)
    }
    .width(72)
    .padding({ top: 14, bottom: 14, left: 7, right: 7 })
    .alignItems(HorizontalAlign.Center)
    .borderRadius(14)
    .margin({ left: 10, top: 16, bottom: 16 })
    .backgroundColor(Color.Transparent)
    .backgroundEffect(ShuYoGlass.floatingDockBlur(this.store.colors.isDark))
    .border({
      width: 1,
      color: this.store.colors.isDark ? '#34FFFFFF' : '#CFD8E6'
    })
    .shadow({
      radius: 20,
      color: this.store.colors.isDark ? '#66000000' : '#1A0F172A',
      offsetX: 0,
      offsetY: 6
    })
  }

  @Builder
  private renderBottomDock() {
    Row() {
      Stack({ alignContent: Alignment.Start }) {
        if (this.getActiveDockPillWidth() > 0) {
          Column() {
            // 顶部对应线路色导轨条
            Row()
              .width('64%')
              .height(2.5)
              .borderRadius(1.5)
              .backgroundColor(this.getActiveLineColor())
          }
          .width(this.getActiveDockPillWidth())
          .height(this.win.isSmallSquareScreen ? 38 : 52)
          .borderRadius(this.win.isSmallSquareScreen ? 9 : 10)
          .backgroundColor(this.store.colors.isDark ? '#24FFFFFF' : '#EBF1F8')
          .border({
            width: 0.7,
            color: this.store.colors.isDark ? '#2EFFFFFF' : '#CFD8E6'
          })
          .alignItems(HorizontalAlign.Center)
          .justifyContent(FlexAlign.Start)
          .translate({ x: this.getActiveDockPillOffset() })
          .animation({
            duration: this.store.reducedMotion ? 120 : 280,
            curve: ShuYoMotion.snappySpring
          })
        }

        Row() {
          ForEach(this.store.supportedTabs, (tabId: ShuYoTabId, idx: number) => {
            if (this.win.isSmallSquareScreen) {
              Row({ space: 4 }) {
                SymbolGlyph(this.getTabSymbolResource(tabId, this.store.activeTabIndex === idx))
                  .fontSize(17)
                  .minFontScale(1)
                  .constraintSize({ minWidth: 17, minHeight: 17 })
                  .fontColor([this.store.activeTabIndex === idx
                    ? this.getTabLineColor(tabId)
                    : this.getTabColor(idx)])
                  .symbolEffect(
                    this.tabBounceEffect,
                    this.getTabBounce(tabId)
                  )
                Text(this.getTabLabel(tabId))
                  .fontSize(9.5)
                  .fontWeight(this.store.activeTabIndex === idx ? FontWeight.Bold : FontWeight.Medium)
                  .fontColor(this.getTabColor(idx))
                  .fontFeature('"tnum" 1')
                  .maxLines(1)
              }
              .layoutWeight(1)
              .height(38)
              .justifyContent(FlexAlign.Center)
              .alignItems(VerticalAlign.Center)
              .backgroundColor(Color.Transparent)
              .clickEffect(ShuYoMotion.snappyClick)
              .onClick(() => {
                this.switchTabWithMotion(idx);
              })
            } else {
              Column({ space: 3 }) {
                SymbolGlyph(this.getTabSymbolResource(tabId, this.store.activeTabIndex === idx))
                  .fontSize(21)
                  .minFontScale(1)
                  .constraintSize({ minWidth: 21, minHeight: 21 })
                  .fontColor([this.store.activeTabIndex === idx
                    ? this.getTabLineColor(tabId)
                    : this.getTabColor(idx)])
                  .symbolEffect(
                    this.tabBounceEffect,
                    this.getTabBounce(tabId)
                  )
                  .scale(ShuYoMotion.anchoredBottomScale(
                    this.store.activeTabIndex === idx,
                    this.store.reducedMotion ? 1.0 : 1.08
                  ))
                  .animation({
                    duration: this.store.reducedMotion ? 120 : 220,
                    curve: ShuYoMotion.snappySpring
                  })
                Text(this.getTabLabel(tabId))
                  .fontSize(this.win.isWideScreen ? 10.5 : 9.5)
                  .fontWeight(this.store.activeTabIndex === idx ? FontWeight.Bold : FontWeight.Medium)
                  .fontColor(this.getTabColor(idx))
                  .fontFeature('"tnum" 1')
                  .maxLines(1)
              }
              .layoutWeight(1)
              .height(52)
              .justifyContent(FlexAlign.Center)
              .alignItems(HorizontalAlign.Center)
              .backgroundColor(Color.Transparent)
              .clickEffect(ShuYoMotion.snappyClick)
              .onClick(() => {
                this.switchTabWithMotion(idx);
              })
            }
          }, (tabId: ShuYoTabId): string => tabId)
        }
        .width('100%')
        .height(this.win.isSmallSquareScreen ? 38 : 52)
      }
      .width('100%')
      .height(this.win.isSmallSquareScreen ? 38 : 52)
      .onSizeChange((_oldVal: SizeOptions, newVal: SizeOptions) => {
        const w = Number(newVal.width);
        if (Number.isFinite(w) && w > 0 && Math.abs(w - this.dockInnerWidth) >= 0.5) {
          this.dockInnerWidth = w;
        }
      })
    }
    .height(this.win.isSmallSquareScreen ? 48 : 64)
    .width(this.win.isWideScreen ? '68%' : undefined)
    .constraintSize({ maxWidth: this.win.isWideScreen ? 460 : undefined })
    .borderRadius(this.win.isSmallSquareScreen ? 12 : 14)
    .margin({ left: 14, right: 14, bottom: this.win.isSmallSquareScreen ? 6 : 10 })
    .padding({ left: 6, right: 6 })
    .alignItems(VerticalAlign.Center)
    .backgroundColor(Color.Transparent)
    .backgroundEffect(ShuYoGlass.floatingDockBlur(this.store.colors.isDark))
    .border({
      width: 1,
      color: this.store.colors.isDark ? '#34FFFFFF' : '#CFD8E6'
    })
    .shadow({
      radius: 20,
      color: this.store.colors.isDark ? '#66000000' : '#1A0F172A',
      offsetX: 0,
      offsetY: 6
    })
    .opacity(this.win.isCompactChromeHidden ? 0 : 1)
    .translate({ y: this.win.isCompactChromeHidden ? 72 : 0 })
    .animation({ duration: this.store.reducedMotion ? 120 : 260, curve: ShuYoMotion.snappySpring })
  }

  @Builder
  private renderV092ThemeNoticeOverlay() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#73000000')
        .onClick(() => {
          // 强制用户通过「确认」或「切换主题」按钮关闭
        })

      Column({ space: 0 }) {
        ShuYoStationAmbientBar({ barHeight: 4 })

        Column({ space: 14 }) {
          Row({ space: 8 }) {
            ShuYoRoomBoxBadge({
              text: 'v0.9.2',
              sizeMode: 'compact',
              accentStripeColor: '#1A5FD0'
            })
            Text('新版新主题')
              .fontSize(19)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.store.colors.textPrimary)
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          Text('本版为新尝试的 SHU TRANSIT OS 数字导视主题，灵感源于莫斯科地铁与大阪轨道交通，并融合上海地铁、圣彼得堡/北京地铁配色以及 Solari 翻页屏、列车进站动效等其他交通元素。\n\n欢迎对新主题和风格提出更多改良建议！')
            .fontSize(13.5)
            .lineHeight(21)
            .fontColor(this.store.colors.textSecondary)
            .width('100%')

          Row({ space: 10 }) {
            Button('切换主题')
              .layoutWeight(1)
              .height(42)
              .fontSize(14)
              .fontWeight(FontWeight.Bold)
              .fontColor('#FFFFFF')
              .backgroundColor('#D0312D')
              .borderRadius(9)
              .clickEffect(ShuYoMotion.lightClick)
              .onClick(() => {
                this.showV092ThemeNotice = false;
                this.store.markV092ThemeNoticeSeen();
                if (this.store.hasCompletedOnboarding) {
                  this.navStack.pushDestination({ name: 'SettingsPage' }).catch(() => {});
                } else {
                  this.store.setTheme('blue_light');
                  try {
                    this.getUIContext().getPromptAction().showToast({
                      message: '已切换为经典蓝主题，完成引导后可在「设置与外观」随时调整'
                    });
                  } catch (_err) {
                    // 忽略提示异常
                  }
                }
              })

            Button('确认')
              .layoutWeight(1)
              .height(42)
              .fontSize(14)
              .fontWeight(FontWeight.Bold)
              .fontColor('#FFFFFF')
              .backgroundColor('#1A5FD0')
              .borderRadius(9)
              .clickEffect(ShuYoMotion.lightClick)
              .onClick(() => {
                this.showV092ThemeNotice = false;
                this.store.markV092ThemeNoticeSeen();
              })
          }
          .width('100%')
          .margin({ top: 4 })
        }
        .width('100%')
        .padding({ left: 18, right: 18, top: 16, bottom: 18 })
        .alignItems(HorizontalAlign.Start)
      }
      .width('86%')
      .constraintSize({ maxWidth: 380 })
      .borderRadius(14)
      .backgroundColor(this.store.colors.surface)
      .border({ width: 1, color: this.store.colors.gridLine })
      .clip(true)
      .shadow({
        radius: 28,
        color: '#4D000000',
        offsetX: 0,
        offsetY: 10
      })
    }
    .width('100%')
    .height('100%')
  }

  build() {
    Stack() {
      Navigation(this.navStack) {
      if (!this.store.hasCompletedOnboarding) {
        this.renderOnboarding()
      } else {
        Stack({ alignContent: this.win.useSideNav ? Alignment.Start : Alignment.Bottom }) {
          // 保持 Tabs 始终挂载在子节点 #0，确保折展切换不销毁页面、不丢滚动状态（FOLD-03）
          Tabs({
            barPosition: BarPosition.End,
            index: this.store.activeTabIndex,
            controller: this.tabsController
          }) {
            ForEach(this.store.supportedTabs, (tabId: ShuYoTabId) => {
              TabContent() {
                if (tabId === ShuYoTabId.HOME) {
                  HomeDashboardView({ navStack: this.navStack })
                } else if (tabId === ShuYoTabId.RATE) {
                  if (this.mountedRate || this.getActiveTabId() === ShuYoTabId.RATE) {
                    RateHomeView({ navStack: this.navStack })
                      .onAppear(() => {
                        this.mountedRate = true;
                      })
                  }
                } else if (tabId === ShuYoTabId.PROGRESS) {
                  if (this.mountedProgress || this.getActiveTabId() === ShuYoTabId.PROGRESS) {
                    AcademicProgressView({ navStack: this.navStack })
                      .onAppear(() => {
                        this.mountedProgress = true;
                      })
                  }
                } else {
                  if (this.mountedSchedule || this.getActiveTabId() === ShuYoTabId.SCHEDULE) {
                    AcademicScheduleView({ navStack: this.navStack })
                      .onAppear(() => {
                        this.mountedSchedule = true;
                      })
                  }
                }
              }
              .width('100%')
              .height('100%')
            }, (tabId: ShuYoTabId): string => tabId)
          }
          .barHeight(0)
          .scrollable(false)
          .animationDuration(this.store.reducedMotion ? 120 : 260)
          .onChange((idx: number) => {
            const tabs = this.store.supportedTabs;
            if (idx >= 0 && idx < tabs.length) {
              this.markTabMounted(tabs[idx]);
              if (this.store.activeTabIndex !== idx) {
                this.store.setActiveTabIndex(idx);
              }
            }
          })
          .width('100%')
          .height('100%')
          .padding({ left: this.win.useSideNav ? 88 : 0 })
          .backgroundColor(this.store.colors.background)

          if (this.win.useSideNav) {
            this.renderSideNavRail()
          } else {
            this.renderBottomDock()
          }
        }
        .width('100%')
        .height('100%')
        .backgroundColor(this.store.colors.background)
      }
    }
      .mode(NavigationMode.Stack)
      .hideTitleBar(true)
      .width('100%')
      .height('100%')
      .backgroundColor(this.store.colors.background)

      if (this.showV092ThemeNotice) {
        this.renderV092ThemeNoticeOverlay()
      }
    }
    .width('100%')
    .height('100%')
  }
}
