import { webview } from '@kit.ArkWeb';
import {
  ShuYoAsyncRequestGuard,
  ShuYoCampusAiLifecycleAction,
  ShuYoCampusAiLifecycleState
} from '../../core/PageLifecycleGuards';
import { ShuYoConstants } from '../../core/ShuYoConstants';
import { ShuYoGlass, ShuYoMotion } from '../../core/ShuYoMotionGlass';
import { ShuYoStatusPulseDot } from '../../components/ShuYoTransitMotion';
import { ShuYoLoginPageParam } from '../../models/ShuYoModels';
import {
  CampusAiService,
  ShuYoAiFailure,
  ShuYoAiModelKey,
  ShuYoAiModelSpec
} from '../../services/CampusAiService';
import { ShuYoCookieJar } from '../../services/HttpClientService';
import { NativeSystemService } from '../../services/NativeSystemService';
import { ShuYoAppStore } from '../../store/ShuYoAppStore';
import { ShuYoTopBar } from '../../components/ShuYoCommonViews';

@Builder
export function CampusAiPageBuilder(): void {
  CampusAiPage()
}

@ComponentV2
export struct CampusAiPage {
  @Local navStack: NavPathStack = new NavPathStack();
  @Local selectedModel: ShuYoAiModelKey = 'R1';
  @Local useWebVpnMode: boolean = true;
  @Local isPreparing: boolean = false;
  @Local isWebLoading: boolean = false;
  @Local hasLoginRequired: boolean = false;
  @Local errorMessage: string = '';
  @Local statusText: string = '正在准备校内大模型连接...';
  @Local webReady: boolean = false;

  private store: ShuYoAppStore = ShuYoAppStore.instance();
  private webController: webview.WebviewController = new webview.WebviewController();
  private lifecycleState: ShuYoCampusAiLifecycleState = new ShuYoCampusAiLifecycleState();
  private requestGuard: ShuYoAsyncRequestGuard = new ShuYoAsyncRequestGuard();
  private keepAliveTimerId: number = -1;
  private recoveryCount: number = 0;
  private isRecovering: boolean = false;
  private isKeepAliveRunning: boolean = false;
  private appVisibilityListener: (inForeground: boolean) => void = (inForeground: boolean) => {
    const action = this.lifecycleState.onAppForegroundChanged(
      inForeground,
      this.hasValidAuth(),
      Date.now()
    );
    this.applyLifecycleAction(action);
  };

  aboutToAppear(): void {
    this.requestGuard.activate();
    NativeSystemService.addForegroundListener(this.appVisibilityListener);
    const action = this.lifecycleState.onAppear(
      this.hasValidAuth(),
      NativeSystemService.isAppForeground()
    );
    this.applyLifecycleAction(action);
  }

  aboutToDisappear(): void {
    this.requestGuard.deactivate();
    NativeSystemService.removeForegroundListener(this.appVisibilityListener);
    this.isRecovering = false;
    this.isKeepAliveRunning = false;
    const action = this.lifecycleState.onDisappear();
    this.applyLifecycleAction(action);
  }

  private hasValidAuth(): boolean {
    return !this.store.isDemoMode && ShuYoCookieJar.hasCookie(ShuYoConstants.ssoBaseUrl, 'SHU_OAUTH2');
  }

  private applyLifecycleAction(action: ShuYoCampusAiLifecycleAction): void {
    this.hasLoginRequired = action.hasLoginRequired;
    if (action.hasLoginRequired) {
      this.isPreparing = false;
      this.isWebLoading = false;
      this.webReady = false;
      this.errorMessage = '';
      this.statusText = '请先登录统一身份认证后使用校内大模型';
    }
    if (action.recoveredFromLogin) {
      this.errorMessage = '';
      this.recoveryCount = 0;
      this.webReady = false;
      this.statusText = '登录已恢复，正在连接校内大模型...';
    }
    if (action.shouldStopKeepAlive) {
      this.stopKeepAliveTimer();
    }
    if (action.shouldStartKeepAlive) {
      this.startKeepAliveTimer();
    }
    if (action.shouldNotifyWebInactive) {
      try {
        this.webController.onInactive();
      } catch (_err) {
        // 忽略 ArkWeb 控制器未就绪时的暂停异常
      }
    }
    if (action.shouldNotifyWebActive) {
      try {
        this.webController.onActive();
      } catch (_err) {
        // 忽略 ArkWeb 控制器未就绪时的恢复异常
      }
    }
    if (action.shouldLaunchSession) {
      this.launchModelSession(false);
    } else if (action.shouldRunKeepAliveNow) {
      this.runKeepAliveCheck();
    }
  }

  private startKeepAliveTimer(): void {
    this.stopKeepAliveTimer();
    // 每 4 分钟静默校验并续期 WebVPN 令牌，确保长对话过程中持续可用
    this.keepAliveTimerId = setInterval(() => {
      this.runKeepAliveCheck();
    }, 240000);
  }

  private runKeepAliveCheck(): void {
    if (this.isKeepAliveRunning || !this.useWebVpnMode || !this.lifecycleState.isActiveForeground()) {
      return;
    }
    if (!this.hasValidAuth()) {
      this.applyLifecycleAction(this.lifecycleState.onLoginRequiredFailure());
      return;
    }
    const gen = this.requestGuard.currentGeneration();
    this.isKeepAliveRunning = true;
    CampusAiService.refreshWebVpnKeepAlive(false).then((ok: boolean) => {
      if (!this.requestGuard.isCurrent(gen) ||
        !this.useWebVpnMode ||
        !this.lifecycleState.isActiveForeground()) {
        return;
      }
      if (ok) {
        this.lifecycleState.onKeepAliveSuccess(Date.now());
        if (this.webReady && this.errorMessage.length === 0) {
          this.statusText = `已连接 · ${this.selectedModel === 'R1' ? 'DeepSeek R1' : 'DeepSeek V3'} · WebVPN 保活正常`;
        }
      } else if (!this.hasValidAuth()) {
        this.applyLifecycleAction(this.lifecycleState.onLoginRequiredFailure());
      }
    }).catch(() => {}).finally(() => {
      this.isKeepAliveRunning = false;
    });
  }

  private stopKeepAliveTimer(): void {
    if (this.keepAliveTimerId !== -1) {
      clearInterval(this.keepAliveTimerId);
      this.keepAliveTimerId = -1;
    }
  }

  private showToast(msg: string): void {
    try {
      this.getUIContext().getPromptAction().showToast({ message: msg });
    } catch (_err) {
      // 忽略页面退出后的提示异常
    }
  }

  private openLogin(): void {
    this.lifecycleState.onOpenLogin();
    const param: ShuYoLoginPageParam = { sourceLabel: 'campusAi' };
    this.navStack.pushDestination({ name: 'NativeLoginPage', param: param });
  }

  private async launchModelSession(forceRefreshWebVpn: boolean): Promise<void> {
    if (!this.hasValidAuth()) {
      this.applyLifecycleAction(this.lifecycleState.onLoginRequiredFailure());
      return;
    }

    const gen = this.requestGuard.begin();
    this.hasLoginRequired = false;
    this.errorMessage = '';
    this.isPreparing = true;
    this.isWebLoading = true;
    this.statusText = this.useWebVpnMode
      ? (forceRefreshWebVpn ? '正在刷新 WebVPN 会话并重新认证...' : '正在握手 WebVPN 并静默登录校内大模型...')
      : '正在静默完成统一身份认证（校园网直连）...';

    try {
      const res = await CampusAiService.prepareLaunch(
        this.selectedModel,
        this.useWebVpnMode,
        forceRefreshWebVpn
      );
      if (!this.requestGuard.isCurrent(gen) || !this.lifecycleState.isPageVisible) {
        return;
      }
      this.isPreparing = false;
      if (!res.ok) {
        this.isWebLoading = false;
        if (res.failure === ShuYoAiFailure.LOGIN_REQUIRED) {
          this.applyLifecycleAction(this.lifecycleState.onLoginRequiredFailure());
        }
        this.errorMessage = res.message;
        this.statusText = res.message;
        return;
      }

      if (!this.lifecycleState.controllerAttached) {
        this.lifecycleState.shouldLoadWhenAttached = true;
        return;
      }
      try {
        this.webController.loadUrl(res.targetUrl);
      } catch (_err) {
        this.isWebLoading = false;
        this.errorMessage = '加载校内大模型页面失败，请点击「刷新会话」重试';
        this.statusText = this.errorMessage;
      }
    } catch (_err) {
      if (!this.requestGuard.isCurrent(gen)) {
        return;
      }
      this.isPreparing = false;
      this.isWebLoading = false;
      this.errorMessage = '启动校内大模型失败，请检查网络或切换通道重试';
      this.statusText = this.errorMessage;
    }
  }

  private async handleSessionExpiredRedirect(isWebVpnExpired: boolean): Promise<void> {
    if (this.isRecovering) {
      return;
    }
    if (this.recoveryCount >= 2) {
      this.isWebLoading = false;
      this.errorMessage = isWebVpnExpired
        ? 'WebVPN 会话已多次失效，请点击右上角「刷新会话」或切换「直连」'
        : '大模型授权已多次失效，请点击右上角「刷新会话」或重新登录';
      this.statusText = this.errorMessage;
      return;
    }
    this.isRecovering = true;
    this.recoveryCount++;
    try {
      this.showToast(isWebVpnExpired ? '正在自动续期 WebVPN...' : '正在自动恢复登录会话...');
      await this.launchModelSession(isWebVpnExpired);
    } finally {
      this.isRecovering = false;
    }
  }

  private switchModel(key: ShuYoAiModelKey): void {
    if (this.selectedModel === key && this.errorMessage.length === 0) {
      return;
    }
    this.selectedModel = key;
    this.recoveryCount = 0;
    this.launchModelSession(false);
  }

  private switchNetworkMode(enableWebVpn: boolean): void {
    if (this.useWebVpnMode === enableWebVpn) {
      return;
    }
    this.useWebVpnMode = enableWebVpn;
    this.recoveryCount = 0;
    const action = this.lifecycleState.onSwitchNetworkMode(enableWebVpn);
    this.applyLifecycleAction(action);
    if (!this.hasLoginRequired) {
      this.launchModelSession(false);
    }
  }

  build() {
    NavDestination() {
      Column() {
        ShuYoTopBar({
          headerTitle: '上大 AI (Beta)',
          subtitleText: '校内 DeepSeek · WebVPN 持续访问',
          lineColor: '#14B8A6',
          iconKind: 'ai',
          showBack: true,
          rightLabel: '刷新会话',
          rightSymbolName: '',
          onBackTap: () => {
            this.navStack.pop();
          },
          onRightTap: () => {
            this.recoveryCount = 0;
            this.launchModelSession(this.useWebVpnMode);
          }
        })

        // 模型与网络通道切换栏
        Row({ space: 8 }) {
          Row({ space: 6 }) {
            ForEach(CampusAiService.models, (m: ShuYoAiModelSpec) => {
              Button(m.label)
                .height(30)
                .fontSize(12)
                .fontWeight(this.selectedModel === m.key ? FontWeight.Bold : FontWeight.Medium)
                .fontColor(this.selectedModel === m.key ? this.store.colors.signageBoxText : this.store.colors.textSecondary)
                .backgroundColor(this.selectedModel === m.key ? this.store.colors.signageBoxBg : this.store.colors.chipFill)
                .borderRadius(7)
                .padding({ left: 10, right: 10 })
                .clickEffect(ShuYoMotion.lightClick)
                .onClick(() => {
                  this.switchModel(m.key);
                })
            }, (m: ShuYoAiModelSpec): string => m.key)
          }
          .layoutWeight(1)

          Row({ space: 4 }) {
            Button('WebVPN')
              .height(28)
              .fontSize(11)
              .fontColor(this.useWebVpnMode ? this.store.colors.onSelectedFill : this.store.colors.textSecondary)
              .backgroundColor(this.useWebVpnMode ? this.store.colors.selectedFill : this.store.colors.chipFill)
              .borderRadius(10)
              .padding({ left: 8, right: 8 })
              .onClick(() => {
                this.switchNetworkMode(true);
              })
            Button('直连')
              .height(28)
              .fontSize(11)
              .fontColor(!this.useWebVpnMode ? this.store.colors.onSelectedFill : this.store.colors.textSecondary)
              .backgroundColor(!this.useWebVpnMode ? this.store.colors.selectedFill : this.store.colors.chipFill)
              .borderRadius(10)
              .padding({ left: 8, right: 8 })
              .onClick(() => {
                this.switchNetworkMode(false);
              })
          }
        }
        .width('100%')
        .padding({ left: 14, right: 14, top: 6, bottom: 8 })
        .backgroundColor(this.store.colors.surface)
        .border({ width: { top: 0, bottom: 0.8, left: 0, right: 0 }, color: this.store.colors.border })

        // 莫斯科数字车站风格：极简状态与保活脉冲指示条
        Row({ space: 6 }) {
          if (this.isPreparing || this.isWebLoading) {
            LoadingProgress()
              .width(13)
              .height(13)
              .color(this.store.colors.transitTeal)
          } else {
            ShuYoStatusPulseDot({
              dotColor: this.errorMessage.length > 0 || this.hasLoginRequired
                ? this.store.colors.alertBannerBg
                : this.store.colors.transitTeal,
              dotSize: 6.5,
              active: this.errorMessage.length === 0 && !this.hasLoginRequired
            })
          }
          Text(this.statusText)
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.errorMessage.length > 0 ? this.store.colors.danger : this.store.colors.textSecondary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
          if (this.errorMessage.length > 0 && !this.hasLoginRequired) {
            Text('重试')
              .fontSize(11)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.store.colors.signageBoxText)
              .padding({ left: 8, right: 8, top: 2, bottom: 2 })
              .borderRadius(5)
              .backgroundColor(this.store.colors.signageBoxBg)
              .onClick(() => {
                this.recoveryCount = 0;
                this.launchModelSession(this.useWebVpnMode);
              })
          }
        }
        .width('100%')
        .padding({ left: 14, right: 14, top: 6, bottom: 6 })
        .linearGradient({
          angle: 90,
          colors: ShuYoGlass.stationWelcomeGradient(this.store.colors)
        })

        if (this.hasLoginRequired) {
          Column({ space: 14 }) {
            SymbolGlyph($r('sys.symbol.info_circle'))
              .fontSize(42)
              .minFontScale(1)
              .fontColor([this.store.colors.accent])
            Text('需要先登录校园账号')
              .fontSize(17)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.store.colors.textPrimary)
            Text('校内 DeepSeek 大模型（ds.shu.edu.cn）通过上海大学统一身份认证鉴权，登录后将自动通过 WebVPN 提供免密持续访问。')
              .fontSize(13)
              .lineHeight(20)
              .textAlign(TextAlign.Center)
              .fontColor(this.store.colors.textSecondary)
              .padding({ left: 18, right: 18 })
            Button('去登录统一身份认证')
              .height(42)
              .fontSize(14)
              .fontColor(this.store.colors.onAccent)
              .backgroundColor(this.store.colors.accent)
              .borderRadius(12)
              .padding({ left: 24, right: 24 })
              .onClick(() => {
                this.openLogin();
              })
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
          .alignItems(HorizontalAlign.Center)
          .padding(24)
        } else {
          Stack() {
            Web({ src: 'about:blank', controller: this.webController })
              .javaScriptAccess(true)
              .domStorageAccess(true)
              .databaseAccess(true)
              .fileAccess(false)
              .geolocationAccess(false)
              .mixedMode(MixedMode.None)
              .onControllerAttached(() => {
                try {
                  this.webController.setCustomUserAgent(ShuYoConstants.userAgent);
                } catch (_err) {
                  // 忽略自定义 UA 设置异常
                }
                const action = this.lifecycleState.onControllerAttached();
                this.applyLifecycleAction(action);
              })
              .onDisAppear(() => {
                this.lifecycleState.onWebDisappeared();
              })
              .onLoadIntercept((event: OnLoadInterceptEvent): boolean => {
                const reqUrl = event.data.getRequestUrl().trim();
                if (reqUrl.length === 0 ||
                  reqUrl === 'about:blank' ||
                  reqUrl.startsWith('blob:') ||
                  reqUrl.startsWith('data:')) {
                  return false;
                }
                if (CampusAiService.isWebVpnLoginRedirect(reqUrl)) {
                  this.handleSessionExpiredRedirect(true);
                  return true;
                }
                if (CampusAiService.isSsoAuthorizeRedirect(reqUrl)) {
                  this.handleSessionExpiredRedirect(false);
                  return true;
                }
                if (CampusAiService.isAllowedWebViewUrl(reqUrl)) {
                  return false;
                }
                // 仅当用户主动点击回答中的外部链接时才拉起外部浏览器，严禁自动重定向跳出 ShuYo
                if (event.data.isRequestGesture() &&
                  !event.data.isRedirect() &&
                  reqUrl.toLowerCase().startsWith('https://')) {
                  NativeSystemService.openExternalUrl(reqUrl, this.getUIContext());
                }
                return true;
              })
              .onPageEnd((event: OnPageEndEvent) => {
                this.isWebLoading = false;
                if (event.url === 'about:blank') {
                  return;
                }
                if (CampusAiService.isAiAgentPageUrl(event.url)) {
                  this.webReady = true;
                  this.recoveryCount = 0;
                  this.errorMessage = '';
                  this.applyLifecycleAction(this.lifecycleState.onPageReady(Date.now()));
                  const modelName = this.selectedModel === 'R1' ? 'DeepSeek R1' : 'DeepSeek V3';
                  const chText = this.useWebVpnMode ? 'WebVPN 持续保活中' : '校园网直连';
                  this.statusText = event.url.includes('/chat/share')
                    ? `已就绪 · ${modelName} · ShuYo 内置对话（${chText}）`
                    : `已连接 · ${modelName} · ${chText}`;
                } else if (this.errorMessage.length === 0) {
                  this.statusText = '正在加载校内对话页面...';
                }
              })
              .onErrorReceive((event: OnErrorReceiveEvent) => {
                if (event.request.isMainFrame()) {
                  this.isWebLoading = false;
                  const errMsg = event.error.getErrorInfo();
                  this.errorMessage = `连接异常：${errMsg.length > 0 ? errMsg : '请切换 WebVPN / 直连重试'}`;
                  this.statusText = this.errorMessage;
                }
              })
              .width('100%')
              .height('100%')

            if (this.isPreparing) {
              Column({ space: 12 }) {
                LoadingProgress()
                  .width(34)
                  .height(34)
                  .color(this.store.colors.accent)
                Text(this.statusText)
                  .fontSize(13)
                  .fontColor(this.store.colors.textSecondary)
                Text('内容由上海大学本地大模型提供，仅供参考')
                  .fontSize(11)
                  .fontColor(this.store.colors.textMuted)
              }
              .width('100%')
              .height('100%')
              .justifyContent(FlexAlign.Center)
              .alignItems(HorizontalAlign.Center)
              .backgroundColor(ShuYoGlass.cardSurfaceBg(this.store.colors))
            }
          }
          .width('100%')
          .layoutWeight(1)
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.store.colors.background)
    }
    .hideTitleBar(true)
    .onShown(() => {
      const action = this.lifecycleState.onPageShown(
        this.hasValidAuth(),
        NativeSystemService.isAppForeground(),
        Date.now()
      );
      this.applyLifecycleAction(action);
    })
    .onHidden(() => {
      this.requestGuard.invalidate();
      this.isPreparing = false;
      const action = this.lifecycleState.onPageHidden(Date.now());
      this.applyLifecycleAction(action);
    })
    .onReady((ctx: NavDestinationContext) => {
      this.navStack = ctx.pathStack;
    })
  }
}
