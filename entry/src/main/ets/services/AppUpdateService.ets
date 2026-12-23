import { HttpClientService } from './HttpClientService';
import { JsonHelpers } from './JsonHelpers';
import { PreferencesService } from './PreferencesService';

/**
 * 解析后的 SemVer 版本结构。
 */
export interface ShuYoParsedSemVer {
  major: number;
  minor: number;
  patch: number;
  prerelease: string[];
  valid: boolean;
}

/**
 * GitHub Release 发布信息。
 */
export interface ShuYoReleaseInfo {
  tagName: string;
  version: string;
  title: string;
  body: string;
  isPrerelease: boolean;
  publishedAt: string;
  releaseUrl: string;
  hapAssetName: string;
  hapDownloadUrl: string;
  hapSizeBytes: number;
}

export type ShuYoUpdateCheckStatus = 'has_update' | 'up_to_date' | 'rate_limited' | 'error';

/**
 * 检查更新结果模型。
 */
export interface ShuYoUpdateCheckResult {
  status: ShuYoUpdateCheckStatus;
  currentVersion: string;
  includeBeta: boolean;
  latestRelease?: ShuYoReleaseInfo;
  message: string;
  checkedAtMs: number;
}

/**
 * 应用更新检查服务：通过匿名 HTTPS GET 请求查询 rskzayton/ShuYoHarmony 的 GitHub Releases。
 */
export class AppUpdateService {
  static readonly releasesApiUrl: string =
    'https://api.github.com/repos/rskzayton/ShuYoHarmony/releases?per_page=30';
  static readonly releasesPageUrl: string = 'https://github.com/rskzayton/ShuYoHarmony/releases';
  private static readonly releasesPrefixUrl: string = 'https://github.com/rskzayton/ShuYoHarmony/releases/';
  private static readonly assetDownloadPrefixUrl: string =
    'https://github.com/rskzayton/ShuYoHarmony/releases/download/';
  private static readonly prefKeyIncludeBeta: string = 'shuyo_update_include_beta_v1';

  /**
   * 严格解析 SemVer 版本字符串（支持前导 v/V、忽略 +build、拆解 -prerelease）。
   */
  static parseSemVer(raw: string): ShuYoParsedSemVer {
    let trimmed = raw.trim();
    if (trimmed.length === 0) {
      return { major: 0, minor: 0, patch: 0, prerelease: [], valid: false };
    }
    if (trimmed.startsWith('v') || trimmed.startsWith('V')) {
      trimmed = trimmed.substring(1);
    }
    const plusIdx = trimmed.indexOf('+');
    if (plusIdx >= 0) {
      trimmed = trimmed.substring(0, plusIdx);
    }
    const dashIdx = trimmed.indexOf('-');
    const corePart = dashIdx >= 0 ? trimmed.substring(0, dashIdx) : trimmed;
    const prePart = dashIdx >= 0 ? trimmed.substring(dashIdx + 1) : '';

    const coreSegs = corePart.split('.');
    if (coreSegs.length !== 3) {
      return { major: 0, minor: 0, patch: 0, prerelease: [], valid: false };
    }
    const digitsRegex = new RegExp('^\\d+$');
    if (!digitsRegex.test(coreSegs[0]) || !digitsRegex.test(coreSegs[1]) || !digitsRegex.test(coreSegs[2])) {
      return { major: 0, minor: 0, patch: 0, prerelease: [], valid: false };
    }
    const major = parseInt(coreSegs[0], 10);
    const minor = parseInt(coreSegs[1], 10);
    const patch = parseInt(coreSegs[2], 10);
    if (!Number.isFinite(major) || !Number.isFinite(minor) || !Number.isFinite(patch)) {
      return { major: 0, minor: 0, patch: 0, prerelease: [], valid: false };
    }

    const prerelease: string[] = [];
    if (dashIdx >= 0) {
      if (prePart.length === 0) {
        return { major: 0, minor: 0, patch: 0, prerelease: [], valid: false };
      }
      const preIdRegex = new RegExp('^[0-9A-Za-z-]+$');
      const preSegs = prePart.split('.');
      for (let i = 0; i < preSegs.length; i++) {
        const seg = preSegs[i];
        if (seg.length === 0 || !preIdRegex.test(seg)) {
          return { major: 0, minor: 0, patch: 0, prerelease: [], valid: false };
        }
        prerelease.push(seg);
      }
    }

    return {
      major: major,
      minor: minor,
      patch: patch,
      prerelease: prerelease,
      valid: true
    };
  }

  /**
   * 按 SemVer 2.0 规则比较两个版本字符串。
   * 返回 1 表示 a > b，-1 表示 a < b，0 表示相等。
   */
  static compareSemVer(a: string, b: string): number {
    const pa = AppUpdateService.parseSemVer(a);
    const pb = AppUpdateService.parseSemVer(b);
    if (!pa.valid && !pb.valid) {
      return 0;
    }
    if (!pa.valid) {
      return -1;
    }
    if (!pb.valid) {
      return 1;
    }
    if (pa.major !== pb.major) {
      return pa.major > pb.major ? 1 : -1;
    }
    if (pa.minor !== pb.minor) {
      return pa.minor > pb.minor ? 1 : -1;
    }
    if (pa.patch !== pb.patch) {
      return pa.patch > pb.patch ? 1 : -1;
    }

    const aHasPre = pa.prerelease.length > 0;
    const bHasPre = pb.prerelease.length > 0;
    if (!aHasPre && !bHasPre) {
      return 0;
    }
    if (!aHasPre) {
      return 1;
    }
    if (!bHasPre) {
      return -1;
    }

    const digitsRegex = new RegExp('^\\d+$');
    const minLen = Math.min(pa.prerelease.length, pb.prerelease.length);
    for (let i = 0; i < minLen; i++) {
      const sa = pa.prerelease[i];
      const sb = pb.prerelease[i];
      if (sa === sb) {
        continue;
      }
      const aNum = digitsRegex.test(sa);
      const bNum = digitsRegex.test(sb);
      if (aNum && bNum) {
        const na = parseInt(sa, 10);
        const nb = parseInt(sb, 10);
        if (na !== nb) {
          return na > nb ? 1 : -1;
        }
        continue;
      }
      if (aNum !== bNum) {
        return aNum ? -1 : 1;
      }
      return sa > sb ? 1 : -1;
    }

    if (pa.prerelease.length === pb.prerelease.length) {
      return 0;
    }
    return pa.prerelease.length > pb.prerelease.length ? 1 : -1;
  }

  private static hasUnsafeUrlChars(url: string): boolean {
    if (url.length === 0 || url.includes('..')) {
      return true;
    }
    return new RegExp('[\\r\\n\\x00\\s]').test(url);
  }

  static isTrustedReleaseUrl(url: string): boolean {
    const trimmed = url.trim();
    if (AppUpdateService.hasUnsafeUrlChars(trimmed)) {
      return false;
    }
    return trimmed === AppUpdateService.releasesPageUrl ||
      trimmed.startsWith(AppUpdateService.releasesPrefixUrl);
  }

  static isTrustedAssetDownloadUrl(url: string): boolean {
    const trimmed = url.trim();
    if (AppUpdateService.hasUnsafeUrlChars(trimmed)) {
      return false;
    }
    return trimmed.startsWith(AppUpdateService.assetDownloadPrefixUrl);
  }

  /**
   * 从 GitHub Releases API JSON 数组中筛选出符合渠道偏好的最高有效版本。
   */
  static selectBestReleaseFromJson(rawJson: string, includeBeta: boolean): ShuYoReleaseInfo | undefined {
    const arr = JsonHelpers.parseArray(rawJson);
    let best: ShuYoReleaseInfo | undefined = undefined;

    for (let i = 0; i < arr.length; i++) {
      const obj = JsonHelpers.asObject(arr[i]);
      if (obj === undefined) {
        continue;
      }
      if (JsonHelpers.bool(obj, 'draft', false)) {
        continue;
      }
      const tagName = JsonHelpers.str(obj, 'tag_name', '').trim();
      const parsed = AppUpdateService.parseSemVer(tagName);
      if (!parsed.valid) {
        continue;
      }
      const isPrerelease = JsonHelpers.bool(obj, 'prerelease', false) || parsed.prerelease.length > 0;
      if (isPrerelease && !includeBeta) {
        continue;
      }

      const version = (tagName.startsWith('v') || tagName.startsWith('V'))
        ? tagName.substring(1)
        : tagName;
      let releaseUrl = JsonHelpers.str(obj, 'html_url', '').trim();
      if (!AppUpdateService.isTrustedReleaseUrl(releaseUrl)) {
        releaseUrl = AppUpdateService.releasesPageUrl;
      }

      let hapAssetName = '';
      let hapDownloadUrl = '';
      let hapSizeBytes = 0;
      const assets = JsonHelpers.asArray(obj['assets']);
      for (let j = 0; j < assets.length; j++) {
        const assetObj = JsonHelpers.asObject(assets[j]);
        if (assetObj === undefined) {
          continue;
        }
        const aName = JsonHelpers.str(assetObj, 'name', '').trim();
        if (!aName.toLowerCase().endsWith('.hap')) {
          continue;
        }
        const aUrl = JsonHelpers.str(assetObj, 'browser_download_url', '').trim();
        if (!AppUpdateService.isTrustedAssetDownloadUrl(aUrl)) {
          continue;
        }
        hapAssetName = aName;
        hapDownloadUrl = aUrl;
        hapSizeBytes = Math.max(0, JsonHelpers.num(assetObj, 'size', 0));
        break;
      }

      const rawTitle = JsonHelpers.str(obj, 'name', '').trim();
      const candidate: ShuYoReleaseInfo = {
        tagName: tagName,
        version: version,
        title: rawTitle.length > 0 ? rawTitle : `ShuYoHarmony ${tagName}`,
        body: JsonHelpers.str(obj, 'body', '').trim(),
        isPrerelease: isPrerelease,
        publishedAt: JsonHelpers.str(obj, 'published_at', '').trim(),
        releaseUrl: releaseUrl,
        hapAssetName: hapAssetName,
        hapDownloadUrl: hapDownloadUrl,
        hapSizeBytes: hapSizeBytes
      };

      if (best === undefined || AppUpdateService.compareSemVer(candidate.version, best.version) > 0) {
        best = candidate;
      }
    }

    return best;
  }

  static formatReleaseDate(isoText: string): string {
    const trimmed = isoText.trim();
    if (trimmed.length >= 10 && new RegExp('^\\d{4}-\\d{2}-\\d{2}').test(trimmed)) {
      return trimmed.substring(0, 10);
    }
    return trimmed;
  }

  static formatFileSize(bytes: number): string {
    if (bytes <= 0) {
      return '';
    }
    const kb = 1024;
    if (bytes >= kb * kb) {
      return `${(bytes / (kb * kb)).toFixed(2)} MB`;
    }
    if (bytes >= kb) {
      return `${(bytes / kb).toFixed(1)} KB`;
    }
    return `${bytes} B`;
  }

  static getIncludeBetaPreference(currentVersion: string): boolean {
    const stored = PreferencesService.getString(AppUpdateService.prefKeyIncludeBeta, '');
    if (stored === '1') {
      return true;
    }
    if (stored === '0') {
      return false;
    }
    return currentVersion.includes('-');
  }

  static setIncludeBetaPreference(includeBeta: boolean): void {
    PreferencesService.setString(AppUpdateService.prefKeyIncludeBeta, includeBeta ? '1' : '0');
  }

  /**
   * 对 GitHub Releases 响应进行严格校验并输出更新判断结果，避免将非数组/网关页/非法版本号误判为最新或有更新。
   */
  static evaluateReleasesResponse(
    statusCode: number,
    rawBody: string,
    currentVersion: string,
    includeBeta: boolean,
    checkedAtMs: number = Date.now()
  ): ShuYoUpdateCheckResult {
    if (statusCode === 0) {
      return {
        status: 'error',
        currentVersion: currentVersion,
        includeBeta: includeBeta,
        message: '连接 GitHub 失败，请检查网络或直接访问 Releases 页面',
        checkedAtMs: checkedAtMs
      };
    }
    if (statusCode === 403 || statusCode === 429) {
      return {
        status: 'rate_limited',
        currentVersion: currentVersion,
        includeBeta: includeBeta,
        message: 'GitHub 接口请求受限，请稍后重试或直接打开 Releases 页面',
        checkedAtMs: checkedAtMs
      };
    }
    if (statusCode !== 200) {
      return {
        status: 'error',
        currentVersion: currentVersion,
        includeBeta: includeBeta,
        message: `检查更新失败（HTTP ${statusCode}），可前往 GitHub Releases 查看`,
        checkedAtMs: checkedAtMs
      };
    }

    const curParsed = AppUpdateService.parseSemVer(currentVersion);
    if (!curParsed.valid) {
      return {
        status: 'error',
        currentVersion: currentVersion,
        includeBeta: includeBeta,
        message: '当前应用版本号格式异常，无法自动比对更新',
        checkedAtMs: checkedAtMs
      };
    }

    const trimmedBody = rawBody.trim();
    if (trimmedBody.length === 0) {
      return {
        status: 'error',
        currentVersion: currentVersion,
        includeBeta: includeBeta,
        message: '更新信息格式异常，请稍后重试或前往 GitHub Releases 查看',
        checkedAtMs: checkedAtMs
      };
    }

    let parsedRaw: Object;
    try {
      parsedRaw = JSON.parse(trimmedBody) as Object;
    } catch (_err) {
      return {
        status: 'error',
        currentVersion: currentVersion,
        includeBeta: includeBeta,
        message: '更新信息格式异常，请稍后重试或前往 GitHub Releases 查看',
        checkedAtMs: checkedAtMs
      };
    }

    if (!Array.isArray(parsedRaw)) {
      return {
        status: 'error',
        currentVersion: currentVersion,
        includeBeta: includeBeta,
        message: '更新信息格式异常，请稍后重试或前往 GitHub Releases 查看',
        checkedAtMs: checkedAtMs
      };
    }

    const arr = parsedRaw as Object[];
    let validTagEntryCount = 0;
    for (let i = 0; i < arr.length; i++) {
      const obj = JsonHelpers.asObject(arr[i]);
      if (obj !== undefined && typeof obj['tag_name'] === 'string' && (obj['tag_name'] as string).trim().length > 0) {
        validTagEntryCount++;
      }
    }
    if (arr.length > 0 && validTagEntryCount === 0) {
      return {
        status: 'error',
        currentVersion: currentVersion,
        includeBeta: includeBeta,
        message: '更新信息格式异常，请稍后重试或前往 GitHub Releases 查看',
        checkedAtMs: checkedAtMs
      };
    }

    const best = AppUpdateService.selectBestReleaseFromJson(trimmedBody, includeBeta);
    if (best === undefined) {
      return {
        status: 'up_to_date',
        currentVersion: currentVersion,
        includeBeta: includeBeta,
        message: includeBeta
          ? '暂未找到可用的发布版本'
          : '暂无正式版更新，可开启 Beta 通道或前往 Releases 查看',
        checkedAtMs: checkedAtMs
      };
    }

    if (AppUpdateService.compareSemVer(best.version, currentVersion) > 0) {
      return {
        status: 'has_update',
        currentVersion: currentVersion,
        includeBeta: includeBeta,
        latestRelease: best,
        message: `发现新版本 ${best.tagName}`,
        checkedAtMs: checkedAtMs
      };
    }

    return {
      status: 'up_to_date',
      currentVersion: currentVersion,
      includeBeta: includeBeta,
      latestRelease: best,
      message: `当前已是最新版本（v${currentVersion}）`,
      checkedAtMs: checkedAtMs
    };
  }

  /**
   * 检查 GitHub Releases 是否存在更高版本。
   */
  static async checkForUpdates(currentVersion: string, includeBeta: boolean): Promise<ShuYoUpdateCheckResult> {
    const checkedAtMs = Date.now();
    try {
      const headers: Record<string, string> = {
        'Accept': 'application/vnd.github+json',
        'User-Agent': `ShuYoHarmony/${currentVersion}`
      };
      const resp = await HttpClientService.requestAnonymousGet(
        AppUpdateService.releasesApiUrl,
        headers,
        10000
      );
      return AppUpdateService.evaluateReleasesResponse(
        resp.statusCode,
        resp.body,
        currentVersion,
        includeBeta,
        checkedAtMs
      );
    } catch (_err) {
      return {
        status: 'error',
        currentVersion: currentVersion,
        includeBeta: includeBeta,
        message: '连接 GitHub 失败，请检查网络或直接访问 Releases 页面',
        checkedAtMs: checkedAtMs
      };
    }
  }
}
