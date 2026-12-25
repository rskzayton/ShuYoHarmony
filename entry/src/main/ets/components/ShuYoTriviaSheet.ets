import { ShuYoMotion } from '../core/ShuYoMotionGlass';
import { ShuYoTrivia, ShuYoTriviaItem } from '../core/ShuYoTrivia';
import { ShuYoAppStore } from '../store/ShuYoAppStore';

/**
 * 可复用的「上大校史小彩蛋」半屏浏览组件，供首页底栏与设置页版本号彩蛋共用。
 */
@ComponentV2
export struct ShuYoTriviaSheetContent {
  @Param initialIndex: number = 0;
  @Local activeIndex: number = 0;
  private store: ShuYoAppStore = ShuYoAppStore.instance();

  aboutToAppear(): void {
    const count = ShuYoTrivia.items.length;
    this.activeIndex = ((this.initialIndex % count) + count) % count;
  }

  private currentItem(): ShuYoTriviaItem {
    return ShuYoTrivia.getItem(this.activeIndex);
  }

  build() {
    Column({ space: 14 }) {
      // 顶部标题与进度胶囊
      Row({ space: 8 }) {
        SymbolGlyph($r('sys.symbol.star_fill'))
          .fontSize(18)
          .minFontScale(1)
          .constraintSize({ minWidth: 18, minHeight: 18 })
          .flexShrink(0)
          .fontColor([this.store.colors.accent])
        Text('上大冷知识 · 校史小彩蛋')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.store.colors.textPrimary)
          .layoutWeight(1)
        Text(`${this.activeIndex + 1} / ${ShuYoTrivia.items.length}`)
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.store.colors.accent)
          .padding({ left: 10, right: 10, top: 4, bottom: 4 })
          .borderRadius(12)
          .backgroundColor(this.store.colors.accentSoft)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      // 当前冷知识详情卡
      Column({ space: 10 }) {
        Text(this.currentItem().tag)
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.store.colors.accent)
          .padding({ left: 8, right: 8, top: 3, bottom: 3 })
          .borderRadius(8)
          .backgroundColor(this.store.colors.accentSoft)

        Text(this.currentItem().title)
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.store.colors.textPrimary)

        Text(this.currentItem().body)
          .fontSize(14)
          .lineHeight(22)
          .fontColor(this.store.colors.textSecondary)
      }
      .width('100%')
      .padding(16)
      .borderRadius(16)
      .backgroundColor(this.store.colors.surface)
      .border({ width: 1, color: this.store.colors.border })
      .alignItems(HorizontalAlign.Start)

      // 切换操作栏
      Row({ space: 10 }) {
        Button() {
          Row({ space: 4 }) {
            SymbolGlyph($r('sys.symbol.chevron_left'))
              .fontSize(18)
              .minFontScale(1)
              .constraintSize({ minWidth: 18, minHeight: 18 })
              .flexShrink(0)
              .fontColor([this.store.colors.textPrimary])
            Text('上一条')
              .fontSize(13)
              .fontColor(this.store.colors.textPrimary)
          }
        }
        .layoutWeight(1)
        .height(38)
        .borderRadius(12)
        .backgroundColor(this.store.colors.surfaceAlt)
        .border({ width: 1, color: this.store.colors.border })
        .clickEffect(ShuYoMotion.lightClick)
        .onClick(() => {
          this.activeIndex = ShuYoTrivia.prevIndex(this.activeIndex);
        })

        Button() {
          Row({ space: 4 }) {
            SymbolGlyph($r('sys.symbol.arrow_clockwise'))
              .fontSize(16)
              .minFontScale(1)
              .constraintSize({ minWidth: 16, minHeight: 16 })
              .flexShrink(0)
              .fontColor([this.store.colors.accent])
            Text('手气不错')
              .fontSize(13)
              .fontColor(this.store.colors.accent)
          }
        }
        .layoutWeight(1)
        .height(38)
        .borderRadius(12)
        .backgroundColor(this.store.colors.accentSoft)
        .clickEffect(ShuYoMotion.lightClick)
        .onClick(() => {
          this.activeIndex = ShuYoTrivia.randomDifferentIndex(this.activeIndex);
        })

        Button() {
          Row({ space: 4 }) {
            Text('下一条')
              .fontSize(13)
              .fontColor(this.store.colors.onAccent)
            SymbolGlyph($r('sys.symbol.chevron_right'))
              .fontSize(18)
              .minFontScale(1)
              .constraintSize({ minWidth: 18, minHeight: 18 })
              .flexShrink(0)
              .fontColor([this.store.colors.onAccent])
          }
        }
        .layoutWeight(1)
        .height(38)
        .borderRadius(12)
        .backgroundColor(this.store.colors.accent)
        .clickEffect(ShuYoMotion.lightClick)
        .onClick(() => {
          this.activeIndex = ShuYoTrivia.nextIndex(this.activeIndex);
        })
      }
      .width('100%')

      Text('全部彩蛋目录')
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.store.colors.textTertiary)
        .width('100%')

      // 全部冷知识索引列表
      Scroll() {
        Column({ space: 8 }) {
          ForEach(ShuYoTrivia.items, (item: ShuYoTriviaItem, idx: number) => {
            Row({ space: 10 }) {
              Text(`${idx + 1}`)
                .fontSize(12)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.activeIndex === idx ? this.store.colors.onAccent : this.store.colors.textTertiary)
                .width(22)
                .height(22)
                .textAlign(TextAlign.Center)
                .borderRadius(11)
                .backgroundColor(this.activeIndex === idx ? this.store.colors.accent : this.store.colors.surfaceAlt)

              Column({ space: 2 }) {
                Text(item.title)
                  .fontSize(14)
                  .fontWeight(this.activeIndex === idx ? FontWeight.Bold : FontWeight.Medium)
                  .fontColor(this.activeIndex === idx ? this.store.colors.accent : this.store.colors.textPrimary)
                Text(item.tag)
                  .fontSize(11)
                  .fontColor(this.store.colors.textMuted)
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)

              SymbolGlyph($r('sys.symbol.chevron_right'))
                .fontSize(18)
                .minFontScale(1)
                .constraintSize({ minWidth: 18, minHeight: 18 })
                .flexShrink(0)
                .fontColor([this.store.colors.textMuted])
            }
            .width('100%')
            .padding({ left: 12, right: 12, top: 10, bottom: 10 })
            .borderRadius(12)
            .backgroundColor(this.activeIndex === idx ? this.store.colors.accentSoft : this.store.colors.surface)
            .border({
              width: 1,
              color: this.activeIndex === idx ? this.store.colors.accent : this.store.colors.border
            })
            .clickEffect(ShuYoMotion.lightClick)
            .onClick(() => {
              this.activeIndex = idx;
            })
          }, (item: ShuYoTriviaItem): string => `trivia-${item.id}`)
        }
        .width('100%')
        .padding({ bottom: 16 })
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .padding({ left: 16, right: 16, top: 16, bottom: 20 })
    .backgroundColor(this.store.colors.background)
  }
}
