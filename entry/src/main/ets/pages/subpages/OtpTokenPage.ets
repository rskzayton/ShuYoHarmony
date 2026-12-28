import { ShuYoMotion } from '../../core/ShuYoMotionGlass';
import { ShuYoOtpToken } from '../../models/ShuYoModels';
import { NativeSystemService } from '../../services/NativeSystemService';
import { OtpTokenService } from '../../services/OtpTokenService';
import { ShuYoAppStore } from '../../store/ShuYoAppStore';
import { ShuYoTopBar } from '../../components/ShuYoCommonViews';
import { ShuYoRoomBoxBadge, ShuYoTransitAlertBanner } from '../../components/ShuYoSignageBadges';
import {
  ShuYoFlipCounter,
  ShuYoStationAmbientBar,
  ShuYoStatusPulseDot
} from '../../components/ShuYoTransitMotion';

@Builder
export function OtpTokenPageBuilder(): void {
  OtpTokenPage()
}

@ComponentV2
export struct OtpTokenPage {
  @Local navStack: NavPathStack = new NavPathStack();
  @Local token: ShuYoOtpToken = { code: '------', account: '', remaining: 0, period: 30 };
  @Local isRefreshing: boolean = false;
  @Local errorMsg: string = '';
  private store: ShuYoAppStore = ShuYoAppStore.instance();
  private timerId: number = -1;
  private pendingRefresh: boolean = false;
  private isPageVisible: boolean = true;
  private readonly pulseSlots: number[] = [
    1, 2, 3, 4, 5, 6, 7, 8, 9, 10,
    11, 12, 13, 14, 15, 16, 17, 18, 19, 20,
    21, 22, 23, 24, 25, 26, 27, 28, 29, 30
  ];
  private appVisibilityListener: (inForeground: boolean) => void = (inForeground: boolean) => {
    if (!inForeground) {
      this.stopCountdown();
    } else if (this.isPageVisible) {
      this.startCountdown();
      if (!this.store.isDemoMode) {
        this.refreshToken();
      }
    }
  };

  aboutToAppear(): void {
    this.isPageVisible = true;
    NativeSystemService.addForegroundListener(this.appVisibilityListener);
    if (this.store.isDemoMode) {
      this.token = OtpTokenService.fetchDemoToken();
    }
    this.refreshToken();
    this.startCountdown();
  }

  aboutToDisappear(): void {
    this.isPageVisible = false;
    NativeSystemService.removeForegroundListener(this.appVisibilityListener);
    this.stopCountdown();
  }

  private stopCountdown(): void {
    if (this.timerId !== -1) {
      clearInterval(this.timerId);
      this.timerId = -1;
    }
  }

  private startCountdown(): void {
    if (this.timerId !== -1) {
      return;
    }
    this.timerId = setInterval(() => {
      if (this.token.remaining <= 1) {
        if (this.token.code !== '------' || this.store.isDemoMode) {
          this.refreshToken();
        }
      } else {
        this.token = {
          code: this.token.code,
          account: this.token.account,
          remaining: this.token.remaining - 1,
          period: this.token.period
        };
      }
    }, 1000);
  }

  private async refreshToken(): Promise<void> {
    if (this.isRefreshing) {
      this.pendingRefresh = true;
      return;
    }
    if (this.store.isDemoMode) {
      this.token = OtpTokenService.fetchDemoToken();
      this.errorMsg = '';
      return;
    }
    this.isRefreshing = true;
    try {
      this.token = await OtpTokenService.fetchLiveToken(this.store.useWebVpn);
      this.errorMsg = '';
    } catch (err) {
      const e = err as Error;
      this.errorMsg = e.message.length > 0 ? e.message : '无法获取动态口令，请检查网络或 WebVPN 设置';
      this.token = { code: '------', account: '', remaining: 0, period: 30 };
    } finally {
      this.isRefreshing = false;
      if (this.pendingRefresh) {
        this.pendingRefresh = false;
        this.refreshToken();
      }
    }
  }

  private isCodeCopyable(): boolean {
    return this.store.isDemoMode || (this.errorMsg.length === 0 && this.token.code.length === 6 && this.token.code !== '------');
  }

  private isExpiringSoon(): boolean {
    return this.token.remaining > 0 && this.token.remaining <= 6;
  }

  private getFirstTriplet(): string {
    const c = this.token.code.replace(/\s+/g, '');
    return c.length >= 3 ? c.substring(0, 3) : '---';
  }

  private getSecondTriplet(): string {
    const c = this.token.code.replace(/\s+/g, '');
    return c.length >= 6 ? c.substring(3, 6) : '---';
  }

  private getSlotColor(slotIdx: number): string {
    const total = this.token.period > 0 ? this.token.period : 30;
    const activeThreshold = Math.round((this.token.remaining / total) * 30);
    if (slotIdx > activeThreshold) {
      return this.store.colors.gridLine;
    }
    return this.isExpiringSoon() ? this.store.colors.alertBannerBg : this.store.colors.transitTeal;
  }

  private copyCode(): void {
    if (!this.isCodeCopyable()) {
      this.getUIContext().getPromptAction().showToast({ message: '当前无有效动态口令，无法复制' });
      return;
    }
    const ok = NativeSystemService.copySensitiveToClipboard(this.token.code);
    this.getUIContext().getPromptAction().showToast({
      message: ok ? '已复制动态口令（仅限本机粘贴）' : '复制失败，请稍后重试'
    });
  }

  build() {
    NavDestination() {
      Column({ space: 14 }) {
        ShuYoTopBar({
          headerTitle: '动态口令',
          subtitleText: 'SECURITY GATE · otp.shu.edu.cn',
          lineColor: '#E4002B',
          iconKind: 'otp',
          showBack: true,
          rightLabel: '',
          rightSymbolName: 'refresh',
          onBackTap: () => {
            this.navStack.pop();
          },
          onRightTap: () => {
            this.refreshToken();
          }
        })

        Column({ space: 14 }) {
          if (this.errorMsg.length > 0) {
            ShuYoTransitAlertBanner({
              title: '口令服务暂不可用',
              subtitle: this.errorMsg,
              actionLabel: '重试',
              onActionTap: () => {
                this.refreshToken();
              }
            })
          }

          // 莫斯科安全闸机灯箱终端
          Column({ space: 0 }) {
            ShuYoStationAmbientBar({
              barHeight: 4,
              primaryColor: this.isExpiringSoon() ? '#F5C400' : '#D0312D',
              secondaryColor: this.isExpiringSoon() ? '#D97706' : this.store.colors.transitTeal
            })

            Column({ space: 18 }) {
              Row({ space: 8 }) {
                ShuYoStatusPulseDot({
                  dotColor: this.isExpiringSoon() ? this.store.colors.alertBannerBg : this.store.colors.transitTeal,
                  dotSize: 7,
                  active: this.isCodeCopyable()
                })
                Text(this.token.account.length > 0 ? `ACCOUNT · ${this.token.account}` : 'SHU TOTP TERMINAL')
                  .fontSize(10)
                  .fontWeight(FontWeight.Bold)
                  .letterSpacing(0.9)
                  .fontColor(this.store.colors.textTertiary)
                  .layoutWeight(1)
                ShuYoRoomBoxBadge({
                  text: this.isExpiringSoon() ? 'EXPIRING' : 'LIVE',
                  sizeMode: 'compact',
                  accentStripeColor: this.isExpiringSoon() ? '#F5C400' : this.store.colors.transitTeal
                })
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)

              // 3+3 超大等宽黑盒数码块
              Row({ space: 12 }) {
                Column() {
                  Text(this.getFirstTriplet())
                    .fontSize(38)
                    .fontWeight(FontWeight.Bold)
                    .letterSpacing(4)
                    .fontColor(this.store.colors.signageBoxText)
                    .fontFeature('"tnum" 1')
                    .maxLines(1)
                }
                .layoutWeight(1)
                .height(78)
                .borderRadius(10)
                .backgroundColor(this.store.colors.signageBoxBg)
                .justifyContent(FlexAlign.Center)
                .alignItems(HorizontalAlign.Center)

                Text('·')
                  .fontSize(26)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.store.colors.textMuted)

                Column() {
                  Text(this.getSecondTriplet())
                    .fontSize(38)
                    .fontWeight(FontWeight.Bold)
                    .letterSpacing(4)
                    .fontColor(this.store.colors.signageBoxText)
                    .fontFeature('"tnum" 1')
                    .maxLines(1)
                }
                .layoutWeight(1)
                .height(78)
                .borderRadius(10)
                .backgroundColor(this.store.colors.signageBoxBg)
                .justifyContent(FlexAlign.Center)
                .alignItems(HorizontalAlign.Center)
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)

              // 30 格莫斯科车厢脉冲衰减格
              Row({ space: 2 }) {
                ForEach(this.pulseSlots, (slotIdx: number) => {
                  Row()
                    .layoutWeight(1)
                    .height(8)
                    .borderRadius(1.5)
                    .backgroundColor(this.getSlotColor(slotIdx))
                }, (slotIdx: number): string => `otp-slot-${slotIdx}`)
              }
              .width('100%')

              Row({ space: 8 }) {
                ShuYoFlipCounter({
                  valueText: `${this.token.remaining}`,
                  fontSize: 22,
                  fontColor: this.isExpiringSoon() ? this.store.colors.warning : this.store.colors.textPrimary
                })
                Text('秒后自动刷新')
                  .fontSize(12)
                  .fontColor(this.store.colors.textTertiary)
                Blank()
                if (this.isRefreshing) {
                  LoadingProgress().width(16).height(16).color(this.store.colors.accent)
                }
              }
              .width('100%')
              .alignItems(VerticalAlign.Bottom)

              Button('复制 6 位动态口令')
                .width('100%')
                .height(46)
                .fontSize(14.5)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.isCodeCopyable() ? this.store.colors.signageBoxText : this.store.colors.textMuted)
                .backgroundColor(this.isCodeCopyable() ? this.store.colors.signageBoxBg : this.store.colors.disabledFill)
                .enabled(this.isCodeCopyable())
                .borderRadius(9)
                .clickEffect(ShuYoMotion.lightClick)
                .onClick(() => {
                  this.copyCode();
                })
            }
            .width('100%')
            .padding(18)
          }
          .width('100%')
          .borderRadius(12)
          .backgroundColor(this.store.colors.surface)
          .border({ width: 1, color: this.store.colors.gridLine })
          .clip(true)

          // 安全提示灯箱
          Row({ space: 8 }) {
            ShuYoRoomBoxBadge({ text: 'SAFE', sizeMode: 'compact', accentStripeColor: this.store.colors.transitTeal })
            Text('口令每 30 秒滚动更新，复制时仅限本机安全粘贴。')
              .fontSize(11.5)
              .fontColor(this.store.colors.textTertiary)
              .layoutWeight(1)
          }
          .width('100%')
          .padding(12)
          .borderRadius(10)
          .backgroundColor(this.store.colors.surface)
          .border({ width: 0.8, color: this.store.colors.gridLine })
        }
        .width('100%')
        .padding({ left: 16, right: 16 })
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.store.colors.background)
    }
    .hideTitleBar(true)
    .onReady((ctx: NavDestinationContext) => {
      this.navStack = ctx.pathStack;
    })
  }
}
