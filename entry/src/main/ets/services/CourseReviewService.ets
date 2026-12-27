import { http } from '@kit.NetworkKit';
import { ShuYoConstants } from '../core/ShuYoConstants';
import {
  ShuYoCampusSystem,
  ShuYoRateCourseCategory,
  ShuYoRateCourseDetail,
  ShuYoRateCourseSummary,
  ShuYoRateHomeData,
  ShuYoRateOption,
  ShuYoRateOptionStat,
  ShuYoRateQuestion,
  ShuYoRateQuestionStat,
  ShuYoRateRankingCategory,
  ShuYoRateRankingPage,
  ShuYoRateReviewRecord,
  ShuYoRateSortMode,
  ShuYoRateUnitDetail,
  ShuYoRateUnitItem,
  ShuYoScheduleData
} from '../models/ShuYoModels';
import { AuthService } from './AuthService';
import { HttpClientService, ShuYoCookieJar, ShuYoHttpResult } from './HttpClientService';
import { JsonHelpers } from './JsonHelpers';
import { PreferencesService } from './PreferencesService';
import { SecureStorageService } from './SecureStorageService';

interface StoredRateStudentSession {
  studentId: string;
  token: string;
  expiresAtMs: number;
}

interface SchoolSessionProofPayload {
  source: string;
  cookie: string;
}

interface CreateSessionPayload {
  schoolSession: SchoolSessionProofPayload;
  expectedStudentId: string;
  deviceLabel: string;
  userInitiated: boolean;
}

interface SaveReviewPayload {
  overall: number;
  answers: Record<string, string[]>;
}

interface IndexedRateUnit {
  unit: ShuYoRateUnitItem;
  idx: number;
}

export class CourseReviewService {
  private static readonly studentTokenKey: string = 'shuyo_rate_student_token_v1';
  private static readonly selectedCollegeKey: string = 'shuyo_rate_selected_college_v1';
  static readonly majorCategoryKey: string = 'major';
  static readonly majorElectiveCategoryKey: string = 'major_elective';

  private static readonly defaultQuestions: ShuYoRateQuestion[] = [
    {
      key: 'overall',
      title: '总体评价',
      multiple: false,
      required: true,
      maxSelections: 1,
      options: [
        { key: '1', label: '不推荐' },
        { key: '2', label: '谨慎选择' },
        { key: '3', label: '中规中矩' },
        { key: '4', label: '值得一选' },
        { key: '5', label: '强烈推荐' }
      ]
    },
    {
      key: 'grading',
      title: '给分倾向',
      multiple: false,
      required: false,
      maxSelections: 1,
      options: [
        { key: 'strict', label: '要求严格' },
        { key: 'fair', label: '给分合理' },
        { key: 'generous', label: '给分宽松' }
      ]
    },
    {
      key: 'teaching',
      title: '课堂体验',
      multiple: true,
      required: false,
      maxSelections: 2,
      options: [
        { key: 'clear', label: '讲解清晰' },
        { key: 'interactive', label: '互动充分' },
        { key: 'practical', label: '注重实践' },
        { key: 'fast', label: '节奏较快' }
      ]
    }
  ];

  private static demoUnitsCache: ShuYoRateUnitItem[] = [];
  private static demoReviewsMap: Map<string, ShuYoRateReviewRecord[]> = new Map<string, ShuYoRateReviewRecord[]>();
  private static liveUnitsById: Map<string, ShuYoRateUnitItem> = new Map<string, ShuYoRateUnitItem>();
  private static liveQuestionsCache: ShuYoRateQuestion[] = [];
  private static collegeCoursesCache: Map<string, ShuYoRateCourseSummary[]> = new Map<string, ShuYoRateCourseSummary[]>();
  private static rankingPagesCache: Map<string, ShuYoRateRankingPage> = new Map<string, ShuYoRateRankingPage>();

  static clearRateBrowseCaches(): void {
    CourseReviewService.collegeCoursesCache.clear();
    CourseReviewService.rankingPagesCache.clear();
  }

  static classifyCourseId(courseId: string): ShuYoRateCourseCategory {
    const code = courseId.trim().toUpperCase();
    if (code.length === 0) {
      return ShuYoRateCourseCategory.OTHER;
    }
    if (code.startsWith('BBK') || code.startsWith('JBK')) {
      return ShuYoRateCourseCategory.MAJOR;
    }
    if (code.startsWith('XBK')) {
      return ShuYoRateCourseCategory.MAJOR_ELECTIVE;
    }
    if (code.startsWith('RBK') || code.startsWith('KBK') || code.startsWith('FBK') ||
      code.startsWith('ZBK') || code.startsWith('YBK')) {
      return ShuYoRateCourseCategory.GENERAL;
    }
    if (code.startsWith('GBK')) {
      return ShuYoRateCourseCategory.PUBLIC;
    }
    const firstChar = code.charAt(0);
    if (firstChar >= '0' && firstChar <= '9' && code.length >= 5) {
      const c4 = code.charAt(4);
      const c45 = code.length >= 6 ? code.substring(4, 6) : '';
      if (c4 === '5' || c4 === 'A') {
        return ShuYoRateCourseCategory.MAJOR;
      }
      if (c4 === '6' || c45 === 'SY' || c45 === 'EY') {
        return ShuYoRateCourseCategory.MAJOR_ELECTIVE;
      }
      if (c4 === '3' || c4 === '4') {
        return ShuYoRateCourseCategory.PUBLIC;
      }
      if (c4 === 'R' || c4 === 'L' || c4 === 'J' || c4 === 'K' ||
        c4 === 'Z' || c4 === 'Y' || c4 === 'F') {
        return ShuYoRateCourseCategory.GENERAL;
      }
    }
    return ShuYoRateCourseCategory.OTHER;
  }

  static categoryLabel(category: ShuYoRateCourseCategory): string {
    if (category === ShuYoRateCourseCategory.MAJOR) {
      return '专业课';
    }
    if (category === ShuYoRateCourseCategory.MAJOR_ELECTIVE) {
      return '专选课';
    }
    if (category === ShuYoRateCourseCategory.GENERAL) {
      return '通识课';
    }
    if (category === ShuYoRateCourseCategory.PUBLIC) {
      return '公共基础课';
    }
    return '';
  }

  static courseCategoryLabel(courseId: string): string {
    return CourseReviewService.categoryLabel(CourseReviewService.classifyCourseId(courseId));
  }

  static sortUnits(
    items: ShuYoRateUnitItem[],
    mode: ShuYoRateSortMode,
    ascending: boolean = false
  ): ShuYoRateUnitItem[] {
    if (mode === ShuYoRateSortMode.DEFAULT) {
      return [...items];
    }
    const wrapped: IndexedRateUnit[] = [];
    for (let i = 0; i < items.length; i++) {
      wrapped.push({ unit: items[i], idx: i });
    }
    wrapped.sort((a: IndexedRateUnit, b: IndexedRateUnit): number => {
      if (mode === ShuYoRateSortMode.SCORE) {
        const aHas = a.unit.reviewCount > 0 && a.unit.average > 0;
        const bHas = b.unit.reviewCount > 0 && b.unit.average > 0;
        if (aHas !== bHas) {
          return aHas ? -1 : 1;
        }
        if (aHas && bHas) {
          if (a.unit.average !== b.unit.average) {
            return ascending
              ? a.unit.average - b.unit.average
              : b.unit.average - a.unit.average;
          }
          if (b.unit.reviewCount !== a.unit.reviewCount) {
            return b.unit.reviewCount - a.unit.reviewCount;
          }
          return a.idx - b.idx;
        }
        if (b.unit.reviewCount !== a.unit.reviewCount) {
          return b.unit.reviewCount - a.unit.reviewCount;
        }
        return a.idx - b.idx;
      }

      // REVIEW_COUNT mode
      const aHas = a.unit.reviewCount > 0;
      const bHas = b.unit.reviewCount > 0;
      if (aHas !== bHas) {
        return aHas ? -1 : 1;
      }
      if (aHas && bHas) {
        if (a.unit.reviewCount !== b.unit.reviewCount) {
          return ascending
            ? a.unit.reviewCount - b.unit.reviewCount
            : b.unit.reviewCount - a.unit.reviewCount;
        }
        if (b.unit.average !== a.unit.average) {
          return b.unit.average - a.unit.average;
        }
      }
      return a.idx - b.idx;
    });

    const out: ShuYoRateUnitItem[] = [];
    for (let i = 0; i < wrapped.length; i++) {
      out.push(wrapped[i].unit);
    }
    return out;
  }

  static courseSummaryToUnitItem(summary: ShuYoRateCourseSummary): ShuYoRateUnitItem {
    const tags: string[] = [];
    const catLabel = CourseReviewService.courseCategoryLabel(summary.id);
    if (catLabel.length > 0) {
      tags.push(catLabel);
    }
    if (summary.credits.length > 0) {
      tags.push(`${summary.credits} 学分`);
    }
    return {
      id: `course:${summary.id}`,
      courseId: summary.id,
      courseName: summary.name,
      college: summary.college,
      credits: summary.credits,
      teacherId: '',
      teacherName: summary.teacherCount > 0 ? `${summary.teacherCount} 位授课教师` : '查看授课教师',
      reviewCount: summary.reviewCount,
      average: summary.average,
      lastReviewedText: summary.reviewCount > 0 ? '点选教师看详情' : '暂无评价',
      tags: tags,
      isCourseSummary: true,
      teacherCount: summary.teacherCount
    };
  }

  static filterCollegeCoursesByCategory(
    courses: ShuYoRateCourseSummary[],
    category: ShuYoRateCourseCategory,
    onlyReviewed: boolean = false
  ): ShuYoRateUnitItem[] {
    const matched: ShuYoRateUnitItem[] = [];
    for (let i = 0; i < courses.length; i++) {
      const c = courses[i];
      if (CourseReviewService.classifyCourseId(c.id) !== category) {
        continue;
      }
      if (onlyReviewed && c.reviewCount <= 0) {
        continue;
      }
      matched.push(CourseReviewService.courseSummaryToUnitItem(c));
    }
    return CourseReviewService.sortUnits(matched, ShuYoRateSortMode.SCORE, false);
  }

  static getSavedCollege(): string {
    return PreferencesService.getString(CourseReviewService.selectedCollegeKey, '').trim();
  }

  static setSavedCollege(college: string): void {
    PreferencesService.setString(CourseReviewService.selectedCollegeKey, college.trim());
  }

  static resolveDefaultCollege(
    colleges: string[],
    savedCollege: string,
    studentCollege: string
  ): string {
    const saved = savedCollege.trim();
    if (saved.length > 0 && colleges.includes(saved)) {
      return saved;
    }
    const stu = studentCollege.trim();
    if (stu.length > 0) {
      for (let i = 0; i < colleges.length; i++) {
        if (colleges[i] === stu) {
          return colleges[i];
        }
      }
      const stuBase = stu.endsWith('学院') && stu.length > 2 ? stu.substring(0, stu.length - 2) : stu;
      for (let i = 0; i < colleges.length; i++) {
        const col = colleges[i];
        const colBase = col.endsWith('学院') && col.length > 2 ? col.substring(0, col.length - 2) : col;
        if (col.includes(stu) || stu.includes(col) ||
          (stuBase.length >= 2 && (col.includes(stuBase) || stu.includes(colBase)))) {
          return col;
        }
      }
    }
    return colleges.length > 0 ? colleges[0] : '';
  }

  static getDemoCollegeCourses(collegeName: string): ShuYoRateCourseSummary[] {
    const target = collegeName.trim();
    const map = new Map<string, ShuYoRateCourseSummary>();
    const teacherSets = new Map<string, Set<string>>();
    const scoreWeightedSum = new Map<string, number>();

    for (let i = 0; i < CourseReviewService.demoUnitsCache.length; i++) {
      const u = CourseReviewService.demoUnitsCache[i];
      if (target.length > 0 && u.college !== target) {
        continue;
      }
      const existing = map.get(u.courseId);
      const tSet = teacherSets.get(u.courseId) ?? new Set<string>();
      tSet.add(u.teacherName);
      teacherSets.set(u.courseId, tSet);

      const prevWeight = scoreWeightedSum.get(u.courseId) ?? 0;
      const addWeight = u.reviewCount > 0 && u.average > 0 ? u.average * u.reviewCount : 0;
      const nextWeight = prevWeight + addWeight;
      scoreWeightedSum.set(u.courseId, nextWeight);

      if (existing === undefined) {
        map.set(u.courseId, {
          id: u.courseId,
          name: u.courseName,
          college: u.college,
          credits: u.credits,
          teacherCount: tSet.size,
          reviewCount: u.reviewCount,
          average: u.reviewCount > 0 && u.average > 0 ? u.average : 0
        });
      } else {
        const nextCount = existing.reviewCount + u.reviewCount;
        const nextAvg = nextCount > 0 ? Number((nextWeight / nextCount).toFixed(1)) : 0;
        map.set(u.courseId, {
          id: existing.id,
          name: existing.name,
          college: existing.college,
          credits: existing.credits,
          teacherCount: tSet.size,
          reviewCount: nextCount,
          average: nextAvg
        });
      }
    }

    const out: ShuYoRateCourseSummary[] = [];
    map.forEach((value: ShuYoRateCourseSummary) => {
      out.push(value);
    });
    return out;
  }

  static getDemoUnitsByCourseId(courseId: string): ShuYoRateUnitItem[] {
    const out: ShuYoRateUnitItem[] = [];
    for (let i = 0; i < CourseReviewService.demoUnitsCache.length; i++) {
      const u = CourseReviewService.demoUnitsCache[i];
      if (u.courseId === courseId) {
        out.push(u);
      }
    }
    return out;
  }

  static emptyHome(): ShuYoRateHomeData {
    return {
      recent: [],
      rankingTitle: '综合评分榜',
      rankingItems: [],
      rankings: [],
      colleges: [],
      questions: CourseReviewService.defaultQuestions
    };
  }

  static buildDemoHome(schedule: ShuYoScheduleData): ShuYoRateHomeData {
    if (CourseReviewService.demoUnitsCache.length === 0) {
      CourseReviewService.initDemoUnits(schedule);
    }
    const items = [...CourseReviewService.demoUnitsCache];
    const generalItems: ShuYoRateUnitItem[] = [];
    const publicItems: ShuYoRateUnitItem[] = [];
    for (let i = 0; i < items.length; i++) {
      const cat = CourseReviewService.classifyCourseId(items[i].courseId);
      if (cat === ShuYoRateCourseCategory.GENERAL) {
        generalItems.push(items[i]);
      } else if (cat === ShuYoRateCourseCategory.PUBLIC) {
        publicItems.push(items[i]);
      }
    }
    const rankedGeneral = CourseReviewService.sortUnits(generalItems, ShuYoRateSortMode.SCORE, false);
    const rankedPublic = CourseReviewService.sortUnits(publicItems, ShuYoRateSortMode.SCORE, false);
    const rankings: ShuYoRateRankingCategory[] = [
      {
        key: 'general',
        title: '通识课',
        total: rankedGeneral.length,
        items: rankedGeneral
      },
      {
        key: 'public',
        title: '公共基础课',
        total: rankedPublic.length,
        items: rankedPublic
      }
    ];
    return {
      recent: items,
      rankingTitle: '通识课',
      rankingItems: rankedGeneral.length > 0 ? rankedGeneral : items,
      rankings: rankings,
      colleges: ['计算机工程与科学学院', '理学院', '文学院'],
      questions: CourseReviewService.defaultQuestions
    };
  }

  private static seedDemoReviews(unitId: string, idx: number): void {
    const sampleReviews: ShuYoRateReviewRecord[] = [
      {
        id: `rev-${idx}-1`,
        unitId: unitId,
        overall: 5,
        answers: { 'grading': ['fair'], 'teaching': ['clear', 'practical'] },
        comment: '老师讲课条理很清晰，平时作业和考试难度匹配，非常推荐！',
        updatedAt: '2026-09-12'
      },
      {
        id: `rev-${idx}-2`,
        unitId: unitId,
        overall: 4,
        answers: { 'grading': ['generous'], 'teaching': ['interactive'] },
        comment: '课堂氛围活跃，给分比较友好，认真完成实验就能拿不错绩点。',
        updatedAt: '2026-09-05'
      }
    ];
    CourseReviewService.demoReviewsMap.set(unitId, sampleReviews);
  }

  private static initDemoUnits(schedule: ShuYoScheduleData): void {
    const seen = new Set<string>();
    const list: ShuYoRateUnitItem[] = [];
    const baseScores: number[] = [9.4, 8.2, 9.7, 7.8, 8.9, 9.1, 8.5, 9.5];
    const baseCounts: number[] = [12, 5, 3, 15, 7, 9, 2, 11];
    const sampleTags: string[][] = [
      ['讲解清晰', '给分合理'],
      ['注重实践', '互动充分'],
      ['给分宽松', '讲解清晰'],
      ['干货满满', '推荐选修'],
      ['节奏较快', '收获大']
    ];
    for (let i = 0; i < schedule.sessions.length; i++) {
      const s = schedule.sessions[i];
      const tName = s.teacherName.length > 0 ? s.teacherName : '授课教师';
      const unitId = `${s.courseCode}:${tName}`;
      if (seen.has(unitId) || s.courseName.length === 0) {
        continue;
      }
      seen.add(unitId);
      const isCs = s.courseCode.startsWith('JBK') || s.courseCode.startsWith('BBK') || s.courseCode.startsWith('XBK');
      const isLit = s.courseCode.startsWith('RBK') || s.courseCode.startsWith('YBK') || s.courseCode.startsWith('ZBK');
      const idx = list.length;
      const avg = baseScores[idx % baseScores.length];
      list.push({
        id: unitId,
        courseId: s.courseCode,
        courseName: s.courseName,
        college: isCs ? '计算机工程与科学学院' : (isLit ? '文学院' : '理学院'),
        credits: s.credit,
        teacherId: `teacher-${idx}`,
        teacherName: tName,
        reviewCount: baseCounts[idx % baseCounts.length],
        average: avg,
        lastReviewedText: `${idx + 1}小时前`,
        tags: sampleTags[idx % sampleTags.length]
      });
      CourseReviewService.seedDemoReviews(unitId, idx);
    }

    const demoExtras: ShuYoRateUnitItem[] = [
      {
        id: 'JBK1235002:封卫兵',
        courseId: 'JBK1235002',
        courseName: '离散数学',
        college: '计算机工程与科学学院',
        credits: '4.0',
        teacherId: 'demo-t-1',
        teacherName: '封卫兵',
        reviewCount: 14,
        average: 9.2,
        lastReviewedText: '2小时前',
        tags: ['专业课', '讲解清晰']
      },
      {
        id: 'JBK1235002:戴东波',
        courseId: 'JBK1235002',
        courseName: '离散数学',
        college: '计算机工程与科学学院',
        credits: '4.0',
        teacherId: 'demo-t-2',
        teacherName: '戴东波',
        reviewCount: 4,
        average: 9.6,
        lastReviewedText: '1天前',
        tags: ['专业课', '给分宽松']
      },
      {
        id: 'BBK1235001:张老师',
        courseId: 'BBK1235001',
        courseName: '数字逻辑',
        college: '计算机工程与科学学院',
        credits: '3.0',
        teacherId: 'demo-t-3',
        teacherName: '张老师',
        reviewCount: 8,
        average: 8.3,
        lastReviewedText: '3小时前',
        tags: ['专业课', '注重实践']
      },
      {
        id: 'XBK1235005:李老师',
        courseId: 'XBK1235005',
        courseName: 'ACM程序设计实践',
        college: '计算机工程与科学学院',
        credits: '2.5',
        teacherId: 'demo-t-4',
        teacherName: '李老师',
        reviewCount: 11,
        average: 9.5,
        lastReviewedText: '4小时前',
        tags: ['专选课', '干货满满']
      },
      {
        id: 'XBK1235002:陈老师',
        courseId: 'XBK1235002',
        courseName: 'Python计算',
        college: '计算机工程与科学学院',
        credits: '2.0',
        teacherId: 'demo-t-5',
        teacherName: '陈老师',
        reviewCount: 6,
        average: 8.8,
        lastReviewedText: '5小时前',
        tags: ['专选课', '给分合理']
      },
      {
        id: 'RBK0400035:王老师',
        courseId: 'RBK0400035',
        courseName: '上海简史',
        college: '文学院',
        credits: '2.0',
        teacherId: 'demo-t-6',
        teacherName: '王老师',
        reviewCount: 9,
        average: 9.4,
        lastReviewedText: '6小时前',
        tags: ['通识课', '互动充分']
      },
      {
        id: 'KBK1500003:赵老师',
        courseId: 'KBK1500003',
        courseName: '生活化学品探究',
        college: '理学院',
        credits: '2.0',
        teacherId: 'demo-t-7',
        teacherName: '赵老师',
        reviewCount: 15,
        average: 8.6,
        lastReviewedText: '7小时前',
        tags: ['通识课', '有趣实用']
      },
      {
        id: 'GBK0102001:周老师',
        courseId: 'GBK0102001',
        courseName: '概率论与数理统计A',
        college: '理学院',
        credits: '4.0',
        teacherId: 'demo-t-8',
        teacherName: '周老师',
        reviewCount: 10,
        average: 9.0,
        lastReviewedText: '8小时前',
        tags: ['公共基础课', '讲解清晰']
      },
      {
        id: '08305011:吴老师',
        courseId: '08305011',
        courseName: '操作系统(1)',
        college: '计算机工程与科学学院',
        credits: '4.0',
        teacherId: 'demo-t-9',
        teacherName: '吴老师',
        reviewCount: 3,
        average: 7.9,
        lastReviewedText: '2天前',
        tags: ['专业课', '节奏较快']
      },
      {
        id: '08306099:孙老师',
        courseId: '08306099',
        courseName: 'Java程序设计(实践)',
        college: '计算机工程与科学学院',
        credits: '4.0',
        teacherId: 'demo-t-10',
        teacherName: '孙老师',
        reviewCount: 0,
        average: 0,
        lastReviewedText: '暂无评价',
        tags: ['专选课']
      }
    ];
    for (let i = 0; i < demoExtras.length; i++) {
      const extra = demoExtras[i];
      if (!seen.has(extra.id)) {
        seen.add(extra.id);
        const idx = list.length;
        list.push(extra);
        if (extra.reviewCount > 0) {
          CourseReviewService.seedDemoReviews(extra.id, idx);
        }
      }
    }
    CourseReviewService.demoUnitsCache = list;
  }

  static getUnitById(unitId: string): ShuYoRateUnitItem | undefined {
    const live = CourseReviewService.liveUnitsById.get(unitId);
    if (live !== undefined) {
      return live;
    }
    for (let i = 0; i < CourseReviewService.demoUnitsCache.length; i++) {
      if (CourseReviewService.demoUnitsCache[i].id === unitId) {
        return CourseReviewService.demoUnitsCache[i];
      }
    }
    return undefined;
  }

  static getReviewsForUnit(unitId: string): ShuYoRateReviewRecord[] {
    return CourseReviewService.demoReviewsMap.get(unitId) ?? [];
  }

  static computeQuestionStats(unitId: string): ShuYoRateQuestionStat[] {
    const reviews = CourseReviewService.getReviewsForUnit(unitId);
    const stats: ShuYoRateQuestionStat[] = [];
    for (let qIdx = 0; qIdx < CourseReviewService.defaultQuestions.length; qIdx++) {
      const q = CourseReviewService.defaultQuestions[qIdx];
      const counts = new Map<string, number>();
      for (let o = 0; o < q.options.length; o++) {
        counts.set(q.options[o].key, 0);
      }
      let answered = 0;
      for (let r = 0; r < reviews.length; r++) {
        const rev = reviews[r];
        if (q.key === 'overall') {
          answered++;
          const k = String(rev.overall);
          counts.set(k, (counts.get(k) ?? 0) + 1);
        } else {
          const arr = rev.answers[q.key];
          if (arr !== undefined && arr.length > 0) {
            answered++;
            for (let a = 0; a < arr.length; a++) {
              const key = arr[a];
              counts.set(key, (counts.get(key) ?? 0) + 1);
            }
          }
        }
      }
      let maxCount = 0;
      for (let o = 0; o < q.options.length; o++) {
        const c = counts.get(q.options[o].key) ?? 0;
        if (c > maxCount) {
          maxCount = c;
        }
      }
      const optStats: ShuYoRateOptionStat[] = [];
      for (let o = 0; o < q.options.length; o++) {
        const opt = q.options[o];
        const c = counts.get(opt.key) ?? 0;
        const pct = answered > 0 ? Math.round((c * 100) / answered) : 0;
        optStats.push({
          key: opt.key,
          label: opt.label,
          count: c,
          percent: pct,
          isTop: maxCount > 0 && c === maxCount
        });
      }
      stats.push({
        key: q.key,
        title: q.title,
        answered: answered,
        options: optStats
      });
    }
    return stats;
  }

  static submitDemoReview(
    unitId: string,
    overall: number,
    gradingKey: string,
    teachingKeys: string[],
    comment: string
  ): void {
    const existing = CourseReviewService.demoReviewsMap.get(unitId) ?? [];
    const answers: Record<string, string[]> = {};
    if (gradingKey.length > 0) {
      answers['grading'] = [gradingKey];
    }
    if (teachingKeys.length > 0) {
      answers['teaching'] = teachingKeys;
    }
    const newRec: ShuYoRateReviewRecord = {
      id: `rev-${Date.now()}`,
      unitId: unitId,
      overall: overall,
      answers: answers,
      comment: comment.trim().length > 0 ? comment.trim() : '已提交课程评价',
      updatedAt: '刚刚'
    };
    const nextList: ShuYoRateReviewRecord[] = [newRec];
    for (let i = 0; i < existing.length; i++) {
      nextList.push(existing[i]);
    }
    CourseReviewService.demoReviewsMap.set(unitId, nextList);

    for (let i = 0; i < CourseReviewService.demoUnitsCache.length; i++) {
      const u = CourseReviewService.demoUnitsCache[i];
      if (u.id === unitId) {
        let sum = 0;
        for (let r = 0; r < nextList.length; r++) {
          sum += nextList[r].overall + 5;
        }
        const avg = Number((sum / nextList.length).toFixed(1));
        CourseReviewService.demoUnitsCache[i] = {
          id: u.id,
          courseId: u.courseId,
          courseName: u.courseName,
          college: u.college,
          credits: u.credits,
          teacherId: u.teacherId,
          teacherName: u.teacherName,
          reviewCount: nextList.length,
          average: avg,
          lastReviewedText: '刚刚',
          tags: u.tags
        };
        break;
      }
    }
  }

  static clearStudentToken(): void {
    SecureStorageService.remove(CourseReviewService.studentTokenKey);
    CourseReviewService.liveUnitsById.clear();
  }

  static async fetchLiveHome(): Promise<ShuYoRateHomeData> {
    const data = await CourseReviewService.getApiData('/api/v1/rate/home', '课评首页加载失败');
    const recentRaw = JsonHelpers.asArray(data['recent']);
    const recent: ShuYoRateUnitItem[] = [];
    for (let i = 0; i < recentRaw.length; i++) {
      const uObj = JsonHelpers.asObject(recentRaw[i]);
      if (uObj !== undefined) {
        const unit = CourseReviewService.parseUnit(uObj);
        CourseReviewService.cacheLiveUnit(unit);
        recent.push(unit);
      }
    }

    const rankingsRaw = JsonHelpers.asArray(data['rankings']);
    const rankings: ShuYoRateRankingCategory[] = [];
    for (let i = 0; i < rankingsRaw.length; i++) {
      const rObj = JsonHelpers.asObject(rankingsRaw[i]);
      if (rObj === undefined) {
        continue;
      }
      const rItemsRaw = JsonHelpers.asArray(rObj['items']);
      const items: ShuYoRateUnitItem[] = [];
      for (let j = 0; j < rItemsRaw.length; j++) {
        const uObj = JsonHelpers.asObject(rItemsRaw[j]);
        if (uObj !== undefined) {
          const unit = CourseReviewService.parseUnit(uObj);
          CourseReviewService.cacheLiveUnit(unit);
          items.push(unit);
        }
      }
      rankings.push({
        key: JsonHelpers.str(rObj, 'key', `rank-${i}`),
        title: JsonHelpers.str(rObj, 'title', '榜单'),
        total: JsonHelpers.num(rObj, 'total', items.length),
        items: items
      });
    }

    const collegesRaw = JsonHelpers.asArray(data['colleges']);
    const colleges: string[] = [];
    for (let i = 0; i < collegesRaw.length; i++) {
      const cObj = JsonHelpers.asObject(collegesRaw[i]);
      if (cObj !== undefined) {
        const cName = JsonHelpers.str(cObj, 'name', '').trim();
        if (cName.length > 0) {
          colleges.push(cName);
        }
      } else if (typeof collegesRaw[i] === 'string') {
        const s = String(collegesRaw[i]).trim();
        if (s.length > 0) {
          colleges.push(s);
        }
      }
    }

    const firstRankTitle = rankings.length > 0 ? rankings[0].title : '综合评分榜';
    const firstRankItems = rankings.length > 0 && rankings[0].items.length > 0
      ? rankings[0].items
      : recent;

    return {
      recent: recent,
      rankingTitle: firstRankTitle,
      rankingItems: firstRankItems,
      rankings: rankings,
      colleges: colleges,
      questions: CourseReviewService.liveQuestionsCache.length > 0
        ? CourseReviewService.liveQuestionsCache
        : CourseReviewService.defaultQuestions
    };
  }

  static async searchLive(query: string): Promise<ShuYoRateUnitItem[]> {
    const trimmed = query.trim();
    if (trimmed.length === 0) {
      return [];
    }
    const data = await CourseReviewService.getApiData(
      `/api/v1/rate/search?q=${encodeURIComponent(trimmed)}`,
      '课程评价搜索失败'
    );
    const unitsOut: ShuYoRateUnitItem[] = [];
    const seen = new Set<string>();

    const unitsRaw = JsonHelpers.asArray(data['units']);
    for (let i = 0; i < unitsRaw.length; i++) {
      const uObj = JsonHelpers.asObject(unitsRaw[i]);
      if (uObj !== undefined) {
        const unit = CourseReviewService.parseUnit(uObj);
        if (unit.id.length > 0 && !seen.has(unit.id)) {
          seen.add(unit.id);
          CourseReviewService.cacheLiveUnit(unit);
          unitsOut.push(unit);
        }
      }
    }

    if (unitsOut.length > 0) {
      return unitsOut;
    }

    // When search returns courses or teachers directly, fetch their reviewable units
    const coursesRaw = JsonHelpers.asArray(data['courses']);
    const courseIds: string[] = [];
    for (let i = 0; i < coursesRaw.length && courseIds.length < 3; i++) {
      const cObj = JsonHelpers.asObject(coursesRaw[i]);
      const cId = JsonHelpers.str(cObj, 'id', '').trim();
      if (cId.length > 0) {
        courseIds.push(cId);
      }
    }
    if (courseIds.length > 0) {
      const fetchedLists = await Promise.all(
        courseIds.map((cId: string): Promise<ShuYoRateUnitItem[]> =>
          CourseReviewService.fetchUnitsFromPathSafe(
            `/api/v1/rate/courses/${encodeURIComponent(cId)}`,
            '加载课程详情失败'
          )
        )
      );
      for (let i = 0; i < fetchedLists.length; i++) {
        const list = fetchedLists[i];
        for (let j = 0; j < list.length; j++) {
          const u = list[j];
          if (u.id.length > 0 && !seen.has(u.id)) {
            seen.add(u.id);
            unitsOut.push(u);
          }
        }
      }
      if (unitsOut.length > 0) {
        return unitsOut;
      }
    }

    const teachersRaw = JsonHelpers.asArray(data['teachers']);
    const teacherIds: string[] = [];
    for (let i = 0; i < teachersRaw.length && teacherIds.length < 2; i++) {
      const tObj = JsonHelpers.asObject(teachersRaw[i]);
      const tId = JsonHelpers.str(tObj, 'id', '').trim();
      if (tId.length > 0) {
        teacherIds.push(tId);
      }
    }
    if (teacherIds.length > 0) {
      const fetchedLists = await Promise.all(
        teacherIds.map((tId: string): Promise<ShuYoRateUnitItem[]> =>
          CourseReviewService.fetchUnitsFromPathSafe(
            `/api/v1/rate/teachers/${encodeURIComponent(tId)}`,
            '加载教师授课详情失败'
          )
        )
      );
      for (let i = 0; i < fetchedLists.length; i++) {
        const list = fetchedLists[i];
        for (let j = 0; j < list.length; j++) {
          const u = list[j];
          if (u.id.length > 0 && !seen.has(u.id)) {
            seen.add(u.id);
            unitsOut.push(u);
          }
        }
      }
    }

    return unitsOut;
  }

  private static async fetchUnitsFromPathSafe(path: string, errMsg: string): Promise<ShuYoRateUnitItem[]> {
    try {
      const data = await CourseReviewService.getApiData(path, errMsg);
      const rawUnits = JsonHelpers.asArray(data['units']);
      const out: ShuYoRateUnitItem[] = [];
      for (let i = 0; i < rawUnits.length; i++) {
        const uObj = JsonHelpers.asObject(rawUnits[i]);
        if (uObj !== undefined) {
          const unit = CourseReviewService.parseUnit(uObj);
          CourseReviewService.cacheLiveUnit(unit);
          out.push(unit);
        }
      }
      return out;
    } catch (_err) {
      return [];
    }
  }

  static getCachedRankingPage(categoryKey: string): ShuYoRateRankingPage | undefined {
    return CourseReviewService.rankingPagesCache.get(categoryKey);
  }

  static async fetchLiveRankingPage(
    categoryKey: string,
    sub: string = '',
    page: number = 1
  ): Promise<ShuYoRateRankingPage> {
    const querySub = sub.trim().length > 0 ? `&sub=${encodeURIComponent(sub.trim())}` : '';
    const data = await CourseReviewService.getApiData(
      `/api/v1/rate/rankings/${encodeURIComponent(categoryKey)}?page=${page}${querySub}`,
      '榜单数据加载失败'
    );
    const itemsRaw = JsonHelpers.asArray(data['items']);
    const items: ShuYoRateUnitItem[] = [];
    for (let i = 0; i < itemsRaw.length; i++) {
      const uObj = JsonHelpers.asObject(itemsRaw[i]);
      if (uObj !== undefined) {
        const unit = CourseReviewService.parseUnit(uObj);
        CourseReviewService.cacheLiveUnit(unit);
        items.push(unit);
      }
    }
    const subsRaw = JsonHelpers.asArray(data['subcategories']);
    const subcategories: string[] = [];
    for (let i = 0; i < subsRaw.length; i++) {
      if (typeof subsRaw[i] === 'string') {
        const s = String(subsRaw[i]).trim();
        if (s.length > 0) {
          subcategories.push(s);
        }
      }
    }
    const result: ShuYoRateRankingPage = {
      key: JsonHelpers.str(data, 'key', categoryKey),
      title: JsonHelpers.str(data, 'title', ''),
      subcategories: subcategories,
      total: JsonHelpers.num(data, 'total', items.length),
      page: JsonHelpers.num(data, 'page', page),
      pageSize: JsonHelpers.num(data, 'pageSize', 20),
      items: items
    };
    if (page === 1 && sub.trim().length === 0) {
      CourseReviewService.rankingPagesCache.set(categoryKey, result);
    }
    return result;
  }

  static async fetchLiveCollegeCourses(
    collegeName: string,
    forceRefresh: boolean = false
  ): Promise<ShuYoRateCourseSummary[]> {
    const key = collegeName.trim();
    if (key.length === 0) {
      return [];
    }
    if (!forceRefresh) {
      const cached = CourseReviewService.collegeCoursesCache.get(key);
      if (cached !== undefined) {
        return cached;
      }
    }
    const data = await CourseReviewService.getApiData(
      `/api/v1/rate/colleges/${encodeURIComponent(key)}/courses`,
      '学院课程列表加载失败'
    );
    const rawCourses = JsonHelpers.asArray(data['courses']);
    const out: ShuYoRateCourseSummary[] = [];
    for (let i = 0; i < rawCourses.length; i++) {
      const cObj = JsonHelpers.asObject(rawCourses[i]);
      if (cObj === undefined) {
        continue;
      }
      const rawAvg = cObj['average'];
      let average = 0;
      if (typeof rawAvg === 'number' && Number.isFinite(rawAvg) && rawAvg > 0) {
        average = Number(rawAvg.toFixed(1));
      }
      const id = JsonHelpers.str(cObj, 'id', '').trim();
      if (id.length === 0) {
        continue;
      }
      out.push({
        id: id,
        name: JsonHelpers.str(cObj, 'name', '未知课程'),
        college: JsonHelpers.str(cObj, 'college', key),
        credits: JsonHelpers.str(cObj, 'credits', ''),
        teacherCount: Math.max(0, JsonHelpers.num(cObj, 'teacherCount', 0)),
        reviewCount: Math.max(0, JsonHelpers.num(cObj, 'reviewCount', 0)),
        average: average
      });
    }
    CourseReviewService.collegeCoursesCache.set(key, out);
    return out;
  }

  static async fetchLiveCourseDetail(courseId: string): Promise<ShuYoRateCourseDetail> {
    const trimmed = courseId.trim();
    const data = await CourseReviewService.getApiData(
      `/api/v1/rate/courses/${encodeURIComponent(trimmed)}`,
      '课程授课教师加载失败'
    );
    const rawNatures = JsonHelpers.asArray(data['natures']);
    const natures: string[] = [];
    for (let i = 0; i < rawNatures.length; i++) {
      if (typeof rawNatures[i] === 'string') {
        const s = String(rawNatures[i]).trim();
        if (s.length > 0) {
          natures.push(s);
        }
      }
    }
    const rawUnits = JsonHelpers.asArray(data['units']);
    const units: ShuYoRateUnitItem[] = [];
    for (let i = 0; i < rawUnits.length; i++) {
      const uObj = JsonHelpers.asObject(rawUnits[i]);
      if (uObj !== undefined) {
        const unit = CourseReviewService.parseUnit(uObj);
        CourseReviewService.cacheLiveUnit(unit);
        units.push(unit);
      }
    }
    return {
      courseId: JsonHelpers.str(data, 'id', trimmed),
      courseName: JsonHelpers.str(data, 'name', '未知课程'),
      college: JsonHelpers.str(data, 'college', ''),
      credits: JsonHelpers.str(data, 'credits', ''),
      natures: natures,
      units: units
    };
  }

  static async fetchLiveUnitDetail(unitId: string): Promise<ShuYoRateUnitDetail> {
    const data = await CourseReviewService.getApiData(
      `/api/v1/rate/units/${encodeURIComponent(unitId)}`,
      '课程评价详情加载失败'
    );
    const unit = CourseReviewService.parseUnit(data);
    CourseReviewService.cacheLiveUnit(unit);
    const statsRaw = JsonHelpers.asArray(data['stats']);
    const stats: ShuYoRateQuestionStat[] = [];
    for (let i = 0; i < statsRaw.length; i++) {
      const sObj = JsonHelpers.asObject(statsRaw[i]);
      if (sObj === undefined) {
        continue;
      }
      const optsRaw = JsonHelpers.asArray(sObj['options']);
      const opts: ShuYoRateOptionStat[] = [];
      for (let j = 0; j < optsRaw.length; j++) {
        const oObj = JsonHelpers.asObject(optsRaw[j]);
        if (oObj === undefined) {
          continue;
        }
        opts.push({
          key: JsonHelpers.str(oObj, 'key', ''),
          label: JsonHelpers.str(oObj, 'label', ''),
          count: JsonHelpers.num(oObj, 'count', 0),
          percent: JsonHelpers.num(oObj, 'percent', 0),
          isTop: JsonHelpers.bool(oObj, 'top', false)
        });
      }
      stats.push({
        key: JsonHelpers.str(sObj, 'key', `stat-${i}`),
        title: JsonHelpers.str(sObj, 'title', ''),
        answered: JsonHelpers.num(sObj, 'answered', 0),
        options: opts
      });
    }
    return {
      unit: unit,
      stats: stats
    };
  }

  static async fetchLiveQuestions(): Promise<ShuYoRateQuestion[]> {
    try {
      const data = await CourseReviewService.getApiData(
        '/api/v1/rate/questions',
        '评课问卷配置加载失败'
      );
      const qRaw = JsonHelpers.asArray(data['questions']);
      const questions: ShuYoRateQuestion[] = [];
      for (let i = 0; i < qRaw.length; i++) {
        const qObj = JsonHelpers.asObject(qRaw[i]);
        if (qObj === undefined) {
          continue;
        }
        const optsRaw = JsonHelpers.asArray(qObj['options']);
        const opts: ShuYoRateOption[] = [];
        for (let j = 0; j < optsRaw.length; j++) {
          const oObj = JsonHelpers.asObject(optsRaw[j]);
          if (oObj !== undefined) {
            opts.push({
              key: JsonHelpers.str(oObj, 'key', ''),
              label: JsonHelpers.str(oObj, 'label', '')
            });
          }
        }
        const maxSel = JsonHelpers.num(qObj, 'maxSelections', 0);
        const multiple = JsonHelpers.bool(qObj, 'multiple', false);
        questions.push({
          key: JsonHelpers.str(qObj, 'key', ''),
          title: JsonHelpers.str(qObj, 'title', ''),
          multiple: multiple,
          required: JsonHelpers.bool(qObj, 'required', false),
          maxSelections: maxSel > 0 ? maxSel : (multiple ? opts.length : 1),
          options: opts
        });
      }
      if (questions.length > 0) {
        CourseReviewService.liveQuestionsCache = questions;
        return questions;
      }
      return CourseReviewService.defaultQuestions;
    } catch (_err) {
      return CourseReviewService.liveQuestionsCache.length > 0
        ? CourseReviewService.liveQuestionsCache
        : CourseReviewService.defaultQuestions;
    }
  }

  static async submitLiveReview(
    studentId: string,
    campusSystem: ShuYoCampusSystem,
    unitId: string,
    overall: number,
    answers: Record<string, string[]>
  ): Promise<void> {
    const trimmedStu = studentId.trim();
    if (trimmedStu.length === 0) {
      throw new Error('请先登录上海大学统一身份认证账号后再提交评价');
    }
    let token = await CourseReviewService.ensureStudentToken(trimmedStu, campusSystem, false);
    const payload: SaveReviewPayload = {
      overall: overall,
      answers: answers
    };
    const path = `/api/v1/student/rate/reviews/${encodeURIComponent(unitId)}`;
    const firstResp = await CourseReviewService.sendApi(
      http.RequestMethod.PUT,
      path,
      token,
      JSON.stringify(payload)
    );
    if (firstResp.statusCode === 401) {
      CourseReviewService.clearStudentToken();
      token = await CourseReviewService.ensureStudentToken(trimmedStu, campusSystem, true);
      const retryResp = await CourseReviewService.sendApi(
        http.RequestMethod.PUT,
        path,
        token,
        JSON.stringify(payload)
      );
      CourseReviewService.ensureJsonSuccess(retryResp.statusCode, retryResp.body, '提交课程评价失败');
      return;
    }
    CourseReviewService.ensureJsonSuccess(firstResp.statusCode, firstResp.body, '提交课程评价失败');
  }

  private static readonly consentKey: string = 'shuyo_rate_session_consent_v1';

  /**
   * 查询用户是否已同意向评课后端发送最小化教务会话标识用于学籍核验。
   */
  static hasIdentityConsent(): boolean {
    return PreferencesService.getBoolean(CourseReviewService.consentKey, false);
  }

  static setIdentityConsent(agreed: boolean): void {
    PreferencesService.setBoolean(CourseReviewService.consentKey, agreed);
  }

  private static async ensureStudentToken(
    studentId: string,
    campusSystem: ShuYoCampusSystem,
    forceRefresh: boolean
  ): Promise<string> {
    if (!forceRefresh) {
      const saved = CourseReviewService.loadStoredStudentSession(studentId);
      if (saved !== undefined) {
        return saved.token;
      }
    }
    if (!CourseReviewService.hasIdentityConsent()) {
      throw new Error('需要您的授权以核验上海大学学生身份');
    }

    let cookieStr = CourseReviewService.buildSchoolProofCookie(campusSystem);
    if (cookieStr.length === 0 && campusSystem === ShuYoCampusSystem.UNDERGRADUATE) {
      const reauthed = await AuthService.trySilentAcademicReauth();
      if (reauthed) {
        cookieStr = CourseReviewService.buildSchoolProofCookie(campusSystem);
      }
    }
    if (cookieStr.length === 0) {
      throw new Error('当前学校会话不可用，请重新登录校园账号后再提交评价');
    }

    const proof: SchoolSessionProofPayload = {
      source: campusSystem === ShuYoCampusSystem.GRADUATE ? 'yjs' : 'jwxt',
      cookie: cookieStr
    };
    const reqBody: CreateSessionPayload = {
      schoolSession: proof,
      expectedStudentId: studentId,
      deviceLabel: 'HarmonyOS',
      userInitiated: true
    };
    const resp = await CourseReviewService.sendApi(
      http.RequestMethod.POST,
      '/api/v1/student/sessions',
      '',
      JSON.stringify(reqBody)
    );
    const decoded = CourseReviewService.ensureJsonSuccess(resp.statusCode, resp.body, '学生身份核验失败');
    const data = JsonHelpers.asObject(decoded['data']);
    const token = JsonHelpers.str(data, 'token', '').trim();
    const expiresStr = JsonHelpers.str(data, 'expiresAt', '').trim();
    const parsedExp = Date.parse(expiresStr);
    const expiresAtMs = Number.isFinite(parsedExp) && parsedExp > Date.now()
      ? parsedExp
      : Date.now() + 7 * 86400000;
    if (token.length === 0) {
      throw new Error('评课服务未返回有效的学生身份凭证');
    }
    CourseReviewService.saveStudentSession({
      studentId: studentId.toUpperCase(),
      token: token,
      expiresAtMs: expiresAtMs
    });
    return token;
  }

  private static buildSchoolProofCookie(campusSystem: ShuYoCampusSystem): string {
    if (campusSystem === ShuYoCampusSystem.GRADUATE) {
      const gsVal = ShuYoCookieJar.getExactHostCookieValue(ShuYoConstants.yjsHost, '/gsapp/', 'GS_SESSIONID');
      return gsVal.length > 0 ? `GS_SESSIONID=${gsVal}` : '';
    }
    const kept: string[] = [];
    const jSessionVal = ShuYoCookieJar.getExactHostCookieValue(ShuYoConstants.jwxtHost, '/jwglxt/', 'JSESSIONID');
    if (jSessionVal.length > 0) {
      kept.push(`JSESSIONID=${jSessionVal}`);
    }
    const routeVal = ShuYoCookieJar.getExactHostCookieValue(ShuYoConstants.jwxtHost, '/jwglxt/', 'route');
    if (routeVal.length > 0) {
      kept.push(`route=${routeVal}`);
    }
    return kept.join('; ');
  }

  private static loadStoredStudentSession(studentId: string): StoredRateStudentSession | undefined {
    const raw = SecureStorageService.getString(CourseReviewService.studentTokenKey, '');
    if (raw.length === 0) {
      return undefined;
    }
    const obj = JsonHelpers.parseObject(raw);
    if (obj === undefined) {
      return undefined;
    }
    const savedStu = JsonHelpers.str(obj, 'studentId', '').trim().toUpperCase();
    const token = JsonHelpers.str(obj, 'token', '').trim();
    const expiresAtMs = JsonHelpers.num(obj, 'expiresAtMs', 0);
    if (savedStu !== studentId.trim().toUpperCase() || token.length === 0 || Date.now() >= expiresAtMs) {
      return undefined;
    }
    return {
      studentId: savedStu,
      token: token,
      expiresAtMs: expiresAtMs
    };
  }

  private static saveStudentSession(session: StoredRateStudentSession): void {
    SecureStorageService.setString(CourseReviewService.studentTokenKey, JSON.stringify(session));
  }

  private static async getApiData(path: string, fallbackErr: string): Promise<Record<string, Object>> {
    const resp = await CourseReviewService.sendApi(http.RequestMethod.GET, path, '', undefined);
    const decoded = CourseReviewService.ensureJsonSuccess(resp.statusCode, resp.body, fallbackErr);
    const data = JsonHelpers.asObject(decoded['data']);
    if (data !== undefined) {
      return data;
    }
    return decoded;
  }

  private static async sendApi(
    method: http.RequestMethod,
    path: string,
    bearerToken: string,
    body?: string
  ): Promise<ShuYoHttpResult> {
    const headers: Record<string, string> = {
      'accept': 'application/json'
    };
    if (bearerToken.length > 0) {
      headers['authorization'] = `Bearer ${bearerToken}`;
    }
    if (body !== undefined) {
      headers['content-type'] = 'application/json; charset=utf-8';
    }
    return HttpClientService.request(
      method,
      `${ShuYoConstants.clientBackendBaseUrl}${path}`,
      headers,
      body
    );
  }

  private static ensureJsonSuccess(
    statusCode: number,
    body: string,
    fallbackErr: string
  ): Record<string, Object> {
    if (statusCode === 204) {
      return {};
    }
    const decoded = JsonHelpers.parseObject(body);
    const serverErr = decoded !== undefined ? JsonHelpers.str(decoded, 'error', '').trim() : '';
    if (statusCode === 429) {
      throw new Error(serverErr.length > 0 ? serverErr : '操作过于频繁，请稍后再试');
    }
    if (statusCode < 200 || statusCode >= 300 || decoded === undefined || decoded['success'] === false) {
      throw new Error(serverErr.length > 0 ? serverErr : `${fallbackErr} (${statusCode})`);
    }
    return decoded;
  }

  private static cacheLiveUnit(unit: ShuYoRateUnitItem): void {
    if (unit.id.length > 0) {
      CourseReviewService.liveUnitsById.set(unit.id, unit);
    }
  }

  private static parseUnit(obj: Record<string, Object>): ShuYoRateUnitItem {
    const course = JsonHelpers.asObject(obj['course']);
    const teacher = JsonHelpers.asObject(obj['teacher']);
    const rawAvg = obj['average'];
    let average = 0;
    if (typeof rawAvg === 'number' && Number.isFinite(rawAvg) && rawAvg > 0) {
      average = Number(rawAvg.toFixed(1));
    }
    const reviewCount = Math.max(0, JsonHelpers.num(obj, 'reviewCount', 0));
    const baseTeacher = JsonHelpers.str(teacher, 'name', '未知教师');
    const duplicate = JsonHelpers.bool(teacher, 'duplicateName', false);
    const teacherCollege = JsonHelpers.str(teacher, 'college', '');
    const teacherTitle = JsonHelpers.str(teacher, 'title', '');
    let displayTeacher = baseTeacher;
    if (duplicate) {
      const hint = teacherCollege.length > 0 ? teacherCollege : teacherTitle;
      if (hint.length > 0) {
        displayTeacher = `${baseTeacher}（${hint}）`;
      }
    }
    const rawDate = JsonHelpers.str(obj, 'lastReviewedAt', '');
    const dateLabel = rawDate.length >= 10
      ? rawDate.substring(0, 10)
      : (reviewCount > 0 ? '近期' : '暂无评价');

    return {
      id: JsonHelpers.str(obj, 'id', ''),
      courseId: JsonHelpers.str(course, 'id', ''),
      courseName: JsonHelpers.str(course, 'name', '未知课程'),
      college: JsonHelpers.str(course, 'college', ''),
      credits: JsonHelpers.str(course, 'credits', ''),
      teacherId: JsonHelpers.str(teacher, 'id', ''),
      teacherName: displayTeacher,
      reviewCount: reviewCount,
      average: average,
      lastReviewedText: dateLabel,
      tags: []
    };
  }
}
