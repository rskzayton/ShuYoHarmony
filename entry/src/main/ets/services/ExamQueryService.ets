import { http } from '@kit.NetworkKit';
import { ShanghaiClock } from '../core/ShanghaiClock';
import { ShuYoConstants } from '../core/ShuYoConstants';
import { ShuYoExamItem, ShuYoExamTermOption } from '../models/ShuYoModels';
import { AuthService } from './AuthService';
import { HttpClientService } from './HttpClientService';
import { JsonHelpers } from './JsonHelpers';

export interface ShuYoExamTermCatalog {
  defaultYearCode: string;
  defaultTermCode: string;
  defaultKey: string;
  options: ShuYoExamTermOption[];
}

export interface ShuYoExamScheduleParts {
  examDate: string;
  timeRangeText: string;
  startHM: string;
  endHM: string;
}

export interface ShuYoExamStatusInfo {
  status: string; // 'ongoing' | 'upcoming' | 'pending' | 'finished'
  badgeText: string;
  sortGroup: number; // 0=进行中/待考, 1=待定, 2=已结束
}

export interface ShuYoExamFetchResult {
  options: ShuYoExamTermOption[];
  selectedKey: string;
  items: ShuYoExamItem[];
}

interface RawSelectOption {
  value: string;
  label: string;
  selected: boolean;
}

/**
 * 上海大学本科生教务系统（正方 N358105）考试信息查询服务。
 * 支持校园网直连、WebVPN 代理链路及 SHU_OAUTH2 静默重登；非演示模式失败不回退演示数据。
 */
export class ExamQueryService {
  private static readonly authRequiredPrefix: string = 'AUTH_REQUIRED:';
  private static cachedCatalog: ShuYoExamTermCatalog | undefined = undefined;
  private static cachedItemsByKey: Map<string, ShuYoExamItem[]> = new Map<string, ShuYoExamItem[]>();

  static isAuthRequiredError(msg: string): boolean {
    return msg.startsWith(ExamQueryService.authRequiredPrefix);
  }

  static stripErrorPrefix(msg: string): string {
    if (msg.startsWith(ExamQueryService.authRequiredPrefix)) {
      return msg.substring(ExamQueryService.authRequiredPrefix.length);
    }
    return msg;
  }

  static clearCache(): void {
    ExamQueryService.cachedCatalog = undefined;
    ExamQueryService.cachedItemsByKey.clear();
  }

  static getCachedCatalog(): ShuYoExamTermCatalog | undefined {
    return ExamQueryService.cachedCatalog;
  }

  private static indicatesSsoLogin(value: string): boolean {
    const lower = value.toLowerCase();
    return lower.includes('oauth2/login') ||
      lower.includes('newsso.shu.edu.cn') ||
      lower.includes('/oauth_shu/login') ||
      lower.includes('统一身份认证') ||
      lower.includes('login_slogin');
  }

  private static indicatesAuthExpired(statusCode: number, body: string, location: string): boolean {
    if (statusCode === 401 || statusCode === 403 || statusCode === 901) {
      return true;
    }
    if (statusCode >= 300 && statusCode < 400 && ExamQueryService.indicatesSsoLogin(location)) {
      return true;
    }
    if (body.trimStart().startsWith('<') && ExamQueryService.indicatesSsoLogin(body)) {
      return true;
    }
    return false;
  }

  private static extractAttrValue(tag: string, attrName: string): string {
    const re = new RegExp(`\\b${attrName}\\s*=\\s*["']([^"']*)["']`, 'i');
    const m = re.exec(tag);
    return m !== null && m.length > 1 ? m[1].trim() : '';
  }

  private static parseSelectOptions(html: string, fieldId: string): RawSelectOption[] {
    const selectRe = new RegExp(
      `<select\\b[^>]*(?:id|name)\\s*=\\s*["']${fieldId}["'][^>]*>([\\s\\S]*?)<\\/select>`,
      'i'
    );
    const selectMatch = selectRe.exec(html);
    if (selectMatch === null || selectMatch.length < 2) {
      return [];
    }
    const inner = selectMatch[1];
    const optionRe = new RegExp('<option\\b([^>]*)>([\\s\\S]*?)<\\/option>', 'gi');
    const out: RawSelectOption[] = [];
    let m = optionRe.exec(inner);
    while (m !== null) {
      const attrs = m[1];
      const rawText = m[2].replace(new RegExp('<[^>]+>', 'g'), '').trim();
      const val = ExamQueryService.extractAttrValue(attrs, 'value');
      if (val.length > 0) {
        const isSelected = new RegExp('\\bselected\\b', 'i').test(attrs);
        out.push({
          value: val,
          label: rawText.length > 0 ? rawText : val,
          selected: isSelected
        });
      }
      m = optionRe.exec(inner);
    }
    return out;
  }

  private static cleanTermLabel(rawLabel: string): string {
    return rawLabel.replace(new RegExp('[（(].*$'), '').trim();
  }

  private static parseMaxInclusiveYear(rawLabel: string): number {
    const m = new RegExp('(\\d{4})\\s*及之前').exec(rawLabel);
    if (m !== null && m.length > 1) {
      const parsed = parseInt(m[1], 10);
      if (Number.isFinite(parsed)) {
        return parsed;
      }
    }
    return 0;
  }

  private static termSortWeight(termCode: string): number {
    if (termCode === '3') {
      return 0;
    }
    if (termCode === '12') {
      return 1;
    }
    if (termCode === '16') {
      return 2;
    }
    if (termCode === '32') {
      return 3;
    }
    if (termCode === 'ALL') {
      return 4;
    }
    return 9;
  }

  static buildFallbackTermCatalog(todayStr?: string): ShuYoExamTermCatalog {
    const dateStr = todayStr !== undefined && todayStr.length >= 7 ? todayStr : ShanghaiClock.todayDateStr();
    const yNum = parseInt(dateStr.substring(0, 4), 10);
    const mNum = parseInt(dateStr.substring(5, 7), 10);
    const safeYear = Number.isFinite(yNum) ? yNum : 2026;
    const safeMonth = Number.isFinite(mNum) ? mNum : 9;
    // 9-1 月默认秋季学年起点为当年（1 月归属上一年秋季学年），2-8 月默认上一年春/夏学期
    const defaultStartYear = safeMonth >= 9 ? safeYear : safeYear - 1;
    const defaultTermCode = safeMonth >= 9 || safeMonth === 1 ? '3' : (safeMonth <= 6 ? '16' : '32');

    const options: ShuYoExamTermOption[] = [];
    const baseTerms: RawSelectOption[] = [
      { value: '3', label: '秋', selected: false },
      { value: '16', label: '春', selected: false },
      { value: '32', label: '夏', selected: false }
    ];
    for (let offset = 0; offset < 3; offset++) {
      const yr = defaultStartYear - offset;
      const yrCode = `${yr}`;
      const yrName = `${yr}-${yr + 1}`;
      for (let t = 0; t < baseTerms.length; t++) {
        const term = baseTerms[t];
        options.push({
          key: `${yrCode}-${term.value}`,
          yearCode: yrCode,
          termCode: term.value,
          academicYearName: yrName,
          termName: term.label,
          label: `${yrName} ${term.label}`
        });
      }
      options.push({
        key: `${yrCode}-ALL`,
        yearCode: yrCode,
        termCode: 'ALL',
        academicYearName: yrName,
        termName: '全年',
        label: `${yrName} 全年`
      });
    }

    const defaultKey = `${defaultStartYear}-${defaultTermCode}`;
    options.sort((a: ShuYoExamTermOption, b: ShuYoExamTermOption): number => {
      if (a.key === defaultKey) {
        return b.key === defaultKey ? 0 : -1;
      }
      if (b.key === defaultKey) {
        return 1;
      }
      if (a.yearCode !== b.yearCode) {
        return b.yearCode.localeCompare(a.yearCode);
      }
      return ExamQueryService.termSortWeight(a.termCode) - ExamQueryService.termSortWeight(b.termCode);
    });

    return {
      defaultYearCode: `${defaultStartYear}`,
      defaultTermCode: defaultTermCode,
      defaultKey: defaultKey,
      options: options
    };
  }

  /**
   * 解析考试信息查询索引页中的学年/学期下拉选项，自动按“2024及之前”等标注过滤不适用学期。
   */
  static parseExamTermCatalog(html: string, todayStr?: string): ShuYoExamTermCatalog {
    const years = ExamQueryService.parseSelectOptions(html, 'xnm');
    const terms = ExamQueryService.parseSelectOptions(html, 'xqm');
    if (years.length === 0 || terms.length === 0) {
      return ExamQueryService.buildFallbackTermCatalog(todayStr);
    }

    let defaultYear = '';
    for (let i = 0; i < years.length; i++) {
      if (years[i].selected) {
        defaultYear = years[i].value;
        break;
      }
    }
    if (defaultYear.length === 0) {
      defaultYear = years[0].value;
    }

    let defaultTerm = '';
    for (let i = 0; i < terms.length; i++) {
      if (terms[i].selected) {
        defaultTerm = terms[i].value;
        break;
      }
    }
    if (defaultTerm.length === 0) {
      defaultTerm = terms[0].value;
    }

    // 选择默认学年及其附近共 4 个学年（优先包含当前学年及历史最近学年）
    const sortedYears = [...years].sort((a: RawSelectOption, b: RawSelectOption): number =>
      parseInt(b.value, 10) - parseInt(a.value, 10)
    );
    const defaultYearNum = parseInt(defaultYear, 10);
    const pickedYears: RawSelectOption[] = [];
    for (let i = 0; i < sortedYears.length; i++) {
      const yNum = parseInt(sortedYears[i].value, 10);
      if (sortedYears[i].value === defaultYear ||
        (Number.isFinite(yNum) && Number.isFinite(defaultYearNum) && yNum <= defaultYearNum && pickedYears.length < 4)) {
        pickedYears.push(sortedYears[i]);
      }
      if (pickedYears.length >= 4) {
        break;
      }
    }
    if (pickedYears.length === 0) {
      for (let i = 0; i < Math.min(4, sortedYears.length); i++) {
        pickedYears.push(sortedYears[i]);
      }
    }

    const options: ShuYoExamTermOption[] = [];
    const seenKeys = new Set<string>();
    for (let yi = 0; yi < pickedYears.length; yi++) {
      const yOpt = pickedYears[yi];
      const yNum = parseInt(yOpt.value, 10);
      for (let ti = 0; ti < terms.length; ti++) {
        const tOpt = terms[ti];
        const maxYear = ExamQueryService.parseMaxInclusiveYear(tOpt.label);
        if (maxYear > 0 && Number.isFinite(yNum) && yNum > maxYear) {
          continue;
        }
        const cleanedTerm = ExamQueryService.cleanTermLabel(tOpt.label);
        const key = `${yOpt.value}-${tOpt.value}`;
        if (seenKeys.has(key)) {
          continue;
        }
        seenKeys.add(key);
        options.push({
          key: key,
          yearCode: yOpt.value,
          termCode: tOpt.value,
          academicYearName: yOpt.label,
          termName: cleanedTerm,
          label: `${yOpt.label} ${cleanedTerm}`
        });
      }
      const allKey = `${yOpt.value}-ALL`;
      if (!seenKeys.has(allKey)) {
        seenKeys.add(allKey);
        options.push({
          key: allKey,
          yearCode: yOpt.value,
          termCode: 'ALL',
          academicYearName: yOpt.label,
          termName: '全年',
          label: `${yOpt.label} 全年`
        });
      }
    }

    const defaultKey = `${defaultYear}-${defaultTerm}`;
    options.sort((a: ShuYoExamTermOption, b: ShuYoExamTermOption): number => {
      if (a.key === defaultKey) {
        return b.key === defaultKey ? 0 : -1;
      }
      if (b.key === defaultKey) {
        return 1;
      }
      const ya = parseInt(a.yearCode, 10);
      const yb = parseInt(b.yearCode, 10);
      if (Number.isFinite(ya) && Number.isFinite(yb) && ya !== yb) {
        return yb - ya;
      }
      return ExamQueryService.termSortWeight(a.termCode) - ExamQueryService.termSortWeight(b.termCode);
    });

    return {
      defaultYearCode: defaultYear,
      defaultTermCode: defaultTerm,
      defaultKey: defaultKey,
      options: options
    };
  }

  /**
   * 清洗正方教务返回的教师字段（如 "10012/张三;10013/李四" -> "张三、李四"）。
   */
  static cleanTeacherText(raw: string): string {
    const trimmed = raw.trim();
    if (trimmed.length === 0) {
      return '';
    }
    const parts = trimmed.split(new RegExp('[,，;；]'));
    const names: string[] = [];
    for (let i = 0; i < parts.length; i++) {
      const seg = parts[i].trim();
      if (seg.length === 0) {
        continue;
      }
      const slashIdx = seg.lastIndexOf('/');
      const nameOnly = slashIdx >= 0 ? seg.substring(slashIdx + 1).trim() : seg;
      if (nameOnly.length > 0 && !names.includes(nameOnly)) {
        names.push(nameOnly);
      }
    }
    return names.join('、');
  }

  /**
   * 从正方考试时间文本（如 "2026-12-28(08:30-10:30)"）提取日期与起止时段。
   */
  static extractExamScheduleParts(kssj: string): ShuYoExamScheduleParts {
    const text = kssj.trim();
    if (text.length === 0) {
      return { examDate: '', timeRangeText: '', startHM: '', endHM: '' };
    }
    const dateMatch = new RegExp('(\\d{4})-(\\d{1,2})-(\\d{1,2})').exec(text);
    let examDate = '';
    if (dateMatch !== null && dateMatch.length >= 4) {
      const mm = dateMatch[2].length === 1 ? `0${dateMatch[2]}` : dateMatch[2];
      const dd = dateMatch[3].length === 1 ? `0${dateMatch[3]}` : dateMatch[3];
      examDate = `${dateMatch[1]}-${mm}-${dd}`;
    }
    const timeMatch = new RegExp('(\\d{1,2}:\\d{2})\\s*[-~～至]\\s*(\\d{1,2}:\\d{2})').exec(text);
    let timeRangeText = '';
    let startHM = '';
    let endHM = '';
    if (timeMatch !== null && timeMatch.length >= 3) {
      startHM = timeMatch[1].length === 4 ? `0${timeMatch[1]}` : timeMatch[1];
      endHM = timeMatch[2].length === 4 ? `0${timeMatch[2]}` : timeMatch[2];
      timeRangeText = `${startHM}-${endHM}`;
    } else {
      const parenMatch = new RegExp('[（(]([^）)]+)[）)]').exec(text);
      if (parenMatch !== null && parenMatch.length > 1) {
        timeRangeText = parenMatch[1].trim();
      }
    }
    return {
      examDate: examDate,
      timeRangeText: timeRangeText,
      startHM: startHM,
      endHM: endHM
    };
  }

  private static utcDayOf(dateStr: string): number {
    const m = new RegExp('^(\\d{4})-(\\d{2})-(\\d{2})$').exec(dateStr.trim());
    if (m === null || m.length < 4) {
      return Number.NaN;
    }
    return Math.floor(Date.UTC(parseInt(m[1], 10), parseInt(m[2], 10) - 1, parseInt(m[3], 10)) / 86400000);
  }

  private static minutesOfHM(hm: string): number {
    const m = new RegExp('^(\\d{2}):(\\d{2})$').exec(hm.trim());
    if (m === null || m.length < 3) {
      return -1;
    }
    return parseInt(m[1], 10) * 60 + parseInt(m[2], 10);
  }

  static evaluateExamStatus(
    item: ShuYoExamItem,
    todayStr?: string,
    nowHM?: string
  ): ShuYoExamStatusInfo {
    const parts = ExamQueryService.extractExamScheduleParts(item.examTime);
    const examDate = item.examDate.length > 0 ? item.examDate : parts.examDate;
    if (examDate.length === 0) {
      return { status: 'pending', badgeText: '时间待定', sortGroup: 1 };
    }
    const nowParts = ShanghaiClock.nowParts();
    const curDate = todayStr !== undefined && todayStr.length > 0 ? todayStr : nowParts.dateStr;
    const curHM = nowHM !== undefined && nowHM.length > 0 ? nowHM : nowParts.timeHM;

    const examDay = ExamQueryService.utcDayOf(examDate);
    const curDay = ExamQueryService.utcDayOf(curDate);
    if (!Number.isFinite(examDay) || !Number.isFinite(curDay)) {
      return { status: 'pending', badgeText: '时间待定', sortGroup: 1 };
    }
    const diffDays = examDay - curDay;
    if (diffDays < 0) {
      return { status: 'finished', badgeText: '已结束', sortGroup: 2 };
    }
    if (diffDays === 0) {
      const nowMin = ExamQueryService.minutesOfHM(curHM);
      const startMin = ExamQueryService.minutesOfHM(parts.startHM);
      const endMin = ExamQueryService.minutesOfHM(parts.endHM);
      if (nowMin >= 0 && endMin >= 0 && nowMin > endMin) {
        return { status: 'finished', badgeText: '已结束', sortGroup: 2 };
      }
      if (nowMin >= 0 && startMin >= 0 && endMin >= 0 && nowMin >= startMin && nowMin <= endMin) {
        return { status: 'ongoing', badgeText: '考试中', sortGroup: 0 };
      }
      return { status: 'upcoming', badgeText: '今天考试', sortGroup: 0 };
    }
    if (diffDays === 1) {
      return { status: 'upcoming', badgeText: '明天考试', sortGroup: 0 };
    }
    return { status: 'upcoming', badgeText: `还有 ${diffDays} 天`, sortGroup: 0 };
  }

  static sortExamItems(
    items: ShuYoExamItem[],
    todayStr?: string,
    nowHM?: string
  ): ShuYoExamItem[] {
    const out = [...items];
    out.sort((a: ShuYoExamItem, b: ShuYoExamItem): number => {
      const sa = ExamQueryService.evaluateExamStatus(a, todayStr, nowHM);
      const sb = ExamQueryService.evaluateExamStatus(b, todayStr, nowHM);
      if (sa.sortGroup !== sb.sortGroup) {
        return sa.sortGroup - sb.sortGroup;
      }
      if (sa.sortGroup === 0) {
        if (a.examDate !== b.examDate) {
          return a.examDate.localeCompare(b.examDate);
        }
        return a.timeRangeText.localeCompare(b.timeRangeText);
      }
      if (sa.sortGroup === 2) {
        if (a.examDate !== b.examDate) {
          return b.examDate.localeCompare(a.examDate);
        }
        return b.timeRangeText.localeCompare(a.timeRangeText);
      }
      return a.courseName.localeCompare(b.courseName);
    });
    return out;
  }

  /**
   * 解析正方考试信息查询接口 JSON 响应（`items` 数组）。
   */
  static parseExamItems(obj: Record<string, Object>): ShuYoExamItem[] {
    const rawItems = JsonHelpers.asArray(obj['items']);
    const out: ShuYoExamItem[] = [];
    for (let i = 0; i < rawItems.length; i++) {
      const row = JsonHelpers.asObject(rawItems[i]);
      if (row === undefined) {
        continue;
      }
      const courseName = JsonHelpers.str(row, 'kcmc', '').trim();
      if (courseName.length === 0) {
        continue;
      }
      const courseCode = JsonHelpers.str(row, 'kch', JsonHelpers.str(row, 'kch_id', '')).trim();
      const examTime = JsonHelpers.str(row, 'kssj', '').trim();
      const parts = ExamQueryService.extractExamScheduleParts(examTime);
      const rawRetake = JsonHelpers.str(row, 'cxbj', '').trim();
      const retakeMark = rawRetake === '重修' || rawRetake === '1' ? '重修' : rawRetake;
      const teacherRaw = JsonHelpers.str(row, 'jsxx', JsonHelpers.str(row, 'jsxm', ''));
      const teacherName = ExamQueryService.cleanTeacherText(teacherRaw);
      const examName = JsonHelpers.str(row, 'ksmc', '').trim();
      const seatNumber = JsonHelpers.str(row, 'zwh', '').trim();
      const location = JsonHelpers.str(row, 'cdmc', '').trim();

      out.push({
        id: `${courseCode.length > 0 ? courseCode : courseName}-${examName}-${parts.examDate}-${seatNumber}-${i}`,
        courseCode: courseCode,
        courseName: courseName,
        examName: examName,
        examTime: examTime,
        examDate: parts.examDate,
        timeRangeText: parts.timeRangeText,
        location: location,
        campus: JsonHelpers.str(row, 'cdxqmc', JsonHelpers.str(row, 'xqmc', '')).trim(),
        seatNumber: seatNumber,
        examMethod: JsonHelpers.str(row, 'ksfs', '').trim(),
        teacherName: teacherName,
        teachingClass: JsonHelpers.str(row, 'jxbmc', '').trim(),
        college: JsonHelpers.str(row, 'kkxy', '').trim(),
        credit: JsonHelpers.str(row, 'xf', '').trim(),
        retakeMark: retakeMark,
        paperCode: JsonHelpers.str(row, 'sjbh', '').trim(),
        remark: JsonHelpers.str(row, 'bz1', JsonHelpers.str(row, 'bz', '')).trim(),
        academicYearName: JsonHelpers.str(row, 'xnmc', '').trim(),
        termName: JsonHelpers.str(row, 'xqmmc', JsonHelpers.str(row, 'xqmc', '')).trim()
      });
    }
    return out;
  }

  static async fetchLiveExamCatalogAndList(
    yearCode: string,
    termCode: string,
    useWebVpn: boolean = false
  ): Promise<ShuYoExamFetchResult> {
    const jwxtBase = HttpClientService.maybeWebVpnUrl(ShuYoConstants.jwxtBaseUrl, useWebVpn);
    const indexUrl = `${jwxtBase}${ShuYoConstants.jwxtExamIndexPath}`;
    const indexHeaders: Record<string, string> = {
      'Accept': 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
      'Referer': `${jwxtBase}/jwglxt/xtgl/index_initMenu.html?jsdm=xs&echarts=1`
    };
    let indexResp = await HttpClientService.getWithRedirects(indexUrl, 10, indexHeaders);
    if (ExamQueryService.indicatesAuthExpired(indexResp.statusCode, indexResp.body, indexResp.location)) {
      const reauthed = await AuthService.trySilentAcademicReauth(useWebVpn);
      if (reauthed) {
        indexResp = await HttpClientService.getWithRedirects(indexUrl, 10, indexHeaders);
      }
    }
    if (ExamQueryService.indicatesAuthExpired(indexResp.statusCode, indexResp.body, indexResp.location)) {
      throw new Error(`${ExamQueryService.authRequiredPrefix}教务系统登录已失效，请重新登录后查询考试安排`);
    }
    if (indexResp.statusCode < 200 || indexResp.statusCode >= 300) {
      throw new Error(`考试查询页面加载失败（HTTP ${indexResp.statusCode}）`);
    }

    const catalog = ExamQueryService.parseExamTermCatalog(indexResp.body);
    ExamQueryService.cachedCatalog = catalog;

    const cleanYear = yearCode.trim();
    const cleanTerm = termCode.trim();
    const reqYear = cleanYear.length > 0 ? cleanYear : catalog.defaultYearCode;
    const reqTerm = cleanYear.length > 0
      ? (cleanTerm === 'ALL' ? '' : cleanTerm)
      : catalog.defaultTermCode;
    const selectedKey = cleanYear.length > 0
      ? `${reqYear}-${cleanTerm.length > 0 ? cleanTerm : 'ALL'}`
      : catalog.defaultKey;

    const queryUrl = `${jwxtBase}${ShuYoConstants.jwxtExamQueryPath}`;
    const body =
      `xnm=${encodeURIComponent(reqYear)}` +
      `&xqm=${encodeURIComponent(reqTerm)}` +
      `&_search=false&nd=${Date.now()}` +
      `&queryModel.showCount=100&queryModel.currentPage=1` +
      `&queryModel.sortName=+&queryModel.sortOrder=asc&time=0`;

    const queryResp = await HttpClientService.request(
      http.RequestMethod.POST,
      queryUrl,
      {
        'Content-Type': 'application/x-www-form-urlencoded;charset=UTF-8',
        'Accept': 'application/json, text/javascript, */*; q=0.01',
        'X-Requested-With': 'XMLHttpRequest',
        'Referer': indexUrl,
        'Origin': jwxtBase
      },
      body,
      15000
    );

    if (ExamQueryService.indicatesAuthExpired(queryResp.statusCode, queryResp.body, queryResp.location)) {
      throw new Error(`${ExamQueryService.authRequiredPrefix}教务系统登录已失效，请重新登录后查询考试安排`);
    }
    if (queryResp.statusCode < 200 || queryResp.statusCode >= 300) {
      throw new Error(`考试信息查询失败（HTTP ${queryResp.statusCode}）`);
    }
    const json = JsonHelpers.parseObject(queryResp.body);
    if (json === undefined) {
      throw new Error('教务系统返回的考试数据格式无效');
    }

    const sortedItems = ExamQueryService.sortExamItems(ExamQueryService.parseExamItems(json));
    ExamQueryService.cachedItemsByKey.set(selectedKey, sortedItems);
    return {
      options: catalog.options,
      selectedKey: selectedKey,
      items: sortedItems
    };
  }

  /**
   * 仅用于免登录演示模式的考试安排示例数据。
   */
  static loadDemoExamData(): ShuYoExamFetchResult {
    const todayStr = ShanghaiClock.todayDateStr();
    const fallback = ExamQueryService.buildFallbackTermCatalog(todayStr);
    const items: ShuYoExamItem[] = [
      {
        id: 'demo-exam-1',
        courseCode: 'GBK0102001',
        courseName: '概率论与数理统计A',
        examName: '2026-2027学年秋季学期期末考试',
        examTime: '2026-12-28(08:30-10:30)',
        examDate: '2026-12-28',
        timeRangeText: '08:30-10:30',
        location: 'AJ204',
        campus: '宝山校区',
        seatNumber: '28',
        examMethod: '闭卷笔试',
        teacherName: '陈明远',
        teachingClass: '26秋-概率论A-03',
        college: '理学院',
        credit: '4.0',
        retakeMark: '',
        paperCode: 'B1024',
        remark: '请携带一卡通或学生证及科学计算器',
        academicYearName: '2026-2027',
        termName: '秋'
      },
      {
        id: 'demo-exam-2',
        courseCode: 'JBK1235001',
        courseName: '面向对象程序设计',
        examName: '2026-2027学年秋季学期期末考试',
        examTime: '2026-12-30(13:30-15:30)',
        examDate: '2026-12-30',
        timeRangeText: '13:30-15:30',
        location: 'BJ312',
        campus: '宝山校区',
        seatNumber: '15',
        examMethod: '机考',
        teacherName: '林志强',
        teachingClass: '26秋-OOP-01',
        college: '计算机工程与科学学院',
        credit: '3.5',
        retakeMark: '',
        paperCode: 'C2048',
        remark: '机考环境提前 15 分钟开放调试',
        academicYearName: '2026-2027',
        termName: '秋'
      },
      {
        id: 'demo-exam-3',
        courseCode: 'GBK2000005',
        courseName: '马克思主义基本原理',
        examName: '2026-2027学年秋季学期期末考试',
        examTime: '2027-01-04(10:00-12:00)',
        examDate: '2027-01-04',
        timeRangeText: '10:00-12:00',
        location: 'D108',
        campus: '宝山校区',
        seatNumber: '',
        examMethod: '开卷笔试',
        teacherName: '周晓燕',
        teachingClass: '26秋-马原-09',
        college: '马克思主义学院',
        credit: '3.0',
        retakeMark: '',
        paperCode: '',
        remark: '座号将于考前 3 天公布',
        academicYearName: '2026-2027',
        termName: '秋'
      },
      {
        id: 'demo-exam-4',
        courseCode: 'GBK0600003',
        courseName: '大学英语A(3)',
        examName: '2026-2027学年秋季学期期中考试',
        examTime: '2026-11-12(18:30-20:30)',
        examDate: '2026-11-12',
        timeRangeText: '18:30-20:30',
        location: 'EJ305',
        campus: '宝山校区',
        seatNumber: '42',
        examMethod: '闭卷笔试',
        teacherName: '王思源',
        teachingClass: '26秋-大英A3-11',
        college: '外国语学院',
        credit: '2.0',
        retakeMark: '',
        paperCode: 'E0305',
        remark: '请自备调频耳机参加听力测试',
        academicYearName: '2026-2027',
        termName: '秋'
      }
    ];
    return {
      options: fallback.options,
      selectedKey: '2026-3',
      items: ExamQueryService.sortExamItems(items, todayStr)
    };
  }
}
