import { ShuYoNumericParts, ShuYoSignageHelpers } from '../core/ShuYoSignageHelpers';
import { ShuYoAppStore } from '../store/ShuYoAppStore';
import { ShuYoLineCircleBadge, ShuYoRoomBoxBadge } from './ShuYoSignageBadges';

/**
 * 复用 4 组 NumericTextTransition 单例，避免每次 build() 创建临时过渡对象。
 */
class ShuYoFlipTransitionCache {
  private static downBlur: NumericTextTransition | undefined = undefined;
  private static downPlain: NumericTextTransition | undefined = undefined;
  private static upBlur: NumericTextTransition | undefined = undefined;
  private static upPlain: NumericTextTransition | undefined = undefined;

  static get(flipUp: boolean, enableBlur: boolean): NumericTextTransition {
    if (flipUp) {
      if (enableBlur) {
        if (ShuYoFlipTransitionCache.upBlur === undefined) {
          ShuYoFlipTransitionCache.upBlur = new NumericTextTransition({
            flipDirection: FlipDirection.UP,
            enableBlur: true
          });
        }
        return ShuYoFlipTransitionCache.upBlur;
      }
      if (ShuYoFlipTransitionCache.upPlain === undefined) {
        ShuYoFlipTransitionCache.upPlain = new NumericTextTransition({
          flipDirection: FlipDirection.UP,
          enableBlur: false
        });
      }
      return ShuYoFlipTransitionCache.upPlain;
    }
    if (enableBlur) {
      if (ShuYoFlipTransitionCache.downBlur === undefined) {
        ShuYoFlipTransitionCache.downBlur = new NumericTextTransition({
          flipDirection: FlipDirection.DOWN,
          enableBlur: true
        });
      }
      return ShuYoFlipTransitionCache.downBlur;
    }
    if (ShuYoFlipTransitionCache.downPlain === undefined) {
      ShuYoFlipTransitionCache.downPlain = new NumericTextTransition({
        flipDirection: FlipDirection.DOWN,
        enableBlur: false
      });
    }
    return ShuYoFlipTransitionCache.downPlain;
  }
}

/**
 * 莫斯科站台翻牌数字组件：
 * 利用 HarmonyOS API 26 原生 NumericTextTransition 实现硬件级翻牌效果，
 * 并通过 @Computed 缓存单次拆分结果与单例过渡对象，消除热路径分配。
 */
@ComponentV2
export struct ShuYoFlipCounter {
  @Param valueText: string = '0';
  @Param fontSize: number = 28;
  @Param suffixFontSize: number = 0;
  @Param fontColor: string = '';
  @Param fontWeight: FontWeight = FontWeight.Bold;
  @Param flipUp: boolean = false;
  @Param enableBlur: boolean = true;
  @Param replayTrigger: number = 0;
  @Local overrideIntPart: string = '';
  private store: ShuYoAppStore = ShuYoAppStore.instance();
  private replayTimerId: number = -1;
  private isAlive: boolean = false;

  aboutToAppear(): void {
    this.isAlive = true;
  }

  aboutToDisappear(): void {
    this.isAlive = false;
    if (this.replayTimerId !== -1) {
      clearTimeout(this.replayTimerId);
      this.replayTimerId = -1;
    }
  }

  @Monitor('replayTrigger')
  onReplayChanged(): void {
    if (!this.isAlive || this.store.reducedMotion || !this.parts.hasInteger) {
      return;
    }
    const targetInt = this.parts.intPart;
    if (targetInt === '0') {
      return;
    }
    if (this.replayTimerId !== -1) {
      clearTimeout(this.replayTimerId);
      this.replayTimerId = -1;
    }
    this.overrideIntPart = '0';
    this.replayTimerId = setTimeout(() => {
      this.replayTimerId = -1;
      if (this.isAlive) {
        this.overrideIntPart = '';
      }
    }, 40);
  }

  private getResolvedColor(): string {
    return this.fontColor.length > 0 ? this.fontColor : this.store.colors.textPrimary;
  }

  private getSuffixSize(): number {
    return this.suffixFontSize > 0 ? this.suffixFontSize : Math.round(this.fontSize * 0.62);
  }

  @Computed
  get parts(): ShuYoNumericParts {
    return ShuYoSignageHelpers.splitNumericForFlip(this.valueText);
  }

  private getTransition(): NumericTextTransition | undefined {
    if (this.store.reducedMotion) {
      return undefined;
    }
    return ShuYoFlipTransitionCache.get(this.flipUp, this.enableBlur);
  }

  build() {
    if (this.parts.hasInteger) {
      Row({ space: 0 }) {
        if (this.parts.prefix.length > 0) {
          Text(this.parts.prefix)
            .fontSize(this.getSuffixSize())
            .fontWeight(this.fontWeight)
            .fontColor(this.getResolvedColor())
            .fontFeature('"tnum" 1')
            .maxLines(1)
            .padding({ right: 1 })
        }
        Text(this.overrideIntPart.length > 0 ? this.overrideIntPart : this.parts.intPart)
          .fontSize(this.fontSize)
          .fontWeight(this.fontWeight)
          .fontColor(this.getResolvedColor())
          .fontFeature('"tnum" 1')
          .maxLines(1)
          .contentTransition(this.getTransition())
        if (this.parts.suffix.length > 0) {
          Text(this.parts.suffix)
            .fontSize(this.getSuffixSize())
            .fontWeight(this.fontWeight)
            .fontColor(this.getResolvedColor())
            .fontFeature('"tnum" 1')
            .maxLines(1)
        }
      }
      .alignItems(VerticalAlign.Bottom)
      .flexShrink(0)
    } else {
      Text(this.valueText)
        .fontSize(this.fontSize)
        .fontWeight(this.fontWeight)
        .fontColor(this.getResolvedColor())
        .fontFeature('"tnum" 1')
        .maxLines(1)
        .flexShrink(0)
    }
  }
}

/**
 * 莫斯科数字车站圆柱屏低频流光顶轨：
 * 退后台、所在 Tab 隐藏或开启减弱动效时立刻停止定时器，实现零后台功耗。
 */
@ComponentV2
export struct ShuYoStationAmbientBar {
  @Param barHeight: number = 3;
  @Param primaryColor: string = '';
  @Param secondaryColor: string = '';
  @Param active: boolean = true;
  @Local sweepProgress: number = -0.35;
  @Local barWidth: number = 320;
  private store: ShuYoAppStore = ShuYoAppStore.instance();
  private initTimerId: number = -1;
  private sweepTimerId: number = -1;
  private isAlive: boolean = false;

  @Computed
  get ambientActive(): boolean {
    return this.active && this.store.canRunAmbientMotion;
  }

  aboutToAppear(): void {
    this.isAlive = true;
    this.syncSweepLoop();
  }

  aboutToDisappear(): void {
    this.isAlive = false;
    this.stopSweepLoop();
  }

  @Monitor('ambientActive')
  onAmbientActiveChanged(): void {
    if (this.isAlive) {
      this.syncSweepLoop();
    }
  }

  private stopSweepLoop(): void {
    if (this.initTimerId !== -1) {
      clearTimeout(this.initTimerId);
      this.initTimerId = -1;
    }
    if (this.sweepTimerId !== -1) {
      clearInterval(this.sweepTimerId);
      this.sweepTimerId = -1;
    }
  }

  private runOneSweep(): void {
    if (!this.isAlive || !this.ambientActive) {
      this.sweepProgress = 0;
      return;
    }
    this.sweepProgress = -0.35;
    try {
      this.getUIContext().animateTo(
        {
          duration: 2400,
          curve: Curve.FastOutSlowIn
        },
        () => {
          if (this.isAlive) {
            this.sweepProgress = 1.15;
          }
        }
      );
    } catch (_err) {
      this.sweepProgress = 0;
    }
  }

  private syncSweepLoop(): void {
    this.stopSweepLoop();
    if (!this.ambientActive) {
      this.sweepProgress = -0.35;
      return;
    }
    this.initTimerId = setTimeout(() => {
      this.initTimerId = -1;
      if (this.isAlive && this.ambientActive) {
        this.runOneSweep();
      }
    }, 180);
    this.sweepTimerId = setInterval(() => {
      if (!this.isAlive || !this.ambientActive) {
        this.stopSweepLoop();
        return;
      }
      this.runOneSweep();
    }, 3600);
  }

  private getStartColor(): string {
    return this.primaryColor.length > 0 ? this.primaryColor : this.store.colors.transitTeal;
  }

  private getEndColor(): string {
    return this.secondaryColor.length > 0 ? this.secondaryColor : this.store.colors.accent;
  }

  build() {
    Stack({ alignContent: Alignment.Start }) {
      Row()
        .width('100%')
        .height(this.barHeight)
        .linearGradient({
          angle: 90,
          colors: [
            [this.getStartColor(), 0.0],
            [this.getEndColor(), 1.0]
          ]
        })
        .opacity(0.88)

      if (this.ambientActive) {
        Row()
          .width(this.barWidth * 0.34)
          .height(this.barHeight)
          .linearGradient({
            angle: 90,
            colors: [
              ['#00FFFFFF', 0.0],
              ['#CCFFFFFF', 0.5],
              ['#00FFFFFF', 1.0]
            ]
          })
          .translate({ x: this.barWidth * this.sweepProgress })
      }
    }
    .width('100%')
    .height(this.barHeight)
    .clip(true)
    .onSizeChange((_oldVal: SizeOptions, newVal: SizeOptions) => {
      const w = Number(newVal.width);
      if (Number.isFinite(w) && w > 0 && Math.abs(w - this.barWidth) >= 2) {
        this.barWidth = w;
      }
    })
  }
}

/**
 * 实时在线/上课中/WebVPN 保活呼吸脉冲圆点（退后台或隐藏 Tab 时自动停表）。
 */
@ComponentV2
export struct ShuYoStatusPulseDot {
  @Param dotColor: string = '';
  @Param dotSize: number = 8;
  @Param active: boolean = true;
  @Local ringScale: number = 1.0;
  @Local ringOpacity: number = 0.0;
  private store: ShuYoAppStore = ShuYoAppStore.instance();
  private pulseTimerId: number = -1;
  private isAlive: boolean = false;

  @Computed
  get ambientActive(): boolean {
    return this.active && this.store.canRunAmbientMotion;
  }

  aboutToAppear(): void {
    this.isAlive = true;
    this.syncLoop();
  }

  aboutToDisappear(): void {
    this.isAlive = false;
    this.stopLoop();
  }

  @Monitor('ambientActive')
  onAmbientActiveChanged(): void {
    if (this.isAlive) {
      this.syncLoop();
    }
  }

  private stopLoop(): void {
    if (this.pulseTimerId !== -1) {
      clearInterval(this.pulseTimerId);
      this.pulseTimerId = -1;
    }
  }

  private pulseOnce(): void {
    if (!this.isAlive || !this.ambientActive) {
      this.ringScale = 1.0;
      this.ringOpacity = 0.0;
      return;
    }
    this.ringScale = 1.0;
    this.ringOpacity = 0.65;
    try {
      this.getUIContext().animateTo(
        {
          duration: 1200,
          curve: Curve.EaseOut
        },
        () => {
          if (this.isAlive) {
            this.ringScale = 2.0;
            this.ringOpacity = 0.0;
          }
        }
      );
    } catch (_err) {
      this.ringScale = 1.0;
      this.ringOpacity = 0.0;
    }
  }

  private syncLoop(): void {
    this.stopLoop();
    if (!this.ambientActive) {
      this.ringScale = 1.0;
      this.ringOpacity = 0.0;
      return;
    }
    this.pulseOnce();
    this.pulseTimerId = setInterval(() => {
      if (!this.isAlive || !this.ambientActive) {
        this.stopLoop();
        return;
      }
      this.pulseOnce();
    }, 1800);
  }

  private getColor(): string {
    return this.dotColor.length > 0 ? this.dotColor : this.store.colors.transitTeal;
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      if (this.ambientActive) {
        Circle()
          .width(this.dotSize)
          .height(this.dotSize)
          .fill(this.getColor())
          .opacity(this.ringOpacity)
          .scale({ x: this.ringScale, y: this.ringScale })
      }
      Circle()
        .width(this.dotSize)
        .height(this.dotSize)
        .fill(this.getColor())
    }
    .width(this.dotSize * 2)
    .height(this.dotSize * 2)
    .flexShrink(0)
  }
}

/**
 * 大阪环状线 Z 轴分层底部滚动字幕槽：
 * 退后台、隐藏 Tab 或开启减弱动效时冻结跑马灯，避免隐藏态 GPU 重绘。
 */
@ComponentV2
export struct ShuYoTickerMarquee {
  @Param tagText: string = 'INFO';
  @Param tagColor: string = '';
  @Param text: string = '';
  @Param active: boolean = true;
  @Event onTickerTap: () => void = () => {};
  private store: ShuYoAppStore = ShuYoAppStore.instance();

  build() {
    Row({ space: 8 }) {
      ShuYoRoomBoxBadge({
        text: this.tagText,
        sizeMode: 'compact',
        accentStripeColor: this.tagColor.length > 0 ? this.tagColor : this.store.colors.transitTeal
      })

      if (this.store.reducedMotion) {
        Text(this.text)
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.store.colors.textSecondary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
      } else {
        Marquee({
          start: this.active && this.store.canRunAmbientMotion,
          step: 3,
          loop: -1,
          fromStart: true,
          src: this.text
        })
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.store.colors.textSecondary)
          .layoutWeight(1)
      }
    }
    .width('100%')
    .padding({ left: 10, right: 10, top: 6, bottom: 6 })
    .backgroundColor(this.store.colors.surfaceAlt)
    .border({ width: { top: 0.8 }, color: this.store.colors.gridLine })
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      this.onTickerTap();
    })
  }
}

/**
 * 莫斯科风格主 Tab 建筑级顶栏。
 */
@ComponentV2
export struct ShuYoTransitHeaderStrip {
  @Param lineCode: string = 'L1';
  @Param lineColor: string = '#1A5FD0';
  @Param titleText: string = '';
  @Param codeSubtitle: string = '';
  @Param badgeText: string = '';
  private store: ShuYoAppStore = ShuYoAppStore.instance();

  build() {
    Row({ space: 10 }) {
      ShuYoLineCircleBadge({
        label: this.lineCode,
        badgeColor: this.lineColor,
        diameter: 28
      })
      Column({ space: 1 }) {
        Text(this.titleText)
          .fontSize(19)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.store.colors.textPrimary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (this.codeSubtitle.length > 0) {
          Text(this.codeSubtitle)
            .fontSize(9.5)
            .fontWeight(FontWeight.Bold)
            .letterSpacing(1.1)
            .fontColor(this.store.colors.textTertiary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      if (this.badgeText.length > 0) {
        ShuYoRoomBoxBadge({
          text: this.badgeText,
          sizeMode: 'normal',
          accentStripeColor: this.lineColor
        })
      }
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }
}
