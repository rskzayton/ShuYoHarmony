import { ShuYoOtpToken } from '../../models/ShuYoModels';
import { NativeSystemService } from '../../services/NativeSystemService';
import { OtpTokenService } from '../../services/OtpTokenService';
import { ShuYoAppStore } from '../../store/ShuYoAppStore';
import { ShuYoTopBar } from '../../components/ShuYoCommonViews';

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
      // 真实模式下禁止回退展示假口令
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
      Column({ space: 18 }) {
        ShuYoTopBar({
          headerTitle: '动态口令',
          subtitleText: 'otp.shu.edu.cn',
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

        Column({ space: 18 }) {
          Column({ space: 12 }) {
            Text(this.token.account.length > 0 ? `绑定账号：${this.token.account}` : '校园动态密码')
              .fontSize(13)
              .fontColor(this.store.colors.textTertiary)

            Text(OtpTokenService.formatGroupedCode(this.token.code))
              .fontSize(44)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.store.colors.accent)
              .letterSpacing(3)

            Progress({
              value: this.token.remaining,
              total: this.token.period > 0 ? this.token.period : 30,
              type: ProgressType.Linear
            })
              .width('100%')
              .color(this.token.remaining <= 6 ? this.store.colors.warning : this.store.colors.accent)
              .backgroundColor(this.store.colors.surfaceMuted)
              .style({ strokeWidth: 6 })

            Text(`${this.token.remaining} 秒后自动刷新`)
              .fontSize(12)
              .fontColor(this.store.colors.textMuted)

            Button('点击复制动态口令')
              .width('100%')
              .height(44)
              .fontSize(15)
              .fontColor(this.isCodeCopyable() ? this.store.colors.onAccent : this.store.colors.textMuted)
              .backgroundColor(this.isCodeCopyable() ? this.store.colors.accent : this.store.colors.disabledFill)
              .enabled(this.isCodeCopyable())
              .borderRadius(12)
              .margin({ top: 6 })
              .onClick(() => {
                this.copyCode();
              })
          }
          .width('100%')
          .padding(24)
          .borderRadius(18)
          .backgroundColor(this.store.colors.surface)
          .border({ width: 1, color: this.store.colors.border })
          .alignItems(HorizontalAlign.Center)

          Row() {
            Column({ space: 2 }) {
              Text('通过 WebVPN 访问')
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.store.colors.textPrimary)
              Text('校外网络可尝试开启 WebVPN 通道')
                .fontSize(12)
                .fontColor(this.store.colors.textTertiary)
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)

            Toggle({ type: ToggleType.Switch, isOn: this.store.useWebVpn })
              .selectedColor(this.store.colors.accent)
              .onChange((val: boolean) => {
                if (val !== this.store.useWebVpn) {
                  this.store.setUseWebVpn(val);
                  this.refreshToken();
                }
              })
          }
          .width('100%')
          .padding(16)
          .borderRadius(14)
          .backgroundColor(this.store.colors.surface)
          .border({ width: 1, color: this.store.colors.border })

          if (this.errorMsg.length > 0) {
            Text(this.errorMsg)
              .fontSize(12)
              .fontColor(this.store.colors.warning)
              .width('100%')
          }
        }
        .padding({ left: 16, right: 16 })
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.store.colors.background)
    }
    .hideTitleBar(true)
    .onHidden(() => {
      this.isPageVisible = false;
      this.stopCountdown();
    })
    .onShown(() => {
      this.isPageVisible = true;
      if (NativeSystemService.isAppForeground()) {
        this.startCountdown();
      }
      if (this.errorMsg.length > 0 && !this.store.isDemoMode) {
        this.refreshToken();
      }
    })
    .onReady((ctx: NavDestinationContext) => {
      this.navStack = ctx.pathStack;
    })
  }
}
