import {
  ShuYoRateCourseCategory,
  ShuYoRateCourseSummary,
  ShuYoRateDetailParam,
  ShuYoRatePublishParam,
  ShuYoRateRankingCategory,
  ShuYoRateSortMode,
  ShuYoRateUnitItem,
  ShuYoTabId
} from '../../models/ShuYoModels';
import { ShuYoAsyncRequestGuard } from '../../core/PageLifecycleGuards';
import { ShuYoGlass, ShuYoMotion } from '../../core/ShuYoMotionGlass';
import { ShuYoWindowState } from '../../core/WindowAdaptiveState';
import {
  ShuYoShanghaiMetroLineColor,
  ShuYoSignageHelpers
} from '../../core/ShuYoSignageHelpers';
import { CourseReviewService } from '../../services/CourseReviewService';
import { ShuYoAppStore } from '../../store/ShuYoAppStore';
import { ShuYoEmptyState } from '../../components/ShuYoCommonViews';
import { ShuYoRoomBoxBadge } from '../../components/ShuYoSignageBadges';
import { ShuYoTransitHeaderStrip } from '../../components/ShuYoTransitMotion';

@ComponentV2
export struct RateHomeView {
  @Param navStack: NavPathStack = new NavPathStack();
  @Local searchKeyword: string = '';
  @Local selectedTab: number = 0; // 0: 近期热评, 1: 排行榜单
  @Local selectedRankIndex: number = 0;
  @Local searchResults: ShuYoRateUnitItem[] = [];
  @Local isSearching: boolean = false;
  @Local hasSearched: boolean = false;
  @Local searchError: string = '';
  @Local sortMode: ShuYoRateSortMode = ShuYoRateSortMode.DEFAULT;
  @Local sortAscending: boolean = false;
  @Local onlyReviewed: boolean = false;

  @Local selectedCollege: string = '';
  @Local collegeSearchKeyword: string = '';
  @Local activeCollegeCourses: ShuYoRateCourseSummary[] = [];
  @Local isLoadingCollege: boolean = false;
  @Local collegeError: string = '';

  @Local activeRankingKey: string = '';
  @Local activeRankingItems: ShuYoRateUnitItem[] = [];
  @Local activeRankingTotal: number = 0;
  @Local activeRankingPage: number = 1;
  @Local isLoadingRanking: boolean = false;

  @Local showCollegeSheet: boolean = false;
  @Local showTeacherSheet: boolean = false;
  @Local teacherSheetCourseName: string = '';
  @Local teacherSheetCourseMeta: string = '';
  @Local teacherSheetNatures: string[] = [];
  @Local teacherSheetUnits: ShuYoRateUnitItem[] = [];
  @Local isLoadingCourseDetail: boolean = false;
  @Local listShiftY: number = 0;
  @Local listOpacity: number = 1;

  private store: ShuYoAppStore = ShuYoAppStore.instance();
  private win: ShuYoWindowState = ShuYoWindowState.instance();
  private rankingGuard: ShuYoAsyncRequestGuard = new ShuYoAsyncRequestGuard();
  private collegeGuard: ShuYoAsyncRequestGuard = new ShuYoAsyncRequestGuard();
  private courseDetailGuard: ShuYoAsyncRequestGuard = new ShuYoAsyncRequestGuard();
  private enterTimerId: number = -1;
  private isAlive: boolean = false;

  @Computed
  get isRateActive(): boolean {
    const tabs = this.store.supportedTabs;
    const idx = this.store.activeTabIndex;
    const curTab = idx >= 0 && idx < tabs.length ? tabs[idx] : undefined;
    return this.store.isAppForeground && curTab === ShuYoTabId.RATE;
  }

  aboutToAppear(): void {
    this.isAlive = true;
    this.rankingGuard.activate();
    this.collegeGuard.activate();
    this.courseDetailGuard.activate();
    if (!this.store.isDemoMode &&
      this.store.rateHome.recent.length === 0 &&
      !this.store.isSyncingRate) {
      this.store.syncRateHome();
    }
    this.ensureSelectedCollegeInitialized();
    if (this.isRateActive) {
      this.playRateEntranceMotion();
    }
  }

  aboutToDisappear(): void {
    this.isAlive = false;
    if (this.enterTimerId !== -1) {
      clearTimeout(this.enterTimerId);
      this.enterTimerId = -1;
    }
    this.rankingGuard.deactivate();
    this.collegeGuard.deactivate();
    this.courseDetailGuard.deactivate();
  }

  @Monitor('isRateActive')
  onRateActiveChanged(): void {
    if (this.isAlive && this.isRateActive) {
      this.playRateEntranceMotion();
    }
  }

  private playRateEntranceMotion(): void {
    if (!this.isAlive) {
      return;
    }
    if (this.enterTimerId !== -1) {
      clearTimeout(this.enterTimerId);
      this.enterTimerId = -1;
    }
    if (this.store.reducedMotion) {
      this.listShiftY = 0;
      this.listOpacity = 1;
      return;
    }
    this.listShiftY = 12;
    this.listOpacity = 0.3;
    this.enterTimerId = setTimeout(() => {
      this.enterTimerId = -1;
      if (!this.isAlive) {
        return;
      }
      try {
        this.getUIContext().animateTo(
          {
            duration: 300,
            curve: ShuYoMotion.gentleSpring
          },
          () => {
            if (this.isAlive) {
              this.listShiftY = 0;
              this.listOpacity = 1;
            }
          }
        );
      } catch (_err) {
        this.listShiftY = 0;
        this.listOpacity = 1;
      }
    }, 20);
  }

  private ensureSelectedCollegeInitialized(): string {
    const colleges = this.store.rateHome.colleges;
    if (colleges.length === 0) {
      return '';
    }
    if (this.selectedCollege.length > 0 && colleges.includes(this.selectedCollege)) {
      return this.selectedCollege;
    }
    const resolved = CourseReviewService.resolveDefaultCollege(
      colleges,
      CourseReviewService.getSavedCollege(),
      this.store.progressSummary.ranking.collegeName
    );
    if (resolved.length > 0) {
      this.selectedCollege = resolved;
    }
    return this.selectedCollege;
  }

  private async handleRefresh(): Promise<void> {
    CourseReviewService.clearRateBrowseCaches();
    const msg = await this.store.syncRateHome();
    this.getUIContext().getPromptAction().showToast({ message: msg });
    if (this.selectedTab === 1) {
      if (this.isCollegeCategorySelected()) {
        const col = this.ensureSelectedCollegeInitialized();
        if (col.length > 0) {
          this.loadCollegeCourses(col, true);
        }
      } else {
        const cat = this.getSelectedRankCategory();
        if (cat !== undefined && !this.store.isDemoMode) {
          this.loadRankingPage(cat.key, 1, true);
        }
      }
    }
  }

  private async runRemoteSearch(): Promise<void> {
    const kw = this.searchKeyword.trim();
    if (kw.length === 0) {
      this.clearSearch();
      return;
    }
    if (this.store.isDemoMode) {
      return;
    }
    this.isSearching = true;
    this.hasSearched = true;
    this.searchError = '';
    try {
      this.searchResults = await CourseReviewService.searchLive(kw);
    } catch (err) {
      const e = err as Error;
      this.searchError = e.message.length > 0 ? e.message : '搜索失败，请稍后重试';
      this.searchResults = [];
    } finally {
      this.isSearching = false;
    }
  }

  private clearSearch(): void {
    this.searchKeyword = '';
    this.hasSearched = false;
    this.searchResults = [];
    this.searchError = '';
  }

  private getRankCategories(): ShuYoRateRankingCategory[] {
    const list: ShuYoRateRankingCategory[] = [];
    let hasMajor = false;
    let hasMajorElective = false;
    const base = this.store.rateHome.rankings;
    for (let i = 0; i < base.length; i++) {
      const c = base[i];
      if (c.key === CourseReviewService.majorCategoryKey) {
        hasMajor = true;
      } else if (c.key === CourseReviewService.majorElectiveCategoryKey) {
        hasMajorElective = true;
      }
      list.push(c);
    }
    if (!hasMajor) {
      list.push({
        key: CourseReviewService.majorCategoryKey,
        title: '专业课',
        total: 0,
        items: []
      });
    }
    if (!hasMajorElective) {
      list.push({
        key: CourseReviewService.majorElectiveCategoryKey,
        title: '专选课',
        total: 0,
        items: []
      });
    }
    return list;
  }

  private getSelectedRankCategory(): ShuYoRateRankingCategory | undefined {
    const cats = this.getRankCategories();
    if (cats.length === 0) {
      return undefined;
    }
    const idx = this.selectedRankIndex >= 0 && this.selectedRankIndex < cats.length
      ? this.selectedRankIndex
      : 0;
    return cats[idx];
  }

  private isCollegeCategoryKey(key: string): boolean {
    return key === CourseReviewService.majorCategoryKey ||
      key === CourseReviewService.majorElectiveCategoryKey;
  }

  private isCollegeCategorySelected(): boolean {
    if (this.selectedTab !== 1) {
      return false;
    }
    const cat = this.getSelectedRankCategory();
    return cat !== undefined && this.isCollegeCategoryKey(cat.key);
  }

  private onSelectTab(idx: number): void {
    this.selectedTab = idx;
    if (idx === 1) {
      this.onSelectRankCategory(this.selectedRankIndex);
    }
  }

  private onSelectRankCategory(idx: number): void {
    const cats = this.getRankCategories();
    const safeIdx = idx >= 0 && idx < cats.length ? idx : 0;
    this.selectedRankIndex = safeIdx;
    if (cats.length === 0) {
      return;
    }
    const cat = cats[safeIdx];
    if (this.isCollegeCategoryKey(cat.key)) {
      const col = this.ensureSelectedCollegeInitialized();
      if (col.length > 0) {
        this.loadCollegeCourses(col, false);
      }
      return;
    }

    if (this.store.isDemoMode) {
      this.activeRankingKey = cat.key;
      this.activeRankingItems = cat.items;
      this.activeRankingTotal = cat.items.length;
      this.activeRankingPage = 1;
      return;
    }

    const cached = CourseReviewService.getCachedRankingPage(cat.key);
    if (cached !== undefined) {
      this.activeRankingKey = cached.key;
      this.activeRankingItems = cached.items;
      this.activeRankingTotal = cached.total;
      this.activeRankingPage = cached.page;
      return;
    }

    this.activeRankingKey = cat.key;
    this.activeRankingItems = cat.items;
    this.activeRankingTotal = cat.total;
    this.activeRankingPage = 1;
    this.loadRankingPage(cat.key, 1, false);
  }

  private async loadRankingPage(categoryKey: string, page: number, forceRefresh: boolean): Promise<void> {
    if (this.store.isDemoMode || categoryKey.length === 0) {
      return;
    }
    if (page > 1 && this.isLoadingRanking) {
      return;
    }
    if (page === 1 && !forceRefresh) {
      const cached = CourseReviewService.getCachedRankingPage(categoryKey);
      if (cached !== undefined) {
        this.activeRankingKey = cached.key;
        this.activeRankingItems = cached.items;
        this.activeRankingTotal = cached.total;
        this.activeRankingPage = cached.page;
        return;
      }
    }
    const gen = this.rankingGuard.begin();
    this.isLoadingRanking = true;
    try {
      const result = await CourseReviewService.fetchLiveRankingPage(categoryKey, '', page);
      if (!this.rankingGuard.isCurrent(gen)) {
        return;
      }
      if (page === 1) {
        this.activeRankingKey = result.key;
        this.activeRankingItems = result.items;
        this.activeRankingTotal = result.total;
        this.activeRankingPage = result.page;
      } else {
        const merged: ShuYoRateUnitItem[] = [...this.activeRankingItems];
        const seen = new Set<string>();
        for (let i = 0; i < merged.length; i++) {
          seen.add(merged[i].id);
        }
        for (let i = 0; i < result.items.length; i++) {
          const item = result.items[i];
          if (!seen.has(item.id)) {
            seen.add(item.id);
            merged.push(item);
          }
        }
        this.activeRankingKey = result.key;
        this.activeRankingItems = merged;
        this.activeRankingTotal = result.total;
        this.activeRankingPage = result.page;
      }
    } catch (err) {
      if (!this.rankingGuard.isCurrent(gen)) {
        return;
      }
      const e = err as Error;
      if (page > 1) {
        this.getUIContext().getPromptAction().showToast({
          message: e.message.length > 0 ? e.message : '加载更多失败，请稍后重试'
        });
      }
    } finally {
      if (this.rankingGuard.isCurrent(gen)) {
        this.isLoadingRanking = false;
      }
    }
  }

  private loadMoreRanking(): void {
    const cat = this.getSelectedRankCategory();
    if (cat === undefined || this.isCollegeCategoryKey(cat.key) || this.store.isDemoMode) {
      return;
    }
    if (this.isLoadingRanking || this.activeRankingItems.length >= this.activeRankingTotal) {
      return;
    }
    this.loadRankingPage(cat.key, this.activeRankingPage + 1, false);
  }

  private selectCollege(collegeName: string): void {
    const target = collegeName.trim();
    if (target.length === 0) {
      return;
    }
    this.selectedCollege = target;
    CourseReviewService.setSavedCollege(target);
    this.showCollegeSheet = false;
    this.collegeSearchKeyword = '';
    this.loadCollegeCourses(target, false);
  }

  private async loadCollegeCourses(collegeName: string, forceRefresh: boolean): Promise<void> {
    const target = collegeName.trim();
    if (target.length === 0) {
      return;
    }
    if (this.store.isDemoMode) {
      this.activeCollegeCourses = CourseReviewService.getDemoCollegeCourses(target);
      this.collegeError = '';
      this.isLoadingCollege = false;
      return;
    }
    const gen = this.collegeGuard.begin();
    this.isLoadingCollege = true;
    this.collegeError = '';
    try {
      const courses = await CourseReviewService.fetchLiveCollegeCourses(target, forceRefresh);
      if (!this.collegeGuard.isCurrent(gen)) {
        return;
      }
      this.activeCollegeCourses = courses;
    } catch (err) {
      if (!this.collegeGuard.isCurrent(gen)) {
        return;
      }
      const e = err as Error;
      this.collegeError = e.message.length > 0 ? e.message : '学院课程加载失败，请稍后重试';
      this.activeCollegeCourses = [];
    } finally {
      if (this.collegeGuard.isCurrent(gen)) {
        this.isLoadingCollege = false;
      }
    }
  }

  private onSelectSortMode(mode: ShuYoRateSortMode): void {
    if (mode === ShuYoRateSortMode.DEFAULT) {
      this.sortMode = ShuYoRateSortMode.DEFAULT;
      this.sortAscending = false;
      return;
    }
    if (this.sortMode === mode) {
      this.sortAscending = !this.sortAscending;
    } else {
      this.sortMode = mode;
      this.sortAscending = false;
    }
  }

  private getSortChipLabel(mode: ShuYoRateSortMode): string {
    if (mode === ShuYoRateSortMode.DEFAULT) {
      return '默认排序';
    }
    const isSelected = this.sortMode === mode;
    if (mode === ShuYoRateSortMode.SCORE) {
      return isSelected ? (this.sortAscending ? '评分 ↑' : '评分 ↓') : '按评分';
    }
    return isSelected ? (this.sortAscending ? '评价数 ↑' : '评价数 ↓') : '按评价数';
  }

  private getSortChipBg(mode: ShuYoRateSortMode): string {
    return this.sortMode === mode ? this.store.colors.selectedFill : this.store.colors.chipFill;
  }

  private getSortChipText(mode: ShuYoRateSortMode): string {
    return this.sortMode === mode ? this.store.colors.onSelectedFill : this.store.colors.textSecondary;
  }

  private getQuickColleges(): string[] {
    const all = this.store.rateHome.colleges;
    const out: string[] = [];
    const seen = new Set<string>();
    const stuCollege = this.store.progressSummary.ranking.collegeName.trim();
    if (this.selectedCollege.length > 0 && all.includes(this.selectedCollege)) {
      seen.add(this.selectedCollege);
      out.push(this.selectedCollege);
    }
    if (stuCollege.length > 0) {
      const matched = CourseReviewService.resolveDefaultCollege(all, '', stuCollege);
      if (matched.length > 0 && !seen.has(matched)) {
        seen.add(matched);
        out.push(matched);
      }
    }
    for (let i = 0; i < all.length && out.length < 8; i++) {
      if (!seen.has(all[i])) {
        seen.add(all[i]);
        out.push(all[i]);
      }
    }
    return out;
  }

  private getFilteredSheetColleges(): string[] {
    const all = this.store.rateHome.colleges;
    const kw = this.collegeSearchKeyword.trim().toLowerCase();
    if (kw.length === 0) {
      return all;
    }
    const out: string[] = [];
    for (let i = 0; i < all.length; i++) {
      if (all[i].toLowerCase().includes(kw)) {
        out.push(all[i]);
      }
    }
    return out;
  }

  private isStudentCollege(collegeName: string): boolean {
    const stu = this.store.progressSummary.ranking.collegeName.trim();
    if (stu.length === 0) {
      return false;
    }
    const stuBase = stu.endsWith('学院') && stu.length > 2 ? stu.substring(0, stu.length - 2) : stu;
    return collegeName === stu || collegeName.includes(stu) ||
      (stuBase.length >= 2 && collegeName.includes(stuBase));
  }

  @Computed
  get displayedUnits(): ShuYoRateUnitItem[] {
    const _rev = this.store.rateRevision;
    const _sortMode = this.sortMode;
    const _sortAsc = this.sortAscending;
    const _onlyReviewed = this.onlyReviewed;
    const _tab = this.selectedTab;
    const _rankIdx = this.selectedRankIndex;
    const _colCourses = this.activeCollegeCourses;
    const _activeRankKey = this.activeRankingKey;
    const _activeRankItems = this.activeRankingItems;
    const kw = this.searchKeyword.trim().toLowerCase();

    let source: ShuYoRateUnitItem[] = [];
    const usingLiveSearch = !this.store.isDemoMode && this.hasSearched && kw.length > 0;
    if (usingLiveSearch) {
      source = this.searchResults;
    } else if (_tab === 1) {
      const cats = this.getRankCategories();
      if (cats.length > 0) {
        const idx = _rankIdx >= 0 && _rankIdx < cats.length ? _rankIdx : 0;
        const cat = cats[idx];
        if (cat.key === CourseReviewService.majorCategoryKey) {
          source = CourseReviewService.filterCollegeCoursesByCategory(
            _colCourses,
            ShuYoRateCourseCategory.MAJOR,
            _onlyReviewed
          );
        } else if (cat.key === CourseReviewService.majorElectiveCategoryKey) {
          source = CourseReviewService.filterCollegeCoursesByCategory(
            _colCourses,
            ShuYoRateCourseCategory.MAJOR_ELECTIVE,
            _onlyReviewed
          );
        } else if (_activeRankKey === cat.key && _activeRankItems.length > 0) {
          source = _activeRankItems;
        } else {
          source = cat.items;
        }
      } else {
        source = this.store.rateHome.rankingItems;
      }
    } else {
      source = this.store.rateHome.recent;
    }

    let filtered: ShuYoRateUnitItem[] = source;
    if (!usingLiveSearch && kw.length > 0) {
      filtered = [];
      for (let i = 0; i < source.length; i++) {
        const u = source[i];
        const hay = `${u.courseName} ${u.courseId} ${u.teacherName} ${u.college}`.toLowerCase();
        if (hay.includes(kw)) {
          filtered.push(u);
        }
      }
    }

    // Deduplicate by unit.id to guarantee unique Repeat keys
    const deduped: ShuYoRateUnitItem[] = [];
    const seen = new Set<string>();
    for (let i = 0; i < filtered.length; i++) {
      const u = filtered[i];
      if (!seen.has(u.id)) {
        seen.add(u.id);
        deduped.push(u);
      }
    }

    return CourseReviewService.sortUnits(deduped, _sortMode, _sortAsc);
  }

  private getDefaultWriteTarget(): ShuYoRateUnitItem | undefined {
    const list = this.displayedUnits;
    for (let i = 0; i < list.length; i++) {
      if (list[i].isCourseSummary !== true) {
        return list[i];
      }
    }
    const recent = this.store.rateHome.recent;
    for (let i = 0; i < recent.length; i++) {
      if (recent[i].isCourseSummary !== true) {
        return recent[i];
      }
    }
    return undefined;
  }

  private openDetail(unit: ShuYoRateUnitItem): void {
    const param: ShuYoRateDetailParam = { unitId: unit.id };
    this.navStack.pushDestination({ name: 'RateDetailPage', param: param });
  }

  private async handleUnitTap(unit: ShuYoRateUnitItem): Promise<void> {
    if (unit.isCourseSummary !== true) {
      this.openDetail(unit);
      return;
    }

    if (this.store.isDemoMode) {
      const units = CourseReviewService.getDemoUnitsByCourseId(unit.courseId);
      if (units.length === 0) {
        this.getUIContext().getPromptAction().showToast({ message: '暂未找到该课程的授课教师评价记录' });
        return;
      }
      if (units.length === 1) {
        this.openDetail(units[0]);
        return;
      }
      this.teacherSheetCourseName = unit.courseName;
      this.teacherSheetCourseMeta = this.formatCourseMeta(unit.courseId, unit.college, unit.credits);
      const catLabel = CourseReviewService.courseCategoryLabel(unit.courseId);
      this.teacherSheetNatures = catLabel.length > 0 ? [catLabel] : [];
      this.teacherSheetUnits = CourseReviewService.sortUnits(
        units,
        this.sortMode === ShuYoRateSortMode.DEFAULT ? ShuYoRateSortMode.SCORE : this.sortMode,
        this.sortAscending
      );
      this.showTeacherSheet = true;
      return;
    }

    const gen = this.courseDetailGuard.begin();
    this.isLoadingCourseDetail = true;
    try {
      const detail = await CourseReviewService.fetchLiveCourseDetail(unit.courseId);
      if (!this.courseDetailGuard.isCurrent(gen)) {
        return;
      }
      if (detail.units.length === 0) {
        this.getUIContext().getPromptAction().showToast({ message: '暂未找到该课程的授课教师评价记录' });
        return;
      }
      if (detail.units.length === 1) {
        this.openDetail(detail.units[0]);
        return;
      }
      this.teacherSheetCourseName = detail.courseName;
      this.teacherSheetCourseMeta = this.formatCourseMeta(detail.courseId, detail.college, detail.credits);
      this.teacherSheetNatures = detail.natures;
      this.teacherSheetUnits = CourseReviewService.sortUnits(
        detail.units,
        this.sortMode === ShuYoRateSortMode.DEFAULT ? ShuYoRateSortMode.SCORE : this.sortMode,
        this.sortAscending
      );
      this.showTeacherSheet = true;
    } catch (err) {
      if (!this.courseDetailGuard.isCurrent(gen)) {
        return;
      }
      const e = err as Error;
      this.getUIContext().getPromptAction().showToast({
        message: e.message.length > 0 ? e.message : '加载授课教师失败，请稍后重试'
      });
    } finally {
      if (this.courseDetailGuard.isCurrent(gen)) {
        this.isLoadingCourseDetail = false;
      }
    }
  }

  private formatCourseMeta(courseId: string, college: string, credits: string): string {
    const parts: string[] = [];
    if (courseId.length > 0) {
      parts.push(courseId);
    }
    if (college.length > 0) {
      parts.push(college);
    }
    if (credits.length > 0) {
      parts.push(`${credits} 学分`);
    }
    return parts.join(' · ');
  }

  private openPublish(unit: ShuYoRateUnitItem): void {
    const param: ShuYoRatePublishParam = {
      unitId: unit.id,
      courseName: unit.courseName,
      teacherName: unit.teacherName
    };
    this.navStack.pushDestination({ name: 'RatePublishPage', param: param });
  }

  private getSegmentBg(idx: number): string {
    return this.selectedTab === idx ? this.store.colors.selectedFill : this.store.colors.chipFill;
  }

  private getSegmentTextColor(idx: number): string {
    return this.selectedTab === idx ? this.store.colors.onSelectedFill : this.store.colors.textSecondary;
  }

  private getRankChipBg(idx: number): string {
    return this.selectedRankIndex === idx ? this.store.colors.selectedFill : this.store.colors.chipFill;
  }

  private getRankChipText(idx: number): string {
    return this.selectedRankIndex === idx ? this.store.colors.onSelectedFill : this.store.colors.textSecondary;
  }

  private formatUnitScore(unit: ShuYoRateUnitItem): string {
    if (unit.reviewCount <= 0 || unit.average <= 0) {
      return '暂无';
    }
    return unit.average.toFixed(1);
  }

  private scoreLineColor(unit: ShuYoRateUnitItem): ShuYoShanghaiMetroLineColor {
    return ShuYoSignageHelpers.shanghaiMetroColorForScore(unit.average, unit.reviewCount);
  }

  private getCardBadges(unit: ShuYoRateUnitItem): string[] {
    if (unit.tags.length > 0) {
      return unit.tags;
    }
    const badges: string[] = [];
    const catLabel = CourseReviewService.courseCategoryLabel(unit.courseId);
    if (catLabel.length > 0) {
      badges.push(catLabel);
    }
    if (unit.credits.length > 0) {
      badges.push(`${unit.credits} 学分`);
    }
    return badges;
  }

  private shouldShowLoadMoreFooter(): boolean {
    if (this.hasSearched || this.selectedTab !== 1 || this.isCollegeCategorySelected() || this.store.isDemoMode) {
      return false;
    }
    const cat = this.getSelectedRankCategory();
    return cat !== undefined &&
      this.activeRankingKey === cat.key &&
      this.activeRankingItems.length < this.activeRankingTotal;
  }

  @Builder
  private collegePickerSheetBuilder() {
    Column({ space: 12 }) {
      Text('选择学院')
        .fontSize(17)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.store.colors.textPrimary)
        .width('100%')

      Row({ space: 8 }) {
        SymbolGlyph($r('sys.symbol.magnifyingglass'))
          .fontSize(16)
          .minFontScale(1)
          .constraintSize({ minWidth: 16, minHeight: 16 })
          .flexShrink(0)
          .fontColor([this.store.colors.textMuted])
        TextInput({ placeholder: '搜索学院名称', text: this.collegeSearchKeyword })
          .layoutWeight(1)
          .height(36)
          .backgroundColor(Color.Transparent)
          .fontColor(this.store.colors.textPrimary)
          .placeholderColor(this.store.colors.textMuted)
          .fontSize(14)
          .onChange((val: string) => {
            this.collegeSearchKeyword = val;
          })
        if (this.collegeSearchKeyword.length > 0) {
          Row() {
            SymbolGlyph($r('sys.symbol.xmark'))
              .fontSize(16)
              .minFontScale(1)
              .constraintSize({ minWidth: 16, minHeight: 16 })
              .flexShrink(0)
              .fontColor([this.store.colors.textMuted])
          }
          .padding(6)
          .onClick(() => {
            this.collegeSearchKeyword = '';
          })
        }
      }
      .width('100%')
      .height(40)
      .padding({ left: 12, right: 12 })
      .borderRadius(12)
      .backgroundColor(this.store.colors.surfaceAlt)

      List({ space: 8 }) {
        ForEach(this.getFilteredSheetColleges(), (collegeName: string) => {
          ListItem() {
            Row({ space: 8 }) {
              Text(collegeName)
                .fontSize(14)
                .fontWeight(this.selectedCollege === collegeName ? FontWeight.Bold : FontWeight.Normal)
                .fontColor(this.selectedCollege === collegeName ? this.store.colors.accent : this.store.colors.textPrimary)
                .layoutWeight(1)
              if (this.isStudentCollege(collegeName)) {
                Text('本学院')
                  .fontSize(11)
                  .fontColor(this.store.colors.accent)
                  .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                  .borderRadius(6)
                  .backgroundColor(this.store.colors.accentSoft)
              }
              if (this.selectedCollege === collegeName) {
                SymbolGlyph($r('sys.symbol.checkmark'))
                  .fontSize(16)
                  .minFontScale(1)
                  .constraintSize({ minWidth: 16, minHeight: 16 })
                  .flexShrink(0)
                  .fontColor([this.store.colors.accent])
              }
            }
            .width('100%')
            .padding({ left: 14, right: 14, top: 12, bottom: 12 })
            .borderRadius(12)
            .backgroundColor(this.selectedCollege === collegeName
              ? this.store.colors.accentSoft
              : this.store.colors.surface)
            .border({ width: 0.8, color: this.store.colors.border })
            .onClick(() => {
              this.selectCollege(collegeName);
            })
          }
        }, (collegeName: string): string => `sheet-col-${collegeName}`)
      }
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .padding({ left: 16, right: 16, top: 12, bottom: 20 })
    .backgroundColor(this.store.colors.background)
  }

  @Builder
  private teacherPickerSheetBuilder() {
    Column({ space: 12 }) {
      Column({ space: 4 }) {
        Text(this.teacherSheetCourseName)
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.store.colors.textPrimary)
          .width('100%')
        if (this.teacherSheetCourseMeta.length > 0) {
          Text(this.teacherSheetCourseMeta)
            .fontSize(12)
            .fontColor(this.store.colors.textTertiary)
            .width('100%')
        }
        if (this.teacherSheetNatures.length > 0) {
          Row({ space: 6 }) {
            ForEach(this.teacherSheetNatures, (nature: string, nIdx: number) => {
              Text(nature)
                .fontSize(11)
                .fontColor(this.store.colors.accent)
                .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                .borderRadius(6)
                .backgroundColor(this.store.colors.accentSoft)
            }, (nature: string, nIdx: number): string => `nat-${nature}-${nIdx}`)
          }
          .margin({ top: 4 })
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)

      Text('选择授课教师查看评价详情')
        .fontSize(12)
        .fontColor(this.store.colors.textMuted)
        .width('100%')

      List({ space: 8 }) {
        ForEach(this.teacherSheetUnits, (tu: ShuYoRateUnitItem) => {
          ListItem() {
            Row({ space: 10 }) {
              Column({ space: 3 }) {
                Text(tu.teacherName)
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.store.colors.textPrimary)
                Text(tu.lastReviewedText)
                  .fontSize(11)
                  .fontColor(this.store.colors.textMuted)
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)

              Column({ space: 2 }) {
                Row({ space: 4 }) {
                  SymbolGlyph($r('sys.symbol.star_fill'))
                    .fontSize(16)
                    .minFontScale(1)
                    .constraintSize({ minWidth: 16, minHeight: 16 })
                    .flexShrink(0)
                    .fontColor([tu.reviewCount > 0 && tu.average > 0
                      ? this.store.colors.warning
                      : this.store.colors.textMuted])
                  Text(this.formatUnitScore(tu))
                    .fontSize(16)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(this.store.colors.textPrimary)
                }
                Text(`${tu.reviewCount} 条评价`)
                  .fontSize(11)
                  .fontColor(this.store.colors.textMuted)
              }
              .alignItems(HorizontalAlign.End)
            }
            .width('100%')
            .padding(14)
            .borderRadius(14)
            .backgroundColor(this.store.colors.surface)
            .border({ width: 0.8, color: this.store.colors.border })
            .clickEffect(ShuYoMotion.lightClick)
            .onClick(() => {
              this.showTeacherSheet = false;
              this.openDetail(tu);
            })
          }
        }, (tu: ShuYoRateUnitItem): string => `sheet-t-${tu.id}-${tu.reviewCount}`)
      }
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .padding({ left: 16, right: 16, top: 12, bottom: 20 })
    .backgroundColor(this.store.colors.background)
  }

  build() {
    Column({ space: 10 }) {
      // 莫斯科线路 2 风格顶栏
      Row({ space: 8 }) {
        Column() {
          ShuYoTransitHeaderStrip({
            lineCode: 'L2',
            lineColor: '#D97706',
            titleText: '课程评价',
            codeSubtitle: 'COURSE REVIEWS · RANKINGS'
          })
        }
        .layoutWeight(1)

        if (this.isLoadingCourseDetail) {
          LoadingProgress().width(22).height(22).color(this.store.colors.accent)
        }

        Button({ type: ButtonType.Normal }) {
          SymbolGlyph($r('sys.symbol.arrow_clockwise'))
            .fontSize(16)
            .minFontScale(1)
            .constraintSize({ minWidth: 16, minHeight: 16 })
            .fontColor([this.store.colors.textPrimary])
        }
        .width(34)
        .height(34)
        .borderRadius(8)
        .backgroundColor(this.store.colors.surface)
        .border({ width: 0.8, color: this.store.colors.gridLine })
        .clickEffect(ShuYoMotion.snappyClick)
        .onClick(() => {
          this.handleRefresh();
        })

        if (this.getDefaultWriteTarget() !== undefined) {
          Button('写评课')
            .height(34)
            .fontSize(12.5)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.store.colors.signageBoxText)
            .backgroundColor(this.store.colors.signageBoxBg)
            .borderRadius(8)
            .padding({ left: 12, right: 12 })
            .clickEffect(ShuYoMotion.snappyClick)
            .onClick(() => {
              const target = this.getDefaultWriteTarget();
              if (target !== undefined) {
                this.openPublish(target);
              }
            })
        }
      }
      .width('100%')
      .padding({ left: this.win.pagePaddingH, right: this.win.pagePaddingH, top: 14 })
      .alignItems(VerticalAlign.Center)

      // Search input
      Row() {
        Row({ space: 8 }) {
          SymbolGlyph($r('sys.symbol.magnifyingglass'))
            .fontSize(18)
            .minFontScale(1)
            .constraintSize({ minWidth: 18, minHeight: 18 })
            .flexShrink(0)
            .fontColor([this.store.colors.textMuted])
          TextInput({ placeholder: '搜索课程名、课程号或教师姓名', text: this.searchKeyword })
            .layoutWeight(1)
            .height(38)
            .backgroundColor(Color.Transparent)
            .fontColor(this.store.colors.textPrimary)
            .placeholderColor(this.store.colors.textMuted)
            .fontSize(14)
            .onChange((val: string) => {
              this.searchKeyword = val;
              if (val.trim().length === 0 && this.hasSearched) {
                this.hasSearched = false;
                this.searchResults = [];
                this.searchError = '';
              }
            })
            .onSubmit(() => {
              this.runRemoteSearch();
            })
          if (this.searchKeyword.length > 0) {
            Row() {
              SymbolGlyph($r('sys.symbol.xmark'))
                .fontSize(16)
                .minFontScale(1)
                .constraintSize({ minWidth: 16, minHeight: 16 })
                .flexShrink(0)
                .fontColor([this.store.colors.textMuted])
            }
            .padding(6)
            .onClick(() => {
              this.clearSearch();
            })
          }
          if (!this.store.isDemoMode && this.searchKeyword.trim().length > 0) {
            Button('搜索')
              .height(28)
              .fontSize(12)
              .fontColor(this.store.colors.onAccent)
              .backgroundColor(this.store.colors.accent)
              .borderRadius(14)
              .padding({ left: 12, right: 12 })
              .onClick(() => {
                this.runRemoteSearch();
              })
          }
        }
        .width('100%')
        .height(44)
        .padding({ left: 14, right: 10 })
        .borderRadius(14)
        .backgroundColor(ShuYoGlass.cardSurfaceBg(this.store.colors))
        .border({ width: 0.8, color: ShuYoGlass.cardGlassBorder(this.store.colors) })
        .shadow(ShadowStyle.OUTER_DEFAULT_XS)
      }
      .width('100%')
      .padding({ left: this.win.pagePaddingH, right: this.win.pagePaddingH })

      // Mode switch chips
      if (!this.hasSearched) {
        Row({ space: 10 }) {
          Button('近期热评')
            .height(32)
            .fontSize(13)
            .fontColor(this.getSegmentTextColor(0))
            .backgroundColor(this.getSegmentBg(0))
            .borderRadius(16)
            .padding({ left: 14, right: 14 })
            .clickEffect(ShuYoMotion.lightClick)
            .onClick(() => {
              this.onSelectTab(0);
              this.playRateEntranceMotion();
            })
          Button('排行榜单')
            .height(32)
            .fontSize(13)
            .fontColor(this.getSegmentTextColor(1))
            .backgroundColor(this.getSegmentBg(1))
            .borderRadius(16)
            .padding({ left: 14, right: 14 })
            .clickEffect(ShuYoMotion.lightClick)
            .onClick(() => {
              this.onSelectTab(1);
              this.playRateEntranceMotion();
            })
        }
        .width('100%')
        .padding({ left: this.win.pagePaddingH, right: this.win.pagePaddingH })

        if (this.selectedTab === 1 && this.getRankCategories().length > 1) {
          Scroll() {
            Row({ space: 8 }) {
              ForEach(this.getRankCategories(), (cat: ShuYoRateRankingCategory, idx: number) => {
                Button(cat.title)
                  .height(28)
                  .fontSize(12)
                  .fontColor(this.getRankChipText(idx))
                  .backgroundColor(this.getRankChipBg(idx))
                  .borderRadius(14)
                  .padding({ left: 12, right: 12 })
                  .clickEffect(ShuYoMotion.lightClick)
                  .onClick(() => {
                    this.onSelectRankCategory(idx);
                    this.playRateEntranceMotion();
                  })
              }, (cat: ShuYoRateRankingCategory, idx: number): string => `rcat-${cat.key}-${idx}`)
            }
            .padding({ left: this.win.pagePaddingH, right: this.win.pagePaddingH })
          }
          .scrollable(ScrollDirection.Horizontal)
          .scrollBar(BarState.Off)
          .width('100%')
          .height(32)
        }

        // College picker row for 专业课 / 专选课 (hosts collegePickerSheet bindSheet)
        if (this.isCollegeCategorySelected() && this.store.rateHome.colleges.length > 0) {
          Row({ space: 8 }) {
            Button() {
              Row({ space: 4 }) {
                Text(this.selectedCollege.length > 0 ? this.selectedCollege : '选择学院')
                  .fontSize(12)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.store.colors.accent)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .constraintSize({ maxWidth: 140 })
                SymbolGlyph($r('sys.symbol.chevron_down'))
                  .fontSize(14)
                  .minFontScale(1)
                  .constraintSize({ minWidth: 14, minHeight: 14 })
                  .flexShrink(0)
                  .fontColor([this.store.colors.accent])
              }
            }
            .height(28)
            .backgroundColor(this.store.colors.accentSoft)
            .borderRadius(14)
            .padding({ left: 10, right: 10 })
            .clickEffect(ShuYoMotion.lightClick)
            .onClick(() => {
              this.collegeSearchKeyword = '';
              this.showCollegeSheet = true;
            })

            Scroll() {
              Row({ space: 6 }) {
                ForEach(this.getQuickColleges(), (colName: string) => {
                  Button(colName)
                    .height(26)
                    .fontSize(11)
                    .fontColor(this.selectedCollege === colName
                      ? this.store.colors.onSelectedFill
                      : this.store.colors.textSecondary)
                    .backgroundColor(this.selectedCollege === colName
                      ? this.store.colors.selectedFill
                      : this.store.colors.chipFill)
                    .borderRadius(13)
                    .padding({ left: 10, right: 10 })
                    .clickEffect(ShuYoMotion.lightClick)
                    .onClick(() => {
                      this.selectCollege(colName);
                    })
                }, (colName: string): string => `qcol-${colName}`)
              }
            }
            .scrollable(ScrollDirection.Horizontal)
            .scrollBar(BarState.Off)
            .layoutWeight(1)
            .height(28)
          }
          .width('100%')
          .padding({ left: this.win.pagePaddingH, right: this.win.pagePaddingH })
          .bindSheet($$this.showCollegeSheet, this.collegePickerSheetBuilder(), {
            height: SheetSize.MEDIUM,
            preferType: this.win.preferredSheetType,
            dragBar: true,
            showClose: true
          })
        }
      }

      // Sort & reviewed filter bar
      if (!(this.store.isSyncingRate && this.displayedUnits.length === 0)) {
        Scroll() {
          Row({ space: 8 }) {
            Button(this.getSortChipLabel(ShuYoRateSortMode.DEFAULT))
              .height(28)
              .fontSize(12)
              .fontColor(this.getSortChipText(ShuYoRateSortMode.DEFAULT))
              .backgroundColor(this.getSortChipBg(ShuYoRateSortMode.DEFAULT))
              .borderRadius(14)
              .padding({ left: 12, right: 12 })
              .clickEffect(ShuYoMotion.lightClick)
              .onClick(() => {
                this.onSelectSortMode(ShuYoRateSortMode.DEFAULT);
              })
            Button(this.getSortChipLabel(ShuYoRateSortMode.SCORE))
              .height(28)
              .fontSize(12)
              .fontColor(this.getSortChipText(ShuYoRateSortMode.SCORE))
              .backgroundColor(this.getSortChipBg(ShuYoRateSortMode.SCORE))
              .borderRadius(14)
              .padding({ left: 12, right: 12 })
              .clickEffect(ShuYoMotion.lightClick)
              .onClick(() => {
                this.onSelectSortMode(ShuYoRateSortMode.SCORE);
              })
            Button(this.getSortChipLabel(ShuYoRateSortMode.REVIEW_COUNT))
              .height(28)
              .fontSize(12)
              .fontColor(this.getSortChipText(ShuYoRateSortMode.REVIEW_COUNT))
              .backgroundColor(this.getSortChipBg(ShuYoRateSortMode.REVIEW_COUNT))
              .borderRadius(14)
              .padding({ left: 12, right: 12 })
              .clickEffect(ShuYoMotion.lightClick)
              .onClick(() => {
                this.onSelectSortMode(ShuYoRateSortMode.REVIEW_COUNT);
              })
            if (!this.hasSearched && this.isCollegeCategorySelected()) {
              Button(this.onlyReviewed ? '仅看有评 ✓' : '仅看有评')
                .height(28)
                .fontSize(12)
                .fontColor(this.onlyReviewed
                  ? this.store.colors.onSelectedFill
                  : this.store.colors.textSecondary)
                .backgroundColor(this.onlyReviewed
                  ? this.store.colors.selectedFill
                  : this.store.colors.chipFill)
                .borderRadius(14)
                .padding({ left: 12, right: 12 })
                .clickEffect(ShuYoMotion.lightClick)
                .onClick(() => {
                  this.onlyReviewed = !this.onlyReviewed;
                })
            }
          }
          .padding({ left: this.win.pagePaddingH, right: this.win.pagePaddingH })
        }
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .width('100%')
        .height(30)
      }

      if ((this.store.isSyncingRate && this.displayedUnits.length === 0) ||
        this.isSearching ||
        (this.isCollegeCategorySelected() && this.isLoadingCollege && this.displayedUnits.length === 0)) {
        Column({ space: 10 }) {
          LoadingProgress().width(34).height(34).color(this.store.colors.accent)
          Text(this.isSearching
            ? '正在检索全校课程评价...'
            : (this.isCollegeCategorySelected() ? `正在加载 ${this.selectedCollege} 课程...` : '正在加载真实课程评价...'))
            .fontSize(13)
            .fontColor(this.store.colors.textTertiary)
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else if (!this.store.isDemoMode &&
        (this.searchError.length > 0 ||
          (this.isCollegeCategorySelected() && this.collegeError.length > 0 && this.displayedUnits.length === 0) ||
          (this.store.rateError.length > 0 && this.displayedUnits.length === 0))) {
        ShuYoEmptyState({
          emptyTitle: this.hasSearched
            ? '课程搜索失败'
            : (this.isCollegeCategorySelected() ? '学院课程加载失败' : '课程评价加载失败'),
          emptyHint: this.hasSearched
            ? this.searchError
            : (this.isCollegeCategorySelected() ? this.collegeError : this.store.rateError),
          actionText: '重试',
          onActionTap: () => {
            if (this.hasSearched) {
              this.runRemoteSearch();
            } else if (this.isCollegeCategorySelected()) {
              this.loadCollegeCourses(this.selectedCollege, true);
            } else {
              this.handleRefresh();
            }
          }
        })
      } else if (this.displayedUnits.length === 0) {
        ShuYoEmptyState({
          emptyTitle: '未找到匹配的课程评价',
          emptyHint: this.isCollegeCategorySelected()
            ? (this.onlyReviewed ? '当前学院该分类下暂无已评价课程，可关闭“仅看有评”查看全部' : '可以尝试切换其他学院或更换搜索关键词')
            : (this.store.isDemoMode
              ? '可以尝试更换课程名称或教师姓名关键词'
              : '可输入完整关键词点击“搜索”检索全校课程库'),
          actionText: this.onlyReviewed && this.isCollegeCategorySelected()
            ? '显示全部课程'
            : (this.hasSearched ? '返回全部列表' : '刷新数据'),
          onActionTap: () => {
            if (this.onlyReviewed && this.isCollegeCategorySelected()) {
              this.onlyReviewed = false;
            } else if (this.hasSearched) {
              this.clearSearch();
            } else {
              this.handleRefresh();
            }
          }
        })
      } else {
        List({ space: 10 }) {
          Repeat<ShuYoRateUnitItem>(this.displayedUnits)
            .each((ri: RepeatItem<ShuYoRateUnitItem>) => {
              ListItem() {
                Column({ space: 8 }) {
                  Row({ space: 10 }) {
                    Column({ space: 4 }) {
                      Text(ri.item.courseName)
                        .fontSize(16)
                        .fontWeight(FontWeight.Bold)
                        .fontColor(this.store.colors.textPrimary)
                      Text(`${ri.item.teacherName} · ${ri.item.courseId}${ri.item.college.length > 0 ? ' · ' + ri.item.college : ''}`)
                        .fontSize(12)
                        .fontColor(this.store.colors.textTertiary)
                    }
                    .alignItems(HorizontalAlign.Start)
                    .layoutWeight(1)

                    Column({ space: 3 }) {
                      ShuYoRoomBoxBadge({
                        text: this.formatUnitScore(ri.item),
                        sizeMode: 'hero',
                        customBgColor: this.scoreLineColor(ri.item).lineNumber > 0
                          ? this.scoreLineColor(ri.item).bgColor
                          : this.store.colors.surfaceAlt,
                        customTextColor: this.scoreLineColor(ri.item).lineNumber > 0
                          ? this.scoreLineColor(ri.item).textColor
                          : this.store.colors.textMuted
                      })
                      Text(`${ri.item.reviewCount} 条评价`)
                        .fontSize(10)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(this.store.colors.textMuted)
                        .fontFeature('"tnum" 1')
                    }
                    .alignItems(HorizontalAlign.End)
                    .flexShrink(0)
                  }
                  .width('100%')

                  Row({ space: 6 }) {
                    ForEach(this.getCardBadges(ri.item), (tag: string, tIdx: number) => {
                      Text(tag)
                        .fontSize(11)
                        .fontColor(this.store.colors.accent)
                        .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                        .borderRadius(6)
                        .backgroundColor(this.store.colors.accentSoft)
                    }, (tag: string, tIdx: number): string => `${ri.item.id}-tag-${tIdx}`)
                    Blank()
                    Text(ri.item.lastReviewedText)
                      .fontSize(11)
                      .fontColor(this.store.colors.textMuted)
                  }
                  .width('100%')
                }
                .width('100%')
                .padding(14)
                .borderRadius(10)
                .backgroundColor(this.store.colors.surface)
                .border({ width: 1, color: this.store.colors.gridLine })
                .clickEffect(ShuYoMotion.lightClick)
                .onClick(() => {
                  this.handleUnitTap(ri.item);
                })
              }
            })
            .key((unit: ShuYoRateUnitItem): string => `${unit.id}-${unit.reviewCount}`)
            .virtualScroll({ totalCount: this.displayedUnits.length })

          if (this.shouldShowLoadMoreFooter()) {
            ListItem() {
              Row() {
                if (this.isLoadingRanking) {
                  LoadingProgress().width(20).height(20).color(this.store.colors.accent)
                  Text('正在加载更多...')
                    .fontSize(13)
                    .fontColor(this.store.colors.textTertiary)
                    .margin({ left: 8 })
                } else {
                  Button(`加载更多（已显示 ${this.activeRankingItems.length} / ${this.activeRankingTotal}）`)
                    .height(36)
                    .fontSize(13)
                    .fontColor(this.store.colors.accent)
                    .backgroundColor(this.store.colors.accentSoft)
                    .borderRadius(18)
                    .padding({ left: 18, right: 18 })
                    .onClick(() => {
                      this.loadMoreRanking();
                    })
                }
              }
              .width('100%')
              .justifyContent(FlexAlign.Center)
              .padding({ top: 6, bottom: 8 })
            }
          }
        }
        .cachedCount(4)
        .lanes(this.win.isLargeScreen ? 3 : (this.win.isWideScreen ? 2 : 1), 12)
        .width('100%')
        .layoutWeight(1)
        .padding({
          left: this.win.pagePaddingH,
          right: this.win.pagePaddingH,
          bottom: this.win.useSideNav ? 24 : (this.win.isSmallSquareScreen ? 72 : 94)
        })
        .scrollBar(BarState.Off)
        .onScrollFrameBegin((offset: number) => {
          if (this.win.isSmallSquareScreen) {
            if (offset > 12) {
              this.win.setCompactChromeHidden(true);
            } else if (offset < -8) {
              this.win.setCompactChromeHidden(false);
            }
          }
          return { offsetRemain: offset };
        })
        .translate({ x: 0, y: this.listShiftY })
        .opacity(this.listOpacity)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Color.Transparent)
    .bindSheet($$this.showTeacherSheet, this.teacherPickerSheetBuilder(), {
      height: SheetSize.MEDIUM,
      preferType: this.win.preferredSheetType,
      dragBar: true,
      showClose: true
    })
  }
}
