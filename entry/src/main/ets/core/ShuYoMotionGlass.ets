import { curves, uiMaterial } from '@kit.ArkUI';
import { ShuYoColorPalette } from './ShuYoTheme';

/**
 * Shared HarmonyOS flagship spring curves, tactile click feedback,
 * and container enter/sheet transitions for ShuYoHarmony.
 */
export class ShuYoMotion {
  static readonly springCurve: ICurve = curves.springCurve(0, 1, 228, 28);
  static readonly snappySpring: ICurve = curves.springCurve(0, 1, 320, 32);
  static readonly gentleSpring: ICurve = curves.springCurve(0, 1, 180, 26);
  // 大阪站台多语译文逐行亮起节奏：30fps 下约隔 2 帧 (≈64ms)
  static readonly staggerStepMs: number = 64;

  static readonly lightClick: ClickEffect = {
    level: ClickEffectLevel.LIGHT,
    scale: 0.96
  };

  static readonly snappyClick: ClickEffect = {
    level: ClickEffectLevel.LIGHT,
    scale: 0.92
  };

  static cardEnterTransition(delayMs: number = 0): TransitionEffect {
    return TransitionEffect.OPACITY
      .combine(TransitionEffect.translate({ y: 12 }))
      .combine(TransitionEffect.scale({ x: 0.97, y: 0.97 }))
      .animation({
        duration: 320,
        delay: delayMs,
        curve: ShuYoMotion.springCurve
      });
  }

  /**
   * 四层错峰转场（底板 0ms → 编号/图标 40ms → 主标题 80ms → 元数据逐行 +64ms，整体 ≤ 680ms）。
   */
  static staggeredLayerTransition(layer: number, reducedMotion: boolean = false): TransitionEffect {
    if (reducedMotion) {
      return TransitionEffect.OPACITY.animation({
        duration: 120,
        curve: Curve.EaseOut
      });
    }
    if (layer <= 0) {
      return TransitionEffect.OPACITY
        .combine(TransitionEffect.scale({ x: 0.985, y: 0.985 }))
        .animation({
          duration: 280,
          delay: 0,
          curve: ShuYoMotion.springCurve
        });
    }
    if (layer === 1) {
      return TransitionEffect.OPACITY
        .combine(TransitionEffect.translate({ y: 6 }))
        .combine(TransitionEffect.scale({ x: 0.94, y: 0.94 }))
        .animation({
          duration: 280,
          delay: 40,
          curve: ShuYoMotion.snappySpring
        });
    }
    if (layer === 2) {
      return TransitionEffect.OPACITY
        .combine(TransitionEffect.translate({ y: 8 }))
        .animation({
          duration: 300,
          delay: 80,
          curve: ShuYoMotion.springCurve
        });
    }
    const lineDelay = Math.min(340, 140 + (layer - 3) * ShuYoMotion.staggerStepMs);
    return TransitionEffect.OPACITY
      .combine(TransitionEffect.translate({ y: 6 }))
      .animation({
        duration: 280,
        delay: lineDelay,
        curve: ShuYoMotion.gentleSpring
      });
  }

  /**
   * 锚点固定 + 局部内容轻滑切换（用于周次切换、校区切换、冷知识换条、余额水合）。
   */
  static anchorContentTransition(reducedMotion: boolean = false): TransitionEffect {
    if (reducedMotion) {
      return TransitionEffect.OPACITY.animation({
        duration: 120,
        curve: Curve.EaseOut
      });
    }
    return TransitionEffect.OPACITY
      .combine(TransitionEffect.translate({ x: 10 }))
      .animation({
        duration: 240,
        curve: ShuYoMotion.gentleSpring
      });
  }

  /**
   * 底部锚点景深缩放（复刻大阪车头从隧道底部驶出感）。
   */
  static anchoredBottomScale(active: boolean, activeScale: number = 1.1): ScaleOptions {
    const s = active ? activeScale : 1.0;
    return {
      x: s,
      y: s,
      centerX: '50%',
      centerY: '88%'
    };
  }

  static sheetCardTransition(): TransitionEffect {
    return TransitionEffect.OPACITY
      .combine(TransitionEffect.move(TransitionEdge.BOTTOM))
      .animation({
        duration: 280,
        curve: ShuYoMotion.springCurve
      });
  }
}

/**
 * Cached HarmonyOS ImmersiveMaterial singletons (API 26) and translucent
 * liquid/frosted glass tokens so RenderService reuses caches cleanly.
 */
export class ShuYoGlass {
  private static dockLight: uiMaterial.Material | undefined = undefined;
  private static dockDark: uiMaterial.Material | undefined = undefined;
  private static buttonLight: uiMaterial.Material | undefined = undefined;
  private static buttonDark: uiMaterial.Material | undefined = undefined;
  private static cardLight: uiMaterial.Material | undefined = undefined;
  private static cardDark: uiMaterial.Material | undefined = undefined;
  private static sheetUltraThick: uiMaterial.Material | undefined = undefined;
  private static toastThin: uiMaterial.Material | undefined = undefined;

  static floatingDockMaterial(isDark: boolean): uiMaterial.Material {
    if (isDark) {
      if (ShuYoGlass.dockDark === undefined) {
        ShuYoGlass.dockDark = new uiMaterial.ImmersiveMaterial({
          style: uiMaterial.ImmersiveStyle.THIN,
          materialColor: '#55141A22',
          applyShadow: true,
          interactive: false,
          lightEffect: { color: undefined }
        });
      }
      return ShuYoGlass.dockDark;
    }
    if (ShuYoGlass.dockLight === undefined) {
      ShuYoGlass.dockLight = new uiMaterial.ImmersiveMaterial({
        style: uiMaterial.ImmersiveStyle.THIN,
        materialColor: '#78FFFFFF',
        applyShadow: true,
        interactive: false,
        lightEffect: { color: undefined }
      });
    }
    return ShuYoGlass.dockLight;
  }

  static interactiveButtonMaterial(isDark: boolean): uiMaterial.Material {
    if (isDark) {
      if (ShuYoGlass.buttonDark === undefined) {
        ShuYoGlass.buttonDark = new uiMaterial.ImmersiveMaterial({
          style: uiMaterial.ImmersiveStyle.ULTRA_THIN,
          materialColor: '#441B232E',
          applyShadow: true,
          interactive: true,
          lightEffect: { color: undefined }
        });
      }
      return ShuYoGlass.buttonDark;
    }
    if (ShuYoGlass.buttonLight === undefined) {
      ShuYoGlass.buttonLight = new uiMaterial.ImmersiveMaterial({
        style: uiMaterial.ImmersiveStyle.ULTRA_THIN,
        materialColor: '#66FFFFFF',
        applyShadow: true,
        interactive: true,
        lightEffect: { color: undefined }
      });
    }
    return ShuYoGlass.buttonLight;
  }

  static floatingCardMaterial(isDark: boolean): uiMaterial.Material {
    if (isDark) {
      if (ShuYoGlass.cardDark === undefined) {
        ShuYoGlass.cardDark = new uiMaterial.ImmersiveMaterial({
          style: uiMaterial.ImmersiveStyle.REGULAR,
          materialColor: '#70151B22',
          applyShadow: true,
          interactive: false,
          lightEffect: { color: undefined }
        });
      }
      return ShuYoGlass.cardDark;
    }
    if (ShuYoGlass.cardLight === undefined) {
      ShuYoGlass.cardLight = new uiMaterial.ImmersiveMaterial({
        style: uiMaterial.ImmersiveStyle.REGULAR,
        materialColor: '#90FFFFFF',
        applyShadow: true,
        interactive: false,
        lightEffect: { color: undefined }
      });
    }
    return ShuYoGlass.cardLight;
  }

  static sheetMaterial(): uiMaterial.Material {
    if (ShuYoGlass.sheetUltraThick === undefined) {
      ShuYoGlass.sheetUltraThick = new uiMaterial.ImmersiveMaterial({
        style: uiMaterial.ImmersiveStyle.ULTRA_THICK
      });
    }
    return ShuYoGlass.sheetUltraThick;
  }

  static toastMaterial(): uiMaterial.Material {
    if (ShuYoGlass.toastThin === undefined) {
      ShuYoGlass.toastThin = new uiMaterial.ImmersiveMaterial({
        style: uiMaterial.ImmersiveStyle.THIN
      });
    }
    return ShuYoGlass.toastThin;
  }

  static blurColorMode(isDark: boolean): ThemeColorMode {
    return isDark ? ThemeColorMode.DARK : ThemeColorMode.LIGHT;
  }

  static ambientGradientColors(colors: ShuYoColorPalette): [ResourceColor, number][] {
    if (colors.isDark) {
      return [
        ['#0F1824', 0.0],
        [colors.background, 0.42],
        ['#0E151D', 1.0]
      ];
    }
    return [
      ['#EEF5FF', 0.0],
      [colors.background, 0.38],
      ['#F2F7FB', 1.0]
    ];
  }

  /**
   * 莫斯科数字车站圆柱屏迎宾柔光渐变（蒂芙尼青 + 校蓝极清透过渡）。
   */
  static stationWelcomeGradient(colors: ShuYoColorPalette): [ResourceColor, number][] {
    if (colors.isDark) {
      return [
        ['#0D2930', 0.0],
        ['#0E1D2F', 0.55],
        ['#111923', 1.0]
      ];
    }
    return [
      ['#E2FAF6', 0.0],
      ['#E8F2FF', 0.58],
      ['#F4F8FD', 1.0]
    ];
  }

  static cardSurfaceBg(colors: ShuYoColorPalette): string {
    return colors.isDark ? '#CC171C22' : '#E6FFFFFF';
  }

  static cardGlassBorder(colors: ShuYoColorPalette): string {
    return colors.isDark ? '#2EFFFFFF' : '#B8FFFFFF';
  }

  static floatingDockBlur(isDark: boolean): BackgroundEffectOptions {
    return {
      radius: 28,
      saturation: isDark ? 1.45 : 1.65,
      brightness: isDark ? 0.92 : 1.06,
      color: isDark ? '#B8151B24' : '#B8FFFFFF'
    };
  }

  static floatingCardBlur(isDark: boolean): BackgroundEffectOptions {
    return {
      radius: 22,
      saturation: isDark ? 1.35 : 1.5,
      brightness: isDark ? 0.94 : 1.04,
      color: isDark ? '#C8161C24' : '#D2FFFFFF'
    };
  }
}
