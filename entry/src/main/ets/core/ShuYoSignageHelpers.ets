import { ShuYoConstants } from './ShuYoConstants';
import {
  ShuYoCampusMapPlace,
  ShuYoClassroomRoom,
  ShuYoCourseSession
} from '../models/ShuYoModels';

/**
 * 教室/空间黑盒编号解析结果（借鉴莫斯科地铁出口与站台编号体系）。
 */
export interface ShuYoRoomBadgeInfo {
  code: string;
  buildingKey: string;
  campusId: string;
  campusShort: string;
  campusColor: string;
  buildingColor: string;
  roomSubtext: string;
}

/**
 * 三大校区对应的上海地铁线路与接驳站点元数据。
 */
export interface ShuYoCampusTransitMeta {
  campusId: string;
  campusShort: string;
  lineCode: string;
  lineTag: string;
  lineLabel: string;
  lineColor: string;
  stationsText: string;
}

/**
 * 供 HarmonyOS API 26 NumericTextTransition 安全使用的整数拆分结构。
 * NumericTextTransition 仅支持纯正整数字符串，前后缀（如 ¥、.50、MIN）须独立渲染。
 */
export interface ShuYoNumericParts {
  prefix: string;
  intPart: string;
  suffix: string;
  hasInteger: boolean;
}

/**
 * 课评评分对应的上海地铁 1–10 号线标志色与高对比文字色。
 */
export interface ShuYoShanghaiMetroLineColor {
  lineNumber: number;
  bgColor: string;
  textColor: string;
}

/**
 * 首页「下一节实时导视带」状态信息（融合莫斯科车厢门上屏时空同屏概念）。
 */
export interface ShuYoNextCourseTransitInfo {
  state: 'ongoing' | 'upcoming' | 'finished' | 'empty';
  activeIndex: number;
  session?: ShuYoCourseSession;
  statusLabel: string;
  countdownMinutes: number;
  isUrgent: boolean;
  totalCount: number;
  completedCount: number;
}

interface ShuYoSessionTimeRange {
  session: ShuYoCourseSession;
  index: number;
  startMin: number;
  endMin: number;
}

/**
 * 零 @kit.* 依赖的纯 ArkTS 导视计算与地图匹配模块，支持本地单元测试直接回归。
 */
export class ShuYoSignageHelpers {
  // 三大校区上海地铁官方标志色：7 号线橘橙 / 1 号线申通红 / 11 号线褐酒红
  static readonly baoshanColor: string = '#FF6900';
  static readonly yanchangColor: string = '#E4002B';
  static readonly jiadingColor: string = '#76232F';
  static readonly showerMinBalanceYuan: number = 10.0;

  // 宝山重点楼固定色（莫斯科地铁 1/2/3 号线经典红/绿/蓝）
  static readonly baoshanBuildingAColor: string = '#E4002B';
  static readonly baoshanBuildingBColor: string = '#1E9E49';
  static readonly baoshanBuildingDColor: string = '#0078BE';

  // 宝山其余楼宇：莫斯科地铁 4–16 号线官方线路色
  static readonly moscowOtherPalette: string[] = [
    '#1CA3EC', '#8D5B2D', '#ED9121', '#8E479B', '#F5B800',
    '#7C8798', '#88B92E', '#00A896', '#67A9DC', '#DE64A1', '#03795F'
  ];

  // 延长校区：圣彼得堡地铁 1–6 号线官方线路色
  static readonly stPetersburgPalette: string[] = [
    '#D6083B', '#0078C9', '#009A49', '#EA7125', '#702785', '#8D5B2D'
  ];

  // 嘉定校区：北京地铁官方线路色
  static readonly beijingPalette: string[] = [
    '#A4343A', '#004B87', '#008C95', '#AA0061', '#B58500',
    '#009B77', '#0092BC', '#653279', '#6BA539'
  ];

  private static readonly baoshanTransitMeta: ShuYoCampusTransitMeta = {
    campusId: 'baoshan',
    campusShort: '宝',
    lineCode: '7',
    lineTag: '7号线',
    lineLabel: '上海地铁 7 号线',
    lineColor: '#FF6900',
    stationsText: '上海大学站 / 南陈路站'
  };
  private static readonly yanchangTransitMeta: ShuYoCampusTransitMeta = {
    campusId: 'yanchang',
    campusShort: '延',
    lineCode: '1',
    lineTag: '1号线',
    lineLabel: '上海地铁 1 号线',
    lineColor: '#E4002B',
    stationsText: '延长路站'
  };
  private static readonly jiadingTransitMeta: ShuYoCampusTransitMeta = {
    campusId: 'jiading',
    campusShort: '嘉',
    lineCode: '11',
    lineTag: '11号线',
    lineLabel: '上海地铁 11 号线',
    lineColor: '#76232F',
    stationsText: '嘉定北 / 嘉定西'
  };

  private static readonly maxCacheEntries: number = 256;
  private static roomBadgeCache: Map<string, ShuYoRoomBadgeInfo> = new Map();
  private static readonly metroScorePalette: ShuYoShanghaiMetroLineColor[] = [
    { lineNumber: 0, bgColor: '', textColor: '' },
    { lineNumber: 1, bgColor: '#E4002B', textColor: '#FFFFFF' },
    { lineNumber: 2, bgColor: '#97D700', textColor: '#111419' },
    { lineNumber: 3, bgColor: '#FFD100', textColor: '#111419' },
    { lineNumber: 4, bgColor: '#5F259F', textColor: '#FFFFFF' },
    { lineNumber: 5, bgColor: '#AC4FC6', textColor: '#FFFFFF' },
    { lineNumber: 6, bgColor: '#D9027D', textColor: '#FFFFFF' },
    { lineNumber: 7, bgColor: '#FF6900', textColor: '#FFFFFF' },
    { lineNumber: 8, bgColor: '#00A3E0', textColor: '#FFFFFF' },
    { lineNumber: 9, bgColor: '#71C5E8', textColor: '#0E1116' },
    { lineNumber: 10, bgColor: '#C1A7E2', textColor: '#111419' }
  ];

  static clearRuntimeCaches(): void {
    ShuYoSignageHelpers.roomBadgeCache.clear();
  }

  static parseTimeToMinutes(timeHM: string): number {
    const trimmed = timeHM.trim();
    const parts = trimmed.split(':');
    if (parts.length < 2) {
      return -1;
    }
    const h = Number(parts[0]);
    const m = Number(parts[1]);
    if (!Number.isFinite(h) || !Number.isFinite(m) || h < 0 || h > 23 || m < 0 || m > 59) {
      return -1;
    }
    return Math.floor(h) * 60 + Math.floor(m);
  }

  static resolveCampusId(location: string, campusHint: string = ''): string {
    const combined = `${campusHint} ${location}`.toLowerCase();
    if (combined.includes('延长') || combined.includes('yanchang')) {
      return 'yanchang';
    }
    if (combined.includes('嘉定') || combined.includes('jiading')) {
      return 'jiading';
    }
    return 'baoshan';
  }

  static campusShortLabel(campusIdOrName: string): string {
    const c = campusIdOrName.toLowerCase();
    if (c.includes('yanchang') || c.includes('延长')) {
      return '延';
    }
    if (c.includes('jiading') || c.includes('嘉定')) {
      return '嘉';
    }
    return '宝';
  }

  static campusTransitMeta(campusIdOrName: string): ShuYoCampusTransitMeta {
    const c = campusIdOrName.toLowerCase();
    if (c.includes('yanchang') || c.includes('延长')) {
      return ShuYoSignageHelpers.yanchangTransitMeta;
    }
    if (c.includes('jiading') || c.includes('嘉定')) {
      return ShuYoSignageHelpers.jiadingTransitMeta;
    }
    return ShuYoSignageHelpers.baoshanTransitMeta;
  }

  static campusBadgeColor(campusIdOrName: string): string {
    return ShuYoSignageHelpers.campusTransitMeta(campusIdOrName).lineColor;
  }

  private static hashColorFromPalette(seed: string, palette: string[]): string {
    if (palette.length === 0) {
      return ShuYoSignageHelpers.baoshanColor;
    }
    let hash = 0;
    for (let i = 0; i < seed.length; i++) {
      hash = (hash * 31 + seed.charCodeAt(i)) | 0;
    }
    const idx = Math.abs(hash) % palette.length;
    return palette[idx];
  }

  private static stripCampusPrefix(raw: string): string {
    const cleaned = raw
      .replace(/^(宝山校区|延长校区|嘉定校区|宝山|延长|嘉定|本部|东区|南区|北区)\s*/i, '')
      .replace(/（.*?）|\(.*?\)/g, '')
      .trim();
    return cleaned.length > 0 ? cleaned : raw.trim();
  }

  /**
   * 按校区与教学楼映射世界地铁官方线路色：
   * - 宝山校区：A/AJ楼红、B/BJ楼绿、D/DJ/D1-D19楼蓝，其余楼按莫斯科地铁线路色
   * - 延长校区：圣彼得堡地铁 1–6 号线官方色
   * - 嘉定校区：北京地铁官方线路色
   */
  static buildingTransitColor(location: string, campusHint: string = '', buildingKeyHint: string = ''): string {
    const raw = location.trim();
    const campusId = ShuYoSignageHelpers.resolveCampusId(raw, campusHint);
    const cleaned = ShuYoSignageHelpers.stripCampusPrefix(raw);
    const bKey = buildingKeyHint.trim().toUpperCase();
    const normSeed = bKey.length > 0 ? bKey : cleaned.toUpperCase();

    // A. 延长校区 -> 圣彼得堡地铁官方线路色
    if (campusId === 'yanchang') {
      if (cleaned.includes('一教') || cleaned.includes('第一教学') || cleaned.includes('行健')) {
        return ShuYoSignageHelpers.stPetersburgPalette[0]; // 1号线红
      }
      if (cleaned.includes('二教') || cleaned.includes('第二教学') || cleaned.includes('南大')) {
        return ShuYoSignageHelpers.stPetersburgPalette[1]; // 2号线蓝
      }
      if (cleaned.includes('三教') || cleaned.includes('第三教学') || cleaned.includes('北大')) {
        return ShuYoSignageHelpers.stPetersburgPalette[2]; // 3号线绿
      }
      if (
        cleaned.includes('四教') || cleaned.includes('科技') || cleaned.includes('电机') ||
        cleaned.includes('自动化') || cleaned.includes('仪表')
      ) {
        return ShuYoSignageHelpers.stPetersburgPalette[3]; // 4号线橙
      }
      if (
        cleaned.includes('图书馆') || cleaned.includes('文荟') || cleaned.includes('电影') ||
        cleaned.includes('新传') || cleaned.includes('美术')
      ) {
        return ShuYoSignageHelpers.stPetersburgPalette[4]; // 5号线紫
      }
      if (
        cleaned.includes('莘远') || cleaned.includes('乐乎') || cleaned.includes('文武') ||
        cleaned.includes('秋实') || cleaned.includes('引力')
      ) {
        return ShuYoSignageHelpers.stPetersburgPalette[5]; // 6号线棕
      }
      return ShuYoSignageHelpers.hashColorFromPalette(normSeed, ShuYoSignageHelpers.stPetersburgPalette);
    }

    // B. 嘉定校区 -> 北京地铁官方线路色
    if (campusId === 'jiading') {
      if (cleaned.includes('一教') || cleaned.includes('第一教学') || cleaned.includes('文德')) {
        return ShuYoSignageHelpers.beijingPalette[0]; // 北京1号线红
      }
      if (cleaned.includes('二教') || cleaned.includes('第二教学') || cleaned.includes('文荟')) {
        return ShuYoSignageHelpers.beijingPalette[1]; // 北京2号线深蓝
      }
      if (cleaned.includes('文商') || cleaned.includes('图书馆')) {
        return ShuYoSignageHelpers.beijingPalette[2]; // 北京4号线青
      }
      if (cleaned.includes('文达') || cleaned.includes('化学')) {
        return ShuYoSignageHelpers.beijingPalette[3]; // 北京5号线紫红
      }
      if (cleaned.includes('文博') || cleaned.includes('行政')) {
        return ShuYoSignageHelpers.beijingPalette[4]; // 北京6号线赭黄
      }
      if (cleaned.includes('微电子') || cleaned.includes('体育馆') || cleaned.includes('行健')) {
        return ShuYoSignageHelpers.beijingPalette[5]; // 北京8号线绿
      }
      return ShuYoSignageHelpers.hashColorFromPalette(normSeed, ShuYoSignageHelpers.beijingPalette);
    }

    // C. 宝山校区 -> 固定 A 红 / B&BJ 绿 / D 蓝 + 其余按莫斯科地铁线路色
    const isBuildingA =
      bKey === 'A' || bKey === 'AJ' || /^A[J]?(?:\s*楼|\s*-?\s*\d|$)/i.test(cleaned);
    if (isBuildingA) {
      return ShuYoSignageHelpers.baoshanBuildingAColor;
    }
    const isBuildingB =
      bKey === 'B' || bKey === 'BJ' || /^B[J]?(?:\s*楼|\s*-?\s*\d|$)/i.test(cleaned);
    if (isBuildingB) {
      return ShuYoSignageHelpers.baoshanBuildingBColor;
    }
    const isBuildingD =
      bKey === 'D' || bKey === 'DJ' || /^D(?:J|\d{1,2})?(?:\s*楼|\s*-?\s*\d|$)/i.test(cleaned);
    if (isBuildingD) {
      return ShuYoSignageHelpers.baoshanBuildingDColor;
    }

    if (bKey === 'C' || bKey === 'CJ' || /^CJ?(?:\s*楼|\s*-?\s*\d|$)/i.test(cleaned)) {
      return ShuYoSignageHelpers.moscowOtherPalette[0]; // 莫斯科4号线天蓝
    }
    if (bKey === 'E' || bKey === 'EJ' || /^EJ?(?:\s*楼|\s*-?\s*\d|$)/i.test(cleaned)) {
      return ShuYoSignageHelpers.moscowOtherPalette[1]; // 莫斯科5号线环线棕
    }
    if (bKey === 'F' || bKey === 'FJ' || /^FJ?(?:\s*楼|\s*-?\s*\d|$)/i.test(cleaned)) {
      return ShuYoSignageHelpers.moscowOtherPalette[2]; // 莫斯科6号线橘橙
    }
    if (bKey === 'G' || bKey === 'GJ' || bKey === 'GA' || /^G[JA]?(?:\s*楼|\s*-?\s*\d|$)/i.test(cleaned)) {
      return ShuYoSignageHelpers.moscowOtherPalette[3]; // 莫斯科7号线紫
    }
    if (
      bKey === 'H' || bKey === 'HA' || bKey === 'HB' || bKey === 'HC' || bKey === 'HD' || bKey === 'HE' ||
      /^H[A-E]?(?:\s*楼|\s*-?\s*\d|$)/i.test(cleaned)
    ) {
      return ShuYoSignageHelpers.moscowOtherPalette[4]; // 莫斯科8号线琥珀黄
    }
    if (bKey === 'J' || /^J(?:\s*楼|\s*-?\s*\d|$)/i.test(cleaned)) {
      return ShuYoSignageHelpers.moscowOtherPalette[5]; // 莫斯科9号线石板灰
    }
    if (cleaned.includes('伟长楼')) {
      return ShuYoSignageHelpers.moscowOtherPalette[6]; // 莫斯科10号线青柠绿
    }
    if (cleaned.includes('图书馆')) {
      return ShuYoSignageHelpers.moscowOtherPalette[7]; // 莫斯科11号线大环青
    }
    if (cleaned.includes('体育馆') || cleaned.includes('游泳馆') || cleaned.includes('操场') || cleaned.includes('体育场')) {
      return ShuYoSignageHelpers.moscowOtherPalette[8]; // 莫斯科12号线冰蓝
    }
    if (cleaned.includes('美术学院') || cleaned.includes('音乐学院') || cleaned.includes('博物馆')) {
      return ShuYoSignageHelpers.moscowOtherPalette[9]; // 莫斯科15号线洋红
    }
    return ShuYoSignageHelpers.hashColorFromPalette(normSeed, ShuYoSignageHelpers.moscowOtherPalette);
  }

  private static compactCodeText(raw: string): string {
    const s = raw.trim().replace(/\s+/g, ' ');
    if (s.length <= 8) {
      return s;
    }
    return `${s.substring(0, 7)}…`;
  }

  /**
   * 解析教室/考场字符串为紧凑黑盒编号牌与教学楼匹配键（带 256 条有界静态缓存）。
   */
  static parseRoomBadge(location: string, campusHint: string = ''): ShuYoRoomBadgeInfo {
    const cacheKey = `${location}\u0000${campusHint}`;
    const cached = ShuYoSignageHelpers.roomBadgeCache.get(cacheKey);
    if (cached !== undefined) {
      return cached;
    }
    const computed = ShuYoSignageHelpers.parseRoomBadgeUncached(location, campusHint);
    if (ShuYoSignageHelpers.roomBadgeCache.size >= ShuYoSignageHelpers.maxCacheEntries) {
      ShuYoSignageHelpers.roomBadgeCache.clear();
    }
    ShuYoSignageHelpers.roomBadgeCache.set(cacheKey, computed);
    return computed;
  }

  private static parseRoomBadgeUncached(location: string, campusHint: string = ''): ShuYoRoomBadgeInfo {
    const raw = location.trim();
    const campusId = ShuYoSignageHelpers.resolveCampusId(raw, campusHint);
    const campusShort = ShuYoSignageHelpers.campusShortLabel(campusId);
    const campusColor = ShuYoSignageHelpers.campusBadgeColor(campusId);

    if (raw.length === 0) {
      return {
        code: '待定',
        buildingKey: '',
        campusId: campusId,
        campusShort: campusShort,
        campusColor: campusColor,
        buildingColor: campusColor,
        roomSubtext: '教室待公布'
      };
    }

    // 去除校区前缀词与括号补充信息
    let cleaned = raw
      .replace(/^(宝山校区|延长校区|嘉定校区|宝山|延长|嘉定|本部)\s*/i, '')
      .replace(/（.*?）|\(.*?\)/g, '')
      .trim();
    if (cleaned.length === 0) {
      cleaned = raw;
    }

    // 匹配图书馆/楼层，例如 "钱伟长图书馆4F" / "图书馆五楼"
    const libFloorMatch = cleaned.match(/图书馆[^\d]*(\d+)[fF楼层]?/);
    if (libFloorMatch !== null && libFloorMatch.length >= 2) {
      return {
        code: `${libFloorMatch[1]}F`,
        buildingKey: '图书馆',
        campusId: campusId,
        campusShort: campusShort,
        campusColor: campusColor,
        buildingColor: ShuYoSignageHelpers.buildingTransitColor(raw, campusHint, '图书馆'),
        roomSubtext: cleaned
      };
    }
    if (cleaned.includes('伟长楼')) {
      const mNum = cleaned.match(/(\d{2,4})/);
      return {
        code: mNum !== null ? `伟长 ${mNum[1]}` : '伟长楼',
        buildingKey: '伟长楼',
        campusId: campusId,
        campusShort: campusShort,
        campusColor: campusColor,
        buildingColor: ShuYoSignageHelpers.buildingTransitColor(raw, campusHint, '伟长楼'),
        roomSubtext: cleaned
      };
    }
    if (cleaned.includes('体育馆')) {
      return {
        code: '体育馆',
        buildingKey: '体育馆',
        campusId: campusId,
        campusShort: campusShort,
        campusColor: campusColor,
        buildingColor: ShuYoSignageHelpers.buildingTransitColor(raw, campusHint, '体育馆'),
        roomSubtext: cleaned
      };
    }
    if (cleaned.includes('游泳馆')) {
      return {
        code: '游泳馆',
        buildingKey: '游泳馆',
        campusId: campusId,
        campusShort: campusShort,
        campusColor: campusColor,
        buildingColor: ShuYoSignageHelpers.buildingTransitColor(raw, campusHint, '游泳馆'),
        roomSubtext: cleaned
      };
    }
    if (cleaned.includes('美术学院')) {
      const mNum = cleaned.match(/(\d{2,4})/);
      return {
        code: mNum !== null ? `美院 ${mNum[1]}` : '美术学院',
        buildingKey: '美术学院',
        campusId: campusId,
        campusShort: campusShort,
        campusColor: campusColor,
        buildingColor: ShuYoSignageHelpers.buildingTransitColor(raw, campusHint, '美术学院'),
        roomSubtext: cleaned
      };
    }
    if (cleaned.includes('图书馆')) {
      return {
        code: '图书馆',
        buildingKey: '图书馆',
        campusId: campusId,
        campusShort: campusShort,
        campusColor: campusColor,
        buildingColor: ShuYoSignageHelpers.buildingTransitColor(raw, campusHint, '图书馆'),
        roomSubtext: cleaned
      };
    }

    // 匹配东区 D1–D19 实验楼群（如 "D14 201" / "D15-302" / "东区D14楼201"）
    const dSeriesMatch = cleaned.match(/^(?:东区\s*)?(D\d{1,2})\s*楼?\s*-?\s*(\d{2,4}[A-Za-z]?)$/i);
    if (dSeriesMatch !== null && dSeriesMatch.length >= 3) {
      const bKey = dSeriesMatch[1].toUpperCase();
      const numPart = dSeriesMatch[2].toUpperCase();
      return {
        code: `${bKey} ${numPart}`,
        buildingKey: bKey,
        campusId: campusId,
        campusShort: campusShort,
        campusColor: campusColor,
        buildingColor: ShuYoSignageHelpers.buildingTransitColor(raw, campusHint, 'D'),
        roomSubtext: `${bKey}楼 ${numPart}`
      };
    }

    // 匹配上大教学楼标准字母编号（AJ/BJ/CJ/DJ/EJ/FJ/GJ/HA-HE/A-J + 室号）
    const alphaRoomMatch = cleaned.match(/^([A-Ga-g][Jj]|[Hh][A-Ea-e]|[A-Ja-j])\s*楼?\s*-?\s*(\d{2,4}[A-Za-z]?)$/);
    if (alphaRoomMatch !== null && alphaRoomMatch.length >= 3) {
      const bKey = alphaRoomMatch[1].toUpperCase();
      const numPart = alphaRoomMatch[2].toUpperCase();
      return {
        code: `${bKey} ${numPart}`,
        buildingKey: bKey,
        campusId: campusId,
        campusShort: campusShort,
        campusColor: campusColor,
        buildingColor: ShuYoSignageHelpers.buildingTransitColor(raw, campusHint, bKey),
        roomSubtext: `${bKey}楼 ${numPart}`
      };
    }

    // 匹配包含字母楼号但带中文尾缀，如 "DJ302机房" / "A201教室"
    const alphaPrefixMatch = cleaned.match(/([A-Ga-g][Jj]|[Hh][A-Ea-e]|[A-Ja-j])\s*楼?\s*-?\s*(\d{2,4})/);
    if (alphaPrefixMatch !== null && alphaPrefixMatch.length >= 3) {
      const bKey = alphaPrefixMatch[1].toUpperCase();
      const numPart = alphaPrefixMatch[2];
      return {
        code: `${bKey} ${numPart}`,
        buildingKey: bKey,
        campusId: campusId,
        campusShort: campusShort,
        campusColor: campusColor,
        buildingColor: ShuYoSignageHelpers.buildingTransitColor(raw, campusHint, bKey),
        roomSubtext: cleaned
      };
    }

    // 匹配中文字号教学楼（如 "东区计401"、"一教202"、"文德楼305"、"二教301"）
    const cnRoomMatch = cleaned.match(/^([\u4e00-\u9fa5]{2,4})[^\d]*(\d{2,4}[A-Za-z]?)$/);
    if (cnRoomMatch !== null && cnRoomMatch.length >= 3) {
      const prefix = cnRoomMatch[1];
      const numPart = cnRoomMatch[2];
      const shortPrefix = prefix.length > 2 ? prefix.substring(0, 2) : prefix;
      return {
        code: ShuYoSignageHelpers.compactCodeText(`${shortPrefix} ${numPart}`),
        buildingKey: prefix,
        campusId: campusId,
        campusShort: campusShort,
        campusColor: campusColor,
        buildingColor: ShuYoSignageHelpers.buildingTransitColor(raw, campusHint, prefix),
        roomSubtext: cleaned
      };
    }

    // 纯楼层或室号
    const floorOnlyMatch = cleaned.match(/^(\d+[fF])$/);
    if (floorOnlyMatch !== null) {
      return {
        code: floorOnlyMatch[1].toUpperCase(),
        buildingKey: '',
        campusId: campusId,
        campusShort: campusShort,
        campusColor: campusColor,
        buildingColor: ShuYoSignageHelpers.buildingTransitColor(raw, campusHint),
        roomSubtext: cleaned
      };
    }

    return {
      code: ShuYoSignageHelpers.compactCodeText(cleaned),
      buildingKey: cleaned,
      campusId: campusId,
      campusShort: campusShort,
      campusColor: campusColor,
      buildingColor: ShuYoSignageHelpers.buildingTransitColor(raw, campusHint, cleaned),
      roomSubtext: raw
    };
  }

  /**
   * 依据当前分钟数（0~1439）计算今日课程的实时导视状态与倒计时。
   */
  static computeNextCourseTransit(
    sessions: ShuYoCourseSession[],
    nowMinutesOfDay: number
  ): ShuYoNextCourseTransitInfo {
    const total = sessions.length;
    if (total === 0) {
      return {
        state: 'empty',
        activeIndex: -1,
        statusLabel: '今日无排课 · 自由节奏',
        countdownMinutes: 0,
        isUrgent: false,
        totalCount: 0,
        completedCount: 0
      };
    }

    const ranges: ShuYoSessionTimeRange[] = [];
    for (let i = 0; i < sessions.length; i++) {
      const s = sessions[i];
      const startSec = Math.max(1, Math.min(ShuYoConstants.classPeriods.length, s.startSection));
      const endSec = Math.max(startSec, Math.min(ShuYoConstants.classPeriods.length, s.endSection));
      const startMin = ShuYoSignageHelpers.parseTimeToMinutes(ShuYoConstants.classPeriods[startSec - 1].startTime);
      const endMin = ShuYoSignageHelpers.parseTimeToMinutes(ShuYoConstants.classPeriods[endSec - 1].endTime);
      ranges.push({
        session: s,
        index: i,
        startMin: startMin >= 0 ? startMin : 0,
        endMin: endMin >= 0 ? endMin : 0
      });
    }
    ranges.sort((a: ShuYoSessionTimeRange, b: ShuYoSessionTimeRange): number => a.startMin - b.startMin);

    let completed = 0;
    for (let i = 0; i < ranges.length; i++) {
      const r = ranges[i];
      if (nowMinutesOfDay >= r.startMin && nowMinutesOfDay < r.endMin) {
        const remain = Math.max(1, r.endMin - nowMinutesOfDay);
        return {
          state: 'ongoing',
          activeIndex: r.index,
          session: r.session,
          statusLabel: `进行中 · 剩 ${remain} 分钟`,
          countdownMinutes: remain,
          isUrgent: true,
          totalCount: total,
          completedCount: completed
        };
      }
      if (nowMinutesOfDay < r.startMin) {
        const diff = Math.max(1, r.startMin - nowMinutesOfDay);
        const label = diff >= 60
          ? `${Math.floor(diff / 60)} 小时 ${diff % 60 > 0 ? `${diff % 60} 分` : ''}后`
          : `${diff} 分钟后上课`;
        return {
          state: 'upcoming',
          activeIndex: r.index,
          session: r.session,
          statusLabel: label,
          countdownMinutes: diff,
          isUrgent: diff <= 20,
          totalCount: total,
          completedCount: completed
        };
      }
      completed++;
    }

    return {
      state: 'finished',
      activeIndex: -1,
      statusLabel: `今日 ${total} 节课程已结束`,
      countdownMinutes: 0,
      isUrgent: false,
      totalCount: total,
      completedCount: total
    };
  }

  private static normalizePlaceText(raw: string): string {
    return raw.toLowerCase().replace(/\s+/g, '');
  }

  /**
   * 依据教室/考场文本匹配校园矢量地图中的对应楼宇节点。
   */
  static matchMapPlace(
    places: ShuYoCampusMapPlace[],
    location: string,
    campusHint: string = ''
  ): ShuYoCampusMapPlace | undefined {
    const cleanLoc = location.trim();
    if (cleanLoc.length === 0 || places.length === 0) {
      return undefined;
    }
    const parsed = ShuYoSignageHelpers.parseRoomBadge(cleanLoc, campusHint);
    const keyLower = parsed.buildingKey.toLowerCase();
    const locNorm = ShuYoSignageHelpers.normalizePlaceText(cleanLoc);

    // 1. 优先在同校区精确匹配 building-{key} 或 "{key}楼"
    if (keyLower.length > 0) {
      const targetIdSuffix = `building-${keyLower}`;
      for (let i = 0; i < places.length; i++) {
        const p = places[i];
        if (p.campusId !== parsed.campusId) {
          continue;
        }
        const pid = p.id.toLowerCase();
        const pname = ShuYoSignageHelpers.normalizePlaceText(p.name);
        if (pid.endsWith(targetIdSuffix) || pname === keyLower || pname === `${keyLower}楼`) {
          return p;
        }
      }
      // 特殊：图书馆
      if (keyLower.includes('图书馆')) {
        for (let i = 0; i < places.length; i++) {
          const p = places[i];
          if (p.campusId === parsed.campusId && p.name.includes('图书馆')) {
            return p;
          }
        }
      }
    }

    // 2. 在同校区按名称/别名最长包含匹配
    let best: ShuYoCampusMapPlace | undefined = undefined;
    let bestLen = 0;
    for (let i = 0; i < places.length; i++) {
      const p = places[i];
      if (p.campusId !== parsed.campusId) {
        continue;
      }
      const candidates: string[] = [p.name];
      for (let a = 0; a < p.aliases.length; a++) {
        candidates.push(p.aliases[a]);
      }
      for (let c = 0; c < candidates.length; c++) {
        const cand = ShuYoSignageHelpers.normalizePlaceText(candidates[c]);
        if (cand.length < 2) {
          continue;
        }
        if (locNorm.includes(cand) && cand.length > bestLen) {
          best = p;
          bestLen = cand.length;
        }
      }
    }
    if (best !== undefined) {
      return best;
    }

    // 3. 回退全校区精确 ID / 名称匹配
    if (keyLower.length > 0) {
      const targetIdSuffix = `building-${keyLower}`;
      for (let i = 0; i < places.length; i++) {
        const p = places[i];
        const pid = p.id.toLowerCase();
        const pname = ShuYoSignageHelpers.normalizePlaceText(p.name);
        if (pid.endsWith(targetIdSuffix) || pname === `${keyLower}楼`) {
          return p;
        }
      }
    }
    return undefined;
  }

  /**
   * 构建 1..totalSections 节次的占用布尔掩码（true=有课占用，false=空闲）。
   */
  static buildRoomOccupancyMask(room: ShuYoClassroomRoom, totalSections: number = 12): boolean[] {
    const count = totalSections > 0 ? totalSections : 12;
    const mask: boolean[] = [];
    for (let i = 0; i < count; i++) {
      mask.push(false);
    }
    for (let i = 0; i < room.courseSlots.length; i++) {
      const slot = room.courseSlots[i];
      const start = Math.max(1, slot.startSection);
      const end = Math.min(count, Math.max(start, slot.endSection));
      for (let s = start; s <= end; s++) {
        mask[s - 1] = true;
      }
    }
    return mask;
  }

  /**
   * 拆分字符串为「前缀 + 纯正整数 + 后缀」，安全适配 NumericTextTransition 翻牌动画。
   */
  static splitNumericForFlip(raw: string): ShuYoNumericParts {
    const trimmed = raw.trim();
    if (trimmed.length === 0) {
      return { prefix: '', intPart: '', suffix: '', hasInteger: false };
    }
    const match = trimmed.match(/^([^\d]*)(\d+)(.*)$/);
    if (match === null || match.length < 4) {
      return { prefix: trimmed, intPart: '', suffix: '', hasInteger: false };
    }
    // 排除负号前缀，避免把负数误送入仅支持正整数的 NumericTextTransition
    if (match[1].endsWith('-')) {
      return { prefix: trimmed, intPart: '', suffix: '', hasInteger: false };
    }
    return {
      prefix: match[1],
      intPart: match[2],
      suffix: match[3],
      hasInteger: true
    };
  }

  /**
   * 格式化等宽周次轨道编号（W01..W20）。
   */
  static formatWeekCode(week: number): string {
    const w = Math.max(0, Math.floor(week));
    return w < 10 ? `W0${w}` : `W${w}`;
  }

  /**
   * 将周次拆分为两位独立翻页字符数组（如 8 -> ['0', '8']，16 -> ['1', '6']），
   * 供顶部 Solari 机械翻页显示屏 `W | 0 | 8` 三格翻页槽使用。
   */
  static splitWeekDigits(week: number): string[] {
    const w = Math.max(0, Math.min(99, Math.floor(week)));
    const tens = Math.floor(w / 10);
    const ones = w % 10;
    return [String(tens), String(ones)];
  }

  /**
   * 拼接大阪环状线式底部流动字幕文案。
   */
  static buildStationMarqueeText(
    sessions: ShuYoCourseSession[],
    transit: ShuYoNextCourseTransitInfo,
    triviaTeaser: string = ''
  ): string {
    const segments: string[] = [];
    if (transit.session !== undefined && (transit.state === 'ongoing' || transit.state === 'upcoming')) {
      const badge = ShuYoSignageHelpers.parseRoomBadge(transit.session.location, transit.session.campus);
      const teacher = transit.session.teacherName.length > 0 ? `（${transit.session.teacherName}）` : '';
      const prefix = transit.state === 'ongoing' ? '当前课程' : '下一站';
      segments.push(`${prefix} ${badge.code} · ${transit.session.courseName}${teacher}`);
      segments.push(transit.statusLabel);
      if (transit.totalCount > 1) {
        segments.push(`今日共 ${transit.totalCount} 节课程`);
      }
    } else if (transit.state === 'finished') {
      segments.push(`今日 ${sessions.length} 节课程已全部完成，辛苦了`);
    } else {
      segments.push('今日无排课 · 可前往空教室或图书馆自习');
    }
    const cleanTrivia = triviaTeaser.trim();
    if (cleanTrivia.length > 0) {
      segments.push(`上大冷知识：${cleanTrivia}`);
    }
    return segments.join('   ◆   ');
  }

  /**
   * 课评评分映射到上海地铁 1–10 号线官方标准标志色（预分配只读表，O(1) 零 GC 分配）：
   * [1.0, 2.0) -> 1 号线，[2.0, 3.0) -> 2 号线，...，[9.0, 10.0) -> 9 号线，>= 10.0 -> 10 号线。
   */
  static shanghaiMetroColorForScore(score: number, reviewCount: number): ShuYoShanghaiMetroLineColor {
    if (reviewCount <= 0 || !Number.isFinite(score) || score < 1.0) {
      return ShuYoSignageHelpers.metroScorePalette[0];
    }
    const line = Math.min(10, Math.floor(score));
    return ShuYoSignageHelpers.metroScorePalette[line];
  }

  /**
   * 上大淋浴门槛为 ¥10.00：当开关开启、一卡通已加载且余额低于 10 元时显示警告。
   */
  static shouldShowShowerPressureAlert(enabled: boolean, isLoaded: boolean, balance: number): boolean {
    return enabled && isLoaded && Number.isFinite(balance) && balance < ShuYoSignageHelpers.showerMinBalanceYuan;
  }

  /**
   * 判定列车进站播报动画模式：
   * - ongoing：已停靠上课中
   * - arriving：即将进站（距开课 <= 20 分钟或紧急态）
   * - upcoming：下一班次预告
   * - idle：暂无待发班次
   */
  static classifyTrainArrivalMode(transit: ShuYoNextCourseTransitInfo): 'arriving' | 'upcoming' | 'ongoing' | 'idle' {
    if (transit.state === 'ongoing') {
      return 'ongoing';
    }
    if (transit.state === 'upcoming') {
      if (transit.isUrgent || transit.countdownMinutes <= 20) {
        return 'arriving';
      }
      return 'upcoming';
    }
    return 'idle';
  }

  /**
   * 生成模仿地铁/列车进站广播的顶部标题文案。
   */
  static buildTrainArrivalHeadline(mode: string, countdownMinutes: number): string {
    const mins = Math.max(1, Math.floor(countdownMinutes));
    if (mode === 'ongoing') {
      return `列车已停靠站台 · 本节剩 ${mins} 分钟`;
    }
    if (mode === 'arriving') {
      return `列车即将进站 · ${mins} 分钟后开课`;
    }
    if (mode === 'upcoming') {
      return `下一班次预告 · ${mins} 分钟后开课`;
    }
    return 'SHU 数字站台 · 暂无待发班次';
  }
}
