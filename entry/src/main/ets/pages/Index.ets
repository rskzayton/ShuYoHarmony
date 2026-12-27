import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  ShuYoCampusSystem,
  ShuYoLoginPageParam,
  ShuYoTabId
} from '../models/ShuYoModels';
import { ShuYoGlass, ShuYoMotion } from '../core/ShuYoMotionGlass';
import { ShuYoPrivacyPolicy } from '../core/ShuYoPrivacyPolicy';
import { ShuYoWindowState } from '../core/WindowAdaptiveState';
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
  @Local mountedHome: boolean = true;
  @Local mountedRate: boolean = false;
  @Local mountedProgress: boolean = false;
  @Local mountedSchedule: boolean = false;
  @Local dockInnerWidth: number = 0;
  private store: ShuYoAppStore = ShuYoAppStore.instance();
  private win: ShuYoWindowState = ShuYoWindowState.instance();
  private tabsController: TabsController = new TabsController();

  aboutToAppear(): void {
    try {
      this.store.initIfNeeded();
      if (NativeSystemService.consumePendingLaunchTab() === 'schedule') {
        this.store.switchToScheduleTab();
      }
      this.markTabMounted(this.getActiveTabId());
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

  private switchTabWithMotion(idx: number): void {
    const tabs = this.store.supportedTabs;
    if (idx < 0 || idx >= tabs.length) {
      return;
    }
    this.markTabMounted(tabs[idx]);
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

  private getTabLabel(tabId: ShuYoTabId): string {
    if (tabId === ShuYoTabId.HOME) {
      return '首页';
    }
    if (tabId === ShuYoTabId.RATE) {
      return '课评';
    }
    if (tabId === ShuYoTabId.PROGRESS) {
      return '学业';
    }
    return '日程';
  }

  private getTabColor(idx: number): string {
    return this.store.activeTabIndex === idx
      ? this.store.colors.navSelected
      : this.store.colors.navUnselected;
  }

  private getSystemBtnBg(sys: ShuYoCampusSystem): string {
    return this.selectedSystemOnboard === sys
      ? this.store.colors.selectedFill
      : this.store.colors.surfaceAlt;
  }

  private getSystemBtnText(sys: ShuYoCampusSystem): string {
    return this.selectedSystemOnboard === sys
      ? this.store.colors.onSelectedFill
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
        Image($rawfile('images/icon.png'))
          .width(this.win.isSmallSquareScreen ? 56 : 84)
          .height(this.win.isSmallSquareScreen ? 56 : 84)
          .borderRadius(this.win.isSmallSquareScreen ? 16 : 22)
        Text('SHU友')
          .fontSize(this.win.isSmallSquareScreen ? 24 : 30)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.store.colors.textPrimary)
        Text('鸿蒙个人移植版 · 非学校官方，非原项目完全复刻')
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.store.colors.accent)
          .textAlign(TextAlign.Center)
        Text('基于开源社区 shuosc/ShuYo 移植的上海大学校园服务原生鸿蒙应用')
          .fontSize(this.win.isSmallSquareScreen ? 12 : 13)
          .fontColor(this.store.colors.textTertiary)
          .textAlign(TextAlign.Center)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Center)

      // Feature summary card
      Column({ space: this.win.isSmallSquareScreen ? 8 : 12 }) {
        this.featureRow('课表与日程同步', '教务课表自动同步、周视图展示、自定义课程与分享')
        this.featureRow('课程评价与学业', '查看历届评课统计、成绩 GPA 绩点与培养方案进度')
        this.featureRow('校园工具箱', '空教室查询、校园一卡通、图书馆预约、三校区矢量地图与动态口令')
      }
      .width('100%')
      .padding(this.win.isSmallSquareScreen ? 12 : 16)
      .borderRadius(18)
      .backgroundColor(Color.Transparent)
      .systemMaterial(ShuYoGlass.floatingCardMaterial(this.store.colors.isDark))
    }
    .width('100%')
  }

  @Builder
  private renderOnboardActionsSection() {
    Column({ space: this.win.isSmallSquareScreen ? 10 : 16 }) {
      // Campus system selection
      Column({ space: 8 }) {
        Text('选择您的学籍身份')
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.store.colors.textSecondary)
        Row({ space: 10 }) {
          Button('本科生系统')
            .layoutWeight(1)
            .height(42)
            .fontSize(14)
            .fontColor(this.getSystemBtnText(ShuYoCampusSystem.UNDERGRADUATE))
            .backgroundColor(this.getSystemBtnBg(ShuYoCampusSystem.UNDERGRADUATE))
            .borderRadius(12)
            .clickEffect(ShuYoMotion.lightClick)
            .onClick(() => {
              this.selectedSystemOnboard = ShuYoCampusSystem.UNDERGRADUATE;
            })
          Button('研究生系统')
            .layoutWeight(1)
            .height(42)
            .fontSize(14)
            .fontColor(this.getSystemBtnText(ShuYoCampusSystem.GRADUATE))
            .backgroundColor(this.getSystemBtnBg(ShuYoCampusSystem.GRADUATE))
            .borderRadius(12)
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
          .fontWeight(FontWeight.Medium)
          .fontColor(this.store.colors.onAccent)
          .backgroundColor(this.store.colors.accent)
          .borderRadius(14)
          .clickEffect(ShuYoMotion.lightClick)
          .onClick(() => {
            this.openLoginFromOnboard();
          })

        Button('先体验一下（演示模式）')
          .width('100%')
          .height(46)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.store.colors.textPrimary)
          .backgroundColor(ShuYoGlass.cardSurfaceBg(this.store.colors))
          .border({ width: 1, color: this.store.colors.borderStrong })
          .borderRadius(14)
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
            top: this.win.isSmallSquareScreen ? 12 : 36,
            bottom: this.win.isSmallSquareScreen ? 20 : 32
          })
        }
      }
      .width('100%')
      .padding({ left: this.win.pagePaddingH + 6, right: this.win.pagePaddingH + 6 })
      .alignItems(HorizontalAlign.Center)
    }
    .width('100%')
    .height('100%')
    .linearGradient({
      angle: 165,
      colors: ShuYoGlass.ambientGradientColors(this.store.colors)
    })
    .scrollBar(BarState.Off)
  }

  @Builder
  private featureRow(titleText: string, descText: string) {
    Row({ space: 12 }) {
      SymbolGlyph($r('sys.symbol.checkmark_circle'))
        .fontSize(20)
        .minFontScale(1)
        .constraintSize({ minWidth: 20, minHeight: 20 })
        .flexShrink(0)
        .fontColor([this.store.colors.accent])
      Column({ space: 2 }) {
        Text(titleText)
          .fontSize(14)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.store.colors.textPrimary)
        Text(descText)
          .fontSize(12)
          .fontColor(this.store.colors.textTertiary)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
  }

  @Builder
  private renderSideNavRail() {
    Column({ space: 8 }) {
      Image($rawfile('images/icon.png'))
        .width(34)
        .height(34)
        .borderRadius(9)
        .margin({ bottom: 8 })

      ForEach(this.store.supportedTabs, (tabId: ShuYoTabId, idx: number) => {
        Column({ space: 4 }) {
          SymbolGlyph(this.getTabSymbolResource(tabId, this.store.activeTabIndex === idx))
            .fontSize(this.win.navIconSize)
            .minFontScale(1)
            .constraintSize({ minWidth: this.win.navIconSize, minHeight: this.win.navIconSize })
            .fontColor([this.getTabColor(idx)])
          Text(this.getTabLabel(tabId))
            .fontSize(11)
            .fontWeight(this.store.activeTabIndex === idx ? FontWeight.Bold : FontWeight.Medium)
            .fontColor(this.getTabColor(idx))
        }
        .width(58)
        .height(64)
        .layoutWeight(0)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
        .borderRadius(20)
        .backgroundColor(this.store.activeTabIndex === idx
          ? (this.store.colors.isDark ? '#32FFFFFF' : '#F2FFFFFF')
          : Color.Transparent)
        .border({
          width: this.store.activeTabIndex === idx ? 0.6 : 0,
          color: this.store.colors.isDark ? '#28FFFFFF' : '#CCFFFFFF'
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
    .borderRadius(26)
    .margin({ left: 10, top: 16, bottom: 16 })
    .backgroundColor(Color.Transparent)
    .backgroundEffect(ShuYoGlass.floatingDockBlur(this.store.colors.isDark))
    .border({
      width: 1,
      color: this.store.colors.isDark ? '#38FFFFFF' : '#E6FFFFFF'
    })
    .shadow({
      radius: 24,
      color: this.store.colors.isDark ? '#66000000' : '#1E0F172A',
      offsetX: 0,
      offsetY: 8
    })
  }

  @Builder
  private renderBottomDock() {
    Row() {
      Stack({ alignContent: Alignment.Start }) {
        // 唯一滑动指示胶囊，切换时横向平滑移动，彻底杜绝双阴影同时出现
        if (this.getActiveDockPillWidth() > 0) {
          Row()
            .width(this.getActiveDockPillWidth())
            .height(this.win.isSmallSquareScreen ? 38 : 50)
            .borderRadius(this.win.isSmallSquareScreen ? 19 : 25)
            .backgroundColor(this.store.colors.isDark ? '#32FFFFFF' : '#F2FFFFFF')
            .border({
              width: 0.6,
              color: this.store.colors.isDark ? '#28FFFFFF' : '#CCFFFFFF'
            })
            .shadow({
              radius: 10,
              color: this.store.colors.isDark ? '#3D000000' : '#140F172A',
              offsetX: 0,
              offsetY: 2
            })
            .translate({ x: this.getActiveDockPillOffset() })
            .animation({ duration: 280, curve: ShuYoMotion.snappySpring })
        }

        Row() {
          ForEach(this.store.supportedTabs, (tabId: ShuYoTabId, idx: number) => {
            if (this.win.isSmallSquareScreen) {
              Row({ space: 4 }) {
                SymbolGlyph(this.getTabSymbolResource(tabId, this.store.activeTabIndex === idx))
                  .fontSize(17)
                  .minFontScale(1)
                  .constraintSize({ minWidth: 17, minHeight: 17 })
                  .fontColor([this.getTabColor(idx)])
                Text(this.getTabLabel(tabId))
                  .fontSize(11)
                  .fontWeight(this.store.activeTabIndex === idx ? FontWeight.Bold : FontWeight.Medium)
                  .fontColor(this.getTabColor(idx))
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
              Column({ space: 2 }) {
                SymbolGlyph(this.getTabSymbolResource(tabId, this.store.activeTabIndex === idx))
                  .fontSize(this.win.navIconSize)
                  .minFontScale(1)
                  .constraintSize({ minWidth: this.win.navIconSize, minHeight: this.win.navIconSize })
                  .fontColor([this.getTabColor(idx)])
                  .scale({
                    x: this.store.activeTabIndex === idx ? 1.08 : 1.0,
                    y: this.store.activeTabIndex === idx ? 1.08 : 1.0
                  })
                  .animation({ duration: 220, curve: ShuYoMotion.snappySpring })
                Text(this.getTabLabel(tabId))
                  .fontSize(this.win.isWideScreen ? 11.5 : 10.5)
                  .fontWeight(this.store.activeTabIndex === idx ? FontWeight.Bold : FontWeight.Medium)
                  .fontColor(this.getTabColor(idx))
              }
              .layoutWeight(1)
              .height(50)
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
        .height(this.win.isSmallSquareScreen ? 38 : 50)
      }
      .width('100%')
      .height(this.win.isSmallSquareScreen ? 38 : 50)
      .onSizeChange((_oldVal: SizeOptions, newVal: SizeOptions) => {
        const w = Number(newVal.width);
        if (Number.isFinite(w) && w > 0 && Math.abs(w - this.dockInnerWidth) >= 0.5) {
          this.dockInnerWidth = w;
        }
      })
    }
    .height(this.win.isSmallSquareScreen ? 48 : 62)
    .width(this.win.isWideScreen ? '68%' : '92%')
    .constraintSize({ maxWidth: this.win.isWideScreen ? 460 : 520 })
    .borderRadius(this.win.isSmallSquareScreen ? 24 : 31)
    .margin({ bottom: this.win.isSmallSquareScreen ? 6 : 10 })
    .padding({ left: 8, right: 8 })
    .alignItems(VerticalAlign.Center)
    .backgroundColor(Color.Transparent)
    .backgroundEffect(ShuYoGlass.floatingDockBlur(this.store.colors.isDark))
    .border({
      width: 1,
      color: this.store.colors.isDark ? '#38FFFFFF' : '#E6FFFFFF'
    })
    .shadow({
      radius: 24,
      color: this.store.colors.isDark ? '#66000000' : '#1E0F172A',
      offsetX: 0,
      offsetY: 8
    })
    .opacity(this.win.isCompactChromeHidden ? 0 : 1)
    .translate({ y: this.win.isCompactChromeHidden ? 72 : 0 })
    .animation({ duration: 260, curve: ShuYoMotion.snappySpring })
  }

  build() {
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
          .animationDuration(260)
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
          .linearGradient({
            angle: 165,
            colors: ShuYoGlass.ambientGradientColors(this.store.colors)
          })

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
  }
}
