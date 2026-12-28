import { curves } from '@kit.ArkUI';
import { ShuYoMotion } from '../core/ShuYoMotionGlass';
import { ShuYoCourseSession } from '../models/ShuYoModels';
import { ShuYoAppStore } from '../store/ShuYoAppStore';
import { ShuYoRoomBoxBadge } from './ShuYoSignageBadges';

/**
 * Solari 机械翻页共用物理运动曲线：
 * - gravityFoldCurve：上半叶脱扣后受重力加速下折
 * - landingCurve：下半叶越过垂直线后减速落定
 */
class ShuYoSolariPhysics {
  static readonly gravityFoldCurve: ICurve = curves.cubicBezierCurve(0.45, 0.05, 0.88, 0.32);
  static readonly landingCurve: ICurve = curves.cubicBezierCurve(0.16, 0.84, 0.32, 1.0);
}

/**
 * Solari Udine 机械翻页显示屏（Split-Flap Display）单格翻页槽。
 * 采用真·四层上下半叶物理分离架构：
 * 1. 静态新上半叶（露底）
 * 2. 静态旧下半叶（承受翻折投影阴影）
 * 3. 动态下折旧上半叶（绕下边缘中缝 0° → -90° 重力加速 + 背光变暗）
 * 4. 动态展开新下半叶（绕上边缘中缝 +90° → -7° 限位回弹 → 0° 由暗渐明）
 * 支持大跨度数字切换时快速滚过中间叶的鼓轮连翻质感，并保持彩色涂装能力。
 */
@ComponentV2
export struct ShuYoSolariCharFlap {
  @Param charText: string = '0';
  @Param flapBg: string = '';
  @Param flapTextColor: string = '';
  @Param flapWidth: number = 22;
  @Param flapHeight: number = 28;
  @Param fontSize: number = 15;
  @Param delayMs: number = 0;
  @Param replayTrigger: number = 0;

  @Local prevChar: string = '';
  @Local nextChar: string = '';
  // 0: 静止；1: 旧上半叶向下折叠；2: 新下半叶向下展开落定
  @Local flipPhase: number = 0;
  @Local topFlapAngle: number = 0;
  @Local bottomFlapAngle: number = 90;
  @Local topFlapShade: number = 0;
  @Local bottomFlapShade: number = 0;
  @Local baseBottomShade: number = 0;
  @Local isFlipping: boolean = false;

  private store: ShuYoAppStore = ShuYoAppStore.instance();
  private timerIds: number[] = [];
  private isAlive: boolean = false;
  private flipGen: number = 0;

  aboutToAppear(): void {
    this.isAlive = true;
    this.prevChar = this.charText;
    this.nextChar = this.charText;
  }

  aboutToDisappear(): void {
    this.isAlive = false;
    this.flipGen++;
    this.clearPendingTimers();
  }

  private clearPendingTimers(): void {
    for (let i = 0; i < this.timerIds.length; i++) {
      clearTimeout(this.timerIds[i]);
    }
    this.timerIds = [];
  }

  private scheduleTimer(fn: () => void, ms: number): void {
    const id = setTimeout(() => {
      const idx = this.timerIds.indexOf(id);
      if (idx !== -1) {
        this.timerIds.splice(idx, 1);
      }
      fn();
    }, ms);
    this.timerIds.push(id);
  }

  private parseSingleDigit(text: string): number {
    if (text.length !== 1) {
      return -1;
    }
    const code = text.charCodeAt(0);
    if (code >= 48 && code <= 57) {
      return code - 48;
    }
    return -1;
  }

  private settleImmediate(target: string): void {
    this.prevChar = target;
    this.nextChar = target;
    this.flipPhase = 0;
    this.topFlapAngle = 0;
    this.bottomFlapAngle = 90;
    this.topFlapShade = 0;
    this.bottomFlapShade = 0;
    this.baseBottomShade = 0;
    this.isFlipping = false;
  }

  /**
   * 执行一次完整的四层上下半叶物理翻落。
   */
  private runSingleFlip(fromChar: string, toChar: string, gen: number, isQuickStep: boolean, done?: () => void): void {
    if (!this.isAlive || gen !== this.flipGen) {
      return;
    }
    const foldDuration = isQuickStep ? 58 : 96;
    const landDuration = isQuickStep ? 68 : 112;
    const bounceDuration = isQuickStep ? 0 : 48;
    const settleDuration = isQuickStep ? 0 : 42;

    this.prevChar = fromChar;
    this.nextChar = toChar;
    this.flipPhase = 1;
    this.isFlipping = true;
    this.topFlapAngle = 0;
    this.topFlapShade = 0;
    this.baseBottomShade = 0;
    this.bottomFlapAngle = 90;
    this.bottomFlapShade = 0.46;

    try {
      // 阶段 1：旧上半叶绕下边缘中缝向下加速折叠，并向底板投下渐深阴影
      this.getUIContext().animateTo(
        {
          duration: foldDuration,
          curve: ShuYoSolariPhysics.gravityFoldCurve,
          onFinish: () => {
            if (!this.isAlive || gen !== this.flipGen) {
              return;
            }
            // 阶段 2：过中线交接，切为新下半叶从 +90° 展开落定并附带限位回弹
            this.flipPhase = 2;
            this.bottomFlapAngle = 90;
            this.bottomFlapShade = 0.46;
            this.baseBottomShade = 0.24;

            if (isQuickStep) {
              this.getUIContext().animateTo(
                {
                  duration: landDuration,
                  curve: ShuYoSolariPhysics.landingCurve,
                  onFinish: () => {
                    if (!this.isAlive || gen !== this.flipGen) {
                      return;
                    }
                    this.prevChar = toChar;
                    this.flipPhase = 0;
                    this.bottomFlapAngle = 0;
                    this.bottomFlapShade = 0;
                    this.baseBottomShade = 0;
                    if (done !== undefined) {
                      done();
                    } else {
                      this.isFlipping = false;
                    }
                  }
                },
                () => {
                  this.bottomFlapAngle = 0;
                  this.bottomFlapShade = 0;
                  this.baseBottomShade = 0.42;
                }
              );
              return;
            }

            this.getUIContext().keyframeAnimateTo(
              {
                iterations: 1,
                onFinish: () => {
                  if (!this.isAlive || gen !== this.flipGen) {
                    return;
                  }
                  this.settleImmediate(toChar);
                  if (done !== undefined) {
                    done();
                  }
                }
              },
              [
                {
                  duration: landDuration,
                  curve: ShuYoSolariPhysics.landingCurve,
                  event: () => {
                    this.bottomFlapAngle = -7;
                    this.bottomFlapShade = 0.04;
                    this.baseBottomShade = 0.42;
                  }
                },
                {
                  duration: bounceDuration,
                  curve: Curve.EaseInOut,
                  event: () => {
                    this.bottomFlapAngle = 2;
                    this.bottomFlapShade = 0.02;
                    this.baseBottomShade = 0.14;
                  }
                },
                {
                  duration: settleDuration,
                  curve: ShuYoMotion.snappySpring,
                  event: () => {
                    this.bottomFlapAngle = 0;
                    this.bottomFlapShade = 0;
                    this.baseBottomShade = 0;
                  }
                }
              ]
            );
          }
        },
        () => {
          this.topFlapAngle = -90;
          this.topFlapShade = 0.52;
          this.baseBottomShade = 0.24;
        }
      );
    } catch (_err) {
      this.settleImmediate(toChar);
    }
  }

  @Monitor('charText')
  onCharChanged(): void {
    if (!this.isAlive) {
      return;
    }
    const target = this.charText;
    const current = this.nextChar.length > 0 ? this.nextChar : target;
    if (target === current && this.flipPhase === 0) {
      return;
    }
    this.flipGen++;
    const gen = this.flipGen;
    this.clearPendingTimers();

    if (this.store.reducedMotion) {
      this.settleImmediate(target);
      return;
    }

    const fromDigit = this.parseSingleDigit(current);
    const toDigit = this.parseSingleDigit(target);
    const diff = (fromDigit >= 0 && toDigit >= 0) ? Math.abs(toDigit - fromDigit) : 0;

    const startSequence = (): void => {
      if (!this.isAlive || gen !== this.flipGen) {
        return;
      }
      // 数字跨度 >= 2 时执行快速鼓轮连翻：先滚过 1 个中间数字，再衔接主翻叶落定
      if (diff >= 2) {
        const midDigit = (fromDigit + Math.floor((toDigit - fromDigit) / 2) + 10) % 10;
        const midChar = String(midDigit);
        this.runSingleFlip(current, midChar, gen, true, () => {
          this.runSingleFlip(midChar, target, gen, false);
        });
      } else {
        this.runSingleFlip(current, target, gen, false);
      }
    };

    if (this.delayMs > 0) {
      this.scheduleTimer(startSequence, this.delayMs);
    } else {
      startSequence();
    }
  }

  @Monitor('replayTrigger')
  onReplayChanged(): void {
    if (!this.isAlive || this.store.reducedMotion) {
      return;
    }
    this.flipGen++;
    const gen = this.flipGen;
    this.clearPendingTimers();
    const cur = this.nextChar.length > 0 ? this.nextChar : this.charText;
    const runReplay = (): void => {
      if (!this.isAlive || gen !== this.flipGen) {
        return;
      }
      this.runSingleFlip(cur, cur, gen, false);
    };
    if (this.delayMs > 0) {
      this.scheduleTimer(runReplay, this.delayMs);
    } else {
      runReplay();
    }
  }

  private getBg(): string {
    return this.flapBg.length > 0 ? this.flapBg : this.store.colors.signageBoxBg;
  }

  private getFg(): string {
    return this.flapTextColor.length > 0 ? this.flapTextColor : this.store.colors.signageBoxText;
  }

  private getDisplayText(ch: string): string {
    return ch.length > 0 ? ch : this.charText;
  }

  private getStaticTopChar(): string {
    return this.nextChar.length > 0 ? this.nextChar : this.charText;
  }

  private getStaticBottomChar(): string {
    if (this.flipPhase === 0) {
      return this.nextChar.length > 0 ? this.nextChar : this.charText;
    }
    return this.prevChar.length > 0 ? this.prevChar : this.charText;
  }

  /**
   * 无参 @Builder 直接读取 @Local / @Param，避免 ArkUI 基本类型按值传参导致静态字符与阴影锁死。
   */
  @Builder
  private renderStaticTopHalf() {
    Stack({ alignContent: Alignment.Top }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.getBg())
        .linearGradient({
          angle: 180,
          colors: [['#26FFFFFF', 0], ['#08FFFFFF', 1]]
        })

      Text(this.getStaticTopChar())
        .width('100%')
        .height(this.flapHeight)
        .textAlign(TextAlign.Center)
        .fontSize(this.fontSize)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.getFg())
        .fontFeature('"tnum" 1')
        .maxLines(1)

      Row()
        .width('100%')
        .height(0.7)
        .backgroundColor('#38FFFFFF')
    }
    .width('100%')
    .height(this.flapHeight / 2)
    .borderRadius({ topLeft: 4.5, topRight: 4.5, bottomLeft: 0, bottomRight: 0 })
    .clip(true)
  }

  @Builder
  private renderStaticBottomHalf() {
    Stack({ alignContent: Alignment.Top }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.getBg())
        .linearGradient({
          angle: 180,
          colors: [['#12000000', 0], ['#24000000', 1]]
        })

      Text(this.getStaticBottomChar())
        .width('100%')
        .height(this.flapHeight)
        .textAlign(TextAlign.Center)
        .fontSize(this.fontSize)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.getFg())
        .fontFeature('"tnum" 1')
        .maxLines(1)
        .offset({ y: -(this.flapHeight / 2) })

      if (this.isFlipping) {
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor('#000000')
          .opacity(this.baseBottomShade)
      }
    }
    .width('100%')
    .height(this.flapHeight / 2)
    .borderRadius({ topLeft: 0, topRight: 0, bottomLeft: 4.5, bottomRight: 4.5 })
    .clip(true)
  }

  @Builder
  private renderFlippingTopHalf() {
    Stack({ alignContent: Alignment.Top }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.getBg())
        .linearGradient({
          angle: 180,
          colors: [['#26FFFFFF', 0], ['#08FFFFFF', 1]]
        })

      Text(this.getDisplayText(this.prevChar))
        .width('100%')
        .height(this.flapHeight)
        .textAlign(TextAlign.Center)
        .fontSize(this.fontSize)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.getFg())
        .fontFeature('"tnum" 1')
        .maxLines(1)

      Row()
        .width('100%')
        .height(0.7)
        .backgroundColor('#38FFFFFF')

      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#000000')
        .opacity(this.topFlapShade)
    }
    .width('100%')
    .height(this.flapHeight / 2)
    .borderRadius({ topLeft: 4.5, topRight: 4.5, bottomLeft: 0, bottomRight: 0 })
    .clip(true)
  }

  @Builder
  private renderFlippingBottomHalf() {
    Stack({ alignContent: Alignment.Top }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.getBg())
        .linearGradient({
          angle: 180,
          colors: [['#12000000', 0], ['#24000000', 1]]
        })

      Text(this.getDisplayText(this.nextChar))
        .width('100%')
        .height(this.flapHeight)
        .textAlign(TextAlign.Center)
        .fontSize(this.fontSize)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.getFg())
        .fontFeature('"tnum" 1')
        .maxLines(1)
        .offset({ y: -(this.flapHeight / 2) })

      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#000000')
        .opacity(this.bottomFlapShade)
    }
    .width('100%')
    .height(this.flapHeight / 2)
    .borderRadius({ topLeft: 0, topRight: 0, bottomLeft: 4.5, bottomRight: 4.5 })
    .clip(true)
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      // Layer 1：静态新上半叶（直接响应 this.nextChar / this.charText）
      Column() {
        this.renderStaticTopHalf()
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Start)

      // Layer 2：静态旧下半叶（静止态显示新字符，翻转期间保留旧下半截并承受投影）
      Column() {
        this.renderStaticBottomHalf()
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.End)

      // Layer 3：动态折叠旧上半叶（绕下边缘中缝 0° → -90° 重力加速下折）
      if (this.flipPhase === 1) {
        Column() {
          this.renderFlippingTopHalf()
        }
        .width('100%')
        .height(this.flapHeight / 2)
        .rotate({
          x: 1,
          y: 0,
          z: 0,
          angle: this.topFlapAngle,
          centerX: '50%',
          centerY: '100%'
        })
      }

      // Layer 4：动态展开新下半叶（绕上边缘中缝 +90° → -7° 限位回弹 → 0°）
      if (this.flipPhase === 2) {
        Column() {
          this.renderFlippingBottomHalf()
        }
        .width('100%')
        .height(this.flapHeight / 2)
        .position({ x: 0, y: this.flapHeight / 2 })
        .rotate({
          x: 1,
          y: 0,
          z: 0,
          angle: this.bottomFlapAngle,
          centerX: '50%',
          centerY: '0%'
        })
      }

      // 中央立体转轴暗缝 + 下缘微反光线
      Column() {
        Row()
          .width('100%')
          .height(1.4)
          .backgroundColor('#4D000000')
        Row()
          .width('100%')
          .height(0.5)
          .backgroundColor('#28FFFFFF')
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
      .hitTestBehavior(HitTestMode.None)

      // 左右对称金属铰链铆钉
      Row() {
        Row()
          .width(2.5)
          .height(6)
          .borderRadius(0.6)
          .backgroundColor('#66000000')
          .border({ width: 0.4, color: '#30FFFFFF' })
        Blank()
        Row()
          .width(2.5)
          .height(6)
          .borderRadius(0.6)
          .backgroundColor('#66000000')
          .border({ width: 0.4, color: '#30FFFFFF' })
      }
      .width('100%')
      .height('100%')
      .alignItems(VerticalAlign.Center)
      .hitTestBehavior(HitTestMode.None)
    }
    .width(this.flapWidth)
    .height(this.flapHeight)
    .borderRadius(4.5)
    .border({ width: 1, color: '#38000000' })
    .shadow({ radius: 4, color: '#2E000000', offsetX: 0, offsetY: 1.5 })
    .renderGroup(this.isFlipping)
    .flexShrink(0)
  }
}

/**
 * 周课表 7 列星期日期 Solari 翻页牌：
 * 采用上下半叶物理分离翻转与动态阴影，周次切换时按周一到周日横向波浪级联翻叶。
 */
@ComponentV2
export struct ShuYoSolariDateFlap {
  @Param weekdayLabel: string = '';
  @Param dateLabel: string = '';
  @Param isToday: boolean = false;
  @Param flipToken: number = 0;
  @Param cascadeDelayMs: number = 0;

  private readonly cardHeight: number = 36;
  @Local prevWeekday: string = '';
  @Local prevDate: string = '';
  @Local currWeekday: string = '';
  @Local currDate: string = '';
  @Local flipPhase: number = 0;
  @Local topFlapAngle: number = 0;
  @Local bottomFlapAngle: number = 90;
  @Local topFlapShade: number = 0;
  @Local bottomFlapShade: number = 0;
  @Local baseBottomShade: number = 0;
  @Local isFlipping: boolean = false;

  private store: ShuYoAppStore = ShuYoAppStore.instance();
  private timerId: number = -1;
  private isAlive: boolean = false;
  private flipGen: number = 0;

  aboutToAppear(): void {
    this.isAlive = true;
    this.prevWeekday = this.weekdayLabel;
    this.prevDate = this.dateLabel;
    this.currWeekday = this.weekdayLabel;
    this.currDate = this.dateLabel;
  }

  aboutToDisappear(): void {
    this.isAlive = false;
    this.flipGen++;
    if (this.timerId !== -1) {
      clearTimeout(this.timerId);
      this.timerId = -1;
    }
  }

  private settleImmediate(): void {
    this.prevWeekday = this.weekdayLabel;
    this.prevDate = this.dateLabel;
    this.currWeekday = this.weekdayLabel;
    this.currDate = this.dateLabel;
    this.flipPhase = 0;
    this.topFlapAngle = 0;
    this.bottomFlapAngle = 90;
    this.topFlapShade = 0;
    this.bottomFlapShade = 0;
    this.baseBottomShade = 0;
    this.isFlipping = false;
  }

  @Monitor('dateLabel', 'flipToken')
  onTokenChanged(): void {
    if (!this.isAlive) {
      return;
    }
    this.flipGen++;
    const gen = this.flipGen;
    if (this.timerId !== -1) {
      clearTimeout(this.timerId);
      this.timerId = -1;
    }
    if (this.store.reducedMotion) {
      this.settleImmediate();
      return;
    }
    const oldW = this.currWeekday.length > 0 ? this.currWeekday : this.weekdayLabel;
    const oldD = this.currDate.length > 0 ? this.currDate : this.dateLabel;
    this.timerId = setTimeout(() => {
      this.timerId = -1;
      if (!this.isAlive || gen !== this.flipGen) {
        return;
      }
      this.prevWeekday = oldW;
      this.prevDate = oldD;
      this.currWeekday = this.weekdayLabel;
      this.currDate = this.dateLabel;
      this.flipPhase = 1;
      this.isFlipping = true;
      this.topFlapAngle = 0;
      this.topFlapShade = 0;
      this.baseBottomShade = 0;
      this.bottomFlapAngle = 90;
      this.bottomFlapShade = 0.42;

      try {
        this.getUIContext().animateTo(
          {
            duration: 92,
            curve: ShuYoSolariPhysics.gravityFoldCurve,
            onFinish: () => {
              if (!this.isAlive || gen !== this.flipGen) {
                return;
              }
              this.flipPhase = 2;
              this.bottomFlapAngle = 90;
              this.bottomFlapShade = 0.42;
              this.baseBottomShade = 0.22;
              this.getUIContext().keyframeAnimateTo(
                {
                  iterations: 1,
                  onFinish: () => {
                    if (this.isAlive && gen === this.flipGen) {
                      this.settleImmediate();
                    }
                  }
                },
                [
                  {
                    duration: 112,
                    curve: ShuYoSolariPhysics.landingCurve,
                    event: () => {
                      this.bottomFlapAngle = -6;
                      this.bottomFlapShade = 0.04;
                      this.baseBottomShade = 0.34;
                    }
                  },
                  {
                    duration: 48,
                    curve: Curve.EaseInOut,
                    event: () => {
                      this.bottomFlapAngle = 1.5;
                      this.bottomFlapShade = 0.01;
                      this.baseBottomShade = 0.1;
                    }
                  },
                  {
                    duration: 44,
                    curve: ShuYoMotion.snappySpring,
                    event: () => {
                      this.bottomFlapAngle = 0;
                      this.bottomFlapShade = 0;
                      this.baseBottomShade = 0;
                    }
                  }
                ]
              );
            }
          },
          () => {
            this.topFlapAngle = -90;
            this.topFlapShade = 0.46;
            this.baseBottomShade = 0.2;
          }
        );
      } catch (_err) {
        this.settleImmediate();
      }
    }, Math.max(0, this.cascadeDelayMs));
  }

  private getCardBg(): string {
    return this.isToday ? this.store.colors.signageBoxBg : this.store.colors.surfaceAlt;
  }

  private getStaticTopWeekday(): string {
    return this.currWeekday.length > 0 ? this.currWeekday : this.weekdayLabel;
  }

  private getStaticTopDate(): string {
    return this.currDate.length > 0 ? this.currDate : this.dateLabel;
  }

  private getDateStaticBottomWeekday(): string {
    if (this.flipPhase === 0) {
      return this.getStaticTopWeekday();
    }
    return this.prevWeekday.length > 0 ? this.prevWeekday : this.weekdayLabel;
  }

  private getDateStaticBottomDate(): string {
    if (this.flipPhase === 0) {
      return this.getStaticTopDate();
    }
    return this.prevDate.length > 0 ? this.prevDate : this.dateLabel;
  }

  /**
   * 无参 @Builder 直接读取 @Local / @Param，避免按值传参及等待期提前闪变。
   */
  @Builder
  private renderDateStaticTopHalf() {
    Stack({ alignContent: Alignment.Top }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.getCardBg())
        .linearGradient({
          angle: 180,
          colors: [[this.isToday ? '#22FFFFFF' : '#16FFFFFF', 0], ['#04FFFFFF', 1]]
        })

      Column({ space: 1 }) {
        Text(this.getStaticTopWeekday())
          .fontSize(10.5)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.isToday ? this.store.colors.signageBoxText : this.store.colors.textSecondary)
          .maxLines(1)
        Text(this.getStaticTopDate())
          .fontSize(8.5)
          .fontWeight(FontWeight.Medium)
          .fontFeature('"tnum" 1')
          .fontColor(this.isToday ? this.store.colors.transitTeal : this.store.colors.textMuted)
          .maxLines(1)
      }
      .width('100%')
      .height(this.cardHeight)
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
    }
    .width('100%')
    .height(this.cardHeight / 2)
    .borderRadius({ topLeft: 5, topRight: 5, bottomLeft: 0, bottomRight: 0 })
    .clip(true)
  }

  @Builder
  private renderDateStaticBottomHalf() {
    Stack({ alignContent: Alignment.Top }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.getCardBg())
        .linearGradient({
          angle: 180,
          colors: [[this.isToday ? '#10000000' : '#08000000', 0], [this.isToday ? '#22000000' : '#14000000', 1]]
        })

      Column({ space: 1 }) {
        Text(this.getDateStaticBottomWeekday())
          .fontSize(10.5)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.isToday ? this.store.colors.signageBoxText : this.store.colors.textSecondary)
          .maxLines(1)
        Text(this.getDateStaticBottomDate())
          .fontSize(8.5)
          .fontWeight(FontWeight.Medium)
          .fontFeature('"tnum" 1')
          .fontColor(this.isToday ? this.store.colors.transitTeal : this.store.colors.textMuted)
          .maxLines(1)
      }
      .width('100%')
      .height(this.cardHeight)
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
      .offset({ y: -(this.cardHeight / 2) })

      if (this.isFlipping) {
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor('#000000')
          .opacity(this.baseBottomShade)
      }
    }
    .width('100%')
    .height(this.cardHeight / 2)
    .borderRadius({ topLeft: 0, topRight: 0, bottomLeft: 5, bottomRight: 5 })
    .clip(true)
  }

  @Builder
  private renderDateFlippingTopHalf() {
    Stack({ alignContent: Alignment.Top }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.getCardBg())
        .linearGradient({
          angle: 180,
          colors: [[this.isToday ? '#22FFFFFF' : '#16FFFFFF', 0], ['#04FFFFFF', 1]]
        })

      Column({ space: 1 }) {
        Text(this.prevWeekday)
          .fontSize(10.5)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.isToday ? this.store.colors.signageBoxText : this.store.colors.textSecondary)
          .maxLines(1)
        Text(this.prevDate)
          .fontSize(8.5)
          .fontWeight(FontWeight.Medium)
          .fontFeature('"tnum" 1')
          .fontColor(this.isToday ? this.store.colors.transitTeal : this.store.colors.textMuted)
          .maxLines(1)
      }
      .width('100%')
      .height(this.cardHeight)
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)

      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#000000')
        .opacity(this.topFlapShade)
    }
    .width('100%')
    .height(this.cardHeight / 2)
    .borderRadius({ topLeft: 5, topRight: 5, bottomLeft: 0, bottomRight: 0 })
    .clip(true)
  }

  @Builder
  private renderDateFlippingBottomHalf() {
    Stack({ alignContent: Alignment.Top }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.getCardBg())
        .linearGradient({
          angle: 180,
          colors: [[this.isToday ? '#10000000' : '#08000000', 0], [this.isToday ? '#22000000' : '#14000000', 1]]
        })

      Column({ space: 1 }) {
        Text(this.currWeekday)
          .fontSize(10.5)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.isToday ? this.store.colors.signageBoxText : this.store.colors.textSecondary)
          .maxLines(1)
        Text(this.currDate)
          .fontSize(8.5)
          .fontWeight(FontWeight.Medium)
          .fontFeature('"tnum" 1')
          .fontColor(this.isToday ? this.store.colors.transitTeal : this.store.colors.textMuted)
          .maxLines(1)
      }
      .width('100%')
      .height(this.cardHeight)
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
      .offset({ y: -(this.cardHeight / 2) })

      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#000000')
        .opacity(this.bottomFlapShade)
    }
    .width('100%')
    .height(this.cardHeight / 2)
    .borderRadius({ topLeft: 0, topRight: 0, bottomLeft: 5, bottomRight: 5 })
    .clip(true)
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      // 静态新上半叶
      Column() {
        this.renderDateStaticTopHalf()
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Start)

      // 静态旧下半叶
      Column() {
        this.renderDateStaticBottomHalf()
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.End)

      // 动态下折旧上半叶
      if (this.flipPhase === 1) {
        Column() {
          this.renderDateFlippingTopHalf()
        }
        .width('100%')
        .height(this.cardHeight / 2)
        .rotate({
          x: 1,
          y: 0,
          z: 0,
          angle: this.topFlapAngle,
          centerX: '50%',
          centerY: '100%'
        })
      }

      // 动态展开新下半叶
      if (this.flipPhase === 2) {
        Column() {
          this.renderDateFlippingBottomHalf()
        }
        .width('100%')
        .height(this.cardHeight / 2)
        .position({ x: 0, y: this.cardHeight / 2 })
        .rotate({
          x: 1,
          y: 0,
          z: 0,
          angle: this.bottomFlapAngle,
          centerX: '50%',
          centerY: '0%'
        })
      }

      // 中央 1.2vp 立体折缝 + 微高光线
      Column() {
        Row()
          .width('100%')
          .height(1.2)
          .backgroundColor(this.isToday ? '#40000000' : '#1E000000')
        Row()
          .width('100%')
          .height(0.5)
          .backgroundColor(this.isToday ? '#24FFFFFF' : '#14FFFFFF')
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
      .hitTestBehavior(HitTestMode.None)

      // 左右微铆钉
      Row() {
        Row()
          .width(2)
          .height(4.5)
          .borderRadius(0.5)
          .backgroundColor(this.isToday ? '#55000000' : '#26000000')
        Blank()
        Row()
          .width(2)
          .height(4.5)
          .borderRadius(0.5)
          .backgroundColor(this.isToday ? '#55000000' : '#26000000')
      }
      .width('100%')
      .height('100%')
      .alignItems(VerticalAlign.Center)
      .hitTestBehavior(HitTestMode.None)
    }
    .width('100%')
    .height(this.cardHeight)
    .borderRadius(5)
    .border({
      width: 0.8,
      color: this.isToday ? this.store.colors.transitTeal : this.store.colors.gridLine
    })
    .shadow({ radius: 2, color: '#14000000', offsetX: 0, offsetY: 1 })
    .renderGroup(this.isFlipping)
  }
}

/**
 * 周视图彩色 Solari 课程翻页叶片：
 * 保持鲜明彩色课程区分，支持工业级光影斜坡、立体转轴暗槽与动态翻折阴影，
 * 并严格遵循 animateOnAppear 门控（首帧零延迟，切周时 3D 级联翻叶）。
 */
@ComponentV2
export struct ShuYoSolariCourseFlap {
  @Param courseName: string = '';
  @Param roomCode: string = '';
  @Param courseColor: string = '#1A5FD0';
  @Param cascadeDelayMs: number = 0;
  @Param flapHeight: number = 96;
  @Param animateOnAppear: boolean = false;
  @Param replayTrigger: number = 0;
  @Event onFlapTap: () => void = () => {};

  @Local flipAngle: number = 0;
  @Local flapOpacity: number = 1;
  @Local foldShade: number = 0;
  @Local isFlipping: boolean = false;
  private store: ShuYoAppStore = ShuYoAppStore.instance();
  private timerId: number = -1;
  private isAlive: boolean = false;

  aboutToAppear(): void {
    this.isAlive = true;
    if (!this.animateOnAppear || this.store.reducedMotion) {
      this.flipAngle = 0;
      this.flapOpacity = 1;
      this.foldShade = 0;
      this.isFlipping = false;
      return;
    }
    this.playFlapMotion();
  }

  @Monitor('replayTrigger')
  onReplayChanged(): void {
    if (!this.isAlive) {
      return;
    }
    if (this.store.reducedMotion) {
      this.flipAngle = 0;
      this.flapOpacity = 1;
      this.foldShade = 0;
      this.isFlipping = false;
      return;
    }
    this.playFlapMotion();
  }

  private playFlapMotion(): void {
    if (this.timerId !== -1) {
      clearTimeout(this.timerId);
      this.timerId = -1;
    }
    this.isFlipping = true;
    this.flipAngle = -86;
    this.flapOpacity = 0.35;
    this.foldShade = 0.48;
    this.timerId = setTimeout(() => {
      this.timerId = -1;
      if (!this.isAlive) {
        return;
      }
      try {
        this.getUIContext().keyframeAnimateTo(
          {
            iterations: 1,
            onFinish: () => {
              if (this.isAlive) {
                this.flipAngle = 0;
                this.flapOpacity = 1;
                this.foldShade = 0;
                this.isFlipping = false;
              }
            }
          },
          [
            {
              duration: 185,
              curve: ShuYoSolariPhysics.gravityFoldCurve,
              event: () => {
                this.flipAngle = 6;
                this.flapOpacity = 1;
                this.foldShade = 0;
              }
            },
            {
              duration: 62,
              curve: Curve.EaseInOut,
              event: () => {
                this.flipAngle = -1.5;
                this.flapOpacity = 1;
                this.foldShade = 0;
              }
            },
            {
              duration: 58,
              curve: ShuYoMotion.snappySpring,
              event: () => {
                this.flipAngle = 0;
                this.flapOpacity = 1;
                this.foldShade = 0;
              }
            }
          ]
        );
      } catch (_err) {
        this.flipAngle = 0;
        this.flapOpacity = 1;
        this.foldShade = 0;
        this.isFlipping = false;
      }
    }, Math.max(0, Math.min(260, this.cascadeDelayMs)));
  }

  aboutToDisappear(): void {
    this.isAlive = false;
    if (this.timerId !== -1) {
      clearTimeout(this.timerId);
      this.timerId = -1;
    }
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      // 彩色叶片双半叶线性光照斜坡底板
      Column() {
        Row()
          .width('100%')
          .height('50%')
          .linearGradient({
            angle: 180,
            colors: [['#28FFFFFF', 0], ['#08FFFFFF', 1]]
          })
        Row()
          .width('100%')
          .height('50%')
          .linearGradient({
            angle: 180,
            colors: [['#08000000', 0], ['#22000000', 1]]
          })
      }
      .width('100%')
      .height('100%')
      .borderRadius(6)
      .backgroundColor(this.courseColor)
      .clip(true)

      // 课程标题 + 紧凑教室黑盒铭牌
      Column({ space: 2 }) {
        Text(this.courseName)
          .fontSize(9.5)
          .fontWeight(FontWeight.Bold)
          .fontColor('#FFFFFF')
          .maxLines(this.flapHeight >= 90 ? 3 : 2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')

        Blank()

        if (this.roomCode.length > 0 && this.roomCode !== '待定') {
          Text(this.roomCode)
            .fontSize(8)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FFFFFF')
            .fontFeature('"tnum" 1')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .padding({ left: 3.5, right: 3.5, top: 1.5, bottom: 1.5 })
            .borderRadius(3)
            .backgroundColor('#4D000000')
        }
      }
      .width('100%')
      .height('100%')
      .padding({ left: 4, right: 4, top: 4, bottom: 4 })
      .alignItems(HorizontalAlign.Start)

      // 动态翻折阴影遮罩
      if (this.isFlipping) {
        Column()
          .width('100%')
          .height('100%')
          .borderRadius(6)
          .backgroundColor('#000000')
          .opacity(this.foldShade)
          .hitTestBehavior(HitTestMode.None)
      }

      // 中央 1.4vp 物理转轴暗槽 + 下缘高光细线
      Column() {
        Row()
          .width('100%')
          .height(1.4)
          .backgroundColor('#3B000000')
        Row()
          .width('100%')
          .height(0.5)
          .backgroundColor('#28FFFFFF')
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
      .hitTestBehavior(HitTestMode.None)

      // 左右对称精致转轴卡口
      Row() {
        Row()
          .width(2.2)
          .height(5.5)
          .borderRadius(0.6)
          .backgroundColor('#59000000')
          .border({ width: 0.4, color: '#2BFFFFFF' })
        Blank()
        Row()
          .width(2.2)
          .height(5.5)
          .borderRadius(0.6)
          .backgroundColor('#59000000')
          .border({ width: 0.4, color: '#2BFFFFFF' })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .hitTestBehavior(HitTestMode.None)
    }
    .width('100%')
    .height('100%')
    .borderRadius(6)
    .border({ width: 0.8, color: '#2EFFFFFF' })
    .shadow({ radius: 4, color: '#33000000', offsetX: 0, offsetY: 1.5 })
    .opacity(this.flapOpacity)
    .rotate({
      x: 1,
      y: 0,
      z: 0,
      angle: this.flipAngle,
      centerX: '50%',
      centerY: '50%'
    })
    .renderGroup(this.isFlipping)
    .clickEffect(ShuYoMotion.snappyClick)
    .onClick(() => {
      this.onFlapTap();
    })
  }
}

/**
 * 日视图（列表模式）彩色 Solari 宽幅翻页牌。
 */
@ComponentV2
export struct ShuYoSolariDayRowFlap {
  @Param session: ShuYoCourseSession = {
    id: '',
    courseName: '',
    courseCode: '',
    teachingClassId: '',
    teacherName: '',
    campus: '',
    location: '',
    weekday: 1,
    startSection: 1,
    endSection: 2,
    sections: [],
    weeks: [],
    weekText: '',
    credit: '',
    note: '',
    isManual: false
  };
  @Param courseColor: string = '#1A5FD0';
  @Param roomCode: string = '';
  @Param campusColor: string = '#1A5FD0';
  @Param periodTime: string = '';
  @Param cascadeDelayMs: number = 0;
  @Param animateOnAppear: boolean = false;
  @Param replayTrigger: number = 0;
  @Event onCardTap: () => void = () => {};
  @Event onRoomTap: () => void = () => {};

  @Local flipAngle: number = 0;
  @Local rowOpacity: number = 1;
  @Local foldShade: number = 0;
  @Local isFlipping: boolean = false;
  private store: ShuYoAppStore = ShuYoAppStore.instance();
  private timerId: number = -1;
  private isAlive: boolean = false;

  aboutToAppear(): void {
    this.isAlive = true;
    if (!this.animateOnAppear || this.store.reducedMotion) {
      this.flipAngle = 0;
      this.rowOpacity = 1;
      this.foldShade = 0;
      this.isFlipping = false;
      return;
    }
    this.playRowFlapMotion();
  }

  @Monitor('replayTrigger')
  onReplayChanged(): void {
    if (!this.isAlive) {
      return;
    }
    if (this.store.reducedMotion) {
      this.flipAngle = 0;
      this.rowOpacity = 1;
      this.foldShade = 0;
      this.isFlipping = false;
      return;
    }
    this.playRowFlapMotion();
  }

  private playRowFlapMotion(): void {
    if (this.timerId !== -1) {
      clearTimeout(this.timerId);
      this.timerId = -1;
    }
    this.isFlipping = true;
    this.flipAngle = -78;
    this.rowOpacity = 0.35;
    this.foldShade = 0.38;
    this.timerId = setTimeout(() => {
      this.timerId = -1;
      if (!this.isAlive) {
        return;
      }
      try {
        this.getUIContext().keyframeAnimateTo(
          {
            iterations: 1,
            onFinish: () => {
              if (this.isAlive) {
                this.flipAngle = 0;
                this.rowOpacity = 1;
                this.foldShade = 0;
                this.isFlipping = false;
              }
            }
          },
          [
            {
              duration: 175,
              curve: ShuYoSolariPhysics.gravityFoldCurve,
              event: () => {
                this.flipAngle = 5.5;
                this.rowOpacity = 1;
                this.foldShade = 0;
              }
            },
            {
              duration: 60,
              curve: Curve.EaseInOut,
              event: () => {
                this.flipAngle = -1.2;
                this.rowOpacity = 1;
                this.foldShade = 0;
              }
            },
            {
              duration: 54,
              curve: ShuYoMotion.snappySpring,
              event: () => {
                this.flipAngle = 0;
                this.rowOpacity = 1;
                this.foldShade = 0;
              }
            }
          ]
        );
      } catch (_err) {
        this.flipAngle = 0;
        this.rowOpacity = 1;
        this.foldShade = 0;
        this.isFlipping = false;
      }
    }, Math.max(0, Math.min(280, this.cascadeDelayMs)));
  }

  aboutToDisappear(): void {
    this.isAlive = false;
    if (this.timerId !== -1) {
      clearTimeout(this.timerId);
      this.timerId = -1;
    }
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Row({ space: 10 }) {
        // 左侧彩色 Solari 节次机械块（立体线性柔光 + 1.4vp 转轴暗缝 + 左右铆钉）
        Stack({ alignContent: Alignment.Center }) {
          Column() {
            Row()
              .width('100%')
              .height('50%')
              .linearGradient({
                angle: 180,
                colors: [['#26FFFFFF', 0], ['#08FFFFFF', 1]]
              })
            Row()
              .width('100%')
              .height('50%')
              .linearGradient({
                angle: 180,
                colors: [['#0C000000', 0], ['#24000000', 1]]
              })
          }
          .width('100%')
          .height('100%')
          .borderRadius(6)
          .backgroundColor(this.courseColor)
          .clip(true)

          Column({ space: 1 }) {
            Text(`${this.session.startSection}-${this.session.endSection}`)
              .fontSize(14)
              .fontWeight(FontWeight.Bold)
              .fontColor('#FFFFFF')
              .fontFeature('"tnum" 1')
            Text('节')
              .fontSize(8.5)
              .fontWeight(FontWeight.Bold)
              .fontColor('#E6FFFFFF')
          }
          .alignItems(HorizontalAlign.Center)

          // 中央 1.4vp 转轴暗缝 + 下缘微反光
          Column() {
            Row().width('100%').height(1.4).backgroundColor('#45000000')
            Row().width('100%').height(0.5).backgroundColor('#28FFFFFF')
          }
          .width('100%')
          .height('100%')
          .justifyContent(FlexAlign.Center)
          .hitTestBehavior(HitTestMode.None)

          // 左右微型铰链铆钉
          Row() {
            Row()
              .width(2.2)
              .height(5.5)
              .borderRadius(0.6)
              .backgroundColor('#5C000000')
              .border({ width: 0.4, color: '#2BFFFFFF' })
            Blank()
            Row()
              .width(2.2)
              .height(5.5)
              .borderRadius(0.6)
              .backgroundColor('#5C000000')
              .border({ width: 0.4, color: '#2BFFFFFF' })
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
          .hitTestBehavior(HitTestMode.None)
        }
        .width(46)
        .height(48)
        .borderRadius(6)
        .border({ width: 0.8, color: '#28FFFFFF' })
        .shadow({ radius: 3, color: '#26000000', offsetX: 0, offsetY: 1 })
        .flexShrink(0)

        // 中部：课程名 + 时间 + 教师
        Column({ space: 3 }) {
          Text(this.session.courseName)
            .fontSize(14.5)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.store.colors.textPrimary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Row({ space: 6 }) {
            if (this.periodTime.length > 0) {
              Text(this.periodTime)
                .fontSize(10.5)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.courseColor)
                .fontFeature('"tnum" 1')
            }
            Text(this.session.teacherName.length > 0 ? this.session.teacherName : '授课教师待公布')
              .fontSize(11)
              .fontColor(this.store.colors.textTertiary)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .alignItems(VerticalAlign.Center)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        // 右侧：点击直达校园地图的黑盒教室牌
        Row() {
          ShuYoRoomBoxBadge({
            text: this.roomCode,
            sizeMode: 'normal',
            accentStripeColor: this.campusColor
          })
        }
        .padding({ left: 4, top: 4, bottom: 4 })
        .clickEffect(ShuYoMotion.snappyClick)
        .onClick(() => {
          this.onRoomTap();
        })
      }
      .width('100%')
      .padding({ left: 10, right: 12, top: 10, bottom: 10 })
      .borderRadius(9)
      .backgroundColor(this.store.colors.surface)
      .border({ width: 1, color: this.store.colors.gridLine })
      .alignItems(VerticalAlign.Center)

      // 动态翻折暗影层
      if (this.isFlipping) {
        Column()
          .width('100%')
          .height('100%')
          .borderRadius(9)
          .backgroundColor('#000000')
          .opacity(this.foldShade)
          .hitTestBehavior(HitTestMode.None)
      }

      // 宽幅翻页牌极细中缝与左右微型卡口
      Row()
        .width('100%')
        .height(0.8)
        .backgroundColor(this.store.colors.isDark ? '#20FFFFFF' : '#14000000')
        .hitTestBehavior(HitTestMode.None)

      Row() {
        Row().width(2.5).height(5.5).borderRadius(0.6).backgroundColor(this.store.colors.borderStrong)
        Blank()
        Row().width(2.5).height(5.5).borderRadius(0.6).backgroundColor(this.store.colors.borderStrong)
      }
      .width('100%')
      .hitTestBehavior(HitTestMode.None)
    }
    .width('100%')
    .opacity(this.rowOpacity)
    .rotate({
      x: 1,
      y: 0,
      z: 0,
      angle: this.flipAngle,
      centerX: '50%',
      centerY: '50%'
    })
    .renderGroup(this.isFlipping)
    .clickEffect(ShuYoMotion.lightClick)
    .onClick(() => {
      this.onCardTap();
    })
  }
}
