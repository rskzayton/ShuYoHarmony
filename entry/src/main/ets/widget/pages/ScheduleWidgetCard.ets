let scheduleWidgetStorage = new LocalStorage();

@Entry(scheduleWidgetStorage)
@Component
struct ScheduleWidgetCard {
  @LocalStorageProp('headerTitle') headerTitle: string = 'SHU友 今日课表';
  @LocalStorageProp('dateLabel') dateLabel: string = '今日课程';
  @LocalStorageProp('summaryText') summaryText: string = '打开 SHU友 查看课表';
  @LocalStorageProp('moreCountText') moreCountText: string = '';
  @LocalStorageProp('updatedAt') updatedAt: string = '--:--';
  @LocalStorageProp('cardAccentColor') cardAccentColor: string = '#1A5FD0';
  @LocalStorageProp('cardBgColor') cardBgColor: string = '#FFFFFF';
  @LocalStorageProp('cardSubBgColor') cardSubBgColor: string = '#ECEFF4';
  @LocalStorageProp('cardTextColor') cardTextColor: string = '#111419';
  @LocalStorageProp('cardSubTextColor') cardSubTextColor: string = '#616C7B';
  @LocalStorageProp('cardBoxBgColor') cardBoxBgColor: string = '#14181F';
  @LocalStorageProp('cardBoxTextColor') cardBoxTextColor: string = '#FFFFFF';
  @LocalStorageProp('isCompact') isCompact: boolean = false;

  @LocalStorageProp('hasCourse1') hasCourse1: boolean = false;
  @LocalStorageProp('course1Name') course1Name: string = '';
  @LocalStorageProp('course1Meta') course1Meta: string = '';
  @LocalStorageProp('course1Room') course1Room: string = '';
  @LocalStorageProp('course1Time') course1Time: string = '';
  @LocalStorageProp('course1Color') course1Color: string = '#1A5FD0';

  @LocalStorageProp('hasCourse2') hasCourse2: boolean = false;
  @LocalStorageProp('course2Name') course2Name: string = '';
  @LocalStorageProp('course2Meta') course2Meta: string = '';
  @LocalStorageProp('course2Room') course2Room: string = '';
  @LocalStorageProp('course2Time') course2Time: string = '';
  @LocalStorageProp('course2Color') course2Color: string = '#0D9488';

  @LocalStorageProp('hasCourse3') hasCourse3: boolean = false;
  @LocalStorageProp('course3Name') course3Name: string = '';
  @LocalStorageProp('course3Meta') course3Meta: string = '';
  @LocalStorageProp('course3Room') course3Room: string = '';
  @LocalStorageProp('course3Time') course3Time: string = '';
  @LocalStorageProp('course3Color') course3Color: string = '#D97706';

  @Builder
  private courseItem(titleText: string, metaText: string, roomCode: string, timeText: string, barColor: string) {
    Row({ space: 6 }) {
      Column()
        .width(3)
        .height(this.isCompact ? 22 : 26)
        .borderRadius(1.5)
        .backgroundColor(barColor)

      Column({ space: 1 }) {
        Text(titleText)
          .fontSize(this.isCompact ? 11.5 : 12)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.cardTextColor)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(timeText.length > 0 ? timeText : metaText)
          .fontSize(9.5)
          .fontColor(this.cardSubTextColor)
          .fontFeature('"tnum" 1')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      if (roomCode.length > 0) {
        Text(roomCode)
          .fontSize(this.isCompact ? 8.5 : 9.5)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.cardBoxTextColor)
          .fontFeature('"tnum" 1')
          .maxLines(1)
          .padding({ left: 5, right: 5, top: 2.5, bottom: 2.5 })
          .borderRadius(4)
          .backgroundColor(this.cardBoxBgColor)
      }
    }
    .width('100%')
    .padding({ left: 6, right: 6, top: 4, bottom: 4 })
    .borderRadius(6)
    .backgroundColor(this.cardSubBgColor)
    .alignItems(VerticalAlign.Center)
  }

  build() {
    Column({ space: this.isCompact ? 4 : 6 }) {
      Row({ space: 6 }) {
        Column({ space: 1 }) {
          Text(this.headerTitle)
            .fontSize(this.isCompact ? 11 : 12.5)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.cardTextColor)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(this.dateLabel)
            .fontSize(this.isCompact ? 9 : 10)
            .fontColor(this.cardSubTextColor)
            .fontFeature('"tnum" 1')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        if (!this.isCompact) {
          Button('刷新')
            .height(20)
            .fontSize(9.5)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.cardBoxTextColor)
            .backgroundColor(this.cardBoxBgColor)
            .borderRadius(5)
            .padding({ left: 7, right: 7 })
            .onClick(() => {
              postCardAction(this, {
                action: 'message',
                params: { action: 'refresh' }
              });
            })
        }
      }
      .width('100%')

      if (!this.hasCourse1) {
        Column() {
          Text(this.summaryText)
            .fontSize(this.isCompact ? 11 : 12)
            .fontColor(this.cardSubTextColor)
            .textAlign(TextAlign.Center)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
      } else {
        Column({ space: this.isCompact ? 3 : 4 }) {
          this.courseItem(this.course1Name, this.course1Meta, this.course1Room, this.course1Time, this.course1Color)
          if (this.hasCourse2) {
            this.courseItem(this.course2Name, this.course2Meta, this.course2Room, this.course2Time, this.course2Color)
          }
          if (!this.isCompact && this.hasCourse3) {
            this.courseItem(this.course3Name, this.course3Meta, this.course3Room, this.course3Time, this.course3Color)
          }
        }
        .width('100%')
        .layoutWeight(1)
      }

      Row() {
        Text(this.moreCountText)
          .fontSize(this.isCompact ? 9 : 10)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.cardAccentColor)
          .fontFeature('"tnum" 1')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        if (!this.isCompact) {
          Text(`更新 ${this.updatedAt}`)
            .fontSize(9)
            .fontColor(this.cardSubTextColor)
            .fontFeature('"tnum" 1')
        }
      }
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .padding(this.isCompact ? 9 : 11)
    .backgroundColor(this.cardBgColor)
    .onClick(() => {
      postCardAction(this, {
        action: 'router',
        abilityName: 'EntryAbility',
        params: { targetTab: 'schedule' }
      });
    })
  }
}
