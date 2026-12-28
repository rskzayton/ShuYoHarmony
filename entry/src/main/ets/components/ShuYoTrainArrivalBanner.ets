import { curves } from '@kit.ArkUI';
import { ShuYoMotion } from '../core/ShuYoMotionGlass';
import { ShuYoSignageHelpers } from '../core/ShuYoSignageHelpers';
import { ShuYoAppStore } from '../store/ShuYoAppStore';
import {
  ShuYoKineticArrow,
  ShuYoLineCircleBadge,
  ShuYoRoomBoxBadge
} from './ShuYoSignageBadges';
import { ShuYoFlipCounter } from './ShuYoTransitMotion';

/**
 * 列车进站物理曲线常量：
 * - trainBrakeCurve：模拟电客车进站阻尼平稳制动停靠
 * - doorSlideCurve：模拟站台屏蔽门顺滑对开
 */
class ShuYoTrainPhysics {
  static readonly trainBrakeCurve: ICurve = curves.cubicBezierCurve(0.12, 0.88, 0.24, 1.0);
  static readonly doorSlideCurve: ICurve = curves.cubicBezierCurve(0.22, 0.85, 0.32, 1.0);
}

/**
 * SHU TRANSIT OS「列车进站 · 下节课播报」专属动效组件。
 * 融合莫斯科站台灯箱 + 列车进站阻尼制动与屏蔽门滑开 + 大阪环状线 Z 轴分层与 45° 斜箭头接力 +
 * 校区上海地铁色（7/1/11）+ 教学楼世界地铁色腰线。
 */
@ComponentV2
export struct ShuYoTrainArrivalBanner {
  @Param mode: string = 'upcoming'; // 'arriving' | 'upcoming' | 'ongoing'
  @Param courseName: string = '';
  @Param roomCode: string = '';
  @Param buildingColor: string = '#0078BE';
  @Param campusLineCode: string = '7';
  @Param campusLineColor: string = '#FF6900';
  @Param teacherName: string = '';
  @Param periodText: string = '';
  @Param countdownMinutes: number = 15;
  @Param replayTrigger: number = 0;
  @Param active: boolean = true;
  @Param compact: boolean = false;
  @Event onLocateTap: () => void = () => {};

  private readonly trainDisplayWidth: number = 84;
  private readonly trainDisplayHeight: number = 21;

  @Local trackWidth: number = 260;
  @Local trainProgress: number = 1;
  @Local brakeNudgeX: number = 0;
  @Local headlightOpacity: number = 0.14;
  @Local doorOpenRatio: number = 1;
  @Local contentShiftY: number = 0;
  @Local contentOpacity: number = 1;
  @Local beaconStep: number = 0;
  @Local arrowTrigger: number = 0;
  @Local isAnimating: boolean = false;

  private store: ShuYoAppStore = ShuYoAppStore.instance();
  private timerIds: number[] = [];
  private beaconIntervalId: number = -1;
  private animGen: number = 0;
  private isAlive: boolean = false;

  @Computed
  get ambientActive(): boolean {
    return this.active && this.store.canRunAmbientMotion;
  }

  aboutToAppear(): void {
    this.isAlive = true;
    this.syncBeaconLoop();
    if (this.ambientActive) {
      this.playArrivalSequence();
    } else {
      this.settleRestState();
    }
  }

  aboutToDisappear(): void {
    this.isAlive = false;
    this.animGen++;
    this.clearSequenceTimers();
    this.stopBeaconLoop();
  }

  @Monitor('replayTrigger')
  onReplayChanged(): void {
    if (!this.isAlive) {
      return;
    }
    this.playArrivalSequence();
  }

  @Monitor('mode', 'ambientActive')
  onStateChanged(): void {
    if (!this.isAlive) {
      return;
    }
    this.syncBeaconLoop();
  }

  private clearSequenceTimers(): void {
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

  private stopBeaconLoop(): void {
    if (this.beaconIntervalId !== -1) {
      clearInterval(this.beaconIntervalId);
      this.beaconIntervalId = -1;
    }
  }

  private syncBeaconLoop(): void {
    this.stopBeaconLoop();
    if (!this.ambientActive || this.mode !== 'arriving') {
      this.beaconStep = 0;
      return;
    }
    this.beaconIntervalId = setInterval(() => {
      if (!this.isAlive || !this.ambientActive || this.mode !== 'arriving') {
        this.stopBeaconLoop();
        return;
      }
      this.beaconStep = this.beaconStep === 0 ? 1 : 0;
    }, 700);
  }

  private settleRestState(): void {
    this.trainProgress = 1;
    this.brakeNudgeX = 0;
    this.headlightOpacity = 0.14;
    this.doorOpenRatio = 1;
    this.contentShiftY = 0;
    this.contentOpacity = 1;
    this.isAnimating = false;
  }

  /**
   * 四幕列车进站演出：
   * 1. 重置到左侧出发区、关门并亮起车头大灯
   * 2. 沿阻尼制动曲线减速滑入站台，同步拉亮教学楼地铁色轨道条
   * 3. 停靠瞬间触发空气悬挂微回弹、屏蔽门对开、课程信息 Z 轴揭示与右侧 45° 斜箭头接力
   * 4. 收尾释放 renderGroup 离屏缓存
   */
  private playArrivalSequence(): void {
    if (!this.isAlive) {
      return;
    }
    this.animGen++;
    const gen = this.animGen;
    this.clearSequenceTimers();

    if (this.store.reducedMotion) {
      this.settleRestState();
      return;
    }

    this.isAnimating = true;
    this.trainProgress = 0;
    this.brakeNudgeX = 0;
    this.headlightOpacity = 0.95;
    this.doorOpenRatio = 0;
    this.contentShiftY = 10;
    this.contentOpacity = 0.15;

    // 第 2 幕：40ms 后开始阻尼制动滑入站台（620ms）
    this.scheduleTimer(() => {
      if (!this.isAlive || gen !== this.animGen) {
        return;
      }
      try {
        this.getUIContext().animateTo(
          {
            duration: 620,
            curve: ShuYoTrainPhysics.trainBrakeCurve
          },
          () => {
            if (this.isAlive && gen === this.animGen) {
              this.trainProgress = 1;
            }
          }
        );
      } catch (_err) {
        this.settleRestState();
      }
    }, 40);

    // 第 3 幕：660ms 停靠瞬间 -> 悬挂微回弹 + 大灯收敛 + 屏蔽门开启 + 信息揭示 + 箭头接力
    this.scheduleTimer(() => {
      if (!this.isAlive || gen !== this.animGen) {
        return;
      }
      this.arrowTrigger++;
      try {
        this.getUIContext().keyframeAnimateTo(
          {
            iterations: 1
          },
          [
            {
              duration: 95,
              curve: Curve.EaseOut,
              event: () => {
                this.brakeNudgeX = 2.5;
              }
            },
            {
              duration: 140,
              curve: ShuYoMotion.snappySpring,
              event: () => {
                this.brakeNudgeX = 0;
              }
            }
          ]
        );
        this.getUIContext().animateTo(
          {
            duration: 300,
            curve: ShuYoTrainPhysics.doorSlideCurve
          },
          () => {
            if (this.isAlive && gen === this.animGen) {
              this.doorOpenRatio = 1;
              this.headlightOpacity = 0.14;
              this.contentShiftY = 0;
              this.contentOpacity = 1;
            }
          }
        );
      } catch (_err) {
        this.settleRestState();
      }
    }, 660);

    // 第 4 幕：980ms 释放离屏缓存，若即将进站且前台活跃则保持低频警示灯交替闪
    this.scheduleTimer(() => {
      if (!this.isAlive || gen !== this.animGen) {
        return;
      }
      this.isAnimating = false;
      this.syncBeaconLoop();
    }, 980);
  }

  private getHeaderBg(): string {
    if (this.mode === 'arriving') {
      return this.store.colors.alertBannerBg;
    }
    if (this.mode === 'ongoing') {
      return this.store.colors.isDark ? '#103B34' : '#E7F7F3';
    }
    return this.store.colors.surfaceAlt;
  }

  private getHeaderTextColor(): string {
    if (this.mode === 'arriving') {
      return this.store.colors.alertBannerText;
    }
    if (this.mode === 'ongoing') {
      return this.store.colors.isDark ? '#7CEBD5' : '#0F766E';
    }
    return this.store.colors.textPrimary;
  }

  private getTrainBodyColor(): string {
    return this.store.colors.isDark ? '#E5ECF6' : '#1C2330';
  }

  private getTrainWindowColor(): string {
    return this.store.colors.isDark ? '#1D293B' : '#CFE6FF';
  }

  private getTrainOffsetX(): number {
    // 计算列车从轨道左侧出发到右侧终点停靠的精准位移（保留终点圆标留白）
    const dockPadding = 30;
    const stopX = Math.max(0, this.trackWidth - this.trainDisplayWidth - dockPadding);
    const startX = -this.trainDisplayWidth - 6;
    return startX + (stopX - startX) * this.trainProgress + this.brakeNudgeX;
  }

  private getRailFillWidth(): number {
    const dockPadding = 28;
    const maxRail = Math.max(12, this.trackWidth - dockPadding);
    return Math.max(0, Math.min(maxRail, maxRail * this.trainProgress));
  }

  @Builder
  private renderTrainVector() {
    Shape() {
      // 车头暖白大灯光锥（进站高亮，停靠后柔和收敛）
      Path()
        .commands('M78 10 L96 4 L96 20 L78 16 Z')
        .fill('#80FFE88A')
        .opacity(this.headlightOpacity)
        .stroke(Color.Transparent)

      // 尾车 / 中车 / 流线斜车头三节圆角编组轮廓
      Path()
        .commands('M2 7 L23 7 L23 18 L2 18 Z M26 7 L49 7 L49 18 L26 18 Z M52 7 L71 7 C76 7 80 11 81 18 L52 18 Z')
        .fill(this.getTrainBodyColor())
        .stroke(Color.Transparent)

      // 贯穿三节车身的教学楼世界地铁色腰线
      Path()
        .commands('M2 14.5 L23 14.5 M26 14.5 L49 14.5 M52 14.5 L80 14.5')
        .stroke(this.buildingColor)
        .strokeWidth('2.4px')
        .strokeLineCap(LineCapStyle.Butt)
        .fill(Color.Transparent)

      // 清晰车窗序列
      Path()
        .commands('M5 9 L9 9 L9 12.2 L5 12.2 Z M12 9 L16 9 L16 12.2 L12 12.2 Z M18.5 9 L21.5 9 L21.5 12.2 L18.5 12.2 Z M29 9 L34 9 L34 12.2 L29 12.2 Z M37 9 L42 9 L42 12.2 L37 12.2 Z M44.5 9 L47.5 9 L47.5 12.2 L44.5 12.2 Z M55 9 L60 9 L60 12.2 L55 12.2 Z M63 9 L68 9 L68 12.2 L63 12.2 Z M71 9 L75 9 L77 12.2 L71 12.2 Z')
        .fill(this.getTrainWindowColor())
        .stroke(Color.Transparent)

      // 车头信号指示小圆点
      Path()
        .commands('M79.2 15.2 A1.3 1.3 0 1 0 79.19 15.2 Z')
        .fill(this.mode === 'arriving' ? '#FFD400' : '#4ADE80')
        .stroke(Color.Transparent)
    }
    .viewPort({ x: 0, y: 0, width: '96px', height: '24px' })
    .width(this.trainDisplayWidth)
    .height(this.trainDisplayHeight)
  }

  build() {
    Column({ space: this.compact ? 8 : 10 }) {
      // 第一层：莫斯科站台播报横幅（即将进站为高饱和暖黄底 + 双警示灯交替闪烁）
      Row({ space: 8 }) {
        if (this.mode === 'arriving') {
          Row({ space: 4 }) {
            Circle()
              .width(7)
              .height(7)
              .fill(this.beaconStep === 0 ? '#E4002B' : '#33111317')
            Circle()
              .width(7)
              .height(7)
              .fill(this.beaconStep === 1 ? '#E4002B' : '#33111317')
          }
          .alignItems(VerticalAlign.Center)
          .flexShrink(0)
        } else {
          Circle()
            .width(8)
            .height(8)
            .fill(this.mode === 'ongoing' ? '#16A34A' : this.buildingColor)
            .flexShrink(0)
        }

        Text(ShuYoSignageHelpers.buildTrainArrivalHeadline(this.mode, this.countdownMinutes))
          .fontSize(this.compact ? 11 : 12)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.getHeaderTextColor())
          .fontFeature('"tnum" 1')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)

        if (!this.compact) {
          Text('点击轨道重播')
            .fontSize(9.5)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.mode === 'arriving' ? '#B3111317' : this.store.colors.textTertiary)
            .flexShrink(0)
        }
      }
      .width('100%')
      .padding({ left: 10, right: 10, top: this.compact ? 6 : 7, bottom: this.compact ? 6 : 7 })
      .borderRadius(7)
      .backgroundColor(this.getHeaderBg())
      .border({
        width: this.mode === 'upcoming' ? 0.8 : 0,
        color: this.store.colors.gridLine
      })
      .alignItems(VerticalAlign.Center)

      // 第二层：流线 3 节编组列车进站轨道 + 屏蔽门开合光带（点击随时重播）
      Stack({ alignContent: Alignment.Start }) {
        // 轨道底槽
        Row()
          .width('100%')
          .height(3.5)
          .borderRadius(2)
          .backgroundColor(this.store.colors.gridLine)
          .position({ x: 0, y: 24 })

        // 车尾同步拉亮的教学楼世界地铁色轨道条
        Row()
          .width(this.getRailFillWidth())
          .height(3.5)
          .borderRadius(2)
          .backgroundColor(this.buildingColor)
          .position({ x: 0, y: 24 })

        // 屏蔽门对开光带（停靠瞬间从中央向左右滑开）
        Row({ space: 0 }) {
          Row()
            .width(Math.max(4, (1 - this.doorOpenRatio) * 34))
            .height(2.5)
            .borderRadius(1.5)
            .backgroundColor(this.buildingColor)
            .opacity(0.65)
          Row()
            .width(Math.max(0, this.doorOpenRatio * 48))
            .height(2.5)
          Row()
            .width(Math.max(4, (1 - this.doorOpenRatio) * 34))
            .height(2.5)
            .borderRadius(1.5)
            .backgroundColor(this.buildingColor)
            .opacity(0.65)
        }
        .position({ x: Math.max(8, this.trackWidth - 118), y: 29 })
        .opacity(this.trainProgress >= 0.9 ? 1 : 0.25)

        // 左侧出发信号点
        Circle()
          .width(7)
          .height(7)
          .fill(this.store.colors.surface)
          .stroke(this.buildingColor)
          .strokeWidth(1.8)
          .position({ x: 0, y: 22.2 })

        // 3 节编组流线地铁列车主体
        Row() {
          this.renderTrainVector()
        }
        .position({ x: 0, y: 2 })
        .translate({ x: this.getTrainOffsetX(), y: 0 })

        // 右侧终点站台校区上海地铁线路圆标（7 / 1 / 11）
        Row() {
          ShuYoLineCircleBadge({
            label: this.campusLineCode,
            badgeColor: this.campusLineColor,
            diameter: 22
          })
        }
        .position({ x: Math.max(0, this.trackWidth - 22), y: 12 })
      }
      .width('100%')
      .height(34)
      .clip(true)
      .onSizeChange((_oldVal: SizeOptions, newVal: SizeOptions) => {
        const w = Number(newVal.width);
        if (Number.isFinite(w) && w > 0 && Math.abs(w - this.trackWidth) >= 2) {
          this.trackWidth = w;
        }
      })
      .onClick(() => {
        this.playArrivalSequence();
      })

      // 第三层：大阪环状线 Z 轴分层课程信息揭示区
      Row({ space: 10 }) {
        // 左侧静止锚点：教学楼世界地铁色黑盒铭牌 + 节次时间
        Column({ space: 4 }) {
          ShuYoRoomBoxBadge({
            text: this.roomCode.length > 0 ? this.roomCode : '待定',
            sizeMode: this.compact ? 'normal' : 'hero',
            accentStripeColor: this.buildingColor
          })
          if (this.periodText.length > 0) {
            Text(this.periodText)
              .fontSize(9.5)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.store.colors.textTertiary)
              .fontFeature('"tnum" 1')
              .maxLines(1)
          }
        }
        .alignItems(HorizontalAlign.Start)
        .flexShrink(0)

        // 中层：翻牌倒计时 + 下节课课程名 + 教师（随列车停靠微错峰揭示）
        Column({ space: 3 }) {
          Row({ space: 5 }) {
            ShuYoFlipCounter({
              valueText: `${Math.max(1, Math.floor(this.countdownMinutes))}`,
              fontSize: this.compact ? 19 : 23,
              fontColor: this.mode === 'arriving'
                ? this.store.colors.warning
                : (this.mode === 'ongoing' ? this.store.colors.transitTeal : this.buildingColor)
            })
            Text(this.mode === 'ongoing' ? 'MIN LEFT' : 'MIN')
              .fontSize(9.5)
              .fontWeight(FontWeight.Bold)
              .letterSpacing(0.8)
              .fontColor(this.store.colors.textTertiary)
              .padding({ bottom: 2 })
          }
          .alignItems(VerticalAlign.Bottom)

          Text(this.courseName)
            .fontSize(this.compact ? 13.5 : 15)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.store.colors.textPrimary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')

          if (this.teacherName.length > 0 && !this.compact) {
            Text(this.teacherName)
              .fontSize(11)
              .fontColor(this.store.colors.textTertiary)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%')
          }
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        .translate({ x: 0, y: this.contentShiftY })
        .opacity(this.contentOpacity)

        // 右侧：停靠瞬间联动大阪 45° 斜箭头三段接力
        Column({ space: 2 }) {
          ShuYoKineticArrow({
            arrowColor: this.mode === 'arriving' ? this.store.colors.warning : this.campusLineColor,
            arrowSize: this.compact ? 22 : 26,
            variant: 'diagonal',
            autoPulse: this.mode === 'arriving',
            active: this.active,
            triggerCount: this.arrowTrigger
          })
          Text('定位')
            .fontSize(9.5)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.store.colors.textTertiary)
        }
        .alignItems(HorizontalAlign.Center)
        .flexShrink(0)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .clickEffect(ShuYoMotion.lightClick)
      .onClick(() => {
        this.onLocateTap();
      })
    }
    .width('100%')
    .renderGroup(this.isAnimating)
  }
}
