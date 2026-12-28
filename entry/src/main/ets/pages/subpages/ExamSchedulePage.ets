import { ShuYoGlass, ShuYoMotion } from '../../core/ShuYoMotionGlass';
import { ShuYoSignageHelpers } from '../../core/ShuYoSignageHelpers';
import {
  ShuYoCampusMapParam,
  ShuYoCampusSystem,
  ShuYoExamItem,
  ShuYoExamTermOption,
  ShuYoLoginPageParam
} from '../../models/ShuYoModels';
import { ExamQueryService, ShuYoExamStatusInfo } from '../../services/ExamQueryService';
import { NativeSystemService } from '../../services/NativeSystemService';
import { ShuYoWindowState } from '../../core/WindowAdaptiveState';
import { ShuYoAppStore } from '../../store/ShuYoAppStore';
import { ShuYoTopBar } from '../../components/ShuYoCommonViews';
import {
  ShuYoLineCircleBadge,
  ShuYoPeriodPill,
  ShuYoRoomBoxBadge,
  ShuYoTransitAlertBanner
} from '../../components/ShuYoSignageBadges';
import { ShuYoFlipCounter } from '../../components/ShuYoTransitMotion';

@Builder
export function ExamSchedulePageBuilder(): void {
  ExamSchedulePage()
}

@ComponentV2
export struct ExamSchedulePage {
  @Local navStack: NavPathStack = new NavPathStack();
  @Local termOptions: ShuYoExamTermOption[] = [];
  @Local selectedTermKey: string = '';
  @Local exams: ShuYoExamItem[] = [];
  @Local statusFilter: string = 'all'; // 'all' | 'upcoming' | 'finished'
  @Local searchText: string = '';
  @Local isLoading: boolean = false;
  @Local errorMsg: string = '';
  @Local authRequired: boolean = false;
  @Local selectedExam: ShuYoExamItem | undefined = undefined;
  @Local showDetailSheet: boolean = false;
  private store: ShuYoAppStore = ShuYoAppStore.instance();
  private win: ShuYoWindowState = ShuYoWindowState.instance();
  private hasAttemptedInitialLoad: boolean = false;

  aboutToAppear(): void {
    this.hasAttemptedInitialLoad = true;
    this.loadExams('', '');
  }

  private getTopBarSubtitle(): string {
    if (this.store.isDemoMode) {
      return '演示模式 · 考场时间与座位示例';
    }
    return this.store.useWebVpn
      ? 'WebVPN 模式 · 本科教务系统 (N358105)'
      : '校园网直连 · 本科教务系统 (N358105)';
  }

  private getTermByKey(key: string): ShuYoExamTermOption | undefined {
    for (let i = 0; i < this.termOptions.length; i++) {
      if (this.termOptions[i].key === key) {
        return this.termOptions[i];
      }
    }
    return undefined;
  }

  private async loadExams(yearCode: string, termCode: string): Promise<void> {
    if (this.store.isDemoMode) {
      const demo = ExamQueryService.loadDemoExamData();
      this.termOptions = demo.options;
      this.selectedTermKey = demo.selectedKey;
      this.exams = demo.items;
      this.errorMsg = '';
      this.authRequired = false;
      return;
    }
    if (this.store.campusSystem === ShuYoCampusSystem.GRADUATE) {
      this.exams = [];
      this.errorMsg = '';
      this.authRequired = false;
      return;
    }
    if (!this.store.isLoggedIn || this.store.studentId.length === 0) {
      this.exams = [];
      this.authRequired = true;
      this.errorMsg = '请先登录上海大学本科生统一身份认证账号';
      return;
    }
    if (this.isLoading) {
      return;
    }
    this.isLoading = true;
    this.errorMsg = '';
    this.authRequired = false;
    try {
      const res = await ExamQueryService.fetchLiveExamCatalogAndList(
        yearCode,
        termCode,
        this.store.useWebVpn
      );
      this.termOptions = res.options;
      this.selectedTermKey = res.selectedKey;
      this.exams = res.items;
    } catch (err) {
      const e = err as Error;
      const raw = e.message.length > 0 ? e.message : '考试信息查询失败，请稍后重试';
      this.authRequired = ExamQueryService.isAuthRequiredError(raw);
      this.errorMsg = ExamQueryService.stripErrorPrefix(raw);
      this.exams = [];
    } finally {
      this.isLoading = false;
    }
  }

  private handleSelectTerm(opt: ShuYoExamTermOption): void {
    this.selectedTermKey = opt.key;
    if (this.store.isDemoMode) {
      const demo = ExamQueryService.loadDemoExamData();
      this.termOptions = demo.options;
      this.selectedTermKey = opt.key;
      if (opt.yearCode === '2026' && (opt.termCode === '3' || opt.termCode === 'ALL')) {
        this.exams = demo.items;
      } else {
        this.exams = [];
      }
      return;
    }
    this.loadExams(opt.yearCode, opt.termCode);
  }

  private handleRefresh(): void {
    const active = this.getTermByKey(this.selectedTermKey);
    if (active !== undefined) {
      this.loadExams(active.yearCode, active.termCode);
    } else {
      this.loadExams('', '');
    }
  }

  private openLogin(): void {
    const param: ShuYoLoginPageParam = { sourceLabel: 'exam_schedule' };
    this.navStack.pushDestination({ name: 'NativeLoginPage', param: param });
  }

  private statusOf(item: ShuYoExamItem): ShuYoExamStatusInfo {
    return ExamQueryService.evaluateExamStatus(item);
  }

  private openExamMap(item: ShuYoExamItem): void {
    const param: ShuYoCampusMapParam = {
      queryLocation: item.location,
      campusHint: item.campus
    };
    this.navStack.pushDestination({ name: 'CampusMapPage', param: param });
  }

  private hasImminentExam(): boolean {
    for (let i = 0; i < this.exams.length; i++) {
      const st = ExamQueryService.evaluateExamStatus(this.exams[i]);
      if (st.status === 'ongoing' || st.badgeText.includes('今天') || st.badgeText.includes('明天') || st.badgeText.includes('1天')) {
        return true;
      }
    }
    return false;
  }

  @Computed
  get upcomingCount(): number {
    let count = 0;
    for (let i = 0; i < this.exams.length; i++) {
      const st = ExamQueryService.evaluateExamStatus(this.exams[i]);
      if (st.status === 'ongoing' || st.status === 'upcoming') {
        count++;
      }
    }
    return count;
  }

  @Computed
  get finishedCount(): number {
    let count = 0;
    for (let i = 0; i < this.exams.length; i++) {
      const st = ExamQueryService.evaluateExamStatus(this.exams[i]);
      if (st.status === 'finished') {
        count++;
      }
    }
    return count;
  }

  @Computed
  get nextUpcomingSummary(): string {
    for (let i = 0; i < this.exams.length; i++) {
      const item = this.exams[i];
      const st = ExamQueryService.evaluateExamStatus(item);
      if (st.status === 'ongoing' || st.status === 'upcoming') {
        const seatPart = item.seatNumber.length > 0 ? ` · 座号 ${item.seatNumber}` : '';
        return `最近一场：${item.courseName}（${st.badgeText}${seatPart}）`;
      }
    }
    if (this.exams.length > 0) {
      return '当前所选学期考试已全部结束或时间待定';
    }
    return '暂无已发布的考试安排';
  }

  @Computed
  get filteredExams(): ShuYoExamItem[] {
    const kw = this.searchText.trim().toLowerCase();
    const out: ShuYoExamItem[] = [];
    for (let i = 0; i < this.exams.length; i++) {
      const item = this.exams[i];
      const st = ExamQueryService.evaluateExamStatus(item);
      if (this.statusFilter === 'upcoming' && st.status === 'finished') {
        continue;
      }
      if (this.statusFilter === 'finished' && st.status !== 'finished') {
        continue;
      }
      if (kw.length > 0) {
        const hay = `${item.courseName} ${item.courseCode} ${item.location} ${item.campus} ${item.teacherName} ${item.examName}`
          .toLowerCase();
        if (!hay.includes(kw)) {
          continue;
        }
      }
      out.push(item);
    }
    return out;
  }

  private getBadgeBg(status: string): string {
    if (status === 'ongoing') {
      return this.store.colors.danger;
    }
    if (status === 'upcoming') {
      return this.store.colors.accentSoft;
    }
    return this.store.colors.surfaceAlt;
  }

  private getBadgeColor(status: string): string {
    if (status === 'ongoing') {
      return this.store.colors.onDanger;
    }
    if (status === 'upcoming') {
      return this.store.colors.accent;
    }
    return this.store.colors.textTertiary;
  }

  private buildCopyText(item: ShuYoExamItem): string {
    const lines: string[] = [];
    lines.push(`课程：${item.courseName}`);
    if (item.examName.length > 0) {
      lines.push(`考试：${item.examName}`);
    }
    lines.push(`时间：${item.examTime.length > 0 ? item.examTime : '待定'}`);
    const loc = `${item.campus} ${item.location}`.trim();
    lines.push(`地点：${loc.length > 0 ? loc : '待定'}`);
    lines.push(`座位号：${item.seatNumber.length > 0 ? item.seatNumber : '待公布'}`);
    if (item.examMethod.length > 0) {
      lines.push(`方式：${item.examMethod}`);
    }
    if (item.teacherName.length > 0) {
      lines.push(`教师：${item.teacherName}`);
    }
    if (item.remark.length > 0) {
      lines.push(`备注：${item.remark}`);
    }
    return lines.join('\n');
  }

  @Builder
  private detailRow(label: string, val: string) {
    Row({ space: 10 }) {
      Text(label)
        .width(74)
        .fontSize(13)
        .fontColor(this.store.colors.textTertiary)
      Text(val.length > 0 ? val : '—')
        .layoutWeight(1)
        .fontSize(14)
        .fontColor(this.store.colors.textPrimary)
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
  }

  @Builder
  private examDetailSheetBuilder() {
    Column({ space: 12 }) {
      if (this.selectedExam !== undefined) {
        Text(this.selectedExam.courseName)
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.store.colors.textPrimary)
          .width('100%')

        Scroll() {
          Column({ space: 12 }) {
            // 醒目座号与状态卡
            Row({ space: 12 }) {
              Column({ space: 4 }) {
                Text('座位号')
                  .fontSize(12)
                  .fontColor(this.store.colors.textSecondary)
                Text(this.selectedExam.seatNumber.length > 0 ? this.selectedExam.seatNumber : '待公布')
                  .fontSize(26)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.store.colors.accent)
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)

              Column({ space: 4 }) {
                Text('考试状态')
                  .fontSize(12)
                  .fontColor(this.store.colors.textSecondary)
                Text(this.statusOf(this.selectedExam).badgeText)
                  .fontSize(14)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.getBadgeColor(this.statusOf(this.selectedExam).status))
                  .padding({ left: 10, right: 10, top: 4, bottom: 4 })
                  .borderRadius(10)
                  .backgroundColor(this.getBadgeBg(this.statusOf(this.selectedExam).status))
              }
              .alignItems(HorizontalAlign.End)
            }
            .width('100%')
            .padding(14)
            .borderRadius(14)
            .backgroundColor(this.store.colors.accentSoft)

            Column({ space: 9 }) {
              this.detailRow('考试时间', this.selectedExam.examTime.length > 0 ? this.selectedExam.examTime : '待定')
              this.detailRow('考场地点', `${this.selectedExam.campus} ${this.selectedExam.location}`.trim())
              this.detailRow('考试批次', this.selectedExam.examName)
              this.detailRow('考试方式', this.selectedExam.examMethod)
              this.detailRow('授课教师', this.selectedExam.teacherName)
              this.detailRow('课程代码', this.selectedExam.courseCode)
              this.detailRow('教学班', this.selectedExam.teachingClass)
              this.detailRow('开课学院', this.selectedExam.college)
              this.detailRow('学分', this.selectedExam.credit)
              if (this.selectedExam.paperCode.length > 0) {
                this.detailRow('试卷编号', this.selectedExam.paperCode)
              }
              if (this.selectedExam.retakeMark.length > 0) {
                this.detailRow('重修标记', this.selectedExam.retakeMark)
              }
              if (this.selectedExam.remark.length > 0) {
                this.detailRow('考务备注', this.selectedExam.remark)
              }
            }
            .width('100%')
            .padding(14)
            .borderRadius(14)
            .backgroundColor(this.store.colors.surfaceAlt)

            Button('复制考试信息')
              .width('100%')
              .height(42)
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.store.colors.onAccent)
              .backgroundColor(this.store.colors.accent)
              .borderRadius(12)
              .onClick(() => {
                if (this.selectedExam !== undefined) {
                  NativeSystemService.copyToClipboard(this.buildCopyText(this.selectedExam));
                  this.getUIContext().getPromptAction().showToast({ message: '已复制考试安排信息' });
                }
              })
          }
          .width('100%')
          .padding({ bottom: 24 })
        }
        .layoutWeight(1)
        .width('100%')
        .nestedScroll({
          scrollForward: NestedScrollMode.PARENT_FIRST,
          scrollBackward: NestedScrollMode.SELF_FIRST
        })
      }
    }
    .width('100%')
    .height('100%')
    .padding({ left: 20, right: 20, top: 8, bottom: 16 })
    .alignItems(HorizontalAlign.Start)
    .backgroundColor(Color.Transparent)
  }

  build() {
    NavDestination() {
      Column({ space: 10 }) {
        ShuYoTopBar({
          headerTitle: '考试信息查询',
          subtitleText: this.getTopBarSubtitle(),
          lineColor: '#0D9488',
          iconKind: 'exam',
          showBack: true,
          rightLabel: this.isLoading ? '同步中' : '刷新',
          rightSymbolName: '',
          onBackTap: () => {
            this.navStack.pop();
          },
          onRightTap: () => {
            this.handleRefresh();
          }
        })

        if (!this.store.isDemoMode && this.store.campusSystem === ShuYoCampusSystem.GRADUATE) {
          Column() {
            Column({ space: 12 }) {
              SymbolGlyph($r('sys.symbol.info_circle'))
                .fontSize(42)
                .minFontScale(1)
                .fontColor([this.store.colors.accent])
              Text('暂仅支持本科生考试查询')
                .fontSize(17)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.store.colors.textPrimary)
              Text('当前功能对接本科生教务系统（jwxt.shu.edu.cn，功能码 N358105），研究生请前往研究生系统查看考试安排。')
                .fontSize(13)
                .fontColor(this.store.colors.textSecondary)
                .textAlign(TextAlign.Center)
              Button('返回日程')
                .width(160)
                .height(40)
                .fontSize(14)
                .fontColor(this.store.colors.onAccent)
                .backgroundColor(this.store.colors.accent)
                .borderRadius(12)
                .onClick(() => {
                  this.navStack.pop();
                })
            }
            .width('100%')
            .padding(24)
            .borderRadius(18)
            .backgroundColor(this.store.colors.surface)
            .border({ width: 1, color: this.store.colors.border })
            .alignItems(HorizontalAlign.Center)
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 24 })
          .layoutWeight(1)
        } else if (!this.store.isDemoMode && (!this.store.isLoggedIn || this.authRequired)) {
          Column() {
            Column({ space: 14 }) {
              SymbolGlyph($r('sys.symbol.doc_text'))
                .fontSize(42)
                .minFontScale(1)
                .fontColor([this.store.colors.accent])
              Text(this.store.isLoggedIn ? '教务登录会话已失效' : '登录后查询考试安排')
                .fontSize(17)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.store.colors.textPrimary)
              Text(this.errorMsg.length > 0 ? this.errorMsg : '使用上海大学统一身份认证登录后，即可实时同步考场、时间与座位号。')
                .fontSize(13)
                .fontColor(this.store.colors.textSecondary)
                .textAlign(TextAlign.Center)

              Row() {
                Text('校外 WebVPN 模式')
                  .fontSize(13)
                  .fontColor(this.store.colors.textPrimary)
                  .layoutWeight(1)
                Toggle({ type: ToggleType.Switch, isOn: this.store.useWebVpn })
                  .selectedColor(this.store.colors.accent)
                  .onChange((isOn: boolean) => {
                    this.store.setUseWebVpn(isOn);
                  })
              }
              .width('100%')
              .padding({ left: 12, right: 12, top: 6, bottom: 6 })
              .borderRadius(12)
              .backgroundColor(this.store.colors.surfaceAlt)

              Row({ space: 10 }) {
                Button('前往统一认证登录')
                  .layoutWeight(1)
                  .height(42)
                  .fontSize(14)
                  .fontColor(this.store.colors.onAccent)
                  .backgroundColor(this.store.colors.accent)
                  .borderRadius(12)
                  .onClick(() => {
                    this.openLogin();
                  })
                if (this.store.isLoggedIn) {
                  Button('重试')
                    .width(86)
                    .height(42)
                    .fontSize(14)
                    .fontColor(this.store.colors.textPrimary)
                    .backgroundColor(this.store.colors.surfaceAlt)
                    .border({ width: 1, color: this.store.colors.border })
                    .borderRadius(12)
                    .onClick(() => {
                      this.handleRefresh();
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
          .padding({ left: 16, right: 16, top: 24 })
          .layoutWeight(1)
        } else {
          // 学期选择横向胶囊栏
          if (this.termOptions.length > 0) {
            Scroll() {
              Row({ space: 6 }) {
                ForEach(this.termOptions, (opt: ShuYoExamTermOption) => {
                  Button(opt.label)
                    .height(30)
                    .fontSize(12)
                    .fontColor(this.selectedTermKey === opt.key
                      ? this.store.colors.onAccent
                      : this.store.colors.textSecondary)
                    .backgroundColor(this.selectedTermKey === opt.key
                      ? this.store.colors.accent
                      : this.store.colors.chipFill)
                    .borderRadius(15)
                    .padding({ left: 12, right: 12 })
                    .onClick(() => {
                      this.handleSelectTerm(opt);
                    })
                }, (opt: ShuYoExamTermOption): string => `examterm-${opt.key}`)
              }
              .padding({ left: 16, right: 16 })
            }
            .scrollable(ScrollDirection.Horizontal)
            .scrollBar(BarState.Off)
            .width('100%')
            .height(34)
          }

          if (this.hasImminentExam()) {
            Row() {
              ShuYoTransitAlertBanner({
                title: '近期有待考科目',
                subtitle: '点击考场黑盒牌可直接在校园地图定位教学楼'
              })
            }
            .width('100%')
            .padding({ left: 16, right: 16 })
          }

          // 汇总卡片
          Column() {
            Column({ space: 8 }) {
              Row({ space: 10 }) {
                Column({ space: 2 }) {
                  ShuYoFlipCounter({
                    valueText: `${this.exams.length}`,
                    fontSize: 22,
                    fontColor: this.store.colors.textPrimary
                  })
                  Text('总场次')
                    .fontSize(11)
                    .fontColor(this.store.colors.textTertiary)
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Center)

                Column({ space: 2 }) {
                  ShuYoFlipCounter({
                    valueText: `${this.upcomingCount}`,
                    fontSize: 22,
                    fontColor: this.store.colors.accent
                  })
                  Text('待考')
                    .fontSize(11)
                    .fontColor(this.store.colors.textTertiary)
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Center)

                Column({ space: 2 }) {
                  ShuYoFlipCounter({
                    valueText: `${this.finishedCount}`,
                    fontSize: 22,
                    fontColor: this.store.colors.textSecondary
                  })
                  Text('已结束')
                    .fontSize(11)
                    .fontColor(this.store.colors.textTertiary)
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Center)
              }
              .width('100%')

              Text(this.nextUpcomingSummary)
                .fontSize(12)
                .fontColor(this.store.colors.textSecondary)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .width('100%')
            }
            .width('100%')
            .padding(14)
            .borderRadius(16)
            .backgroundColor(ShuYoGlass.cardSurfaceBg(this.store.colors))
            .border({ width: 0.8, color: ShuYoGlass.cardGlassBorder(this.store.colors) })
          }
          .width('100%')
          .padding({ left: 16, right: 16 })

          // 错误横幅
          if (this.errorMsg.length > 0) {
            Row() {
              Row({ space: 8 }) {
                Text(this.errorMsg)
                  .fontSize(12)
                  .fontColor(this.store.colors.danger)
                  .layoutWeight(1)
                  .maxLines(2)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                Button('重试')
                  .height(26)
                  .fontSize(11)
                  .fontColor(this.store.colors.onAccent)
                  .backgroundColor(this.store.colors.accent)
                  .borderRadius(13)
                  .padding({ left: 10, right: 10 })
                  .onClick(() => {
                    this.handleRefresh();
                  })
              }
              .width('100%')
              .padding({ left: 12, right: 10, top: 8, bottom: 8 })
              .borderRadius(12)
              .backgroundColor(this.store.colors.surfaceAlt)
            }
            .width('100%')
            .padding({ left: 16, right: 16 })
          }

          // 状态筛选与搜索
          Row({ space: 8 }) {
            Row({ space: 4 }) {
              Button('全部')
                .height(32)
                .fontSize(12)
                .padding({ left: 10, right: 10 })
                .borderRadius(12)
                .fontColor(this.statusFilter === 'all'
                  ? this.store.colors.onSelectedFill
                  : this.store.colors.textSecondary)
                .backgroundColor(this.statusFilter === 'all'
                  ? this.store.colors.selectedFill
                  : this.store.colors.chipFill)
                .onClick(() => {
                  this.statusFilter = 'all';
                })

              Button('待考')
                .height(32)
                .fontSize(12)
                .padding({ left: 10, right: 10 })
                .borderRadius(12)
                .fontColor(this.statusFilter === 'upcoming'
                  ? this.store.colors.onSelectedFill
                  : this.store.colors.textSecondary)
                .backgroundColor(this.statusFilter === 'upcoming'
                  ? this.store.colors.selectedFill
                  : this.store.colors.chipFill)
                .onClick(() => {
                  this.statusFilter = 'upcoming';
                })

              Button('已结束')
                .height(32)
                .fontSize(12)
                .padding({ left: 10, right: 10 })
                .borderRadius(12)
                .fontColor(this.statusFilter === 'finished'
                  ? this.store.colors.onSelectedFill
                  : this.store.colors.textSecondary)
                .backgroundColor(this.statusFilter === 'finished'
                  ? this.store.colors.selectedFill
                  : this.store.colors.chipFill)
                .onClick(() => {
                  this.statusFilter = 'finished';
                })
            }

            TextInput({ placeholder: '搜索课程 / 教室', text: this.searchText })
              .layoutWeight(1)
              .height(32)
              .fontSize(12)
              .borderRadius(12)
              .backgroundColor(this.store.colors.surface)
              .fontColor(this.store.colors.textPrimary)
              .onChange((val: string) => {
                this.searchText = val;
              })
          }
          .width('100%')
          .padding({ left: 16, right: 16 })

          // 列表区
          if (this.isLoading) {
            Column({ space: 10 }) {
              LoadingProgress()
                .width(36)
                .height(36)
                .color(this.store.colors.accent)
              Text('正在从教务系统查询考试安排...')
                .fontSize(13)
                .fontColor(this.store.colors.textTertiary)
            }
            .width('100%')
            .layoutWeight(1)
            .justifyContent(FlexAlign.Center)
          } else if (this.filteredExams.length === 0) {
            Column({ space: 10 }) {
              SymbolGlyph($r('sys.symbol.checkmark_circle'))
                .fontSize(40)
                .minFontScale(1)
                .fontColor([this.store.colors.textMuted])
              Text(this.exams.length === 0 ? '当前所选学期暂无已发布的考试安排' : '没有符合筛选条件的考试')
                .fontSize(14)
                .fontColor(this.store.colors.textSecondary)
              if (this.exams.length === 0) {
                Text('可点击上方切换其他学期，或稍后点击右上角刷新')
                  .fontSize(12)
                  .fontColor(this.store.colors.textTertiary)
              }
            }
            .width('100%')
            .layoutWeight(1)
            .justifyContent(FlexAlign.Center)
            .padding({ left: 24, right: 24 })
          } else {
            List({ space: 12 }) {
              Repeat<ShuYoExamItem>(this.filteredExams)
                .each((ri: RepeatItem<ShuYoExamItem>) => {
                  ListItem() {
                    // 直接在 Repeat.each 内读取 ri.item.*，避免按值 @Builder 导致虚拟列表滚动复用冻结
                    Column({ space: 10 }) {
                      Row({ space: 8 }) {
                        Column({ space: 2 }) {
                          Row({ space: 6 }) {
                            Text(ri.item.courseName)
                              .fontSize(16)
                              .fontWeight(FontWeight.Bold)
                              .fontColor(this.store.colors.textPrimary)
                              .maxLines(1)
                              .textOverflow({ overflow: TextOverflow.Ellipsis })
                              .layoutWeight(1)

                            if (ri.item.retakeMark.length > 0) {
                              Text(ri.item.retakeMark)
                                .fontSize(10)
                                .fontWeight(FontWeight.Medium)
                                .fontColor(this.store.colors.warning)
                                .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                                .borderRadius(6)
                                .backgroundColor(this.store.colors.surfaceAlt)
                            }
                          }
                          .width('100%')

                          if (ri.item.examName.length > 0) {
                            Text(ri.item.examName)
                              .fontSize(11)
                              .fontColor(this.store.colors.textTertiary)
                              .maxLines(1)
                              .textOverflow({ overflow: TextOverflow.Ellipsis })
                          }
                        }
                        .layoutWeight(1)
                        .alignItems(HorizontalAlign.Start)

                        Text(this.statusOf(ri.item).badgeText)
                          .fontSize(11)
                          .fontWeight(FontWeight.Bold)
                          .fontColor(this.getBadgeColor(this.statusOf(ri.item).status))
                          .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                          .borderRadius(10)
                          .backgroundColor(this.getBadgeBg(this.statusOf(ri.item).status))
                      }
                      .width('100%')
                      .alignItems(VerticalAlign.Top)

                      // 莫斯科双黑盒醒目锚点：考场编号牌 + 独立座号黑盒牌
                      Row({ space: 8 }) {
                        ShuYoLineCircleBadge({
                          label: ShuYoSignageHelpers.campusShortLabel(ri.item.campus),
                          badgeColor: ShuYoSignageHelpers.campusBadgeColor(ri.item.campus),
                          diameter: 20
                        })
                        Row() {
                          ShuYoRoomBoxBadge({
                            text: ShuYoSignageHelpers.parseRoomBadge(ri.item.location, ri.item.campus).code,
                            sizeMode: 'normal',
                            accentStripeColor: ShuYoSignageHelpers.campusBadgeColor(ri.item.campus)
                          })
                        }
                        .clickEffect(ShuYoMotion.snappyClick)
                        .onClick(() => {
                          this.openExamMap(ri.item);
                        })

                        ShuYoRoomBoxBadge({
                          text: ri.item.seatNumber.length > 0 ? `座 ${ri.item.seatNumber}` : '座 待定',
                          sizeMode: 'normal',
                          customBgColor: ri.item.seatNumber.length > 0
                            ? this.store.colors.accent
                            : this.store.colors.surfaceAlt,
                          customTextColor: ri.item.seatNumber.length > 0
                            ? this.store.colors.onAccent
                            : this.store.colors.textMuted
                        })

                        Blank()

                        Text('定位考场')
                          .fontSize(11)
                          .fontWeight(FontWeight.Bold)
                          .fontColor(this.store.colors.accent)
                          .onClick(() => {
                            this.openExamMap(ri.item);
                          })
                      }
                      .width('100%')
                      .alignItems(VerticalAlign.Center)

                      Row({ space: 10 }) {
                        Column({ space: 4 }) {
                          Row({ space: 6 }) {
                            SymbolGlyph($r('sys.symbol.calendar'))
                              .fontSize(16)
                              .minFontScale(1)
                              .constraintSize({ minWidth: 16, minHeight: 16 })
                              .flexShrink(0)
                              .fontColor([this.store.colors.accent])
                            Text(ri.item.examTime.length > 0 ? ri.item.examTime : '考试时间待定')
                              .fontSize(13)
                              .fontWeight(FontWeight.Medium)
                              .fontColor(this.store.colors.textPrimary)
                              .fontFeature('"tnum" 1')
                              .maxLines(1)
                              .textOverflow({ overflow: TextOverflow.Ellipsis })
                              .layoutWeight(1)
                          }
                          .width('100%')

                          Text(`${ri.item.campus} ${ri.item.location}`.trim().length > 0
                            ? `${ri.item.campus} ${ri.item.location}`.trim()
                            : '考场地点待定')
                            .fontSize(11.5)
                            .fontColor(this.store.colors.textTertiary)
                            .maxLines(1)
                            .textOverflow({ overflow: TextOverflow.Ellipsis })
                            .width('100%')
                        }
                        .layoutWeight(1)
                        .alignItems(HorizontalAlign.Start)
                      }
                      .width('100%')
                      .alignItems(VerticalAlign.Center)

                      Row({ space: 8 }) {
                        if (ri.item.examMethod.length > 0) {
                          Text(ri.item.examMethod)
                            .fontSize(11)
                            .fontColor(this.store.colors.textSecondary)
                            .padding({ left: 8, right: 8, top: 2, bottom: 2 })
                            .borderRadius(8)
                            .backgroundColor(this.store.colors.surfaceAlt)
                        }
                        if (ri.item.teacherName.length > 0) {
                          Text(ri.item.teacherName)
                            .fontSize(11)
                            .fontColor(this.store.colors.textTertiary)
                            .maxLines(1)
                            .textOverflow({ overflow: TextOverflow.Ellipsis })
                            .layoutWeight(1)
                        } else {
                          Blank().layoutWeight(1)
                        }
                        SymbolGlyph($r('sys.symbol.chevron_right'))
                          .fontSize(18)
                          .minFontScale(1)
                          .constraintSize({ minWidth: 18, minHeight: 18 })
                          .flexShrink(0)
                          .fontColor([this.store.colors.textMuted])
                      }
                      .width('100%')
                      .alignItems(VerticalAlign.Center)
                    }
                    .width('100%')
                    .padding(14)
                    .borderRadius(16)
                    .backgroundColor(ShuYoGlass.cardSurfaceBg(this.store.colors))
                    .border({ width: 0.8, color: ShuYoGlass.cardGlassBorder(this.store.colors) })
                    .shadow(ShadowStyle.OUTER_DEFAULT_XS)
                    .clickEffect(ShuYoMotion.lightClick)
                    .onClick(() => {
                      this.selectedExam = ri.item;
                      this.showDetailSheet = true;
                    })
                  }
                })
                .key((item: ShuYoExamItem): string => item.id)
                .virtualScroll({ totalCount: this.filteredExams.length })
            }
            .layoutWeight(1)
            .width('100%')
            .cachedCount(4)
            .padding({ left: 16, right: 16, bottom: 24 })
          }
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.store.colors.background)
      .bindSheet($$this.showDetailSheet, this.examDetailSheetBuilder(), {
        height: SheetSize.MEDIUM,
        preferType: this.win.preferredSheetType,
        dragBar: true,
        showClose: true,
        backgroundColor: Color.Transparent,
        systemMaterial: ShuYoGlass.sheetMaterial()
      })
    }
    .hideTitleBar(true)
    .onShown(() => {
      // 从登录页返回后若已恢复登录态，自动重新拉取考试安排
      if (this.hasAttemptedInitialLoad &&
        this.authRequired &&
        this.store.isLoggedIn &&
        !this.store.isDemoMode &&
        !this.isLoading) {
        this.handleRefresh();
      }
    })
    .onReady((ctx: NavDestinationContext) => {
      this.navStack = ctx.pathStack;
    })
  }
}
