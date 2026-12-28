import { ShuYoMotion } from '../core/ShuYoMotionGlass';
import { ShuYoAppStore } from '../store/ShuYoAppStore';

/**
 * 莫斯科地铁出口风格：深炭黑（或暗夜反白）高对比空间编号黑盒牌。
 * 适合教室号（DJ 302）、考场座号（座 17）、楼层（4F）等强锚点信息。
 */
@ComponentV2
export struct ShuYoRoomBoxBadge {
  @Param text: string = '';
  @Param sizeMode: string = 'normal'; // 'compact' | 'normal' | 'hero'
  @Param accentStripeColor: string = '';
  @Param customBgColor: string = '';
  @Param customTextColor: string = '';
  private store: ShuYoAppStore = ShuYoAppStore.instance();

  private getBoxBg(): string {
    return this.customBgColor.length > 0 ? this.customBgColor : this.store.colors.signageBoxBg;
  }

  private getBoxText(): string {
    return this.customTextColor.length > 0 ? this.customTextColor : this.store.colors.signageBoxText;
  }

  private getFontSize(): number {
    if (this.sizeMode === 'hero') {
      return 15;
    }
    if (this.sizeMode === 'compact') {
      return 10.5;
    }
    return 12;
  }

  private getPadH(): number {
    if (this.sizeMode === 'hero') {
      return 10;
    }
    if (this.sizeMode === 'compact') {
      return 6;
    }
    return 8;
  }

  private getPadV(): number {
    if (this.sizeMode === 'hero') {
      return 6;
    }
    if (this.sizeMode === 'compact') {
      return 2.5;
    }
    return 4;
  }

  private getRadius(): number {
    return this.sizeMode === 'hero' ? 6 : 4;
  }

  build() {
    Row({ space: 0 }) {
      if (this.accentStripeColor.length > 0) {
        Column()
          .width(3)
          .height(this.sizeMode === 'hero' ? 20 : (this.sizeMode === 'compact' ? 12 : 14))
          .borderRadius(1)
          .backgroundColor(this.accentStripeColor)
          .margin({ right: this.sizeMode === 'compact' ? 4 : 6 })
          .flexShrink(0)
      }
      Text(this.text)
        .fontSize(this.getFontSize())
        .fontWeight(FontWeight.Bold)
        .fontColor(this.getBoxText())
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .fontFeature('"tnum" 1')
    }
    .padding({
      left: this.getPadH(),
      right: this.getPadH(),
      top: this.getPadV(),
      bottom: this.getPadV()
    })
    .borderRadius(this.getRadius())
    .backgroundColor(this.getBoxBg())
    .alignItems(VerticalAlign.Center)
    .flexShrink(0)
  }
}

/**
 * 莫斯科地铁线路标：高饱和圆形几何徽章（如 宝/延/嘉、L1/L2、4F）。
 */
@ComponentV2
export struct ShuYoLineCircleBadge {
  @Param label: string = '';
  @Param badgeColor: string = '#1A5FD0';
  @Param diameter: number = 22;
  @Param textColor: string = '#FFFFFF';

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Circle()
        .width(this.diameter)
        .height(this.diameter)
        .fill(this.badgeColor)
      Text(this.label)
        .fontSize(this.label.length >= 2 ? this.diameter * 0.36 : this.diameter * 0.48)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.textColor)
        .maxLines(1)
        .fontFeature('"tnum" 1')
    }
    .width(this.diameter)
    .height(this.diameter)
    .flexShrink(0)
  }
}

/**
 * 莫斯科 D2/D4 直径线风格等宽胶囊标签（节次/状态/倒计时）。
 */
@ComponentV2
export struct ShuYoPeriodPill {
  @Param text: string = '';
  @Param bgColor: string = '';
  @Param fgColor: string = '';
  private store: ShuYoAppStore = ShuYoAppStore.instance();

  build() {
    Text(this.text)
      .fontSize(11)
      .fontWeight(FontWeight.Bold)
      .fontColor(this.fgColor.length > 0 ? this.fgColor : this.store.colors.onAccentSoft)
      .maxLines(1)
      .fontFeature('"tnum" 1')
      .padding({ left: 7, right: 7, top: 2.5, bottom: 2.5 })
      .borderRadius(5)
      .backgroundColor(this.bgColor.length > 0 ? this.bgColor : this.store.colors.accentSoft)
      .flexShrink(0)
  }
}

/**
 * 莫斯科临时变更通知海报风格：高饱和暖黄底 + 纯黑粗体应急横幅。
 */
@ComponentV2
export struct ShuYoTransitAlertBanner {
  @Param title: string = '';
  @Param subtitle: string = '';
  @Param actionLabel: string = '';
  @Param dismissible: boolean = false;
  @Event onActionTap: () => void = () => {};
  @Event onDismiss: () => void = () => {};
  private store: ShuYoAppStore = ShuYoAppStore.instance();

  build() {
    Row({ space: 10 }) {
      SymbolGlyph($r('sys.symbol.exclamationmark_triangle_fill'))
        .fontSize(18)
        .minFontScale(1)
        .constraintSize({ minWidth: 18, minHeight: 18 })
        .flexShrink(0)
        .fontColor([this.store.colors.alertBannerText])

      Column({ space: 2 }) {
        Text(this.title)
          .fontSize(13)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.store.colors.alertBannerText)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (this.subtitle.length > 0) {
          Text(this.subtitle)
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor('#D9111317')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      if (this.actionLabel.length > 0) {
        Button(this.actionLabel)
          .height(28)
          .fontSize(12)
          .fontWeight(FontWeight.Bold)
          .fontColor('#FFFFFF')
          .backgroundColor('#11151C')
          .borderRadius(5)
          .padding({ left: 10, right: 10 })
          .flexShrink(0)
          .clickEffect(ShuYoMotion.snappyClick)
          .onClick(() => {
            this.onActionTap();
          })
      }

      if (this.dismissible) {
        Button({ type: ButtonType.Normal }) {
          SymbolGlyph($r('sys.symbol.xmark'))
            .fontSize(16)
            .minFontScale(1)
            .constraintSize({ minWidth: 16, minHeight: 16 })
            .fontColor([this.store.colors.alertBannerText])
        }
        .width(26)
        .height(26)
        .borderRadius(5)
        .backgroundColor('#1A111317')
        .flexShrink(0)
        .clickEffect(ShuYoMotion.snappyClick)
        .onClick(() => {
          this.onDismiss();
        })
      }
    }
    .width('100%')
    .padding({ left: 12, right: 10, top: 10, bottom: 10 })
    .borderRadius(8)
    .backgroundColor(this.store.colors.alertBannerBg)
    .alignItems(VerticalAlign.Center)
  }
}

/**
 * 大阪环状线 / 中央线 2.0 多形态动态箭头：
 * 支持 'diagonal'（45°斜箭头三段接力）、'uturn'（U形弯箭头上收展开+两次轻回弹）、'straight'（粗直箭头）。
 */
@ComponentV2
export struct ShuYoKineticArrow {
  @Param arrowColor: string = '';
  @Param arrowSize: number = 20;
  @Param variant: string = 'diagonal'; // 'diagonal' | 'uturn' | 'straight'
  @Param autoPulse: boolean = false;
  @Param active: boolean = true;
  @Param triggerCount: number = 0;

  @Local shaftOffset: number = 0;
  @Local wingsOpacity: number = 1;
  @Local wingsScale: number = 1;
  @Local nudgeX: number = 0;
  @Local nudgeY: number = 0;

  private store: ShuYoAppStore = ShuYoAppStore.instance();
  private pulseTimerId: number = -1;
  private isAlive: boolean = false;

  @Computed
  get pulseActive(): boolean {
    return this.active && this.autoPulse && this.store.canRunAmbientMotion;
  }

  aboutToAppear(): void {
    this.isAlive = true;
    this.startPulseIfNeeded();
    if (this.active && this.store.canRunAmbientMotion) {
      this.playRelayAnimation();
    }
  }

  aboutToDisappear(): void {
    this.isAlive = false;
    this.stopPulseTimer();
  }

  @Monitor('triggerCount', 'variant')
  onTriggerChanged(): void {
    if (!this.isAlive) {
      return;
    }
    this.startPulseIfNeeded();
    if (this.active && this.store.canRunAmbientMotion) {
      this.playRelayAnimation();
    }
  }

  @Monitor('pulseActive')
  onPulseActiveChanged(): void {
    if (this.isAlive) {
      this.startPulseIfNeeded();
    }
  }

  @Monitor('active')
  onActiveChanged(): void {
    if (!this.isAlive) {
      return;
    }
    this.startPulseIfNeeded();
    if (this.active && this.store.canRunAmbientMotion) {
      this.playRelayAnimation();
    }
  }

  private stopPulseTimer(): void {
    if (this.pulseTimerId !== -1) {
      clearInterval(this.pulseTimerId);
      this.pulseTimerId = -1;
    }
  }

  private startPulseIfNeeded(): void {
    this.stopPulseTimer();
    if (!this.pulseActive) {
      this.nudgeX = 0;
      this.nudgeY = 0;
      return;
    }
    this.pulseTimerId = setInterval(() => {
      if (!this.isAlive || !this.pulseActive) {
        this.stopPulseTimer();
        return;
      }
      this.playBouncePulse();
    }, 2600);
  }

  private getDashLength(): number {
    if (this.variant === 'uturn') {
      return 36;
    }
    if (this.variant === 'diagonal') {
      return 22;
    }
    return 16;
  }

  /**
   * 将 24px 视口坐标系下的路径长度换算为 vp，保证 strokeDashArray 与 strokeDashOffset 在任意 DPI 下精准对齐。
   */
  private getDashLengthVp(): number {
    const pxLen = this.getDashLength();
    try {
      const vpLen = this.getUIContext().px2vp(pxLen);
      return vpLen > 0 ? vpLen : pxLen / 3;
    } catch (_err) {
      return pxLen / 3;
    }
  }

  private getShaftCommands(): string {
    if (this.variant === 'uturn') {
      return 'M6 19 L6 10 A5.5 5.5 0 0 1 17 10 L17 16.5';
    }
    if (this.variant === 'diagonal') {
      return 'M5 19 L18.5 5.5';
    }
    return 'M4 12 L19 12';
  }

  private getWingsCommands(): string {
    if (this.variant === 'uturn') {
      return 'M13 13 L17 17.5 L21 13';
    }
    if (this.variant === 'diagonal') {
      return 'M9.5 5.5 L18.5 5.5 L18.5 14.5';
    }
    return 'M13 6 L19.5 12 L13 18';
  }

  private playRelayAnimation(): void {
    if (!this.isAlive || this.store.reducedMotion) {
      this.shaftOffset = 0;
      this.wingsOpacity = 1;
      this.wingsScale = 1;
      this.nudgeX = 0;
      this.nudgeY = 0;
      return;
    }
    const dash = this.getDashLengthVp();
    const isDiag = this.variant === 'diagonal';
    const isUturn = this.variant === 'uturn';
    try {
      this.getUIContext().keyframeAnimateTo(
        {
          iterations: 1,
          onFinish: () => {
            if (this.isAlive) {
              this.shaftOffset = 0;
              this.wingsOpacity = 1;
              this.wingsScale = 1;
              this.nudgeX = 0;
              this.nudgeY = 0;
            }
          }
        },
        [
          {
            duration: 140,
            curve: Curve.EaseIn,
            event: () => {
              this.shaftOffset = dash;
              this.wingsOpacity = 0.2;
              this.wingsScale = 0.7;
              this.nudgeX = isUturn ? 0 : -2;
              this.nudgeY = isUturn ? -2 : (isDiag ? 2 : 0);
            }
          },
          {
            duration: 320,
            curve: Curve.FastOutSlowIn,
            event: () => {
              this.shaftOffset = 0;
              this.wingsOpacity = 0.8;
              this.wingsScale = 0.94;
              this.nudgeX = isUturn ? 0 : 1.5;
              this.nudgeY = isUturn ? 1.5 : (isDiag ? -1.5 : 0);
            }
          },
          {
            duration: 220,
            curve: ShuYoMotion.snappySpring,
            event: () => {
              this.shaftOffset = 0;
              this.wingsOpacity = 1;
              this.wingsScale = 1;
              this.nudgeX = 0;
              this.nudgeY = 0;
            }
          }
        ]
      );
    } catch (_err) {
      this.shaftOffset = 0;
      this.wingsOpacity = 1;
      this.wingsScale = 1;
      this.nudgeX = 0;
      this.nudgeY = 0;
    }
  }

  private playBouncePulse(): void {
    if (!this.isAlive || this.store.reducedMotion) {
      return;
    }
    const isDiag = this.variant === 'diagonal';
    const isUturn = this.variant === 'uturn';
    try {
      this.getUIContext().keyframeAnimateTo(
        {
          iterations: 1
        },
        [
          {
            duration: 170,
            curve: Curve.EaseOut,
            event: () => {
              this.nudgeX = isUturn ? 0 : 3;
              this.nudgeY = isUturn ? 3.2 : (isDiag ? -3 : 0);
            }
          },
          {
            duration: 230,
            curve: ShuYoMotion.snappySpring,
            event: () => {
              this.nudgeX = 0;
              this.nudgeY = 0;
            }
          },
          {
            duration: 140,
            curve: Curve.EaseOut,
            event: () => {
              this.nudgeX = isUturn ? 0 : 1.8;
              this.nudgeY = isUturn ? 2.0 : (isDiag ? -1.8 : 0);
            }
          },
          {
            duration: 220,
            curve: ShuYoMotion.gentleSpring,
            event: () => {
              this.nudgeX = 0;
              this.nudgeY = 0;
            }
          }
        ]
      );
    } catch (_err) {
      this.nudgeX = 0;
      this.nudgeY = 0;
    }
  }

  private getStrokeColor(): string {
    return this.arrowColor.length > 0 ? this.arrowColor : this.store.colors.accent;
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Shape() {
        Path()
          .commands(this.getShaftCommands())
          .stroke(this.getStrokeColor())
          .strokeWidth('2.3px')
          .strokeLineCap(LineCapStyle.Round)
          .strokeDashArray([this.getDashLengthVp(), this.getDashLengthVp()])
          .strokeDashOffset(this.shaftOffset)
          .fill(Color.Transparent)

        Path()
          .commands(this.getWingsCommands())
          .stroke(this.getStrokeColor())
          .strokeWidth('2.3px')
          .strokeLineCap(LineCapStyle.Round)
          .strokeLineJoin(LineJoinStyle.Round)
          .fill(Color.Transparent)
          .opacity(this.wingsOpacity)
          .scale({
            x: this.wingsScale,
            y: this.wingsScale,
            centerX: this.variant === 'uturn' ? '70%' : '75%',
            centerY: this.variant === 'uturn' ? '68%' : (this.variant === 'diagonal' ? '26%' : '50%')
          })
      }
      .viewPort({ x: 0, y: 0, width: '24px', height: '24px' })
      .width(this.arrowSize)
      .height(this.arrowSize)
      .translate({ x: this.nudgeX, y: this.nudgeY })
    }
    .width(this.arrowSize)
    .height(this.arrowSize)
    .flexShrink(0)
  }
}

/**
 * 莫斯科车厢编组风格：1–12 节空闲/占用可视化方块条（按 上午4 / 下午4 / 晚上4 微分组）。
 */
@ComponentV2
export struct ShuYoSectionGridStrip {
  @Param occupiedMask: boolean[] = [];
  @Param selectedSections: number[] = [];
  private store: ShuYoAppStore = ShuYoAppStore.instance();
  private readonly sectionIndices: number[] = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12];

  private isOccupied(sec: number): boolean {
    const idx = sec - 1;
    if (idx < 0 || idx >= this.occupiedMask.length) {
      return false;
    }
    return this.occupiedMask[idx];
  }

  private isSelected(sec: number): boolean {
    return this.selectedSections.includes(sec);
  }

  private getCellBg(sec: number): string {
    if (this.isOccupied(sec)) {
      return this.store.colors.isDark ? '#2A3340' : '#CBD5E1';
    }
    return this.store.colors.isDark ? '#145848' : '#16A34A';
  }

  private getCellTextColor(sec: number): string {
    if (this.isOccupied(sec)) {
      return this.store.colors.isDark ? '#6B7788' : '#64748B';
    }
    return '#FFFFFF';
  }

  build() {
    Row({ space: 3 }) {
      ForEach(this.sectionIndices, (sec: number) => {
        Text(`${sec}`)
          .layoutWeight(1)
          .height(20)
          .textAlign(TextAlign.Center)
          .fontSize(9.5)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.getCellTextColor(sec))
          .fontFeature('"tnum" 1')
          .maxLines(1)
          .borderRadius(3)
          .backgroundColor(this.getCellBg(sec))
          .border({
            width: this.isSelected(sec) ? 1.5 : 0,
            color: this.isSelected(sec) ? this.store.colors.alertBannerBg : Color.Transparent
          })
          .margin({ right: (sec === 4 || sec === 8) ? 5 : 0 })
      }, (sec: number): string => `sec-cell-${sec}`)
    }
    .width('100%')
  }
}
