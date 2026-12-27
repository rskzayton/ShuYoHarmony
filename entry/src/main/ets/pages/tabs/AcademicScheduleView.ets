import { ShuYoConstants } from '../../core/ShuYoConstants';
import { ShuYoGlass, ShuYoMotion } from '../../core/ShuYoMotionGlass';
import { ShuYoThemes } from '../../core/ShuYoTheme';
import { ShuYoWindowState } from '../../core/WindowAdaptiveState';
import {
  ShuYoCourseSession,
  ShuYoScheduleEditorParam,
  ShuYoUntimedCourse
} from '../../models/ShuYoModels';
import { ScheduleService, ShuYoCalendarPreset } from '../../services/ScheduleService';
import { ShuYoAppStore } from '../../store/ShuYoAppStore';

interface ShuYoScheduleDayHeader {
  dayNum: number;
  weekdayLabel: string;
  dateLabel: string;
  isToday: boolean;
}

@ComponentV2
export struct AcademicScheduleView {
  @Param navStack: NavPathStack = new NavPathStack();
  @Local selectedSession: ShuYoCourseSession | undefined = undefined;
  @Local showDetailSheet: boolean = false;
  @Local showStartWeekSheet: boolean = false;
  @Local showDayListMode: boolean = false;
  @Local showTermSwitchTip: boolean = true;
  @Local selectedDayFilter: number = 1;
  @Local todayDateStr: string = ScheduleService.getTodayDateStr();
  @Local draftActualWeek: number = 1;
  @Local draftPickerDateStr: string = '2026-09-14';
  @Local draftPickerDate: Date = ScheduleService.makeDate('2026-09-14');
  private store: ShuYoAppStore = ShuYoAppStore.instance();
  private win: ShuYoWindowState = ShuYoWindowState.instance();
  private readonly sectionNumbers: number[] = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12];
  private readonly weekdayNumbers: number[] = [1, 2, 3, 4, 5, 6, 7];
  private readonly rowHeight: number = 52;
  private readonly pickerMinDate: Date = ScheduleService.makeDate('2025-01-01');
  private readonly pickerMaxDate: Date = ScheduleService.makeDate('2028-12-31');

  aboutToAppear(): void {
    this.todayDateStr = ScheduleService.getTodayDateStr();
    const jsDay = new Date().getDay();
    this.selectedDayFilter = jsDay === 0 ? 7 : jsDay;
  }

  @Computed
  get weekNumbersList(): number[] {
    const _rev = this.store.scheduleRevision;
    const maxW = this.store.getEffectiveMaxWeek();
    const arr: number[] = [];
    for (let i = 1; i <= maxW; i++) {
      arr.push(i);
    }
    return arr;
  }

  @Computed
  get weekDayHeaders(): ShuYoScheduleDayHeader[] {
    const _rev = this.store.scheduleRevision;
    const week = this.store.currentWeek;
    const today = this.todayDateStr;
    const startStr = this.store.getEffectiveTermStartDate();
    const headers: ShuYoScheduleDayHeader[] = [];
    for (let i = 0; i < this.weekdayNumbers.length; i++) {
      const dayNum = this.weekdayNumbers[i];
      const offset = (week - 1) * 7 + (dayNum - 1);
      const dateStr = ScheduleService.addDaysToDateStr(startStr, offset);
      headers.push({
        dayNum: dayNum,
        weekdayLabel: ShuYoConstants.weekdayLabels[dayNum - 1],
        dateLabel: ScheduleService.formatMonthDay(dateStr),
        isToday: dateStr === today
      });
    }
    return headers;
  }

  private isViewingActualWeek(): boolean {
    return this.store.getRawActualWeek() === this.store.currentWeek;
  }

  private isExamWeek(): boolean {
    return this.store.getEffectiveMaxWeek() >= 17 && this.store.currentWeek >= 17;
  }

  private getDateStrForCell(dayNum: number): string {
    const startStr = this.store.getEffectiveTermStartDate();
    const offset = (this.store.currentWeek - 1) * 7 + (dayNum - 1);
    return ScheduleService.addDaysToDateStr(startStr, offset);
  }

  private getHeaderDayDateLabel(dayNum: number): string {
    return ScheduleService.formatMonthDay(this.getDateStrForCell(dayNum));
  }

  private isTodayCell(dayNum: number): boolean {
    return this.getDateStrForCell(dayNum) === this.todayDateStr;
  }

  private getSubtitleSummary(): string {
    const base = `${this.store.scheduleData.term.academicYearName} ${this.store.scheduleData.term.termName}`.trim();
    const md = ScheduleService.formatMonthDay(this.store.getEffectiveTermStartDate());
    const tag = this.store.customTermStartDate.length > 0 ? '自定义' : '校历';
    return `${base} · ${md}起(${tag})`;
  }

  private openStartWeekSheet(): void {
    this.todayDateStr = ScheduleService.getTodayDateStr();
    const effectiveStart = this.store.getEffectiveTermStartDate();
    this.draftPickerDateStr = effectiveStart;
    this.draftPickerDate = ScheduleService.makeDate(effectiveStart);
    const rawActual = this.store.getRawActualWeek();
    this.draftActualWeek = rawActual >= 1 && rawActual <= 20 ? rawActual : this.store.currentWeek;
    this.showStartWeekSheet = true;
  }

  private handlePickerDateChange(val: Date): void {
    const y = val.getFullYear();
    const m = val.getMonth() + 1;
    const d = val.getDate();
    const mStr = m < 10 ? `0${m}` : `${m}`;
    const dStr = d < 10 ? `0${d}` : `${d}`;
    this.draftPickerDateStr = `${y}-${mStr}-${dStr}`;
  }

  private getDraftAlignedStart(): string {
    return ScheduleService.alignToMonday(this.draftPickerDateStr);
  }

  private getDraftWeekComputedStart(): string {
    return ScheduleService.computeStartMondayForActualWeek(this.draftActualWeek, this.todayDateStr);
  }

  private getActualStatusPreview(): string {
    const raw = this.store.getRawActualWeek();
    const maxW = this.store.getEffectiveMaxWeek();
    if (raw < 1) {
      return `当前日期 ${this.todayDateStr} 尚未开学（第1周始于 ${this.store.getEffectiveTermStartDate()}）`;
    }
    if (raw > maxW) {
      return `当前日期 ${this.todayDateStr} 已超出本学期周次（共 ${maxW} 周）`;
    }
    return `按当前设置，今天（${this.todayDateStr}）为第 ${raw} 周`;
  }

  @Computed
  get weekSessionsByDay(): Map<number, ShuYoCourseSession[]> {
    const _rev = this.store.scheduleRevision;
    const week = this.store.currentWeek;
    const grouped = new Map<number, ShuYoCourseSession[]>();
    for (let i = 0; i < this.store.scheduleData.sessions.length; i++) {
      const s = this.store.scheduleData.sessions[i];
      if (s.weeks.length === 0 || s.weeks.includes(week)) {
        let bucket = grouped.get(s.weekday);
        if (bucket === undefined) {
          bucket = [];
          grouped.set(s.weekday, bucket);
        }
        bucket.push(s);
      }
    }
    grouped.forEach((list: ShuYoCourseSession[]) => {
      list.sort((a: ShuYoCourseSession, b: ShuYoCourseSession): number => a.startSection - b.startSection);
    });
    return grouped;
  }

  private getSessionsForDay(weekday: number): ShuYoCourseSession[] {
    return this.weekSessionsByDay.get(weekday) ?? [];
  }

  @Computed
  get untimedForCurrentWeek(): ShuYoUntimedCourse[] {
    const _rev = this.store.scheduleRevision;
    const week = this.store.currentWeek;
    const out: ShuYoUntimedCourse[] = [];
    for (let i = 0; i < this.store.scheduleData.untimedCourses.length; i++) {
      const u = this.store.scheduleData.untimedCourses[i];
      if (u.weeks.length === 0 || u.weeks.includes(week)) {
        out.push(u);
      }
    }
    return out;
  }

  private getWeekChipBg(w: number): string {
    return this.store.currentWeek === w ? this.store.colors.accent : this.store.colors.chipFill;
  }

  private getWeekChipText(w: number): string {
    return this.store.currentWeek === w ? this.store.colors.onAccent : this.store.colors.textSecondary;
  }

  private getDayTabBg(d: number): string {
    return this.selectedDayFilter === d ? this.store.colors.selectedFill : this.store.colors.chipFill;
  }

  private getDayTabText(d: number): string {
    return this.selectedDayFilter === d ? this.store.colors.onSelectedFill : this.store.colors.textSecondary;
  }

  private getCardTop(s: ShuYoCourseSession): number {
    const start = s.startSection >= 1 ? s.startSection : 1;
    return (start - 1) * this.rowHeight + 2;
  }

  private getCardHeight(s: ShuYoCourseSession): number {
    const start = s.startSection >= 1 ? s.startSection : 1;
    const end = s.endSection >= start ? s.endSection : start;
    const span = end - start + 1;
    return span * this.rowHeight - 4;
  }

  private openAddCourse(): void {
    const param: ShuYoScheduleEditorParam = {
      sessionId: '',
      defaultWeekday: this.selectedDayFilter
    };
    this.navStack.pushDestination({ name: 'ScheduleEditorPage', param: param });
  }

  private openEditCourse(sessionId: string, weekday: number): void {
    this.showDetailSheet = false;
    const param: ShuYoScheduleEditorParam = {
      sessionId: sessionId,
      defaultWeekday: weekday
    };
    this.navStack.pushDestination({ name: 'ScheduleEditorPage', param: param });
  }

  private async handleSync(): Promise<void> {
    const msg = await this.store.syncSchedule();
    this.getUIContext().getPromptAction().showToast({ message: msg });
  }

  private getEmptyTitle(): string {
    return this.store.isLoggedIn ? '尚未同步到课程表数据' : '尚未登录校园账号';
  }

  private getEmptySubtitle(): string {
    if (!this.store.isDemoMode && this.store.statusBanner.length > 0) {
      return this.store.statusBanner;
    }
    if (this.store.isLoggedIn) {
      return '点击“立即同步课表”从学校系统获取本学期个人课程安排';
    }
    return '使用上海大学统一身份认证登录后即可自动同步真实课表（支持二步验证）';
  }

  @Builder
  private startWeekSheetBuilder() {
    Scroll() {
      Column({ space: 14 }) {
        Text('学期起始周设置')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.store.colors.textPrimary)

        // Current status card
        Column({ space: 6 }) {
          Text(this.store.getEffectiveTermLabel())
            .fontSize(13)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.store.colors.accent)
          Text(this.getActualStatusPreview())
            .fontSize(12)
            .fontColor(this.store.colors.textSecondary)
        }
        .width('100%')
        .padding(14)
        .borderRadius(12)
        .backgroundColor(this.store.colors.accentSoft)
        .alignItems(HorizontalAlign.Start)

        // Quick calibrate by setting "this week is week N"
        Column({ space: 10 }) {
          Text('方式一：直接指定本周为第几周')
            .fontSize(14)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.store.colors.textPrimary)

          Row({ space: 10 }) {
            Button('-1周')
              .height(36)
              .fontSize(13)
              .fontColor(this.store.colors.textPrimary)
              .backgroundColor(this.store.colors.surface)
              .border({ width: 1, color: this.store.colors.border })
              .borderRadius(10)
              .onClick(() => {
                if (this.draftActualWeek > 1) {
                  this.draftActualWeek--;
                }
              })

            Text(`第 ${this.draftActualWeek} 周`)
              .layoutWeight(1)
              .fontSize(17)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.store.colors.accent)
              .textAlign(TextAlign.Center)

            Button('+1周')
              .height(36)
              .fontSize(13)
              .fontColor(this.store.colors.textPrimary)
              .backgroundColor(this.store.colors.surface)
              .border({ width: 1, color: this.store.colors.border })
              .borderRadius(10)
              .onClick(() => {
                if (this.draftActualWeek < 20) {
                  this.draftActualWeek++;
                }
              })
          }
          .width('100%')

          Text(`推算第 1 周周一：${this.getDraftWeekComputedStart()}`)
            .fontSize(12)
            .fontColor(this.store.colors.textTertiary)

          Button(`将本周设为第 ${this.draftActualWeek} 周`)
            .width('100%')
            .height(40)
            .fontSize(13)
            .fontColor(this.store.colors.onAccent)
            .backgroundColor(this.store.colors.accent)
            .borderRadius(10)
            .onClick(() => {
              this.store.setActualWeekNumber(this.draftActualWeek);
              this.showStartWeekSheet = false;
              this.getUIContext().getPromptAction().showToast({
                message: `已校准本周为第 ${this.draftActualWeek} 周`
              });
            })
        }
        .width('100%')
        .padding(14)
        .borderRadius(14)
        .backgroundColor(this.store.colors.surfaceAlt)
        .alignItems(HorizontalAlign.Start)

        // Custom Week 1 start date via DatePicker
        Column({ space: 10 }) {
          Text('方式二：自定义第 1 周起始日期')
            .fontSize(14)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.store.colors.textPrimary)

          Text(`当前选择 ${this.draftPickerDateStr}（将自动对齐到周一 ${this.getDraftAlignedStart()}）`)
            .fontSize(12)
            .fontColor(this.store.colors.textTertiary)

          DatePicker({
            start: this.pickerMinDate,
            end: this.pickerMaxDate,
            selected: this.draftPickerDate
          })
            .height(140)
            .width('100%')
            .onDateChange((val: Date) => {
              this.handlePickerDateChange(val);
            })

          Button(`使用 ${this.getDraftAlignedStart()} 作为第 1 周`)
            .width('100%')
            .height(40)
            .fontSize(13)
            .fontColor(this.store.colors.textPrimary)
            .backgroundColor(this.store.colors.surface)
            .border({ width: 1, color: this.store.colors.borderStrong })
            .borderRadius(10)
            .onClick(() => {
              this.store.setCustomTermStartDate(this.draftPickerDateStr);
              this.showStartWeekSheet = false;
              this.getUIContext().getPromptAction().showToast({
                message: `第 1 周已设为 ${this.store.getEffectiveTermStartDate()}`
              });
            })
        }
        .width('100%')
        .padding(14)
        .borderRadius(14)
        .backgroundColor(this.store.colors.surfaceAlt)
        .alignItems(HorizontalAlign.Start)

        // SHU Official Calendar Presets & Term Switch
        Column({ space: 8 }) {
          Row() {
            Text('上海大学校历预设与学期切换')
              .fontSize(14)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.store.colors.textPrimary)
              .layoutWeight(1)
            Button('恢复默认校历')
              .height(28)
              .fontSize(11)
              .fontColor(this.store.colors.onSelectedFill)
              .backgroundColor(this.store.colors.selectedFill)
              .borderRadius(14)
              .padding({ left: 10, right: 10 })
              .onClick(() => {
                this.showStartWeekSheet = false;
                this.store.restoreDefaultCalendarAndSync().then((msg: string) => {
                  this.getUIContext().getPromptAction().showToast({ message: msg });
                });
              })
          }
          .width('100%')

          Text('点击学期预设将校准第 1 周起始日，并在登录状态下自动同步该学期课表')
            .fontSize(11)
            .fontColor(this.store.colors.textTertiary)
            .width('100%')

          ForEach(ScheduleService.calendarPresets, (preset: ShuYoCalendarPreset, idx: number) => {
            Row() {
              Column({ space: 2 }) {
                Text(preset.label)
                  .fontSize(13)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.store.colors.textPrimary)
                Text(`${preset.startDate} · ${preset.maxWeek}周`)
                  .fontSize(11)
                  .fontColor(this.store.colors.textTertiary)
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)

              if (this.store.getEffectiveTermStartDate() === preset.startDate) {
                Text('当前')
                  .fontSize(11)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.store.colors.accent)
                  .padding({ left: 8, right: 8, top: 2, bottom: 2 })
                  .borderRadius(8)
                  .backgroundColor(this.store.colors.accentSoft)
              }
            }
            .width('100%')
            .padding({ left: 12, right: 12, top: 10, bottom: 10 })
            .borderRadius(10)
            .backgroundColor(this.store.colors.surface)
            .border({
              width: 1,
              color: this.store.getEffectiveTermStartDate() === preset.startDate
                ? this.store.colors.accent
                : this.store.colors.border
            })
            .onClick(() => {
              this.showStartWeekSheet = false;
              this.store.switchToCalendarPreset(preset).then((msg: string) => {
                this.getUIContext().getPromptAction().showToast({ message: msg });
              });
            })
          }, (preset: ShuYoCalendarPreset, idx: number): string => `preset-${preset.id}`)
        }
        .width('100%')
        .padding(14)
        .borderRadius(14)
        .backgroundColor(this.store.colors.surfaceAlt)
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 8, bottom: 32 })
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .height('100%')
    .align(Alignment.TopStart)
    .backgroundColor(Color.Transparent)
  }

  @Builder
  private courseDetailSheetBuilder() {
    Column({ space: 14 }) {
      if (this.selectedSession !== undefined) {
        Text(this.selectedSession.courseName)
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.store.colors.textPrimary)

        Column({ space: 8 }) {
          this.detailRow('上课时间',
            `${ShuYoConstants.weekdayLabels[Math.max(0, Math.min(6, this.selectedSession.weekday - 1))]} 第${this.selectedSession.startSection}-${this.selectedSession.endSection}节 (${ShuYoConstants.getPeriodTimeText(this.selectedSession.startSection, this.selectedSession.endSection)})`)
          this.detailRow('上课地点',
            this.selectedSession.location.length > 0 ? `${this.selectedSession.campus} ${this.selectedSession.location}` : '未指定')
          this.detailRow('授课教师', this.selectedSession.teacherName.length > 0 ? this.selectedSession.teacherName : '未指定')
          this.detailRow('上课周次', this.selectedSession.weekText.length > 0 ? this.selectedSession.weekText : '全学期')
          if (this.selectedSession.courseCode.length > 0) {
            this.detailRow('课程代码', this.selectedSession.courseCode)
          }
          if (this.selectedSession.credit.length > 0) {
            this.detailRow('学分', this.selectedSession.credit)
          }
          if (this.selectedSession.note.length > 0) {
            this.detailRow('备注', this.selectedSession.note)
          }
        }
        .width('100%')
        .padding(14)
        .borderRadius(14)
        .backgroundColor(this.store.colors.surfaceAlt)

        Row({ space: 12 }) {
          Button('编辑课程')
            .layoutWeight(1)
            .height(42)
            .fontSize(14)
            .fontColor(this.store.colors.onAccent)
            .backgroundColor(this.store.colors.accent)
            .borderRadius(12)
            .onClick(() => {
              if (this.selectedSession !== undefined) {
                this.openEditCourse(this.selectedSession.id, this.selectedSession.weekday);
              }
            })

          Button('删除')
            .width(96)
            .height(42)
            .fontSize(14)
            .fontColor(this.store.colors.onDanger)
            .backgroundColor(this.store.colors.danger)
            .borderRadius(12)
            .onClick(() => {
              if (this.selectedSession !== undefined) {
                this.store.deleteCourseSession(this.selectedSession.id);
                this.showDetailSheet = false;
                this.getUIContext().getPromptAction().showToast({ message: '已删除该课程安排' });
              }
            })
        }
        .width('100%')
      }
    }
    .width('100%')
    .height('100%')
    .padding({ left: 20, right: 20, top: 8, bottom: 28 })
    .alignItems(HorizontalAlign.Start)
    .backgroundColor(Color.Transparent)
  }

  @Builder
  private detailRow(label: string, val: string) {
    Row({ space: 10 }) {
      Text(label)
        .width(72)
        .fontSize(13)
        .fontColor(this.store.colors.textTertiary)
      Text(val)
        .layoutWeight(1)
        .fontSize(14)
        .fontColor(this.store.colors.textPrimary)
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
  }

  build() {
    Column({ space: 8 }) {
      // Top Header
      Row({ space: 6 }) {
        Column({ space: 2 }) {
          Row({ space: 6 }) {
            Text(`第 ${this.store.currentWeek} 周`)
              .fontSize(20)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.store.colors.textPrimary)

            if (this.isViewingActualWeek()) {
              Text('本周')
                .fontSize(10)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.store.colors.onAccent)
                .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                .borderRadius(8)
                .backgroundColor(this.store.colors.accent)
            } else {
              Text('回本周')
                .fontSize(10)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.store.colors.accent)
                .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                .borderRadius(8)
                .backgroundColor(this.store.colors.accentSoft)
                .onClick(() => {
                  this.store.setCurrentWeek(this.store.computeActualCurrentWeek());
                })
            }

            if (this.isExamWeek()) {
              Text('考试周')
                .fontSize(10)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.store.colors.warning)
                .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                .borderRadius(8)
                .backgroundColor(this.store.colors.surfaceAlt)
            }
          }

          Text(this.getSubtitleSummary())
            .fontSize(11)
            .fontColor(this.store.colors.textTertiary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .onClick(() => {
              this.navStack.pushDestination({ name: 'ScheduleCollectionPage' });
            })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        Button('起始周')
          .height(30)
          .fontSize(11)
          .fontColor(this.store.colors.textPrimary)
          .backgroundColor(ShuYoGlass.cardSurfaceBg(this.store.colors))
          .border({ width: 0.8, color: ShuYoGlass.cardGlassBorder(this.store.colors) })
          .borderRadius(15)
          .padding({ left: 9, right: 9 })
          .clickEffect(ShuYoMotion.snappyClick)
          .onClick(() => {
            this.openStartWeekSheet();
          })

        Button(this.showDayListMode ? '周' : '列表')
          .height(30)
          .fontSize(11)
          .fontColor(this.store.colors.textPrimary)
          .backgroundColor(ShuYoGlass.cardSurfaceBg(this.store.colors))
          .border({ width: 0.8, color: ShuYoGlass.cardGlassBorder(this.store.colors) })
          .borderRadius(15)
          .padding({ left: 9, right: 9 })
          .clickEffect(ShuYoMotion.snappyClick)
          .onClick(() => {
            this.showDayListMode = !this.showDayListMode;
          })

        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.upload'))
            .fontSize(16)
            .minFontScale(1)
            .constraintSize({ minWidth: 16, minHeight: 16 })
            .fontColor([this.store.colors.textPrimary])
        }
        .width(32)
        .height(32)
        .backgroundColor(Color.Transparent)
        .systemMaterial(ShuYoGlass.interactiveButtonMaterial(this.store.colors.isDark))
        .clickEffect(ShuYoMotion.snappyClick)
        .onClick(() => {
          this.navStack.pushDestination({ name: 'ScheduleSharePage' });
        })

        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.arrow_clockwise'))
            .fontSize(16)
            .minFontScale(1)
            .constraintSize({ minWidth: 16, minHeight: 16 })
            .fontColor([this.store.colors.textPrimary])
        }
        .width(32)
        .height(32)
        .backgroundColor(Color.Transparent)
        .systemMaterial(ShuYoGlass.interactiveButtonMaterial(this.store.colors.isDark))
        .clickEffect(ShuYoMotion.snappyClick)
        .onClick(() => {
          this.handleSync();
        })

        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.plus'))
            .fontSize(16)
            .minFontScale(1)
            .constraintSize({ minWidth: 16, minHeight: 16 })
            .fontColor([this.store.colors.onAccent])
        }
        .width(32)
        .height(32)
        .backgroundColor(this.store.colors.accent)
        .clickEffect(ShuYoMotion.snappyClick)
        .onClick(() => {
          this.openAddCourse();
        })
      }
      .width('100%')
      .padding({ left: this.win.pagePaddingH, right: this.win.pagePaddingH, top: 12 })
      .bindSheet($$this.showStartWeekSheet, this.startWeekSheetBuilder(), {
        height: SheetSize.LARGE,
        preferType: this.win.preferredSheetType,
        dragBar: true,
        showClose: true,
        backgroundColor: Color.Transparent,
        systemMaterial: ShuYoGlass.sheetMaterial()
      })

      // Week Selector Strip + Exam Query Entry
      Row({ space: 8 }) {
        Scroll() {
          Row({ space: 6 }) {
            ForEach(this.weekNumbersList, (w: number, idx: number) => {
              Button(`第${w}周`)
                .height(28)
                .fontSize(12)
                .fontColor(this.getWeekChipText(w))
                .backgroundColor(this.getWeekChipBg(w))
                .borderRadius(14)
                .padding({ left: 10, right: 10 })
                .onClick(() => {
                  this.store.setCurrentWeek(w);
                })
            }, (w: number, idx: number): string => `week-${w}-${this.store.getEffectiveMaxWeek()}`)
          }
          .padding({ left: 16, right: 4 })
        }
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .layoutWeight(1)
        .height(32)

        Button() {
          Row({ space: 4 }) {
            SymbolGlyph($r('sys.symbol.doc_text'))
              .fontSize(16)
              .minFontScale(1)
              .constraintSize({ minWidth: 16, minHeight: 16 })
              .flexShrink(0)
              .fontColor([this.store.colors.accent])
            Text('考试查询')
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.store.colors.accent)
          }
        }
        .height(28)
        .padding({ left: 10, right: 10 })
        .backgroundColor(this.store.colors.accentSoft)
        .border({ width: 0.8, color: ShuYoGlass.cardGlassBorder(this.store.colors) })
        .borderRadius(14)
        .margin({ right: 16 })
        .clickEffect(ShuYoMotion.snappyClick)
        .onClick(() => {
          this.navStack.pushDestination({ name: 'ExamSchedulePage' });
        })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      // 学期课表切换小提示
      if (this.showTermSwitchTip) {
        Row() {
          Row({ space: 8 }) {
            Row({ space: 6 }) {
              SymbolGlyph($r('sys.symbol.info_circle'))
                .fontSize(16)
                .minFontScale(1)
                .constraintSize({ minWidth: 16, minHeight: 16 })
                .flexShrink(0)
                .fontColor([this.store.colors.accent])
              Text('如何切换学期课表？点击「起始周」按钮，在下方校历预设切换')
                .fontSize(11)
                .fontColor(this.store.colors.textSecondary)
                .maxLines(2)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)
            }
            .layoutWeight(1)
            .alignItems(VerticalAlign.Center)
            .onClick(() => {
              this.openStartWeekSheet();
            })

            Button({ type: ButtonType.Circle }) {
              SymbolGlyph($r('sys.symbol.xmark'))
                .fontSize(16)
                .minFontScale(1)
                .constraintSize({ minWidth: 16, minHeight: 16 })
                .fontColor([this.store.colors.textTertiary])
            }
            .width(26)
            .height(26)
            .backgroundColor(Color.Transparent)
            .onClick(() => {
              this.showTermSwitchTip = false;
            })
          }
          .width('100%')
          .padding({ left: 10, right: 8, top: 6, bottom: 6 })
          .borderRadius(10)
          .backgroundColor(this.store.colors.accentSoft)
          .border({ width: 0.6, color: ShuYoGlass.cardGlassBorder(this.store.colors) })
        }
        .width('100%')
        .padding({ left: 16, right: 16 })
      }

      if (this.store.isSyncingSchedule) {
        Row({ space: 8 }) {
          LoadingProgress()
            .width(16)
            .height(16)
            .color(this.store.colors.accent)
          Text('正在从教务系统同步真实课表...')
            .fontSize(12)
            .fontColor(this.store.colors.accent)
            .layoutWeight(1)
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 6, bottom: 6 })
        .backgroundColor(this.store.colors.accentSoft)
      } else if (!this.store.isDemoMode && this.store.statusBanner.length > 0) {
        Row({ space: 8 }) {
          Text(this.store.statusBanner)
            .fontSize(12)
            .fontColor(this.store.colors.danger)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
          Button('重试')
            .height(26)
            .fontSize(11)
            .fontColor(this.store.colors.onAccent)
            .backgroundColor(this.store.colors.accent)
            .borderRadius(13)
            .padding({ left: 10, right: 10 })
            .onClick(() => {
              this.handleSync();
            })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 6, bottom: 6 })
        .backgroundColor(this.store.colors.surfaceAlt)
      }

      if (!this.store.isDemoMode &&
        this.store.isHydratingSchedule &&
        this.store.scheduleData.sessions.length === 0) {
        Column() {
          Column({ space: 12 }) {
            LoadingProgress()
              .width(36)
              .height(36)
              .color(this.store.colors.accent)
            Text('正在读取本地加密课表...')
              .fontSize(13)
              .fontColor(this.store.colors.textSecondary)
          }
          .width('100%')
          .padding({ top: 56, bottom: 56 })
          .borderRadius(18)
          .backgroundColor(this.store.colors.surface)
          .border({ width: 1, color: this.store.colors.border })
          .alignItems(HorizontalAlign.Center)
        }
        .layoutWeight(1)
        .width('100%')
        .padding(16)
      } else if (!this.store.isDemoMode &&
        !this.store.isSyncingSchedule &&
        this.store.scheduleData.sessions.length === 0) {
        Column() {
          Column({ space: 14 }) {
            SymbolGlyph($r('sys.symbol.calendar'))
              .fontSize(44)
              .minFontScale(1)
              .fontColor([this.store.colors.accent])
            Text(this.getEmptyTitle())
              .fontSize(17)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.store.colors.textPrimary)
            Text(this.getEmptySubtitle())
              .fontSize(13)
              .fontColor(this.store.colors.textSecondary)
              .textAlign(TextAlign.Center)
            Row({ space: 12 }) {
              if (this.store.isLoggedIn) {
                Button('立即同步课表')
                  .layoutWeight(1)
                  .height(42)
                  .fontSize(14)
                  .fontColor(this.store.colors.onAccent)
                  .backgroundColor(this.store.colors.accent)
                  .borderRadius(12)
                  .onClick(() => {
                    this.handleSync();
                  })
                Button('重新登录')
                  .layoutWeight(1)
                  .height(42)
                  .fontSize(14)
                  .fontColor(this.store.colors.textPrimary)
                  .backgroundColor(this.store.colors.surfaceAlt)
                  .border({ width: 1, color: this.store.colors.border })
                  .borderRadius(12)
                  .onClick(() => {
                    this.navStack.pushDestination({ name: 'NativeLoginPage' });
                  })
              } else {
                Button('前往统一认证登录')
                  .layoutWeight(1)
                  .height(42)
                  .fontSize(14)
                  .fontColor(this.store.colors.onAccent)
                  .backgroundColor(this.store.colors.accent)
                  .borderRadius(12)
                  .onClick(() => {
                    this.navStack.pushDestination({ name: 'NativeLoginPage' });
                  })
                Button('手动添加课程')
                  .layoutWeight(1)
                  .height(42)
                  .fontSize(14)
                  .fontColor(this.store.colors.textPrimary)
                  .backgroundColor(this.store.colors.surfaceAlt)
                  .border({ width: 1, color: this.store.colors.border })
                  .borderRadius(12)
                  .onClick(() => {
                    this.openAddCourse();
                  })
              }
            }
            .width('100%')
          }
          .width('100%')
          .padding(24)
          .borderRadius(18)
          .backgroundColor(this.store.colors.surface)
          .border({ width: 1, color: this.store.colors.border })
          .alignItems(HorizontalAlign.Center)
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 28 })
        .layoutWeight(1)
      } else if (this.showDayListMode) {
        // Day selector + list view
        Row({ space: 6 }) {
          ForEach(this.weekdayNumbers, (dayNum: number, idx: number) => {
            Button(ShuYoConstants.weekdayLabels[dayNum - 1])
              .layoutWeight(1)
              .height(30)
              .fontSize(12)
              .fontColor(this.getDayTabText(dayNum))
              .backgroundColor(this.getDayTabBg(dayNum))
              .borderRadius(10)
              .onClick(() => {
                this.selectedDayFilter = dayNum;
              })
          }, (dayNum: number, idx: number): string => `daybtn-${dayNum}`)
        }
        .width('100%')
        .padding({ left: 16, right: 16 })

        List({ space: 10 }) {
          ForEach(this.getSessionsForDay(this.selectedDayFilter), (s: ShuYoCourseSession, idx: number) => {
            ListItem() {
              Row({ space: 12 }) {
                Column()
                  .width(5)
                  .height(44)
                  .borderRadius(3)
                  .backgroundColor(ShuYoThemes.courseColorFor(s.courseName))
                Column({ space: 3 }) {
                  Text(s.courseName)
                    .fontSize(15)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(this.store.colors.textPrimary)
                  Text(`${s.location.length > 0 ? s.location : '待定教室'} · ${s.teacherName}`)
                    .fontSize(12)
                    .fontColor(this.store.colors.textTertiary)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)

                Column({ space: 2 }) {
                  Text(`第${s.startSection}-${s.endSection}节`)
                    .fontSize(12)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.store.colors.accent)
                  Text(ShuYoConstants.getPeriodTimeText(s.startSection, s.endSection))
                    .fontSize(11)
                    .fontColor(this.store.colors.textMuted)
                }
                .alignItems(HorizontalAlign.End)
              }
              .width('100%')
              .padding(14)
              .borderRadius(14)
              .backgroundColor(this.store.colors.surface)
              .border({ width: 1, color: this.store.colors.border })
              .onClick(() => {
                this.selectedSession = s;
                this.showDetailSheet = true;
              })
            }
          }, (s: ShuYoCourseSession): string => `list-${s.id}-${this.store.currentWeek}`)
        }
        .width('100%')
        .layoutWeight(1)
        .padding({ left: 16, right: 16, bottom: 94 })
      } else {
        // 7-day Timetable Grid Header with actual calendar dates
        Row() {
          Text('节')
            .width(38)
            .fontSize(11)
            .textAlign(TextAlign.Center)
            .fontColor(this.store.colors.textMuted)
          ForEach(this.weekDayHeaders, (hdr: ShuYoScheduleDayHeader) => {
            Column({ space: 1 }) {
              Text(hdr.weekdayLabel)
                .fontSize(12)
                .fontWeight(hdr.isToday ? FontWeight.Bold : FontWeight.Medium)
                .fontColor(hdr.isToday ? this.store.colors.accent : this.store.colors.textSecondary)
              Text(hdr.dateLabel)
                .fontSize(9)
                .fontColor(hdr.isToday ? this.store.colors.accent : this.store.colors.textMuted)
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Center)
          }, (hdr: ShuYoScheduleDayHeader): string => `hdr-${hdr.dayNum}`)
        }
        .width('100%')
        .padding({ left: 6, right: 6, top: 4, bottom: 4 })

        // Timetable Body
        Scroll() {
          Column({ space: 12 }) {
            Row() {
              // Left Period Index Column
              Column() {
                ForEach(this.sectionNumbers, (sec: number) => {
                  Column({ space: 1 }) {
                    Text(String(sec))
                      .fontSize(12)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(this.store.colors.textSecondary)
                    Text(ShuYoConstants.classPeriods[sec - 1].startTime)
                      .fontSize(8)
                      .fontColor(this.store.colors.textMuted)
                    Text(ShuYoConstants.classPeriods[sec - 1].endTime)
                      .fontSize(8)
                      .fontColor(this.store.colors.textMuted)
                      .opacity(0.78)
                  }
                  .width(38)
                  .height(this.rowHeight)
                  .justifyContent(FlexAlign.Center)
                  .alignItems(HorizontalAlign.Center)
                }, (sec: number): string => `sec-${sec}`)
              }
              .width(38)

              // 7 Day Columns
              ForEach(this.weekdayNumbers, (dayNum: number) => {
                Stack({ alignContent: Alignment.TopStart }) {
                  // Background grid cells
                  Column() {
                    ForEach(this.sectionNumbers, (sec: number) => {
                      Row()
                        .width('100%')
                        .height(this.rowHeight)
                        .border({ width: { bottom: 0.5, right: 0.5 }, color: this.store.colors.border })
                    }, (sec: number): string => `bg-${dayNum}-${sec}`)
                  }
                  .width('100%')

                  // Course Blocks
                  ForEach(this.getSessionsForDay(dayNum), (session: ShuYoCourseSession) => {
                    Column({ space: 2 }) {
                      Text(session.courseName)
                        .fontSize(this.win.isWideScreen ? 12 : 10)
                        .fontWeight(FontWeight.Bold)
                        .fontColor('#FFFFFF')
                        .maxLines(3)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                      if (session.location.length > 0) {
                        Text(session.location)
                          .fontSize(this.win.isWideScreen ? 10 : 9)
                          .fontColor('#FFFFFF')
                          .opacity(0.92)
                          .maxLines(2)
                          .textOverflow({ overflow: TextOverflow.Ellipsis })
                      }
                    }
                    .width('94%')
                    .height(this.getCardHeight(session))
                    .margin({ left: '3%' })
                    .position({ x: 0, y: this.getCardTop(session) })
                    .padding(4)
                    .borderRadius(8)
                    .backgroundColor(ShuYoThemes.courseColorFor(session.courseName))
                    .shadow(ShadowStyle.OUTER_DEFAULT_XS)
                    .alignItems(HorizontalAlign.Start)
                    .clickEffect(ShuYoMotion.snappyClick)
                    .transition(
                      TransitionEffect.OPACITY
                        .combine(TransitionEffect.scale({ x: 0.94, y: 0.94 }))
                        .animation({ duration: 220, curve: ShuYoMotion.springCurve })
                    )
                    .onClick(() => {
                      this.selectedSession = session;
                      this.showDetailSheet = true;
                    })
                  }, (session: ShuYoCourseSession): string => `blk-${session.id}-${session.weekday}-${session.startSection}-${this.store.currentWeek}`)
                }
                .layoutWeight(1)
                .height(this.rowHeight * 12)
              }, (dayNum: number): string => `col-${dayNum}`)
            }
            .width('100%')
            .padding({ left: 6, right: 6 })
            .alignItems(VerticalAlign.Top)

            if (this.untimedForCurrentWeek.length > 0) {
              Column({ space: 8 }) {
                Text('实践 / 未排定时间课程')
                  .fontSize(13)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.store.colors.textSecondary)
                ForEach(this.untimedForCurrentWeek, (u: ShuYoUntimedCourse, idx: number) => {
                  Column({ space: 3 }) {
                    Text(`${u.courseName} (${u.credit}学分)`)
                      .fontSize(13)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(this.store.colors.textPrimary)
                    Text(u.summary.length > 0 ? u.summary : `${u.teacherName} · ${u.weekText}`)
                      .fontSize(11)
                      .fontColor(this.store.colors.textTertiary)
                  }
                  .width('100%')
                  .padding(10)
                  .borderRadius(12)
                  .backgroundColor(ShuYoGlass.cardSurfaceBg(this.store.colors))
                  .border({ width: 0.8, color: ShuYoGlass.cardGlassBorder(this.store.colors) })
                  .alignItems(HorizontalAlign.Start)
                }, (u: ShuYoUntimedCourse, idx: number): string => `${u.id}-${idx}`)
              }
              .width('100%')
              .padding({ left: 14, right: 14 })
              .alignItems(HorizontalAlign.Start)
            }
          }
          .width('100%')
          .padding({ bottom: this.win.useSideNav ? 24 : (this.win.isSmallSquareScreen ? 72 : 94) })
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Off)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Color.Transparent)
    .bindSheet($$this.showDetailSheet, this.courseDetailSheetBuilder(), {
      height: SheetSize.MEDIUM,
      preferType: this.win.preferredSheetType,
      dragBar: true,
      showClose: true,
      backgroundColor: Color.Transparent,
      systemMaterial: ShuYoGlass.sheetMaterial()
    })
  }
}
