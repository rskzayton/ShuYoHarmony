import { AppStorageV2, display, window } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { BreakpointType } from './BreakpointType';

const DOMAIN = 0x0000;
const TAG = 'ShuYo';

/**
 * 全局响应式窗口断点、折展状态与折痕几何状态管理（基于 @ObservedV2 / AppStorageV2）。
 * 严格遵循：所有派生状态均通过 recomputeDerived() 显式同步，禁止用 plain getter 驱动 UI 分支。
 */
@ObservedV2
export class ShuYoWindowState {
  // 原始窗口与折叠态信号
  @Trace widthBp: WidthBreakpoint = WidthBreakpoint.WIDTH_SM;
  @Trace heightBp: HeightBreakpoint = HeightBreakpoint.HEIGHT_LG;
  @Trace screenWidthVp: number = 360;
  @Trace screenHeightVp: number = 800;
  @Trace windowStatus: number = 1; // window.WindowStatusType.FULL_SCREEN
  @Trace isFoldable: boolean = false;
  @Trace foldStatus: number = 0; // display.FoldStatus.FOLD_STATUS_UNKNOWN
  @Trace foldDisplayMode: number = 0; // display.FoldDisplayMode.FOLD_DISPLAY_MODE_UNKNOWN
  @Trace creaseTopVp: number = 0;
  @Trace creaseHeightVp: number = 0;
  @Trace isCompactChromeHidden: boolean = false;

  // 显式派生的布局状态（供 @ComponentV2 直接响应）
  @Trace isWideScreen: boolean = false;
  @Trace isLargeScreen: boolean = false;
  @Trace isExtraLargeScreen: boolean = false;
  @Trace isSmallSquareScreen: boolean = false;
  @Trace isShortWideScreen: boolean = false;
  @Trace isFloatingWindow: boolean = false;
  @Trace isSplitWindow: boolean = false;
  @Trace useSideNav: boolean = false;
  @Trace isHoverMode: boolean = false;
  @Trace pagePaddingH: number = 16;
  @Trace maxSingleImageHeightVp: number = 190;
  @Trace preferredSheetType: SheetType = SheetType.BOTTOM;
  @Trace popupSheetType: SheetType = SheetType.BOTTOM;
  @Trace titleFontSize: number = 19;
  @Trace navIconSize: number = 21;
  @Trace toolIconSize: number = 22;

  private mainWindow: window.Window | undefined = undefined;
  private resizeTimer: number = -1;
  private isListeningWindowStatus: boolean = false;
  private isListeningFold: boolean = false;
  private sizeChangeCallback: ((size: window.Size) => void) | undefined = undefined;
  private statusChangeCallback: ((status: window.WindowStatusType) => void) | undefined = undefined;
  private foldStatusCallback: ((status: display.FoldStatus) => void) | undefined = undefined;
  private foldModeCallback: ((mode: display.FoldDisplayMode) => void) | undefined = undefined;

  private readonly paddingBreakpoints: BreakpointType<number> = new BreakpointType<number>(16, 20, 24, 28);

  static instance(): ShuYoWindowState {
    return AppStorageV2.connect(ShuYoWindowState, 'ShuYoWindowState', () => new ShuYoWindowState())!;
  }

  /**
   * 折痕厚度安全钳位：禁止超过屏幕对应维度的 35%，超阈值时回退至 8vp 估算值。
   */
  static clampCreaseHeight(rawHeightVp: number, screenHeightVp: number): number {
    if (!Number.isFinite(rawHeightVp) || rawHeightVp <= 0) {
      return 0;
    }
    if (screenHeightVp > 0 && rawHeightVp > screenHeightVp * 0.35) {
      return 8;
    }
    return Math.round(rawHeightVp * 10) / 10;
  }

  /**
   * 根据窗口尺寸计算横向/纵向系统断点兜底值（供单元测试或异常回退使用）。
   */
  static computeWidthBreakpoint(widthVp: number): WidthBreakpoint {
    if (widthVp < 320) {
      return WidthBreakpoint.WIDTH_XS;
    }
    if (widthVp < 600) {
      return WidthBreakpoint.WIDTH_SM;
    }
    if (widthVp < 840) {
      return WidthBreakpoint.WIDTH_MD;
    }
    if (widthVp < 1440) {
      return WidthBreakpoint.WIDTH_LG;
    }
    return WidthBreakpoint.WIDTH_XL;
  }

  static computeHeightBreakpoint(widthVp: number, heightVp: number): HeightBreakpoint {
    if (widthVp <= 0 || heightVp <= 0) {
      return HeightBreakpoint.HEIGHT_LG;
    }
    const ratio = heightVp / widthVp;
    if (ratio < 0.8) {
      return HeightBreakpoint.HEIGHT_SM;
    }
    if (ratio < 1.2) {
      return HeightBreakpoint.HEIGHT_MD;
    }
    return HeightBreakpoint.HEIGHT_LG;
  }

  /**
   * 纯数据更新入口：同步原始状态、派生布局状态与 AppStorage 镜像，便于单元测试覆盖全部形态。
   */
  applyMetrics(
    widthVp: number,
    heightVp: number,
    widthBp: WidthBreakpoint,
    heightBp: HeightBreakpoint,
    windowStatus: number,
    isFoldable: boolean,
    foldStatus: number,
    foldDisplayMode: number,
    creaseTopVp: number,
    creaseHeightVp: number
  ): void {
    const safeW = Number.isFinite(widthVp) && widthVp > 0 ? Math.round(widthVp) : this.screenWidthVp;
    const safeH = Number.isFinite(heightVp) && heightVp > 0 ? Math.round(heightVp) : this.screenHeightVp;
    this.screenWidthVp = safeW;
    this.screenHeightVp = safeH;
    this.widthBp = widthBp;
    this.heightBp = heightBp;
    this.windowStatus = windowStatus;
    this.isFoldable = isFoldable;
    this.foldStatus = foldStatus;
    this.foldDisplayMode = foldDisplayMode;
    this.creaseHeightVp = ShuYoWindowState.clampCreaseHeight(creaseHeightVp, safeH);
    this.creaseTopVp = creaseTopVp > 0 && creaseTopVp < safeH ? Math.round(creaseTopVp * 10) / 10 : 0;

    this.recomputeDerived();
    this.syncToLegacyAppStorage();
  }

  private recomputeDerived(): void {
    this.isFloatingWindow = this.windowStatus === window.WindowStatusType.FLOATING;
    this.isSplitWindow = this.windowStatus === window.WindowStatusType.SPLIT_SCREEN;
    this.isSmallSquareScreen = this.widthBp === WidthBreakpoint.WIDTH_SM &&
      this.heightBp === HeightBreakpoint.HEIGHT_MD;
    this.isShortWideScreen = this.heightBp === HeightBreakpoint.HEIGHT_SM;

    // 悬浮窗模式下自动降级为紧凑单栏布局（SPEC-15）
    this.isWideScreen = !this.isFloatingWindow &&
      (this.widthBp === WidthBreakpoint.WIDTH_MD ||
        this.widthBp === WidthBreakpoint.WIDTH_LG ||
        this.widthBp === WidthBreakpoint.WIDTH_XL);
    this.isLargeScreen = !this.isFloatingWindow &&
      (this.widthBp === WidthBreakpoint.WIDTH_LG || this.widthBp === WidthBreakpoint.WIDTH_XL);
    this.isExtraLargeScreen = !this.isFloatingWindow &&
      this.widthBp === WidthBreakpoint.WIDTH_XL;

    // 宽屏 lg (≥840vp) 切换为左侧竖排导航栏（SPEC-08）
    this.useSideNav = this.isLargeScreen;

    // 半折叠且宽屏进入悬停态布局（FOLD-01/02）
    this.isHoverMode = !this.isFloatingWindow &&
      this.foldStatus === display.FoldStatus.FOLD_STATUS_HALF_FOLDED &&
      this.screenWidthVp >= 500;

    // 离开小方屏/矮屏后自动恢复隐藏的导航栏
    const compactAllowed = this.isSmallSquareScreen ||
      (this.heightBp === HeightBreakpoint.HEIGHT_MD && this.screenHeightVp < 500);
    if (!compactAllowed && this.isCompactChromeHidden) {
      this.isCompactChromeHidden = false;
    }

    // 信息流水平边距 ≤ 20% 屏宽（SPEC-07）
    const basePad = this.paddingBreakpoints.getValue(this.widthBp);
    const maxPad = this.screenWidthVp > 0 ? Math.floor(this.screenWidthVp * 0.2) : basePad;
    this.pagePaddingH = Math.max(12, Math.min(basePad, maxPad));

    // 单图最大高度不超过 50% 屏高（SPEC-02）
    this.maxSingleImageHeightVp = this.screenHeightVp > 0
      ? Math.max(110, Math.min(240, Math.floor(this.screenHeightVp * 0.5)))
      : 190;

    // 宽屏半模态切换为居中/跟手样式（SPEC-14 / bpta-purax-guide）
    this.preferredSheetType = this.isWideScreen ? SheetType.CENTER : SheetType.BOTTOM;
    this.popupSheetType = this.isWideScreen ? SheetType.POPUP : SheetType.BOTTOM;

    // 折叠屏/大屏文字与图标放大倍数严格合规（折叠屏 ≤ 1.2x，平板 ≤ 1.5x）（SPEC-11/12/13）
    this.titleFontSize = this.isSmallSquareScreen
      ? 17
      : (this.isExtraLargeScreen ? 23 : (this.isWideScreen ? 21 : 19));
    this.navIconSize = this.isExtraLargeScreen ? 23 : (this.isWideScreen ? 22 : 21);
    this.toolIconSize = this.isExtraLargeScreen ? 26 : (this.isWideScreen ? 24 : 22);
  }

  private syncToLegacyAppStorage(): void {
    try {
      AppStorage.setOrCreate('currentWidthBreakpoint', this.widthBp);
      AppStorage.setOrCreate('currentHeightBreakpoint', this.heightBp);
      AppStorage.setOrCreate('screenWidthVp', this.screenWidthVp);
      AppStorage.setOrCreate('screenHeightVp', this.screenHeightVp);
      AppStorage.setOrCreate('windowStatus', this.windowStatus);
    } catch (_err) {
      // 单元测试宿主环境中忽略 AppStorage 不可用异常
    }
  }

  setCompactChromeHidden(hidden: boolean): void {
    const compactAllowed = this.isSmallSquareScreen ||
      (this.heightBp === HeightBreakpoint.HEIGHT_MD && this.screenHeightVp < 500);
    if (!compactAllowed) {
      if (this.isCompactChromeHidden) {
        this.isCompactChromeHidden = false;
      }
      return;
    }
    if (this.isCompactChromeHidden !== hidden) {
      this.isCompactChromeHidden = hidden;
    }
  }

  /**
   * 必须在 EntryAbility.onWindowStageCreate 的 loadContent 回调内调用。
   */
  attachWindow(mainWindow: window.Window): void {
    this.detachWindow();
    this.mainWindow = mainWindow;

    let uiContext: UIContext | undefined = undefined;
    try {
      uiContext = mainWindow.getUIContext();
    } catch (_err) {
      uiContext = undefined;
    }

    const readAndApply = (source: string, overrideWidthPx?: number, overrideHeightPx?: number): void => {
      if (this.mainWindow === undefined || uiContext === undefined) {
        return;
      }
      let widthPx = overrideWidthPx ?? 0;
      let heightPx = overrideHeightPx ?? 0;
      if (widthPx <= 0 || heightPx <= 0) {
        try {
          const rect = this.mainWindow.getWindowProperties().windowRect;
          widthPx = rect.width;
          heightPx = rect.height;
        } catch (_err) {
          // 保持已有值
        }
      }
      const widthVp = widthPx > 0 ? uiContext.px2vp(widthPx) : this.screenWidthVp;
      const heightVp = heightPx > 0 ? uiContext.px2vp(heightPx) : this.screenHeightVp;

      let widthBp: WidthBreakpoint = ShuYoWindowState.computeWidthBreakpoint(widthVp);
      let heightBp: HeightBreakpoint = ShuYoWindowState.computeHeightBreakpoint(widthVp, heightVp);
      try {
        widthBp = uiContext.getWindowWidthBreakpoint();
        heightBp = uiContext.getWindowHeightBreakpoint();
      } catch (_err) {
        // 回退至计算断点
      }

      let winStatus: number = this.windowStatus;
      try {
        if (canIUse('SystemCapability.Window.SessionManager')) {
          winStatus = this.mainWindow.getWindowStatus();
        }
      } catch (_err) {
        winStatus = window.WindowStatusType.FULL_SCREEN;
      }

      let foldable = false;
      let foldSt: number = display.FoldStatus.FOLD_STATUS_UNKNOWN;
      let foldMode: number = display.FoldDisplayMode.FOLD_DISPLAY_MODE_UNKNOWN;
      let creaseTopVp = 0;
      let creaseHeightVp = 0;
      try {
        foldable = display.isFoldable();
        if (foldable) {
          foldSt = display.getFoldStatus();
          foldMode = display.getFoldDisplayMode();
          if (foldSt === display.FoldStatus.FOLD_STATUS_HALF_FOLDED) {
            const region = display.getCurrentFoldCreaseRegion();
            if (region !== undefined && region.creaseRects !== undefined && region.creaseRects.length > 0) {
              const rect = region.creaseRects[0];
              creaseTopVp = uiContext.px2vp(rect.top);
              creaseHeightVp = uiContext.px2vp(rect.height);
            }
          }
        }
      } catch (_err) {
        // 非折叠设备或模拟器不支持部分字段时安全降级
      }

      this.applyMetrics(
        widthVp,
        heightVp,
        widthBp,
        heightBp,
        winStatus,
        foldable,
        foldSt,
        foldMode,
        creaseTopVp,
        creaseHeightVp
      );

      hilog.info(
        DOMAIN,
        TAG,
        '%{public}s: %{public}dx%{public}d vp widthBp=%{public}d heightBp=%{public}d status=%{public}d fold=%{public}d mode=%{public}d',
        source,
        this.screenWidthVp,
        this.screenHeightVp,
        this.widthBp,
        this.heightBp,
        this.windowStatus,
        this.foldStatus,
        this.foldDisplayMode
      );
    };

    // 首次读取并记录窗口尺寸（供多形态验证脚本核对）
    readAndApply('Initial window size');

    // 窗口尺寸变化监听（100ms 防抖）
    this.sizeChangeCallback = (size: window.Size) => {
      if (this.resizeTimer >= 0) {
        clearTimeout(this.resizeTimer);
      }
      this.resizeTimer = setTimeout(() => {
        this.resizeTimer = -1;
        readAndApply('windowSizeChange', size.width, size.height);
      }, 100);
    };
    try {
      mainWindow.on('windowSizeChange', this.sizeChangeCallback);
    } catch (_err) {
      this.sizeChangeCallback = undefined;
    }

    // 窗口状态变化监听（分屏/悬浮窗，需 SysCap 检查）
    try {
      if (canIUse('SystemCapability.Window.SessionManager')) {
        this.statusChangeCallback = (status: window.WindowStatusType) => {
          this.windowStatus = status;
          readAndApply('windowStatusChange');
        };
        mainWindow.on('windowStatusChange', this.statusChangeCallback);
        this.isListeningWindowStatus = true;
      }
    } catch (_err) {
      this.statusChangeCallback = undefined;
      this.isListeningWindowStatus = false;
    }

    // 折展状态与显示模式变化监听（仅折叠设备关注）
    try {
      if (display.isFoldable()) {
        this.foldStatusCallback = (_status: display.FoldStatus) => {
          readAndApply('foldStatusChange');
        };
        this.foldModeCallback = (_mode: display.FoldDisplayMode) => {
          readAndApply('foldDisplayModeChange');
        };
        display.on('foldStatusChange', this.foldStatusCallback);
        display.on('foldDisplayModeChange', this.foldModeCallback);
        this.isListeningFold = true;
      }
    } catch (_err) {
      this.foldStatusCallback = undefined;
      this.foldModeCallback = undefined;
      this.isListeningFold = false;
    }
  }

  /**
   * 必须在 EntryAbility.onWindowStageDestroy 中调用，避免监听器泄漏。
   */
  detachWindow(): void {
    if (this.resizeTimer >= 0) {
      clearTimeout(this.resizeTimer);
      this.resizeTimer = -1;
    }
    if (this.mainWindow !== undefined) {
      try {
        if (this.sizeChangeCallback !== undefined) {
          this.mainWindow.off('windowSizeChange', this.sizeChangeCallback);
        }
      } catch (_err) {
        // 忽略解绑异常
      }
      try {
        if (this.isListeningWindowStatus && this.statusChangeCallback !== undefined) {
          this.mainWindow.off('windowStatusChange', this.statusChangeCallback);
        }
      } catch (_err) {
        // 忽略解绑异常
      }
    }
    if (this.isListeningFold) {
      try {
        if (this.foldStatusCallback !== undefined) {
          display.off('foldStatusChange', this.foldStatusCallback);
        }
      } catch (_err) {
        // 忽略解绑异常
      }
      try {
        if (this.foldModeCallback !== undefined) {
          display.off('foldDisplayModeChange', this.foldModeCallback);
        }
      } catch (_err) {
        // 忽略解绑异常
      }
    }
    this.sizeChangeCallback = undefined;
    this.statusChangeCallback = undefined;
    this.foldStatusCallback = undefined;
    this.foldModeCallback = undefined;
    this.isListeningWindowStatus = false;
    this.isListeningFold = false;
    this.mainWindow = undefined;
  }
}
