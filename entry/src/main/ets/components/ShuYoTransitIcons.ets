import { ShuYoAppStore } from '../store/ShuYoAppStore';

/**
 * 机场 / 地铁导视规范（ISO 7001 / 莫斯科 & 上海地铁）双色线条矢量图标组件：
 * - 主结构使用统一 2.0 粗圆头线条，跟随主题 textPrimary（日间深炭黑 / 暗夜纯白）；
 * - 仅对最核心的 1–2 个语义识别部位做高饱和轨道色实心填充突出。
 */
@ComponentV2
export struct ShuYoTransitIcon {
  @Param kind: string = 'vod'; // 'vod' | 'classroom' | 'library' | 'map' | 'otp' | 'exam' | 'ai'
  @Param iconSize: number = 32;
  @Param accentColor: string = '';
  @Param strokeColor: string = '';
  private store: ShuYoAppStore = ShuYoAppStore.instance();

  private getStroke(): string {
    return this.strokeColor.length > 0 ? this.strokeColor : this.store.colors.textPrimary;
  }

  private getAccent(defaultHex: string): string {
    return this.accentColor.length > 0 ? this.accentColor : defaultHex;
  }

  @Builder
  private renderVodIcon() {
    Shape() {
      // 宽屏监视器外框 + 底座支架
      Path()
        .commands('M3 5 L21 5 L21 16 L3 16 Z M9 19 L15 19 M12 16 L12 19')
        .stroke(this.getStroke())
        .strokeWidth('1.8px')
        .strokeLineCap(LineCapStyle.Round)
        .strokeLineJoin(LineJoinStyle.Round)
        .fill(Color.Transparent)

      // 突出色块 1：校蓝播放三角
      Path()
        .commands('M10.2 7.8 L10.2 13.2 L15.4 10.5 Z')
        .fill(this.getAccent('#1A5FD0'))
        .stroke(Color.Transparent)

      // 突出色块 2：REC 录制红点
      Path()
        .commands('M6.6 8.2 A1.2 1.2 0 1 0 6.59 8.2 Z')
        .fill('#E4002B')
        .stroke(Color.Transparent)
    }
    .viewPort({ x: 0, y: 0, width: '24px', height: '24px' })
    .width(this.iconSize)
    .height(this.iconSize)
  }

  @Builder
  private renderClassroomIcon() {
    Shape() {
      // 黑板外框 + 左半板书双线 + 下方两张课桌线条
      Path()
        .commands('M3 4 L21 4 L21 13 L3 13 Z M5.5 7 L11 7 M5.5 9.8 L9.5 9.8 M4 19.5 L10 19.5 M5.5 16.5 L8.5 16.5 M14 19.5 L20 19.5 M15.5 16.5 L18.5 16.5 M7 16.5 L7 19.5 M17 16.5 L17 19.5')
        .stroke(this.getStroke())
        .strokeWidth('1.75px')
        .strokeLineCap(LineCapStyle.Round)
        .strokeLineJoin(LineJoinStyle.Round)
        .fill(Color.Transparent)

      // 突出色块：黑板右半“空闲席位”翠绿色块
      Path()
        .commands('M13.5 6.2 L18.8 6.2 L18.8 10.8 L13.5 10.8 Z')
        .fill(this.getAccent('#16A34A'))
        .stroke(Color.Transparent)
    }
    .viewPort({ x: 0, y: 0, width: '24px', height: '24px' })
    .width(this.iconSize)
    .height(this.iconSize)
  }

  @Builder
  private renderLibraryIcon() {
    Shape() {
      // 翻开书本轮廓 + 左页文字行
      Path()
        .commands('M3 6 C6 5 9 5.5 12 7 C15 5.5 18 5 21 6 L21 18 C18 17 15 17.5 12 19 C9 17.5 6 17 3 18 Z M12 7 L12 19 M5.8 10 L9.8 10.5 M5.8 13 L9.8 13.5')
        .stroke(this.getStroke())
        .strokeWidth('1.75px')
        .strokeLineCap(LineCapStyle.Round)
        .strokeLineJoin(LineJoinStyle.Round)
        .fill(Color.Transparent)

      // 突出色块：紫罗兰实心书签色带
      Path()
        .commands('M14.8 6.6 L18.4 6.6 L18.4 14.4 L16.6 12.8 L14.8 14.4 Z')
        .fill(this.getAccent('#7C3AED'))
        .stroke(Color.Transparent)
    }
    .viewPort({ x: 0, y: 0, width: '24px', height: '24px' })
    .width(this.iconSize)
    .height(this.iconSize)
  }

  @Builder
  private renderMapIcon() {
    Shape() {
      // 三折折叠导视地图轮廓
      Path()
        .commands('M3 6.5 L8.5 4.5 L15.5 7.5 L21 5.5 L21 18 L15.5 20 L8.5 17 L3 19 Z M8.5 4.5 L8.5 17 M15.5 14 L15.5 20')
        .stroke(this.getStroke())
        .strokeWidth('1.75px')
        .strokeLineCap(LineCapStyle.Round)
        .strokeLineJoin(LineJoinStyle.Round)
        .fill(Color.Transparent)

      // 突出色块：上海地铁 7 号线橘橙定位针
      Path()
        .commands('M16.2 2.8 C13.8 2.8 11.8 4.7 11.8 7.1 C11.8 10.3 16.2 13.8 16.2 13.8 C16.2 13.8 20.6 10.3 20.6 7.1 C20.6 4.7 18.6 2.8 16.2 2.8 Z')
        .fill(this.getAccent('#FF6900'))
        .stroke(Color.Transparent)

      // 定位针中心纯白圆点
      Path()
        .commands('M16.2 5.6 A1.5 1.5 0 1 0 16.19 5.6 Z')
        .fill('#FFFFFF')
        .stroke(Color.Transparent)
    }
    .viewPort({ x: 0, y: 0, width: '24px', height: '24px' })
    .width(this.iconSize)
    .height(this.iconSize)
  }

  @Builder
  private renderOtpIcon() {
    Shape() {
      // 安全闸机盾牌外框 + 顶部锁梁弧线
      Path()
        .commands('M12 2.8 L19.2 5.8 L19.2 11.8 C19.2 16.2 16.2 19.6 12 21.2 C7.8 19.6 4.8 16.2 4.8 11.8 L4.8 5.8 Z M9.6 11.2 L9.6 9.2 C9.6 7.8 10.7 6.8 12 6.8 C13.3 6.8 14.4 7.8 14.4 9.2 L14.4 11.2')
        .stroke(this.getStroke())
        .strokeWidth('1.75px')
        .strokeLineCap(LineCapStyle.Round)
        .strokeLineJoin(LineJoinStyle.Round)
        .fill(Color.Transparent)

      // 突出色块：1 号线朱红实心锁芯方块
      Path()
        .commands('M8.5 11.2 L15.5 11.2 L15.5 16.5 L8.5 16.5 Z')
        .fill(this.getAccent('#E4002B'))
        .stroke(Color.Transparent)

      // 锁孔高对比白点
      Path()
        .commands('M12 12.9 A1 1 0 1 0 11.99 12.9 Z')
        .fill('#FFFFFF')
        .stroke(Color.Transparent)
    }
    .viewPort({ x: 0, y: 0, width: '24px', height: '24px' })
    .width(this.iconSize)
    .height(this.iconSize)
  }

  @Builder
  private renderExamIcon() {
    Shape() {
      // 考卷轮廓 + 题行横线
      Path()
        .commands('M4.5 3.5 L16.5 3.5 L16.5 11.5 M16.5 19.5 L4.5 19.5 L4.5 3.5 M7.5 7.5 L13.5 7.5 M7.5 11 L11.5 11 M7.5 14.5 L10 14.5')
        .stroke(this.getStroke())
        .strokeWidth('1.75px')
        .strokeLineCap(LineCapStyle.Round)
        .strokeLineJoin(LineJoinStyle.Round)
        .fill(Color.Transparent)

      // 突出色块：蒂芙尼青圆形考场印章
      Path()
        .commands('M16.8 11.2 A4.6 4.6 0 1 0 16.79 11.2 Z')
        .fill(this.getAccent('#0D9488'))
        .stroke(Color.Transparent)

      // 印章内白色勾选线条
      Path()
        .commands('M14.7 15.8 L16.2 17.3 L19 14.3')
        .stroke('#FFFFFF')
        .strokeWidth('1.7px')
        .strokeLineCap(LineCapStyle.Round)
        .strokeLineJoin(LineJoinStyle.Round)
        .fill(Color.Transparent)
    }
    .viewPort({ x: 0, y: 0, width: '24px', height: '24px' })
    .width(this.iconSize)
    .height(this.iconSize)
  }

  @Builder
  private renderAiIcon() {
    Shape() {
      // 四角终端取景框括号
      Path()
        .commands('M4 8.5 L4 4 L8.5 4 M15.5 4 L20 4 L20 8.5 M20 15.5 L20 20 L15.5 20 M8.5 20 L4 20 L4 15.5')
        .stroke(this.getStroke())
        .strokeWidth('1.85px')
        .strokeLineCap(LineCapStyle.Round)
        .strokeLineJoin(LineJoinStyle.Round)
        .fill(Color.Transparent)

      // 突出色块：蒂芙尼青四角星芒核
      Path()
        .commands('M12 5.8 L13.8 10.2 L18.2 12 L13.8 13.8 L12 18.2 L10.2 13.8 L5.8 12 L10.2 10.2 Z')
        .fill(this.getAccent('#14B8A6'))
        .stroke(Color.Transparent)
    }
    .viewPort({ x: 0, y: 0, width: '24px', height: '24px' })
    .width(this.iconSize)
    .height(this.iconSize)
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      if (this.kind === 'classroom') {
        this.renderClassroomIcon()
      } else if (this.kind === 'library') {
        this.renderLibraryIcon()
      } else if (this.kind === 'map') {
        this.renderMapIcon()
      } else if (this.kind === 'otp') {
        this.renderOtpIcon()
      } else if (this.kind === 'exam') {
        this.renderExamIcon()
      } else if (this.kind === 'ai') {
        this.renderAiIcon()
      } else {
        this.renderVodIcon()
      }
    }
    .width(this.iconSize)
    .height(this.iconSize)
    .renderGroup(true)
    .flexShrink(0)
  }
}
