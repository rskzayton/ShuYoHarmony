import { ShuYoGlass, ShuYoMotion } from '../core/ShuYoMotionGlass';
import { ShuYoWindowState } from '../core/WindowAdaptiveState';
import { ShuYoAppStore } from '../store/ShuYoAppStore';
import { ShuYoRoomBoxBadge } from './ShuYoSignageBadges';
import { ShuYoTransitIcon } from './ShuYoTransitIcons';

@ComponentV2
export struct ShuYoTopBar {
  @Param headerTitle: string = '';
  @Param subtitleText: string = '';
  @Param showBack: boolean = true;
  @Param rightLabel: string = '';
  @Param rightSymbolName: string = '';
  @Param lineColor: string = '';
  @Param iconKind: string = '';
  @Event onBackTap: () => void = () => {};
  @Event onRightTap: () => void = () => {};
  private store: ShuYoAppStore = ShuYoAppStore.instance();
  private win: ShuYoWindowState = ShuYoWindowState.instance();

  build() {
    Column({ space: 0 }) {
      // 莫斯科站台顶梁细线路轨
      Row()
        .width('100%')
        .height(2)
        .backgroundColor(this.lineColor.length > 0 ? this.lineColor : this.store.colors.transitTeal)

      Row({ space: 10 }) {
        if (this.showBack) {
          Button({ type: ButtonType.Normal }) {
            SymbolGlyph($r('sys.symbol.chevron_left'))
              .fontSize(18)
              .minFontScale(1)
              .constraintSize({ minWidth: 18, minHeight: 18 })
              .fontColor([this.store.colors.textPrimary])
          }
          .width(34)
          .height(34)
          .borderRadius(8)
          .backgroundColor(this.store.colors.surfaceAlt)
          .border({ width: 0.8, color: this.store.colors.gridLine })
          .clickEffect(ShuYoMotion.snappyClick)
          .onClick(() => {
            this.onBackTap();
          })
        }

        if (this.iconKind.length > 0) {
          ShuYoTransitIcon({
            kind: this.iconKind,
            iconSize: 26,
            accentColor: this.lineColor
          })
        }

        Column({ space: 1 }) {
          Text(this.headerTitle)
            .fontSize(this.win.isSmallSquareScreen ? 16 : 17.5)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.store.colors.textPrimary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          if (this.subtitleText.length > 0) {
            Text(this.subtitleText)
              .fontSize(10.5)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.store.colors.textTertiary)
              .fontFeature('"tnum" 1')
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        if (this.rightLabel.length > 0) {
          Button(this.rightLabel)
            .height(30)
            .fontSize(12)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.store.colors.signageBoxText)
            .backgroundColor(this.store.colors.signageBoxBg)
            .borderRadius(6)
            .padding({ left: 11, right: 11 })
            .clickEffect(ShuYoMotion.snappyClick)
            .onClick(() => {
              this.onRightTap();
            })
        } else if (this.rightSymbolName === 'refresh') {
          Button({ type: ButtonType.Normal }) {
            SymbolGlyph($r('sys.symbol.arrow_clockwise'))
              .fontSize(17)
              .minFontScale(1)
              .constraintSize({ minWidth: 17, minHeight: 17 })
              .fontColor([this.store.colors.textPrimary])
          }
          .width(34)
          .height(34)
          .borderRadius(8)
          .backgroundColor(this.store.colors.surfaceAlt)
          .border({ width: 0.8, color: this.store.colors.gridLine })
          .clickEffect(ShuYoMotion.snappyClick)
          .onClick(() => {
            this.onRightTap();
          })
        } else if (this.rightSymbolName === 'add') {
          Button({ type: ButtonType.Normal }) {
            SymbolGlyph($r('sys.symbol.plus'))
              .fontSize(17)
              .minFontScale(1)
              .constraintSize({ minWidth: 17, minHeight: 17 })
              .fontColor([this.store.colors.signageBoxText])
          }
          .width(34)
          .height(34)
          .borderRadius(8)
          .backgroundColor(this.store.colors.signageBoxBg)
          .clickEffect(ShuYoMotion.snappyClick)
          .onClick(() => {
            this.onRightTap();
          })
        }
      }
      .width('100%')
      .height(this.win.isSmallSquareScreen ? 44 : 52)
      .padding({ left: this.win.pagePaddingH, right: this.win.pagePaddingH })
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .backgroundColor(Color.Transparent)
    .backgroundBlurStyle(BlurStyle.COMPONENT_THIN, {
      colorMode: ShuYoGlass.blurColorMode(this.store.colors.isDark),
      adaptiveColor: AdaptiveColor.DEFAULT,
      scale: 0.8
    })
    .border({
      width: { bottom: 0.8 },
      color: this.store.colors.gridLine
    })
  }
}

@ComponentV2
export struct ShuYoEmptyState {
  @Param emptyTitle: string = '暂无内容';
  @Param emptyHint: string = '';
  @Param actionText: string = '';
  @Event onActionTap: () => void = () => {};
  private readonly pulseEffect: PulseSymbolEffect = new PulseSymbolEffect();
  private store: ShuYoAppStore = ShuYoAppStore.instance();

  build() {
    Column({ space: 10 }) {
      ShuYoRoomBoxBadge({
        text: 'NO SERVICE',
        sizeMode: 'compact',
        accentStripeColor: this.store.colors.textMuted
      })
      SymbolGlyph($r('sys.symbol.info_circle'))
        .fontSize(34)
        .minFontScale(1)
        .constraintSize({ minWidth: 34, minHeight: 34 })
        .fontColor([this.store.colors.textMuted])
        .symbolEffect(this.pulseEffect, this.store.canRunAmbientMotion)
      Text(this.emptyTitle)
        .fontSize(15)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.store.colors.textSecondary)
      if (this.emptyHint.length > 0) {
        Text(this.emptyHint)
          .fontSize(12.5)
          .fontColor(this.store.colors.textTertiary)
          .textAlign(TextAlign.Center)
      }
      if (this.actionText.length > 0) {
        Button(this.actionText)
          .height(36)
          .fontSize(13)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.store.colors.signageBoxText)
          .backgroundColor(this.store.colors.signageBoxBg)
          .borderRadius(7)
          .padding({ left: 18, right: 18 })
          .margin({ top: 4 })
          .clickEffect(ShuYoMotion.lightClick)
          .onClick(() => {
            this.onActionTap();
          })
      }
    }
    .width('100%')
    .padding({ top: 36, bottom: 36, left: 24, right: 24 })
    .alignItems(HorizontalAlign.Center)
  }
}

@ComponentV2
export struct ShuYoSectionHeader {
  @Param sectionTitle: string = '';
  @Param sectionCode: string = '';
  @Param lineColor: string = '';
  @Param actionLabel: string = '';
  @Event onActionTap: () => void = () => {};
  private store: ShuYoAppStore = ShuYoAppStore.instance();

  build() {
    Row({ space: 8 }) {
      Column()
        .width(3.5)
        .height(15)
        .borderRadius(1.5)
        .backgroundColor(this.lineColor.length > 0 ? this.lineColor : this.store.colors.accent)
        .flexShrink(0)

      Row({ space: 6 }) {
        Text(this.sectionTitle)
          .fontSize(15.5)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.store.colors.textPrimary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (this.sectionCode.length > 0) {
          Text(this.sectionCode)
            .fontSize(9.5)
            .fontWeight(FontWeight.Bold)
            .letterSpacing(0.9)
            .fontColor(this.store.colors.textMuted)
            .maxLines(1)
        }
      }
      .alignItems(VerticalAlign.Bottom)
      .layoutWeight(1)
      if (this.actionLabel.length > 0) {
        Row({ space: 2 }) {
          Text(this.actionLabel)
            .fontSize(12)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.store.colors.accent)
          SymbolGlyph($r('sys.symbol.chevron_right'))
            .fontSize(14)
            .minFontScale(1)
            .constraintSize({ minWidth: 14, minHeight: 14 })
            .flexShrink(0)
            .fontColor([this.store.colors.accent])
        }
        .alignItems(VerticalAlign.Center)
        .clickEffect(ShuYoMotion.lightClick)
        .onClick(() => {
          this.onActionTap();
        })
      }
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }
}
