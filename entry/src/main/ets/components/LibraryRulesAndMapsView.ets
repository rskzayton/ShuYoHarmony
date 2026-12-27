import { ShuYoGlass } from '../core/ShuYoMotionGlass';
import { ShuYoColorPalette, ShuYoThemes } from '../core/ShuYoTheme';
import { ShuYoWindowState } from '../core/WindowAdaptiveState';
import { LibraryBookingService } from '../services/LibraryBookingService';

// ArkTS 要求 $rawfile() 参数必须为编译期字符串字面量，此处静态映射原图资源
function resolvePreviewRawfile(mapKey: string): Resource {
  if (mapKey === 'qwc_5f') {
    return $rawfile('library_booking/qianweichang_5f.jpg');
  }
  if (mapKey === 'lib_map') {
    return $rawfile('library_booking/lib_map.jpg');
  }
  if (mapKey === 'study_seats') {
    return $rawfile('library_booking/seats.jpg');
  }
  return $rawfile('library_booking/qianweichang_4f.jpg');
}

/**
 * 图书馆预约“说明与规则”独立视图（含各馆就座惯例、高清楼层图入口、规则与 Q&A）。
 */
@ComponentV2
export struct LibraryRulesTabContent {
  @Param colors: ShuYoColorPalette = ShuYoThemes.all[0].colors;
  @Event onSwitchToFloorPlan: () => void = () => {};
  @Event onOpenMapPreview: (mapKey: string) => void = (_mapKey: string) => {};
  private win: ShuYoWindowState = ShuYoWindowState.instance();

  build() {
    Scroll() {
      Column({ space: 14 }) {
        // 置顶说明卡：各馆就座方式与校本部惯例对比
        Column({ space: 8 }) {
          Row({ space: 6 }) {
            SymbolGlyph($r('sys.symbol.info_circle'))
              .fontSize(17)
              .minFontScale(1)
              .constraintSize({ minWidth: 17, minHeight: 17 })
              .flexShrink(0)
              .fontColor([this.colors.accent])
            Text('各馆就座方式与校本部惯例')
              .fontSize(15)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.colors.textPrimary)
          }
          .width('100%')

          Text('• 宝山校本部图书馆（主馆）：日常几乎不使用线上预约，校内惯例为「先到先得」——刷校园卡/刷脸过闸机后直接找空位入座即可（离开请带走随身物品，勿占座）。')
            .fontSize(13)
            .lineHeight(20)
            .fontColor(this.colors.textPrimary)
          Text('• 钱伟长图书馆（宝山分馆）：已内置四楼（外圈 248 / 内圈 56）与五楼（外圈 123 / 内圈 58）座位分布图，支持超星当天线上预约。')
            .fontSize(13)
            .lineHeight(20)
            .fontColor(this.colors.textSecondary)
          Text('• 宝山 24H 学习空间 / 嘉定联合馆 / 延长文荟馆等：请按预约规则先预约再签到使用。')
            .fontSize(13)
            .lineHeight(20)
            .fontColor(this.colors.textSecondary)
        }
        .width('100%')
        .padding(14)
        .borderRadius(16)
        .backgroundColor(this.colors.accentSoft)
        .border({ width: 0.8, color: ShuYoGlass.cardGlassBorder(this.colors) })
        .alignItems(HorizontalAlign.Start)

        Column({ space: 10 }) {
          Row() {
            Text('场馆楼层示意图（点击放大）')
              .fontSize(15)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.colors.textPrimary)
              .layoutWeight(1)
            Button('查看时段空位平面图')
              .height(28)
              .fontSize(11)
              .fontColor(this.colors.onAccent)
              .backgroundColor(this.colors.accent)
              .borderRadius(14)
              .padding({ left: 10, right: 10 })
              .onClick(() => {
                this.onSwitchToFloorPlan();
              })
          }
          .width('100%')

          if (this.win.isWideScreen) {
            GridRow({ columns: { sm: 4, md: 8, lg: 8 }, gutter: { x: 12, y: 12 } }) {
              GridCol({ span: { sm: 4, md: 4, lg: 4 } }) {
                Column({ space: 6 }) {
                  Text('钱伟长图书馆 · 四楼座位分布图（外圈 248 / 内圈 56）')
                    .fontSize(12)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.colors.textSecondary)
                  Image($rawfile('library_booking/qianweichang_4f.jpg'))
                    .width('100%')
                    .height(190)
                    .constraintSize({ maxHeight: this.win.maxSingleImageHeightVp })
                    .objectFit(ImageFit.Contain)
                    .borderRadius(12)
                    .backgroundColor('#DFEEFA')
                    .onClick(() => {
                      this.onOpenMapPreview('qwc_4f');
                    })
                }
                .width('100%')
                .alignItems(HorizontalAlign.Start)
              }

              GridCol({ span: { sm: 4, md: 4, lg: 4 } }) {
                Column({ space: 6 }) {
                  Text('钱伟长图书馆 · 五楼座位分布图（外圈 123 / 内圈 58）')
                    .fontSize(12)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.colors.textSecondary)
                  Image($rawfile('library_booking/qianweichang_5f.jpg'))
                    .width('100%')
                    .height(190)
                    .constraintSize({ maxHeight: this.win.maxSingleImageHeightVp })
                    .objectFit(ImageFit.Contain)
                    .borderRadius(12)
                    .backgroundColor('#DFEEFA')
                    .onClick(() => {
                      this.onOpenMapPreview('qwc_5f');
                    })
                }
                .width('100%')
                .alignItems(HorizontalAlign.Start)
              }

              GridCol({ span: { sm: 4, md: 4, lg: 4 } }) {
                Column({ space: 6 }) {
                  Text('宝山 24H 学习空间 · 区域分布图')
                    .fontSize(12)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.colors.textSecondary)
                  Image($rawfile('library_booking/lib_map.jpg'))
                    .width('100%')
                    .height(190)
                    .constraintSize({ maxHeight: this.win.maxSingleImageHeightVp })
                    .objectFit(ImageFit.Contain)
                    .borderRadius(12)
                    .onClick(() => {
                      this.onOpenMapPreview('lib_map');
                    })
                }
                .width('100%')
                .alignItems(HorizontalAlign.Start)
              }

              GridCol({ span: { sm: 4, md: 4, lg: 4 } }) {
                Column({ space: 6 }) {
                  Text('宝山 24H 学习空间 · 座位编号图')
                    .fontSize(12)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.colors.textSecondary)
                  Image($rawfile('library_booking/seats.jpg'))
                    .width('100%')
                    .height(190)
                    .constraintSize({ maxHeight: this.win.maxSingleImageHeightVp })
                    .objectFit(ImageFit.Contain)
                    .borderRadius(12)
                    .onClick(() => {
                      this.onOpenMapPreview('study_seats');
                    })
                }
                .width('100%')
                .alignItems(HorizontalAlign.Start)
              }
            }
            .width('100%')
          } else {
            Text('钱伟长图书馆 · 四楼座位分布图（外圈 248 / 内圈 56）')
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.colors.textSecondary)
            Image($rawfile('library_booking/qianweichang_4f.jpg'))
              .width('100%')
              .height(190)
              .constraintSize({ maxHeight: this.win.maxSingleImageHeightVp })
              .objectFit(ImageFit.Contain)
              .borderRadius(12)
              .backgroundColor('#DFEEFA')
              .onClick(() => {
                this.onOpenMapPreview('qwc_4f');
              })

            Text('钱伟长图书馆 · 五楼座位分布图（外圈 123 / 内圈 58）')
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.colors.textSecondary)
            Image($rawfile('library_booking/qianweichang_5f.jpg'))
              .width('100%')
              .height(190)
              .constraintSize({ maxHeight: this.win.maxSingleImageHeightVp })
              .objectFit(ImageFit.Contain)
              .borderRadius(12)
              .backgroundColor('#DFEEFA')
              .onClick(() => {
                this.onOpenMapPreview('qwc_5f');
              })

            Text('宝山 24H 学习空间 · 区域分布图')
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.colors.textSecondary)
            Image($rawfile('library_booking/lib_map.jpg'))
              .width('100%')
              .height(190)
              .constraintSize({ maxHeight: this.win.maxSingleImageHeightVp })
              .objectFit(ImageFit.Contain)
              .borderRadius(12)
              .onClick(() => {
                this.onOpenMapPreview('lib_map');
              })

            Text('宝山 24H 学习空间 · 座位编号图')
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.colors.textSecondary)
            Image($rawfile('library_booking/seats.jpg'))
              .width('100%')
              .height(190)
              .constraintSize({ maxHeight: this.win.maxSingleImageHeightVp })
              .objectFit(ImageFit.Contain)
              .borderRadius(12)
              .onClick(() => {
                this.onOpenMapPreview('study_seats');
              })
          }
        }
        .width('100%')
        .padding(14)
        .borderRadius(16)
        .backgroundColor(this.colors.surface)
        .border({ width: 1, color: this.colors.border })
        .alignItems(HorizontalAlign.Start)

        Column({ space: 8 }) {
          Text('预约规则说明')
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.colors.textPrimary)
          Text(LibraryBookingService.getRulesMarkdown())
            .fontSize(13)
            .lineHeight(20)
            .fontColor(this.colors.textSecondary)
        }
        .width('100%')
        .padding(14)
        .borderRadius(16)
        .backgroundColor(this.colors.surface)
        .border({ width: 1, color: this.colors.border })
        .alignItems(HorizontalAlign.Start)

        Column({ space: 8 }) {
          Text('常见问题 Q&A')
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.colors.textPrimary)
          Text(LibraryBookingService.getQaMarkdown())
            .fontSize(13)
            .lineHeight(20)
            .fontColor(this.colors.textSecondary)
        }
        .width('100%')
        .padding(14)
        .borderRadius(16)
        .backgroundColor(this.colors.surface)
        .border({ width: 1, color: this.colors.border })
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .padding({ left: this.win.pagePaddingH, right: this.win.pagePaddingH, bottom: 24 })
    }
    .layoutWeight(1)
    .scrollBar(BarState.Off)
  }
}

/**
 * 图书馆高清原图全屏缩放/拖拽查看浮层。
 */
@ComponentV2
export struct LibraryRawMapPreviewCover {
  @Param initialMapKey: string = 'qwc_4f';
  @Param colors: ShuYoColorPalette = ShuYoThemes.all[0].colors;
  @Event onClose: () => void = () => {};

  @Local previewMapKey: string = 'qwc_4f';
  @Local previewZoom: number = 1.0;
  @Local previewOffsetX: number = 0;
  @Local previewOffsetY: number = 0;
  private previewPinchStart: number = 1.0;
  private previewPanStartX: number = 0;
  private previewPanStartY: number = 0;

  aboutToAppear(): void {
    this.previewMapKey = this.initialMapKey;
    this.resetPreviewTransform();
  }

  private resetPreviewTransform(): void {
    this.previewZoom = 1.0;
    this.previewOffsetX = 0;
    this.previewOffsetY = 0;
  }

  private getPreviewMapTitle(): string {
    if (this.previewMapKey === 'qwc_5f') {
      return '钱伟长图书馆 · 五楼座位分布图';
    }
    if (this.previewMapKey === 'lib_map') {
      return '24H学习空间 · 区域分布图';
    }
    if (this.previewMapKey === 'study_seats') {
      return '24H学习空间 · 座位分布图';
    }
    return '钱伟长图书馆 · 四楼座位分布图';
  }

  private getPreviewChipBg(key: string): string {
    return this.previewMapKey === key ? this.colors.accent : 'rgba(255,255,255,0.16)';
  }

  private getPreviewChipText(key: string): string {
    return this.previewMapKey === key ? this.colors.onAccent : '#FFFFFF';
  }

  build() {
    Column({ space: 10 }) {
      // 顶部栏
      Row({ space: 10 }) {
        Text(this.getPreviewMapTitle())
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor('#FFFFFF')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.xmark'))
            .fontSize(16)
            .minFontScale(1)
            .constraintSize({ minWidth: 16, minHeight: 16 })
            .fontColor(['#FFFFFF'])
        }
        .width(34)
        .height(34)
        .backgroundColor('rgba(255,255,255,0.18)')
        .onClick(() => {
          this.onClose();
        })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 14 })

      // 楼层/图源切换胶囊
      Scroll() {
        Row({ space: 8 }) {
          Button('钱伟长四楼')
            .height(28)
            .fontSize(12)
            .fontColor(this.getPreviewChipText('qwc_4f'))
            .backgroundColor(this.getPreviewChipBg('qwc_4f'))
            .borderRadius(14)
            .padding({ left: 12, right: 12 })
            .onClick(() => {
              this.previewMapKey = 'qwc_4f';
              this.resetPreviewTransform();
            })
          Button('钱伟长五楼')
            .height(28)
            .fontSize(12)
            .fontColor(this.getPreviewChipText('qwc_5f'))
            .backgroundColor(this.getPreviewChipBg('qwc_5f'))
            .borderRadius(14)
            .padding({ left: 12, right: 12 })
            .onClick(() => {
              this.previewMapKey = 'qwc_5f';
              this.resetPreviewTransform();
            })
          Button('24H区域图')
            .height(28)
            .fontSize(12)
            .fontColor(this.getPreviewChipText('lib_map'))
            .backgroundColor(this.getPreviewChipBg('lib_map'))
            .borderRadius(14)
            .padding({ left: 12, right: 12 })
            .onClick(() => {
              this.previewMapKey = 'lib_map';
              this.resetPreviewTransform();
            })
          Button('24H座位图')
            .height(28)
            .fontSize(12)
            .fontColor(this.getPreviewChipText('study_seats'))
            .backgroundColor(this.getPreviewChipBg('study_seats'))
            .borderRadius(14)
            .padding({ left: 12, right: 12 })
            .onClick(() => {
              this.previewMapKey = 'study_seats';
              this.resetPreviewTransform();
            })
        }
        .padding({ left: 16, right: 16 })
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%')

      // 高清原图缩放/拖拽查看区
      Stack({ alignContent: Alignment.Center }) {
        Image(resolvePreviewRawfile(this.previewMapKey))
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Contain)
          .scale({
            x: this.previewZoom,
            y: this.previewZoom,
            centerX: '50%',
            centerY: '50%'
          })
          .translate({ x: this.previewOffsetX, y: this.previewOffsetY })
      }
      .layoutWeight(1)
      .width('100%')
      .clip(true)
      .gesture(
        GestureGroup(
          GestureMode.Parallel,
          PinchGesture({ fingers: 2 })
            .onActionStart(() => {
              this.previewPinchStart = this.previewZoom;
            })
            .onActionUpdate((ev: GestureEvent) => {
              const next = Math.max(1.0, Math.min(5.0, this.previewPinchStart * ev.scale));
              this.previewZoom = next;
              if (next <= 1.02) {
                this.previewOffsetX = 0;
                this.previewOffsetY = 0;
              }
            }),
          PanGesture({ fingers: 1 })
            .onActionStart(() => {
              this.previewPanStartX = this.previewOffsetX;
              this.previewPanStartY = this.previewOffsetY;
            })
            .onActionUpdate((ev: GestureEvent) => {
              if (this.previewZoom <= 1.02) {
                return;
              }
              this.previewOffsetX = Math.max(-420, Math.min(420, this.previewPanStartX + ev.offsetX));
              this.previewOffsetY = Math.max(-420, Math.min(420, this.previewPanStartY + ev.offsetY));
            })
        )
      )

      // 底部缩放控制栏
      Row({ space: 10 }) {
        Button('−')
          .width(38)
          .height(34)
          .fontSize(16)
          .fontColor('#FFFFFF')
          .backgroundColor('rgba(255,255,255,0.18)')
          .borderRadius(10)
          .onClick(() => {
            const next = Math.max(1.0, Math.round((this.previewZoom - 0.6) * 100) / 100);
            this.previewZoom = next;
            if (next <= 1.02) {
              this.previewOffsetX = 0;
              this.previewOffsetY = 0;
            }
          })
        Text(`${this.previewZoom.toFixed(1)}×`)
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor('#FFFFFF')
          .width(46)
          .textAlign(TextAlign.Center)
        Button('+')
          .width(38)
          .height(34)
          .fontSize(16)
          .fontColor('#FFFFFF')
          .backgroundColor('rgba(255,255,255,0.18)')
          .borderRadius(10)
          .onClick(() => {
            this.previewZoom = Math.min(5.0, Math.round((this.previewZoom + 0.6) * 100) / 100);
          })
        Button(this.previewZoom >= 2.2 ? '还原 1×' : '放大 2.5×')
          .height(34)
          .fontSize(12)
          .fontColor(this.colors.onAccent)
          .backgroundColor(this.colors.accent)
          .borderRadius(10)
          .padding({ left: 14, right: 14 })
          .onClick(() => {
            if (this.previewZoom >= 2.2) {
              this.resetPreviewTransform();
            } else {
              this.previewZoom = 2.5;
            }
          })
      }
      .padding({ left: 16, right: 16, bottom: 24, top: 4 })
      .justifyContent(FlexAlign.Center)
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#0B1220')
  }
}
