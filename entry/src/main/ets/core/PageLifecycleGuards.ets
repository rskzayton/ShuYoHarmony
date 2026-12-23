/**
 * 异步请求代次保护器：在页面隐藏、销毁或切换通道时作废在途请求，防止过期响应回写 UI。
 */
export class ShuYoAsyncRequestGuard {
  private active: boolean = true;
  private generation: number = 0;

  activate(): void {
    this.active = true;
  }

  deactivate(): number {
    this.active = false;
    this.generation++;
    return this.generation;
  }

  begin(): number {
    this.generation++;
    return this.generation;
  }

  invalidate(): number {
    this.generation++;
    return this.generation;
  }

  isCurrent(gen: number): boolean {
    return this.active && gen === this.generation;
  }

  isActive(): boolean {
    return this.active;
  }

  currentGeneration(): number {
    return this.generation;
  }
}

/**
 * 上大 AI 页面生命周期事件应执行的副作用指令集合。
 */
export interface ShuYoCampusAiLifecycleAction {
  hasLoginRequired: boolean;
  shouldStartKeepAlive: boolean;
  shouldStopKeepAlive: boolean;
  shouldLaunchSession: boolean;
  shouldRunKeepAliveNow: boolean;
  shouldNotifyWebActive: boolean;
  shouldNotifyWebInactive: boolean;
  recoveredFromLogin: boolean;
}

/**
 * 纯 ArkTS 的上大 AI 页面生命周期状态机，统一协调登录返回恢复、ArkWeb 挂载与前后台保活。
 */
export class ShuYoCampusAiLifecycleState {
  static readonly foregroundResumeKeepAliveThresholdMs: number = 60000;

  isPageVisible: boolean = false;
  isAppForeground: boolean = true;
  hasLoginRequired: boolean = false;
  pendingLoginReturn: boolean = false;
  controllerAttached: boolean = false;
  shouldLoadWhenAttached: boolean = false;
  webReady: boolean = false;
  useWebVpnMode: boolean = true;
  lastKeepAliveAtMs: number = 0;
  lastBackgroundAtMs: number = 0;

  private emptyAction(): ShuYoCampusAiLifecycleAction {
    return {
      hasLoginRequired: this.hasLoginRequired,
      shouldStartKeepAlive: false,
      shouldStopKeepAlive: false,
      shouldLaunchSession: false,
      shouldRunKeepAliveNow: false,
      shouldNotifyWebActive: false,
      shouldNotifyWebInactive: false,
      recoveredFromLogin: false
    };
  }

  isActiveForeground(): boolean {
    return this.isPageVisible && this.isAppForeground && !this.hasLoginRequired;
  }

  shouldTriggerImmediateKeepAlive(nowMs: number): boolean {
    if (this.lastBackgroundAtMs > 0 &&
      nowMs - this.lastBackgroundAtMs >= ShuYoCampusAiLifecycleState.foregroundResumeKeepAliveThresholdMs) {
      return true;
    }
    if (this.lastKeepAliveAtMs > 0 &&
      nowMs - this.lastKeepAliveAtMs >= ShuYoCampusAiLifecycleState.foregroundResumeKeepAliveThresholdMs) {
      return true;
    }
    return false;
  }

  private transitionToLoginRequired(): ShuYoCampusAiLifecycleAction {
    this.hasLoginRequired = true;
    this.pendingLoginReturn = false;
    this.controllerAttached = false;
    this.shouldLoadWhenAttached = false;
    this.webReady = false;
    const action = this.emptyAction();
    action.shouldStopKeepAlive = true;
    return action;
  }

  private recoverFromLogin(): ShuYoCampusAiLifecycleAction {
    this.hasLoginRequired = false;
    this.pendingLoginReturn = false;
    this.webReady = false;
    this.lastBackgroundAtMs = 0;
    const action = this.emptyAction();
    action.recoveredFromLogin = true;
    if (this.controllerAttached) {
      action.shouldLaunchSession = true;
    } else {
      this.shouldLoadWhenAttached = true;
    }
    if (this.useWebVpnMode && this.isAppForeground) {
      action.shouldStartKeepAlive = true;
    }
    return action;
  }

  onAppear(hasAuth: boolean, appInForeground: boolean): ShuYoCampusAiLifecycleAction {
    this.isPageVisible = true;
    this.isAppForeground = appInForeground;
    if (!hasAuth) {
      return this.transitionToLoginRequired();
    }
    this.hasLoginRequired = false;
    this.shouldLoadWhenAttached = !this.controllerAttached;
    const action = this.emptyAction();
    if (this.useWebVpnMode && appInForeground) {
      action.shouldStartKeepAlive = true;
    }
    return action;
  }

  onOpenLogin(): void {
    this.pendingLoginReturn = true;
  }

  onControllerAttached(): ShuYoCampusAiLifecycleAction {
    this.controllerAttached = true;
    const action = this.emptyAction();
    if (!this.hasLoginRequired && this.shouldLoadWhenAttached) {
      this.shouldLoadWhenAttached = false;
      action.shouldLaunchSession = true;
      if (this.useWebVpnMode && this.isActiveForeground()) {
        action.shouldStartKeepAlive = true;
      }
    }
    return action;
  }

  onWebDisappeared(): void {
    this.controllerAttached = false;
  }

  onLoginRequiredFailure(): ShuYoCampusAiLifecycleAction {
    return this.transitionToLoginRequired();
  }

  onPageReady(nowMs: number): ShuYoCampusAiLifecycleAction {
    this.webReady = true;
    this.lastKeepAliveAtMs = nowMs;
    const action = this.emptyAction();
    if (this.useWebVpnMode && this.isActiveForeground()) {
      action.shouldStartKeepAlive = true;
    }
    return action;
  }

  onKeepAliveSuccess(nowMs: number): void {
    this.lastKeepAliveAtMs = nowMs;
  }

  onSwitchNetworkMode(enableWebVpn: boolean): ShuYoCampusAiLifecycleAction {
    this.useWebVpnMode = enableWebVpn;
    const shouldStart = enableWebVpn && this.isActiveForeground();
    const action = this.emptyAction();
    action.shouldStartKeepAlive = shouldStart;
    action.shouldStopKeepAlive = !shouldStart;
    return action;
  }

  onPageShown(hasAuth: boolean, appInForeground: boolean, nowMs: number): ShuYoCampusAiLifecycleAction {
    this.isPageVisible = true;
    this.isAppForeground = appInForeground;
    if (!hasAuth) {
      return this.transitionToLoginRequired();
    }
    if (this.hasLoginRequired || this.pendingLoginReturn) {
      return this.recoverFromLogin();
    }
    const action = this.emptyAction();
    action.shouldNotifyWebActive = this.controllerAttached;
    if (this.useWebVpnMode && this.isAppForeground) {
      action.shouldStartKeepAlive = true;
      if (this.webReady && this.shouldTriggerImmediateKeepAlive(nowMs)) {
        action.shouldRunKeepAliveNow = true;
      }
    }
    this.lastBackgroundAtMs = 0;
    return action;
  }

  onPageHidden(nowMs: number): ShuYoCampusAiLifecycleAction {
    this.isPageVisible = false;
    if (this.lastBackgroundAtMs === 0) {
      this.lastBackgroundAtMs = nowMs;
    }
    const action = this.emptyAction();
    action.shouldStopKeepAlive = true;
    action.shouldNotifyWebInactive = this.controllerAttached;
    return action;
  }

  onAppForegroundChanged(
    inForeground: boolean,
    hasAuth: boolean,
    nowMs: number
  ): ShuYoCampusAiLifecycleAction {
    this.isAppForeground = inForeground;
    if (!inForeground) {
      if (this.lastBackgroundAtMs === 0) {
        this.lastBackgroundAtMs = nowMs;
      }
      const action = this.emptyAction();
      action.shouldStopKeepAlive = true;
      action.shouldNotifyWebInactive = this.controllerAttached;
      return action;
    }
    if (!this.isPageVisible) {
      return this.emptyAction();
    }
    if (!hasAuth) {
      return this.transitionToLoginRequired();
    }
    if (this.hasLoginRequired) {
      return this.recoverFromLogin();
    }
    const action = this.emptyAction();
    action.shouldNotifyWebActive = this.controllerAttached;
    if (this.useWebVpnMode) {
      action.shouldStartKeepAlive = true;
      if (this.webReady && this.shouldTriggerImmediateKeepAlive(nowMs)) {
        action.shouldRunKeepAliveNow = true;
      }
    }
    this.lastBackgroundAtMs = 0;
    return action;
  }

  onDisappear(): ShuYoCampusAiLifecycleAction {
    this.isPageVisible = false;
    this.controllerAttached = false;
    this.shouldLoadWhenAttached = false;
    const action = this.emptyAction();
    action.shouldStopKeepAlive = true;
    return action;
  }
}
