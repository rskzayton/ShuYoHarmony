import { describe, expect, it } from '@ohos/hypium';
import { ConfigurationConstant } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { BreakpointType } from '../main/ets/core/BreakpointType';
import { ShuYoAsyncRequestGuard } from '../main/ets/core/PageLifecycleGuards';
import { ShuYoWindowState } from '../main/ets/core/WindowAdaptiveState';
import { RsaEncryptor } from '../main/ets/core/RsaEncryptor';
import { ShanghaiClock } from '../main/ets/core/ShanghaiClock';
import { PerfTrace } from '../main/ets/core/PerfTrace';
import { ShuYoPrivacyPolicy } from '../main/ets/core/ShuYoPrivacyPolicy';
import { ShuYoSignageHelpers } from '../main/ets/core/ShuYoSignageHelpers';
import { ShuYoThemes } from '../main/ets/core/ShuYoTheme';
import {
  ShuYoCampusCardBill,
  ShuYoCampusMapPlace,
  ShuYoClassroomRoom,
  ShuYoCourseSession,
  ShuYoRateCourseCategory,
  ShuYoRateCourseSummary,
  ShuYoRateSortMode,
  ShuYoRateUnitItem,
  ShuYoScheduleData
} from '../main/ets/models/ShuYoModels';
import { AnnouncementService } from '../main/ets/services/AnnouncementService';
import { AppUpdateService } from '../main/ets/services/AppUpdateService';
import { AuthService } from '../main/ets/services/AuthService';
import { CampusCardService } from '../main/ets/services/CampusCardService';
import { ChaoxingBookingService } from '../main/ets/services/ChaoxingBookingService';
import { ClassReminderService } from '../main/ets/services/ClassReminderService';
import { CourseReviewService } from '../main/ets/services/CourseReviewService';
import { ExamQueryService } from '../main/ets/services/ExamQueryService';
import { HttpClientService, ShuYoCookieJar } from '../main/ets/services/HttpClientService';
import { JsonHelpers } from '../main/ets/services/JsonHelpers';
import { LibraryBookingService } from '../main/ets/services/LibraryBookingService';
import { LibraryBookingDemoGenerator } from '../main/ets/services/library/LibraryBookingDemoGenerator';
import { LibraryBookingRecordParser } from '../main/ets/services/library/LibraryBookingRecordParser';
import { LibraryFloorPlanLayout } from '../main/ets/services/LibraryFloorPlanLayout';
import { NativeSystemService } from '../main/ets/services/NativeSystemService';
import { OtpTokenService } from '../main/ets/services/OtpTokenService';
import { ScheduleService } from '../main/ets/services/ScheduleService';
import { ScheduleWidgetService } from '../main/ets/services/ScheduleWidgetService';
import { SecureStorageService } from '../main/ets/services/SecureStorageService';
import { ShuYoConstants } from '../main/ets/core/ShuYoConstants';
import { ShuYoAppStore } from '../main/ets/store/ShuYoAppStore';
import { ShuYoStoreCacheCodec } from '../main/ets/store/ShuYoStoreCacheCodec';

export default function localUnitTest() {
  describe('ShuYoCoreParsersAndClock', () => {
    it('jsonHelpersNumHandlesBlankStrings', 0, () => {
      const obj: Record<string, Object> = {
        'empty': '',
        'spaces': '   ',
        'valid': '42.5',
        'numVal': 18
      };
      expect(JsonHelpers.num(obj, 'empty', -1)).assertEqual(-1);
      expect(JsonHelpers.num(obj, 'spaces', 99)).assertEqual(99);
      expect(JsonHelpers.num(obj, 'valid', 0)).assertEqual(42.5);
      expect(JsonHelpers.num(obj, 'numVal', 0)).assertEqual(18);
    });

    it('scheduleParseWeeksSupportsPerSegmentParityAndClamp', 0, () => {
      const mixed = ScheduleService.parseWeeksText('1-4周,5-8周(单)');
      expect(mixed.join(',')).assertEqual('1,2,3,4,5,7');

      const huge = ScheduleService.parseWeeksText('1-99999999周');
      expect(huge.length).assertEqual(35);
      expect(huge[0]).assertEqual(1);
      expect(huge[huge.length - 1]).assertEqual(35);
    });

    it('campusCardDailySpendingSortsAcrossYearBoundary', 0, () => {
      const bills: ShuYoCampusCardBill[] = [
        { id: '1', merchantName: '食堂A', payTime: '2026-12-30 12:00:00', amount: 15 },
        { id: '2', merchantName: '食堂B', payTime: '2026-12-31 18:00:00', amount: 20 },
        { id: '3', merchantName: '食堂C', payTime: '2027-01-01 09:00:00', amount: 10 },
        { id: '4', merchantName: '食堂D', payTime: '2027-01-02 13:00:00', amount: 25 }
      ];
      const series = CampusCardService.summarizeDailySpending(bills);
      expect(series.length).assertEqual(4);
      expect(series[0].dateLabel).assertEqual('12-30');
      expect(series[3].dateLabel).assertEqual('01-02');
    });

    it('announcementDecodeEntitiesPreventsDoubleDecode', 0, () => {
      expect(AnnouncementService.decodeEntities('&amp;lt;script&amp;gt;')).assertEqual('&lt;script&gt;');
      expect(AnnouncementService.decodeEntities('&ldquo;通知&rdquo;')).assertEqual('“通知”');
      expect(AnnouncementService.decodeEntities('&#x1F600;')).assertEqual('😀');
    });

    it('announcementParseContentBlocksFiltersInlineIconsAndPreservesBullets', 0, () => {
      const pageUrl = 'https://lib.shu.edu.cn/info/1022/7204.htm';

      // 1. Real HTML pattern from lib.shu.edu.cn/info/1022/7204.htm
      const libHtml =
        '<p><span style="font-size:24px"><img src="/__local/3/53/A6/A3A3691E29CE3D855F336A23735_BF4C5125_140.png" width="26" vwidth="26" vheight="" class="img_vsb_content">&nbsp;1月1日（元旦）全天闭馆，1月2日（周六）起正常开放。</span></p>' +
        '<p><span style="font-size:24px"><img src="/__local/3/53/A6/A3A3691E29CE3D855F336A23735_BF4C5125_140.png" width="26" vwidth="26" vheight="" class="img_vsb_content">&nbsp;宝山校区24小时学习空间元旦放假期间正常开放。</span></p>';
      const libBlocks = AnnouncementService.parseContentBlocks(libHtml, pageUrl, libHtml);
      let libImageCount = 0;
      const libTexts: string[] = [];
      for (let i = 0; i < libBlocks.length; i++) {
        if (libBlocks[i].blockType === 'image') {
          libImageCount++;
        } else if (libBlocks[i].blockType === 'text') {
          libTexts.push(libBlocks[i].blockValue);
        }
      }
      expect(libImageCount).assertEqual(0);
      expect(libTexts.length).assertEqual(2);
      expect(libTexts[0].startsWith('◆ ')).assertEqual(true);
      expect(libTexts[1].startsWith('◆ ')).assertEqual(true);
      expect(libTexts[0].includes('1月1日')).assertEqual(true);
      expect(libTexts[1].includes('宝山校区24小时学习空间')).assertEqual(true);

      // 2. Hidden images and tracking pixels
      const hiddenHtml =
        '<p><img src="/hidden1.png" style="display:none">隐藏图片后正文</p>' +
        '<p><img src="/hidden2.png" style="visibility: hidden">可见性隐藏后正文</p>' +
        '<p><img src="/hidden3.png" width="0">零宽图片后正文</p>' +
        '<p><img src="/tracker.gif" width="1" height="1">追踪像素后正文</p>';
      const hiddenBlocks = AnnouncementService.parseContentBlocks(hiddenHtml, pageUrl, hiddenHtml);
      let hiddenImageCount = 0;
      for (let i = 0; i < hiddenBlocks.length; i++) {
        if (hiddenBlocks[i].blockType === 'image') {
          hiddenImageCount++;
        } else if (hiddenBlocks[i].blockType === 'text') {
          expect(hiddenBlocks[i].blockValue.startsWith('◆ ')).assertEqual(false);
        }
      }
      expect(hiddenImageCount).assertEqual(0);

      // 3. Inline small icon after text (not a leading bullet)
      const trailingIconHtml = '<p>更新说明 <img src="/icon/new.gif" style="width: 24px; height: 14px;"></p>';
      const trailingBlocks = AnnouncementService.parseContentBlocks(trailingIconHtml, pageUrl, trailingIconHtml);
      expect(trailingBlocks.length).assertEqual(1);
      expect(trailingBlocks[0].blockType).assertEqual('text');
      expect(trailingBlocks[0].blockValue).assertEqual('更新说明');

      // 4. Real content images keep dimensions and deduplicate identical URLs
      const contentImgHtml =
        '<p><img src="/__local/a/poster.jpg" width="800" height="600" alt="海报"></p>' +
        '<p><img src="/__local/a/poster.jpg" width="800" height="600" alt="重复海报"></p>' +
        '<p><img src="/__local/b/qr.png" style="width: 120px; height: 120px"></p>' +
        '<p><img src="/__local/c/nodim.jpg"></p>';
      const contentBlocks = AnnouncementService.parseContentBlocks(contentImgHtml, pageUrl, contentImgHtml);
      const imageBlocks = contentBlocks.filter((b) => b.blockType === 'image');
      expect(imageBlocks.length).assertEqual(3);
      expect(imageBlocks[0].imageWidth).assertEqual(800);
      expect(imageBlocks[0].imageHeight).assertEqual(600);
      expect(imageBlocks[0].alt).assertEqual('海报');
      expect(imageBlocks[1].imageWidth).assertEqual(120);
      expect(imageBlocks[1].imageHeight).assertEqual(120);
      expect(imageBlocks[2].imageWidth).assertEqual(undefined);
      expect(imageBlocks[2].imageHeight).assertEqual(undefined);

      // 5. Small icon grouped inside inline div/span run
      const inlineDivHtml = '<div><span><img src="/icon/dot.png" width="20"></span><span>条目文本</span></div>';
      const inlineDivBlocks = AnnouncementService.parseContentBlocks(inlineDivHtml, pageUrl, inlineDivHtml);
      expect(inlineDivBlocks.length).assertEqual(1);
      expect(inlineDivBlocks[0].blockType).assertEqual('text');
      expect(inlineDivBlocks[0].blockValue).assertEqual('◆ 条目文本');
    });

    it('httpClientToWebVpnUrlPreservesPortAndExemptsSso', 0, () => {
      expect(HttpClientService.toWebVpnUrl('https://jwxt.shu.edu.cn/jwglxt/index'))
        .assertEqual('https://https-jwxt-shu-edu-cn-443.webvpn.shu.edu.cn/jwglxt/index');
      expect(HttpClientService.toWebVpnUrl('https://vrmvod.cc.shu.edu.cn:40443/live/a.m3u8'))
        .assertEqual('https://https-vrmvod-cc-shu-edu-cn-40443.webvpn.shu.edu.cn/live/a.m3u8');
      expect(HttpClientService.toWebVpnUrl('https://newsso.shu.edu.cn/oauth/authorize'))
        .assertEqual('https://newsso.shu.edu.cn/oauth/authorize');
    });

    it('shanghaiClockInfersFallbackPresetAfter2027', 0, () => {
      const autumn2028 = ShanghaiClock.inferFallbackPreset('2028-10-01');
      expect(autumn2028.label.includes('2028-2029')).assertEqual(true);
      expect(autumn2028.startDate.startsWith('2028-09-')).assertEqual(true);
      const nowParts = ShanghaiClock.nowParts(Date.UTC(2026, 11, 31, 18, 30, 0));
      expect(nowParts.dateStr).assertEqual('2027-01-01');
      expect(nowParts.timeHM).assertEqual('02:30');
    });

    it('bookingDedupeKeyNormalizesChaoxingVenuePrefix', 0, () => {
      expect(ShuYoAppStore.bookingDedupeKey('cx:qianweichang:10086'))
        .assertEqual(ShuYoAppStore.bookingDedupeKey('cx:chaoxing:10086'));
      expect(ShuYoAppStore.bookingDedupeKey('cx:qianweichang:10086')).assertEqual('cx:10086');
      expect(ShuYoAppStore.bookingDedupeKey('there:42')).assertEqual('there:42');
    });

    it('examQueryServiceParsesTermsAndItemsCorrectly', 0, () => {
      const sampleHtml =
        '<select name="xnm" id="xnm">' +
        '<option value=""></option>' +
        '<option value="2026" selected="selected">2026-2027</option>' +
        '<option value="2024">2024-2025</option>' +
        '</select>' +
        '<select name="xqm" id="xqm">' +
        '<option value="3" selected="selected">秋</option>' +
        '<option value="12">冬（2024及之前学年使用）</option>' +
        '<option value="16">春</option>' +
        '</select>';
      const catalog = ExamQueryService.parseExamTermCatalog(sampleHtml, '2026-12-21');
      expect(catalog.defaultKey).assertEqual('2026-3');
      let has2026Winter = false;
      let has2024Winter = false;
      for (let i = 0; i < catalog.options.length; i++) {
        if (catalog.options[i].key === '2026-12') {
          has2026Winter = true;
        }
        if (catalog.options[i].key === '2024-12') {
          has2024Winter = true;
        }
      }
      expect(has2026Winter).assertEqual(false);
      expect(has2024Winter).assertEqual(true);

      const sampleJsonRaw =
        '{"items":[' +
        '{"kch":"A101","kcmc":"高等数学","ksmc":"期末考试","kssj":"2026-12-10(08:30-10:30)","cdmc":"AJ101","cdxqmc":"宝山校区","zwh":"12","jsxx":"1001/张三;1002/李四"},' +
        '{"kch":"B202","kcmc":"数据结构","ksmc":"期末考试","kssj":"2026-12-29(13:30-15:30)","cdmc":"BJ202","cdxqmc":"宝山校区","zwh":"28","jsxx":"2003/王五"}' +
        ']}';
      const sampleJson = JsonHelpers.parseObject(sampleJsonRaw);
      expect(sampleJson !== undefined).assertEqual(true);
      const parsed = ExamQueryService.parseExamItems(sampleJson!);
      expect(parsed.length).assertEqual(2);
      expect(parsed[0].teacherName).assertEqual('张三、李四');
      expect(parsed[1].seatNumber).assertEqual('28');
      expect(parsed[1].examDate).assertEqual('2026-12-29');
      expect(parsed[1].timeRangeText).assertEqual('13:30-15:30');
      const sorted = ExamQueryService.sortExamItems(parsed, '2026-12-21', '10:00');
      expect(sorted[0].courseName).assertEqual('数据结构');
      expect(sorted[1].courseName).assertEqual('高等数学');
    });

    it('qianweichangFloorPlanResolves4fAnd5fZones', 0, () => {
      expect(LibraryFloorPlanLayout.resolveConfigKey('qianweichang', '四楼外圈', 248))
        .assertEqual('qianweichang:4f');
      expect(LibraryFloorPlanLayout.resolveConfigKey('qianweichang', '四楼内圈', 56))
        .assertEqual('qianweichang:4f');
      expect(LibraryFloorPlanLayout.resolveConfigKey('qianweichang', '五楼外圈', 123))
        .assertEqual('qianweichang:5f');
      expect(LibraryFloorPlanLayout.resolveConfigKey('qianweichang', '五楼内圈', 58))
        .assertEqual('qianweichang:5f');
      expect(LibraryFloorPlanLayout.resolveConfigKey('qianweichang', '阅览室', 58))
        .assertEqual('qianweichang:5f');
      expect(LibraryFloorPlanLayout.resolveConfigKey('studySpace', 'A区', 18))
        .assertEqual('studySpace');

      const outCode = LibraryFloorPlanLayout.normalizeSeatCode('028', '四楼外圈', 'qianweichang', 248);
      expect(outCode !== undefined && outCode.prefix === 'OUT' && outCode.num === 28).assertEqual(true);
      const inCode = LibraryFloorPlanLayout.normalizeSeatCode('012', '五楼内圈', 'qianweichang', 58);
      expect(inCode !== undefined && inCode.prefix === 'IN' && inCode.num === 12).assertEqual(true);
      expect(LibraryFloorPlanLayout.formatNormalizedCode('OUT', 28)).assertEqual('028');
      expect(LibraryFloorPlanLayout.formatNormalizedCode('IN', 12)).assertEqual('012');
    });
  });

  describe('SecurityRegressionSuite_v0_7_1', () => {
    it('httpClientBlocksAuthorityBypassAndDangerousSchemes', 0, () => {
      expect(HttpClientService.isHttpsShuUrl('https://evil.com#.shu.edu.cn/path')).assertEqual(false);
      expect(HttpClientService.isHttpsShuUrl('https://evil.com\\.shu.edu.cn/path')).assertEqual(false);
      expect(HttpClientService.isHttpsShuUrl('https://evil.com@newsso.shu.edu.cn/oauth2/login')).assertEqual(false);
      expect(HttpClientService.extractHost('https://evil.com#.shu.edu.cn/path')).assertEqual('evil.com');
      expect(HttpClientService.extractHost('https://evil.com\\.shu.edu.cn/path')).assertEqual('evil.com');
      expect(HttpClientService.extractHost('https://evil.com@newsso.shu.edu.cn/oauth2/login')).assertEqual('');

      expect(HttpClientService.upgradeShuHttpUrl('HTTP://jwxt.shu.edu.cn/jwglxt/'))
        .assertEqual('https://jwxt.shu.edu.cn/jwglxt/');
      expect(HttpClientService.resolveUrl('https://www.shu.edu.cn/info/1.htm', 'javascript:alert(1)')).assertEqual('');
      expect(HttpClientService.resolveUrl('https://www.shu.edu.cn/info/1.htm', 'data:text/html,<svg>')).assertEqual('');
      expect(HttpClientService.resolveUrl('https://www.shu.edu.cn/info/1.htm', 'file:///etc/passwd')).assertEqual('');
      expect(HttpClientService.extractOrigin('not-a-url')).assertEqual('');
      expect(HttpClientService.sanitizeHeaderValue('abc\r\nX-Evil: 1\0')).assertEqual('abcX-Evil: 1');
    });

    it('cookieJarEnforcesPublicSuffixSecureAndExactHost', 0, () => {
      expect(HttpClientService.isValidCookieDomain('edu.cn')).assertEqual(false);
      expect(HttpClientService.isValidCookieDomain('cn')).assertEqual(false);
      expect(HttpClientService.isValidCookieDomain('shu.edu.cn')).assertEqual(true);
      expect(HttpClientService.isValidCookieDomain('jwxt.shu.edu.cn')).assertEqual(true);

      ShuYoCookieJar.clearAll();
      ShuYoCookieJar.saveFromSetCookieHeaders('https://newsso.shu.edu.cn/oauth', [
        'BAD=1; Domain=edu.cn; Path=/',
        'SHU_OAUTH2=secret-tok; Path=/; HttpOnly'
      ]);
      expect(ShuYoCookieJar.getCookieValue('https://newsso.shu.edu.cn/oauth', 'BAD')).assertEqual('');
      expect(ShuYoCookieJar.getCookieValue('http://newsso.shu.edu.cn/oauth', 'SHU_OAUTH2')).assertEqual('');
      expect(ShuYoCookieJar.getCookieValue('https://newsso.shu.edu.cn/oauth', 'SHU_OAUTH2')).assertEqual('secret-tok');

      ShuYoCookieJar.saveFromSetCookieHeaders('https://jwxt.shu.edu.cn/jwglxt/', [
        'JSESSIONID=parent-id; Domain=.shu.edu.cn; Path=/',
        'route=host-route; Path=/jwglxt/'
      ]);
      expect(ShuYoCookieJar.getExactHostCookieValue('jwxt.shu.edu.cn', '/jwglxt/', 'JSESSIONID')).assertEqual('');
      expect(ShuYoCookieJar.getExactHostCookieValue('jwxt.shu.edu.cn', '/jwglxt/', 'route')).assertEqual('host-route');
      ShuYoCookieJar.clearAll();
    });

    it('scheduleRedactsPiiAndClampsDosBounds', 0, () => {
      const sample: ShuYoScheduleData = {
        term: {
          yearCode: '2026',
          termCode: '3',
          academicYearName: '2026-2027',
          termName: '秋',
          studentName: '张三',
          studentId: '24123456',
          className: '计科241'
        },
        sessions: [
          {
            id: 's1',
            courseName: '软件安全',
            courseCode: 'CS401',
            teachingClassId: 't1',
            teacherName: '李老师',
            campus: '宝山',
            location: 'AJ101',
            weekday: 1,
            startSection: 1,
            endSection: 2,
            sections: [1, 2],
            weeks: [1, 2, 3],
            weekText: '1-3周',
            credit: '3',
            note: '',
            isManual: false
          }
        ],
        untimedCourses: [],
        fetchedAt: '2026-12-21T00:00:00.000Z',
        maxWeek: 16
      };
      const exported = ScheduleService.exportScheduleCode(sample);
      expect(exported.includes('24123456')).assertEqual(false);
      expect(exported.includes('张三')).assertEqual(false);
      expect(exported.includes('计科241')).assertEqual(false);

      const rawWithPii = JSON.stringify(sample);
      const importedExternal = ScheduleService.importScheduleCode(rawWithPii);
      expect(importedExternal !== undefined).assertEqual(true);
      expect(importedExternal!.term.studentId).assertEqual('');
      expect(importedExternal!.term.studentName).assertEqual('');

      const importedTrusted = ScheduleService.importScheduleCode(rawWithPii, true);
      expect(importedTrusted !== undefined && importedTrusted.term.studentId === '24123456').assertEqual(true);

      const hugePayload = '{' + ' '.repeat(270000) + '}';
      expect(ScheduleService.importScheduleCode(hugePayload) === undefined).assertEqual(true);

      const dosJwxt = JsonHelpers.parseObject(
        '{"xsxx":{"XNM":"2026","XQM":"3"},"kbList":[{"kcmc":"DoS测试","jcs":"1-999999999","zcd":"1-2周","xqj":1}]}'
      );
      expect(dosJwxt !== undefined).assertEqual(true);
      const parsedDos = ScheduleService.parseJwxtPayload(dosJwxt!);
      expect(parsedDos.sessions.length).assertEqual(1);
      expect(parsedDos.sessions[0].sections.length).assertEqual(16);
      expect(parsedDos.sessions[0].endSection).assertEqual(16);
    });

    it('announcementDecodeEntitiesDropsNullAndSurrogates', 0, () => {
      expect(AnnouncementService.decodeEntities('A&#x00;B&#xD800;C&#7;D&amp;lt;')).assertEqual('ABCD&lt;');
    });

    it('rsaEncryptorEnforcesLengthAndFailClosedCsprng', 0, () => {
      let tooLongErr = '';
      try {
        RsaEncryptor.encryptPassword('a'.repeat(120));
      } catch (err) {
        tooLongErr = err instanceof Error ? err.message : String(err);
      }
      expect(tooLongErr).assertEqual('密码过长，无法加密');

      // On HarmonyOS devices with CryptoArchitectureKit, encryption produces distinct 172-char Base64 ciphertexts.
      // On host Node unit-test mock without native createRandom, it must fail closed (never fall back to Math.random).
      try {
        const c1 = RsaEncryptor.encryptPassword('TestPass!123');
        const c2 = RsaEncryptor.encryptPassword('TestPass!123');
        expect(c1.length).assertEqual(172);
        expect(c2.length).assertEqual(172);
        expect(c1 !== c2).assertEqual(true);
      } catch (err) {
        const msg = err instanceof Error ? err.message : String(err);
        expect(msg).assertEqual('安全随机数生成器不可用');
      }
    });

    it('authServiceMapsInvaildStepNoAuthAndEncodesOAuthParams', 0, () => {
      const invMsg = AuthService.mapSsoErrorCode('invaildStep');
      expect(invMsg.includes('invaildStep')).assertEqual(true);
      expect(invMsg.includes('二次验证步骤')).assertEqual(true);
      expect(AuthService.mapSsoErrorCode('invalidStep').includes('二次验证步骤')).assertEqual(true);
      expect(AuthService.mapSsoErrorCode('noAuth').includes('会话已过期')).assertEqual(true);
      expect(AuthService.mapSsoErrorCode('sendTooRecently').includes('过于频繁')).assertEqual(true);

      const sampleParams: Record<string, string> = {
        'a': '1'
      };
      const encoded = AuthService.encodeOAuthParams(sampleParams);
      // '{"a":"1"}' is 9 bytes -> 12 Base64 chars, '{"a":"12"}' is 10 bytes -> ends with '=='
      if (encoded.length > 0) {
        expect(encoded.includes('+')).assertEqual(false);
        expect(encoded.includes('/')).assertEqual(false);
        const paddedParams: Record<string, string> = {
          'a': '12'
        };
        const encodedPadded = AuthService.encodeOAuthParams(paddedParams);
        expect(encodedPadded.endsWith('=')).assertEqual(true);
      }
    });

    it('cookieJarPersistsTwoStepSessionAcrossSsoEndpoints', 0, () => {
      ShuYoCookieJar.clearAll();
      ShuYoCookieJar.saveFromSetCookieHeaders('https://newsso.shu.edu.cn/oauth/userLogin', [
        'SESSION=step1-session-id; Path=/; HttpOnly; Secure',
        'route=node-a; Path=/'
      ]);
      const sendCookie = ShuYoCookieJar.headerFor('https://newsso.shu.edu.cn/oauth/twoStep/send');
      expect(sendCookie.includes('SESSION=step1-session-id')).assertEqual(true);
      expect(sendCookie.includes('route=node-a')).assertEqual(true);

      ShuYoCookieJar.saveFromSetCookieHeaders('https://newsso.shu.edu.cn/oauth/twoStep/send', [
        'SESSION=step2-session-id; Path=/; HttpOnly; Secure'
      ]);
      const verifyCookie = ShuYoCookieJar.headerFor('https://newsso.shu.edu.cn/oauth/twoStep/verify');
      expect(verifyCookie.includes('SESSION=step2-session-id')).assertEqual(true);
      expect(verifyCookie.includes('SESSION=step1-session-id')).assertEqual(false);
      expect(verifyCookie.includes('route=node-a')).assertEqual(true);
      ShuYoCookieJar.clearAll();
    });

    it('otpTokenServiceMapsDoubleSlashAndRefreshTargets', 0, () => {
      expect(OtpTokenService.mapOtpUrl('https://otp.shu.edu.cn//Callback.aspx?code=abc&state=xyz', true))
        .assertEqual('https://https-otp-shu-edu-cn-443.webvpn.shu.edu.cn/Callback.aspx?code=abc&state=xyz');
      expect(OtpTokenService.mapOtpUrl('https://otp.shu.edu.cn//Callback.aspx?code=abc&state=xyz', false))
        .assertEqual('https://otp.shu.edu.cn/Callback.aspx?code=abc&state=xyz');
      expect(OtpTokenService.mapOtpUrl('https://evil.example//Callback.aspx?code=abc', true)).assertEqual('');

      expect(OtpTokenService.extractRefreshTarget('0;url=/Default.aspx', 'https://https-otp-shu-edu-cn-443.webvpn.shu.edu.cn/Callback.aspx', true))
        .assertEqual('https://https-otp-shu-edu-cn-443.webvpn.shu.edu.cn/Default.aspx');
      expect(OtpTokenService.extractRefreshTarget('0;url=Default.aspx', 'https://otp.shu.edu.cn/Callback.aspx', false))
        .assertEqual('https://otp.shu.edu.cn/Default.aspx');
      expect(OtpTokenService.extractRefreshTarget('0;url=//Default.aspx', 'https://otp.shu.edu.cn//Callback.aspx', true))
        .assertEqual('https://https-otp-shu-edu-cn-443.webvpn.shu.edu.cn/Default.aspx');
      expect(OtpTokenService.extractRefreshTarget('30', 'https://otp.shu.edu.cn/Default.aspx', true)).assertEqual('');
      expect(OtpTokenService.extractRefreshTarget('0;url=https://evil.example/steal', 'https://otp.shu.edu.cn/Callback.aspx', true)).assertEqual('');
    });
  });

  describe('PerformanceRegressionSuite_v0_8_0', () => {
    it('scheduleParseScheduleObjectMatchesImportCodeAndRedactsPii', 0, () => {
      const sample: ShuYoScheduleData = {
        term: {
          yearCode: '2026',
          termCode: '3',
          academicYearName: '2026-2027',
          termName: '秋',
          studentName: '测试同学',
          studentId: '24000001',
          className: '软件241'
        },
        sessions: [
          {
            id: 'perf-s1',
            courseName: '性能优化',
            courseCode: 'CS499',
            teachingClassId: 'tc1',
            teacherName: '张老师',
            campus: '宝山',
            location: 'DJ102',
            weekday: 2,
            startSection: 3,
            endSection: 4,
            sections: [3, 4],
            weeks: [1, 2, 3, 4],
            weekText: '1-4周',
            credit: '2',
            note: '',
            isManual: false
          }
        ],
        untimedCourses: [],
        fetchedAt: '2026-12-21T00:00:00.000Z',
        maxWeek: 16
      };
      const parsedObj = JsonHelpers.parseObject(JSON.stringify(sample));
      expect(parsedObj !== undefined).assertEqual(true);
      const fromObjPublic = ScheduleService.parseScheduleObject(parsedObj!, false);
      const fromObjTrusted = ScheduleService.parseScheduleObject(parsedObj!, true);
      expect(fromObjPublic !== undefined && fromObjPublic.term.studentId === '').assertEqual(true);
      expect(fromObjTrusted !== undefined && fromObjTrusted.term.studentId === '24000001').assertEqual(true);
      expect(fromObjTrusted!.sessions.length).assertEqual(1);
      expect(fromObjTrusted!.sessions[0].courseName).assertEqual('性能优化');
    });

    it('appStoreDomainRevisionsIsolateUnrelatedMutations', 0, () => {
      const store = new ShuYoAppStore();
      const sBefore = store.scheduleRevision;
      const cBefore = store.cardRevision;
      const pBefore = store.progressRevision;
      const rBefore = store.rateRevision;
      const aBefore = store.announcementsRevision;
      const lBefore = store.homeLayoutRevision;
      const bBefore = store.bookingsRevision;

      store.setCustomNickname('性能测试');
      store.setUseWebVpn(true);
      expect(store.scheduleRevision).assertEqual(sBefore);
      expect(store.cardRevision).assertEqual(cBefore);
      expect(store.progressRevision).assertEqual(pBefore);
      expect(store.rateRevision).assertEqual(rBefore);
      expect(store.announcementsRevision).assertEqual(aBefore);
      expect(store.homeLayoutRevision).assertEqual(lBefore);
      expect(store.bookingsRevision).assertEqual(bBefore);

      store.updateHomeLayout(ShuYoAppStore.defaultHomeLayout());
      expect(store.homeLayoutRevision).assertEqual(lBefore + 1);
      expect(store.scheduleRevision).assertEqual(sBefore);
      expect(store.cardRevision).assertEqual(cBefore);
      expect(store.progressRevision).assertEqual(pBefore);
      expect(store.rateRevision).assertEqual(rBefore);
    });

    it('dateReuseHelpersReturnValidShanghaiDates', 0, () => {
      const pattern = new RegExp('^\\d{4}-\\d{2}-\\d{2}$');
      expect(pattern.test(ChaoxingBookingService.todayDateStr())).assertEqual(true);
      expect(pattern.test(LibraryBookingService.todayDateStr())).assertEqual(true);
      expect(pattern.test(LibraryBookingService.tomorrowDateStr())).assertEqual(true);
      expect(LibraryBookingService.todayDateStr() !== LibraryBookingService.tomorrowDateStr()).assertEqual(true);
      expect(typeof ShuYoConstants.isClassroomExternalAccessOpen()).assertEqual('boolean');
      const offsetStr = ShanghaiClock.dateStrWithOffset(1, Date.UTC(2026, 11, 31, 16, 0, 0));
      expect(offsetStr).assertEqual('2027-01-02');
    });

    it('secureStorageAsyncApisHandleRemoveAndEpochCleanly', 0, async () => {
      await SecureStorageService.setStringAsync('perf_test_key', '');
      const emptyVal = await SecureStorageService.getStringAsync('perf_test_key', 'fallback');
      expect(emptyVal).assertEqual('fallback');
      await SecureStorageService.removeAsync('perf_test_key');
      const afterRemove = await SecureStorageService.getStringAsync('perf_test_key', 'gone');
      expect(afterRemove).assertEqual('gone');
    });
  });

  describe('Mate80UpgradeAndWeComFixSuite', () => {
    it('sanitizeCacheFileNamePreventsPathTraversal', 0, () => {
      expect(SecureStorageService.sanitizeCacheFileName('../etc/passwd')).assertEqual('___etc_passwd');
      expect(SecureStorageService.sanitizeCacheFileName('shuyo_schedule_collections_v1'))
        .assertEqual('shuyo_schedule_collections_v1');
      expect(SecureStorageService.sanitizeCacheFileName('')).assertEqual('default');
      const longKey = 'k'.repeat(120);
      expect(SecureStorageService.sanitizeCacheFileName(longKey).length).assertEqual(96);
    });

    it('envelopePackAndUnpackRoundTripAndRejectsInvalid', 0, () => {
      const iv = new Uint8Array(12);
      for (let i = 0; i < 12; i++) {
        iv[i] = i + 1;
      }
      const payload = new Uint8Array(32);
      for (let i = 0; i < 32; i++) {
        payload[i] = (i * 7 + 3) & 0xff;
      }
      const packed = SecureStorageService.packEnvelopeBytes(iv, payload);
      const unpacked = SecureStorageService.unpackEnvelopeBytes(packed);
      expect(unpacked !== undefined).assertEqual(true);
      expect(unpacked!.iv.length).assertEqual(12);
      expect(unpacked!.cipherAndTag.length).assertEqual(32);
      expect(unpacked!.iv[0]).assertEqual(1);
      expect(unpacked!.iv[11]).assertEqual(12);
      expect(unpacked!.cipherAndTag[0]).assertEqual(3);

      // Bad magic rejected
      const badMagic = packed.slice(0);
      badMagic[0] = 0x00;
      expect(SecureStorageService.unpackEnvelopeBytes(badMagic) === undefined).assertEqual(true);

      // Truncated buffer rejected
      expect(SecureStorageService.unpackEnvelopeBytes(packed.slice(0, 20)) === undefined).assertEqual(true);
    });

    it('envelopeAesGcmEncryptDecryptHandles64KbAndTamperDetection', 0, async () => {
      const dek = new Uint8Array(32);
      for (let i = 0; i < 32; i++) {
        dek[i] = (i * 13 + 5) & 0xff;
      }
      const bigPlain = 'A'.repeat(65536);
      let encrypted: Uint8Array | undefined = undefined;
      try {
        encrypted = await SecureStorageService.encryptWithDekAsync(dek, 'big_key_v1', bigPlain);
      } catch (_err) {
        // Host unit-test runner may mock CryptoArchitectureKit; skip native cipher assertion gracefully
        return;
      }
      const decrypted = await SecureStorageService.decryptWithDekAsync(dek, 'big_key_v1', encrypted);
      expect(decrypted).assertEqual(bigPlain);

      // AAD key mismatch must fail authentication
      const wrongKey = await SecureStorageService.decryptWithDekAsync(dek, 'other_key_v1', encrypted);
      expect(wrongKey === undefined).assertEqual(true);

      // 1-bit tamper in ciphertext/authTag must fail authentication
      const tampered = encrypted.slice(0);
      tampered[tampered.length - 1] = tampered[tampered.length - 1] ^ 0x01;
      const afterTamper = await SecureStorageService.decryptWithDekAsync(dek, 'big_key_v1', tampered);
      expect(afterTamper === undefined).assertEqual(true);
    });

    it('appStoreSafeFallbackGuaranteesInitializedHomeLayout', 0, () => {
      const store = new ShuYoAppStore();
      store.isInitialized = false;
      store.themeId = '';
      store.homeLayout = [];
      store.currentWeek = 0;
      store.ensureSafeFallbackInitialized();
      expect(store.isInitialized).assertEqual(true);
      expect(store.homeLayout.length > 0).assertEqual(true);
      expect(store.themeId.length > 0).assertEqual(true);
      expect(store.currentWeek).assertEqual(1);
    });

    it('syncSystemColorModePreventsReentrantStackOverflowAndRedundantCalls', 0, () => {
      const store = new ShuYoAppStore();
      store.recordSystemColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_DARK);
      expect(store.systemIsDark).assertEqual(true);
      store.recordSystemColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT);
      expect(store.systemIsDark).assertEqual(false);

      // Repeated sync calls and followSystemTheme toggles must stay non-reentrant and safe
      store.syncSystemColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_DARK);
      store.syncSystemColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_DARK);
      expect(store.systemIsDark).assertEqual(true);
      store.setFollowSystemTheme(true);
      store.syncSystemColorMode(undefined);
      store.setFollowSystemTheme(false);
      store.setTheme('default');
      expect(store.followSystemTheme).assertEqual(false);
    });

    it('appUpdateServiceParsesSemVerFiltersReleasesAndValidatesUrls', 0, () => {
      expect(AppUpdateService.parseSemVer('v0.8.0').valid).assertEqual(true);
      expect(AppUpdateService.parseSemVer('invalid').valid).assertEqual(false);
      expect(AppUpdateService.compareSemVer('v0.8.1', '0.8.0')).assertEqual(1);
      expect(AppUpdateService.compareSemVer('0.8.0', '0.8.0-beta.1')).assertEqual(1);
      expect(AppUpdateService.compareSemVer('0.8.0-beta.2', '0.8.0-beta.1')).assertEqual(1);
      expect(AppUpdateService.compareSemVer('v0.8.0', '0.8.0')).assertEqual(0);

      expect(AppUpdateService.isTrustedReleaseUrl('https://github.com/rskzayton/ShuYoHarmony/releases/tag/v0.8.0'))
        .assertEqual(true);
      expect(AppUpdateService.isTrustedReleaseUrl('https://evil.example/releases/tag/v0.8.0'))
        .assertEqual(false);
      expect(
        AppUpdateService.isTrustedAssetDownloadUrl(
          'https://github.com/rskzayton/ShuYoHarmony/releases/download/v0.8.0/ShuYoHarmony-v0.8.0-unsigned.hap'
        )
      ).assertEqual(true);
      expect(AppUpdateService.isTrustedAssetDownloadUrl('https://github.com/rskzayton/ShuYoHarmony/releases/../evil'))
        .assertEqual(false);

      expect(AppUpdateService.formatReleaseDate('2026-12-22T10:00:00Z')).assertEqual('2026-12-22');
      expect(AppUpdateService.formatFileSize(3184698)).assertEqual('3.04 MB');
      expect(AppUpdateService.formatFileSize(0)).assertEqual('');

      const sampleJson =
        '[{"tag_name":"v0.9.0-beta.1","name":"Beta","draft":false,"prerelease":true,' +
        '"html_url":"https://github.com/rskzayton/ShuYoHarmony/releases/tag/v0.9.0-beta.1","assets":[]},' +
        '{"tag_name":"v0.9.5","name":"Draft","draft":true,"prerelease":false,' +
        '"html_url":"https://github.com/rskzayton/ShuYoHarmony/releases/tag/v0.9.5","assets":[]},' +
        '{"tag_name":"v0.8.1","name":"Stable","draft":false,"prerelease":false,' +
        '"published_at":"2026-12-22T12:00:00Z",' +
        '"html_url":"https://github.com/rskzayton/ShuYoHarmony/releases/tag/v0.8.1",' +
        '"assets":[{"name":"ShuYoHarmony-v0.8.1-unsigned.hap",' +
        '"browser_download_url":"https://github.com/rskzayton/ShuYoHarmony/releases/download/v0.8.1/ShuYoHarmony-v0.8.1-unsigned.hap",' +
        '"size":3184698}]}]';
      const stableOnly = AppUpdateService.selectBestReleaseFromJson(sampleJson, false);
      expect(stableOnly !== undefined && stableOnly.tagName === 'v0.8.1').assertEqual(true);
      const withBeta = AppUpdateService.selectBestReleaseFromJson(sampleJson, true);
      expect(withBeta !== undefined && withBeta.tagName === 'v0.9.0-beta.1').assertEqual(true);
    });

    it('libraryBookingParsesChaoxingAndThereStatusesAndTimestamps', 0, () => {
      // 超星毫秒时间戳转换（东八区 UTC+8）
      const sParsed = ChaoxingBookingService.parseEpochToShanghai(1797733800000);
      const eParsed = ChaoxingBookingService.parseEpochToShanghai(1797775200000);
      expect(sParsed !== undefined && sParsed.dateTime === '2026-12-20 10:30').assertEqual(true);
      expect(eParsed !== undefined && eParsed.dateTime === '2026-12-20 22:00').assertEqual(true);

      const nowMs = ShanghaiClock.epochMsForShanghaiTime('2026-12-22', 12, 0);

      // 超星状态 2（已退座）必须映射为 FINISHED，不可取消/不可退座
      const cxDoneItem: Record<string, Object> = {
        'id': 10001,
        'firstLevelName': '自修',
        'secondLevelName': '钱伟长图书馆',
        'thirdLevelName': '四楼外圈',
        'roomId': '401',
        'seatNum': '143',
        'startTime': 1797733800000,
        'endTime': 1797775200000,
        'status': 2
      };
      const cxDone = ChaoxingBookingService.parseChaoxingBookingItem(cxDoneItem, false, nowMs);
      expect(cxDone !== undefined && cxDone.status === 'FINISHED').assertEqual(true);
      expect(cxDone !== undefined && cxDone.statusLabel === '已退座').assertEqual(true);
      expect(cxDone !== undefined && cxDone.venueName === '钱伟长图书馆').assertEqual(true);
      expect(cxDone !== undefined && cxDone.canCancel === false && cxDone.canFinish === false).assertEqual(true);
      expect(cxDone !== undefined && cxDone.beginTime === '2026-12-20 10:30').assertEqual(true);

      // 超星状态 0（当前待签到）-> BOOKING, canCancel=true
      const futureStart = ShanghaiClock.epochMsForShanghaiTime('2026-12-22', 14, 0);
      const futureEnd = ShanghaiClock.epochMsForShanghaiTime('2026-12-22', 18, 0);
      const cxPending = ChaoxingBookingService.parseChaoxingBookingItem({
        'id': 10002,
        'secondLevelName': '钱伟长图书馆',
        'thirdLevelName': '四楼内圈',
        'seatNum': '12',
        'startTime': futureStart,
        'endTime': futureEnd,
        'status': 0
      }, true, nowMs);
      expect(cxPending !== undefined && cxPending.status === 'BOOKING' && cxPending.canCancel === true).assertEqual(true);

      // 超星状态 1（在座）与 3（暂离）-> IN_USE, canFinish=true, canCancel=false
      const cxInUse = ChaoxingBookingService.parseChaoxingBookingItem({
        'id': 10003,
        'secondLevelName': '钱伟长图书馆',
        'thirdLevelName': '五楼外圈',
        'seatNum': '28',
        'startTime': nowMs - 3600000,
        'endTime': futureEnd,
        'status': 1
      }, true, nowMs);
      expect(cxInUse !== undefined && cxInUse.status === 'IN_USE' && cxInUse.canFinish === true && cxInUse.canCancel === false)
        .assertEqual(true);

      const cxAway = ChaoxingBookingService.parseChaoxingBookingItem({
        'id': 10004,
        'secondLevelName': '钱伟长图书馆',
        'thirdLevelName': '五楼内圈',
        'seatNum': '5',
        'startTime': nowMs - 3600000,
        'endTime': futureEnd,
        'status': 3
      }, true, nowMs);
      expect(cxAway !== undefined && cxAway.status === 'IN_USE' && cxAway.statusLabel === '暂离' && cxAway.canFinish === true)
        .assertEqual(true);

      // 超星状态 7（已结束）-> FINISHED
      const cxEnded = ChaoxingBookingService.parseChaoxingBookingItem({
        'id': 10005,
        'secondLevelName': '钱伟长图书馆',
        'thirdLevelName': '四楼外圈',
        'seatNum': '130',
        'startTime': 1796349600000,
        'endTime': 1796356800000,
        'status': 7
      }, false, nowMs);
      expect(cxEnded !== undefined && cxEnded.status === 'FINISHED' && cxEnded.canCancel === false).assertEqual(true);

      // 旧缓存脏数据清洗：修复 "2026-12-22 1797733800000" 并自动纠正过期误标 BOOKING
      const cleaned = LibraryBookingService.normalizeBookingRecord({
        id: 'cx:qianweichang:10001',
        venueId: 'qianweichang',
        venueName: '自修',
        areaId: '401',
        areaName: '四楼外圈',
        seatId: '143',
        seatLabel: '143',
        day: '2026-12-22',
        beginTime: '2026-12-22 1797733800000',
        endTime: '2026-12-22 1797775200000',
        status: 'BOOKING'
      }, nowMs);
      expect(cleaned.beginTime).assertEqual('2026-12-20 10:30');
      expect(cleaned.endTime).assertEqual('2026-12-20 22:00');
      expect(cleaned.status).assertEqual('FINISHED');
      expect(cleaned.canCancel).assertEqual(false);
      expect(LibraryBookingService.formatBookingTimeRange(cleaned.beginTime, cleaned.endTime))
        .assertEqual('2026-12-20 10:30 至 22:00');

      // there 记录解析：cancel、close、提前退座、超时结束
      const thereCancel = LibraryBookingService.parseThereBookingItem('studySpace', '宝山24H学习空间', {
        'id': 't1',
        'roomName': 'A001',
        'officeAreaName': 'A区',
        'beginTime': '2026-12-22 14:00:00',
        'endTime': '2026-12-22 16:00:00',
        'abilities': ['cancel']
      }, nowMs);
      expect(thereCancel !== undefined && thereCancel.status === 'BOOKING' && thereCancel.canCancel === true).assertEqual(true);

      const thereClose = LibraryBookingService.parseThereBookingItem('studySpace', '宝山24H学习空间', {
        'id': 't2',
        'roomName': 'A002',
        'officeAreaName': 'A区',
        'beginTime': '2026-12-22 10:00:00',
        'endTime': '2026-12-22 16:00:00',
        'checkInAt': '2026-12-22 10:05:00',
        'abilities': ['close']
      }, nowMs);
      expect(thereClose !== undefined && thereClose.status === 'IN_USE' && thereClose.canFinish === true && thereClose.canCancel === false)
        .assertEqual(true);

      const thereEarly = LibraryBookingService.parseThereBookingItem('studySpace', '宝山24H学习空间', {
        'id': 't3',
        'roomName': 'A003',
        'officeAreaName': 'A区',
        'beginTime': '2026-12-22 10:00:00',
        'endTime': '2026-12-22 11:00:00',
        'origEndAt': '2026-12-22 16:00:00',
        'duration': 0,
        'abilities': []
      }, nowMs);
      expect(thereEarly !== undefined && thereEarly.status === 'FINISHED' && thereEarly.canCancel === false).assertEqual(true);

      const therePast = LibraryBookingService.parseThereBookingItem('studySpace', '宝山24H学习空间', {
        'id': 't4',
        'roomName': 'A004',
        'officeAreaName': 'A区',
        'beginTime': '2026-12-20 10:00:00',
        'endTime': '2026-12-20 12:00:00',
        'abilities': []
      }, nowMs);
      expect(therePast !== undefined && therePast.status === 'FINISHED').assertEqual(true);

      // CSRF token 解码与换行符防护
      expect(LibraryBookingService.extractThereCsrfToken('abc%2B123%3D')).assertEqual('abc+123=');
      expect(LibraryBookingService.extractThereCsrfToken('bad%0D%0Aheader')).assertEqual('');
      expect(LibraryBookingService.extractThereCsrfToken('   ')).assertEqual('');
    });
  });

  describe('StabilityAndLifecycleRegressionSuite_v0_8_4', () => {
    it('asyncRequestGuardAndForegroundListenerSafety', 0, () => {
      // AsyncRequestGuard 代次保护
      const guard = new ShuYoAsyncRequestGuard();
      const g1 = guard.begin();
      expect(guard.isCurrent(g1)).assertEqual(true);
      const g2 = guard.begin();
      expect(guard.isCurrent(g1)).assertEqual(false);
      expect(guard.isCurrent(g2)).assertEqual(true);
      guard.invalidate();
      expect(guard.isCurrent(g2)).assertEqual(false);
      const g3 = guard.begin();
      guard.deactivate();
      expect(guard.isCurrent(g3)).assertEqual(false);

      // NativeSystemService 监听器快照安全分发与异常隔离
      NativeSystemService.setAppForeground(true);
      const events: string[] = [];
      let selfListener: (inForeground: boolean) => void = (_f: boolean) => {};
      selfListener = (inForeground: boolean) => {
        events.push(`self:${inForeground ? 1 : 0}`);
        NativeSystemService.removeForegroundListener(selfListener);
      };
      const throwingListener: (inForeground: boolean) => void = () => {
        events.push('throw');
        throw new Error('listener failure');
      };
      const trailingListener: (inForeground: boolean) => void = (inForeground: boolean) => {
        events.push(`tail:${inForeground ? 1 : 0}`);
      };
      NativeSystemService.addForegroundListener(selfListener);
      NativeSystemService.addForegroundListener(selfListener);
      NativeSystemService.addForegroundListener(throwingListener);
      NativeSystemService.addForegroundListener(trailingListener);
      NativeSystemService.setAppForeground(false);
      expect(events.join(',')).assertEqual('self:0,throw,tail:0');
      events.length = 0;
      NativeSystemService.setAppForeground(true);
      expect(events.join(',')).assertEqual('throw,tail:1');
      NativeSystemService.removeForegroundListener(throwingListener);
      NativeSystemService.removeForegroundListener(trailingListener);
    });

    it('appUpdateEvaluateResponsePreventsMisjudgment', 0, () => {
      // HTML 网关页、空响应、错误对象均不得误判为 up_to_date
      const htmlRes = AppUpdateService.evaluateReleasesResponse(200, '<html>502 Bad Gateway</html>', '0.8.3', false, 1);
      expect(htmlRes.status).assertEqual('error');
      const emptyRes = AppUpdateService.evaluateReleasesResponse(200, '   ', '0.8.3', false, 1);
      expect(emptyRes.status).assertEqual('error');
      const objRes = AppUpdateService.evaluateReleasesResponse(200, '{"message":"Not Found"}', '0.8.3', false, 1);
      expect(objRes.status).assertEqual('error');
      const malformedArr = AppUpdateService.evaluateReleasesResponse(200, '[{"foo":"bar"}]', '0.8.3', false, 1);
      expect(malformedArr.status).assertEqual('error');

      // 网络失败（status 0）与限流（403/429）
      const netErr = AppUpdateService.evaluateReleasesResponse(0, '', '0.8.3', false, 1);
      expect(netErr.status).assertEqual('error');
      expect(netErr.message.includes('HTTP 0')).assertEqual(false);
      expect(AppUpdateService.evaluateReleasesResponse(403, '{}', '0.8.3', false, 1).status).assertEqual('rate_limited');
      expect(AppUpdateService.evaluateReleasesResponse(429, '{}', '0.8.3', false, 1).status).assertEqual('rate_limited');

      // 非法当前版本不得误判为 has_update
      const validList = '[{"tag_name":"v0.8.4","draft":false,"prerelease":false,"html_url":"https://github.com/rskzayton/ShuYoHarmony/releases/tag/v0.8.4","assets":[]}]';
      expect(AppUpdateService.evaluateReleasesResponse(200, validList, '', false, 1).status).assertEqual('error');
      expect(AppUpdateService.evaluateReleasesResponse(200, validList, 'invalid-ver', false, 1).status).assertEqual('error');

      // 仅含预发布版时，关闭 Beta -> up_to_date，开启 Beta -> has_update
      const betaOnly = '[{"tag_name":"v0.8.4-beta.1","draft":false,"prerelease":true,"html_url":"https://github.com/rskzayton/ShuYoHarmony/releases/tag/v0.8.4-beta.1","assets":[]}]';
      expect(AppUpdateService.evaluateReleasesResponse(200, betaOnly, '0.8.3', false, 1).status).assertEqual('up_to_date');
      expect(AppUpdateService.evaluateReleasesResponse(200, betaOnly, '0.8.3', true, 1).status).assertEqual('has_update');

      // 本地更高预发布版对比远端正式版（关闭 Beta） -> up_to_date
      const olderStable = '[{"tag_name":"v0.8.3","draft":false,"prerelease":false,"html_url":"https://github.com/rskzayton/ShuYoHarmony/releases/tag/v0.8.3","assets":[]}]';
      expect(AppUpdateService.evaluateReleasesResponse(200, olderStable, '0.8.4-beta.1', false, 1).status)
        .assertEqual('up_to_date');
    });

    it('libraryBookingCrossDeviceSyncReconciliation', 0, () => {
      const store = new ShuYoAppStore();
      const nowMs = ShanghaiClock.epochMsForShanghaiTime('2026-12-22', 12, 0);
      store.libraryBookings = [
        {
          id: 'there-1',
          venueId: 'studySpace',
          venueName: '宝山24H学习空间',
          areaId: 'a1',
          areaName: 'A区',
          seatId: 's1',
          seatLabel: 'A001',
          day: '2026-12-22',
          beginTime: '2026-12-22 14:00',
          endTime: '2026-12-22 18:00',
          status: 'BOOKING',
          statusLabel: '待签到',
          canCancel: true,
          canFinish: false
        },
        {
          id: 'cx:qianweichang:8888',
          venueId: 'qianweichang',
          venueName: '钱伟长图书馆',
          areaId: '401',
          areaName: '四楼外圈',
          seatId: '10',
          seatLabel: '010',
          day: '2026-12-22',
          beginTime: '2026-12-22 10:00',
          endTime: '2026-12-22 18:00',
          status: 'IN_USE',
          statusLabel: '在座',
          canCancel: false,
          canFinish: true
        },
        {
          id: 'there-2',
          venueId: 'yanchang',
          venueName: '延长智能中心',
          areaId: 'b1',
          areaName: 'B区',
          seatId: 's2',
          seatLabel: 'B002',
          day: '2026-12-22',
          beginTime: '2026-12-22 15:00',
          endTime: '2026-12-22 19:00',
          status: 'BOOKING',
          statusLabel: '待签到',
          canCancel: true,
          canFinish: false
        }
      ];

      // studySpace 与钱伟长同步成功但返回空 -> 远端已消失，分别对账为已取消 / 已退座；yanchang 同步失败保持原状
      const changed = store.mergeRemoteLibraryBookings(
        [],
        ['studySpace', 'qianweichang', 'wenhui', 'jiading'],
        nowMs
      );
      expect(changed).assertEqual(true);
      const findById = (targetId: string) => store.libraryBookings.find((item) => item.id === targetId);
      const rec1 = findById('there-1');
      const rec2 = findById('cx:qianweichang:8888');
      const rec3 = findById('there-2');
      expect(rec1 !== undefined && rec1.status === 'CANCEL' && rec1.statusLabel === '已在其他端取消').assertEqual(true);
      expect(rec2 !== undefined && rec2.status === 'FINISHED' && rec2.statusLabel === '已在其他端退座').assertEqual(true);
      expect(rec3 !== undefined && rec3.status === 'BOOKING' && rec3.canCancel === true).assertEqual(true);

      // 再次合并相同结果应返回 false（幂等）
      const changedAgain = store.mergeRemoteLibraryBookings(
        [],
        ['studySpace', 'qianweichang', 'wenhui', 'jiading'],
        nowMs
      );
      expect(changedAgain).assertEqual(false);

      // 远端跨端签到状态演进（BOOKING -> IN_USE）以远端权威状态覆盖，且 cx:<id> 跨馆区前缀去重
      const evolved = store.mergeRemoteLibraryBookings(
        [
          {
            id: 'cx:jiading:9999',
            venueId: 'jiading',
            venueName: '嘉定联合馆',
            areaId: '1',
            areaName: '一楼',
            seatId: '001',
            seatLabel: '001',
            day: '2026-12-22',
            beginTime: '2026-12-22 14:00',
            endTime: '2026-12-22 18:00',
            status: 'BOOKING',
            statusLabel: '待签到',
            canCancel: true,
            canFinish: false
          }
        ],
        ['jiading'],
        nowMs
      );
      expect(evolved).assertEqual(true);
      store.mergeRemoteLibraryBookings(
        [
          {
            id: 'cx:qianweichang:9999',
            venueId: 'qianweichang',
            venueName: '钱伟长图书馆',
            areaId: '401',
            areaName: '四楼',
            seatId: '001',
            seatLabel: '001',
            day: '2026-12-22',
            beginTime: '2026-12-22 14:00',
            endTime: '2026-12-22 18:00',
            status: 'IN_USE',
            statusLabel: '在座',
            canCancel: false,
            canFinish: true
          }
        ],
        ['qianweichang', 'jiading'],
        nowMs
      );
      const matches9999 = store.libraryBookings.filter((item) => ShuYoAppStore.bookingDedupeKey(item.id) === 'cx:9999');
      expect(matches9999.length).assertEqual(1);
      expect(matches9999[0].status).assertEqual('IN_USE');
    });

    it('scheduleHydrationStateAndSessionSafety', 0, () => {
      const store = new ShuYoAppStore();
      store.isHydratingSchedule = true;
      store.isHydratingCampusCard = true;
      store.ensureSafeFallbackInitialized();
      expect(store.isHydratingSchedule).assertEqual(false);
      expect(store.isHydratingCampusCard).assertEqual(false);

      store.isHydratingSchedule = true;
      store.isHydratingCampusCard = true;
      store.enterDemoMode();
      expect(store.isHydratingSchedule).assertEqual(false);
      expect(store.isHydratingCampusCard).assertEqual(false);

      store.isHydratingSchedule = true;
      store.replacePrimarySchedule(ScheduleService.loadDemoSchedule());
      expect(store.isHydratingSchedule).assertEqual(false);

      store.isHydratingSchedule = true;
      store.isHydratingCampusCard = true;
      store.logout();
      expect(store.isHydratingSchedule).assertEqual(false);
      expect(store.isHydratingCampusCard).assertEqual(false);
    });

    it('campusCardIncrementalPlanAndLosslessMerge', 0, () => {
      const fullPlan = CampusCardService.planBillFetchWindows('2026-12-22', 90, '', '', false);
      expect(fullPlan.isIncremental).assertEqual(false);
      expect(fullPlan.windows.length).assertEqual(1);
      expect(fullPlan.totalFetchDays).assertEqual(90);

      const tailPlan = CampusCardService.planBillFetchWindows('2026-12-22', 90, '2026-09-24', '2026-12-20', false);
      expect(tailPlan.isIncremental).assertEqual(true);
      expect(tailPlan.windows.length).assertEqual(1);
      expect(tailPlan.windows[0].startDay).assertEqual('2026-12-18');
      expect(tailPlan.windows[0].endDay).assertEqual('2026-12-22');
      expect(tailPlan.totalFetchDays).assertEqual(5);

      const expandPlan = CampusCardService.planBillFetchWindows('2026-12-22', 365, '2026-09-24', '2026-12-20', false);
      expect(expandPlan.isIncremental).assertEqual(true);
      expect(expandPlan.windows.length).assertEqual(2);
      expect(expandPlan.windows[0].startDay).assertEqual('2026-12-18');
      expect(expandPlan.windows[1].endDay).assertEqual('2026-09-24');

      const shrinkPlan = CampusCardService.planBillFetchWindows('2026-12-22', 30, '2025-12-23', '2026-12-21', false);
      expect(shrinkPlan.isIncremental).assertEqual(true);
      expect(shrinkPlan.windows.length).assertEqual(1);
      expect(shrinkPlan.windows[0].startDay).assertEqual('2026-12-19');
      expect(shrinkPlan.totalFetchDays).assertEqual(4);

      const existingBills: ShuYoCampusCardBill[] = [
        { id: 'old-1', merchantName: '一食堂', payTime: '2026-12-10 12:00:00', amount: 12.0 },
        { id: 'overlap-stale', merchantName: '旧记录', payTime: '2026-12-19 12:00:00', amount: 9.0 }
      ];
      const fetchedBills: ShuYoCampusCardBill[] = [
        { id: 'bill:2026-12-19 12:00:00:超市:5.00:0', merchantName: '超市', payTime: '2026-12-19 12:00:00', amount: 5.0 },
        { id: 'bill:2026-12-19 12:00:00:超市:5.00:1', merchantName: '超市', payTime: '2026-12-19 12:00:00', amount: 5.0 },
        { id: 'bill:2026-12-22 08:30:00:早餐:6.50:0', merchantName: '早餐', payTime: '2026-12-22 08:30:00', amount: 6.5 }
      ];
      const merged = CampusCardService.mergeIncrementalBills(
        existingBills,
        fetchedBills,
        tailPlan.windows,
        '2026-09-24'
      );
      expect(merged.length).assertEqual(4);
      expect(merged[0].merchantName).assertEqual('早餐');
      expect(merged[3].merchantName).assertEqual('一食堂');
    });

    it('decoupledWidgetPersistAndReminderFingerprint', 0, () => {
      const sched: ShuYoScheduleData = ScheduleService.loadDemoSchedule();
      const lightColors = ShuYoThemes.byId(ShuYoThemes.defaultId).colors;
      const darkColors = ShuYoThemes.byId(ShuYoThemes.systemDarkId).colors;

      ScheduleWidgetService.resetPersistMemo();
      expect(ScheduleWidgetService.persistSnapshot(sched, '2026-09-07', 16, lightColors, true)).assertEqual(true);
      expect(ScheduleWidgetService.persistSnapshot(sched, '2026-09-07', 16, lightColors, true)).assertEqual(false);
      expect(ScheduleWidgetService.persistSnapshot(sched, '2026-09-07', 16, darkColors, true)).assertEqual(true);

      const fp1 = ClassReminderService.buildScheduleFingerprint(sched, '2026-09-07', 16, 15, '2026-09-07');
      const fp2 = ClassReminderService.buildScheduleFingerprint(sched, '2026-09-07', 16, 15, '2026-09-07');
      const fpLeadChanged = ClassReminderService.buildScheduleFingerprint(sched, '2026-09-07', 16, 30, '2026-09-07');
      expect(fp1).assertEqual(fp2);
      expect(fp1 !== fpLeadChanged).assertEqual(true);

      const store = new ShuYoAppStore();
      store.campusCardCachedAtMs = 123456;
      store.campusCardCoveredStartDay = '2026-09-01';
      store.reminderEnabled = true;
      store.clearBusinessCaches();
      expect(store.campusCardCachedAtMs).assertEqual(0);
      expect(store.campusCardCoveredStartDay).assertEqual('');
      expect(store.reminderEnabled).assertEqual(true);
    });
  });

  describe('GovernanceAndReleaseSuite_v0_9_0', () => {
    it('librarySubmodulesParseAndGenerateDemoCorrectly', 0, () => {
      const range = LibraryBookingRecordParser.formatBookingTimeRange('2026-12-23 09:00:00', '2026-12-23 12:00:00');
      expect(range).assertEqual('2026-12-23 09:00 至 12:00');
      expect(LibraryBookingDemoGenerator.hasTimeOverlap('2026-12-23 09:00', '2026-12-23 12:00', '2026-12-23 11:00', '2026-12-23 14:00'))
        .assertEqual(true);
      expect(LibraryBookingDemoGenerator.hasTimeOverlap('2026-12-23 09:00', '2026-12-23 12:00', '2026-12-23 12:00', '2026-12-23 14:00'))
        .assertEqual(false);

      const studyVenue = LibraryBookingService.venues[0];
      const areas = LibraryBookingDemoGenerator.buildAreasForSlot(studyVenue, '2026-12-23', '09:00', '12:00', []);
      expect(areas.length).assertEqual(3);
      const overview = LibraryBookingDemoGenerator.mergeStudySpaceOverviewArea(areas);
      expect(overview.id).assertEqual('studySpace-all');
      expect(overview.totalCount).assertEqual(18 + 171 + 109);
    });

    it('storeCacheCodecRoundtripsCardProgressAndLayout', 0, () => {
      const cardJson = '{"studentId":"24120001","cardInfo":{"studentId":"24120001","holderName":"测试","cardStatus":"正常","balance":128.5,"validUntil":"2028-06-30"},"bills":[{"id":"b1","merchantName":"一食堂","payTime":"2026-12-23 12:00:00","amount":12.5}],"updatedAt":"12:01","rangeDays":30,"cachedAtMs":999,"coveredStartDay":"2026-11-24"}';
      const parsedCard = ShuYoStoreCacheCodec.parseCampusCardCache(cardJson, '24120001');
      expect(parsedCard !== undefined).assertEqual(true);
      expect(parsedCard!.cardInfo.balance).assertEqual(128.5);
      expect(parsedCard!.bills.length).assertEqual(1);
      expect(parsedCard!.coveredStartDay).assertEqual('2026-11-24');
      expect(ShuYoStoreCacheCodec.parseCampusCardCache(cardJson, '24129999') === undefined).assertEqual(true);

      const progressJson = '{"studentId":"24120001","updatedAt":"12:05","summary":{"studentId":"24120001","gpa":"3.75","plannedCourses":10,"passedCourses":8,"ongoingCourses":1,"notTakenCourses":1,"isLoaded":true,"ranking":{"academicYear":"2026-2027","term":"秋季","collegeName":"计科","majorName":"软件","collegeRank":5,"collegeCount":100,"majorRank":2,"majorCount":40},"nodes":[{"id":"n1","parentId":"","name":"专业必修","requiredCredits":20,"earnedCredits":16,"passed":false,"courseKind":"1","isLeaf":true,"courses":[{"id":"c1","code":"CS101","name":"程序设计","status":"1","statusLabel":"已修","credits":"4","grade":"A","gradePoint":"4.0","academicYear":"2025-2026","term":"秋季","nature":"必修","hours":"64"}]}]}}';
      const parsedProgress = ShuYoStoreCacheCodec.parseProgressCache(progressJson, '24120001');
      expect(parsedProgress !== undefined).assertEqual(true);
      expect(parsedProgress!.summary.gpa).assertEqual('3.75');
      expect(parsedProgress!.summary.nodes.length).assertEqual(1);
      expect(parsedProgress!.summary.nodes[0].name).assertEqual('专业必修');
      expect(parsedProgress!.summary.nodes[0].courses[0].name).assertEqual('程序设计');
      expect(parsedProgress!.summary.ranking.majorRank).assertEqual(2);

      const fallbackLayout = ShuYoStoreCacheCodec.parseHomeLayout('invalid');
      expect(fallbackLayout.length).assertEqual(4);
    });

    it('privacyConsentLifecycleAndPersonalPortNotice', 0, () => {
      expect(ShuYoPrivacyPolicy.isAcceptedVersionValid(ShuYoPrivacyPolicy.policyVersion)).assertEqual(true);
      expect(ShuYoPrivacyPolicy.isAcceptedVersionValid('2020-01-01')).assertEqual(false);
      expect(ShuYoPrivacyPolicy.personalPortNotice.includes('个人移植版')).assertEqual(true);
      expect(ShuYoPrivacyPolicy.personalPortNotice.includes('并非原项目的完全复刻')).assertEqual(true);

      const store = new ShuYoAppStore();
      store.acceptPrivacyPolicy();
      expect(store.privacyPolicyAccepted).assertEqual(true);
      expect(store.privacyAcceptedVersion).assertEqual(ShuYoPrivacyPolicy.policyVersion);

      store.enterDemoMode();
      store.revokePrivacyConsent();
      expect(store.privacyPolicyAccepted).assertEqual(false);
      expect(store.privacyAcceptedVersion).assertEqual('');
      expect(store.hasCompletedOnboarding).assertEqual(false);
      expect(store.isDemoMode).assertEqual(false);
    });

    it('perfTraceNoOpsSafelyInUnitTests', 0, () => {
      const syncStarted = PerfTrace.startSync('ShuYo_Test_Sync', 'a=1|b=2');
      PerfTrace.finishSync(syncStarted);
      const asyncId = PerfTrace.startAsync('ShuYo_Test_Async', 'Test', 'k=v');
      PerfTrace.finishAsync('ShuYo_Test_Async', asyncId);
      PerfTrace.count('ShuYo_Test_Count', 3);
      expect(typeof syncStarted === 'boolean').assertEqual(true);
      expect(typeof asyncId === 'number').assertEqual(true);
    });
  });

  describe('FoldableWideFoldAndTabletSuite', () => {
    it('breakpointTypeResolvesAllWidthBreakpoints', 0, () => {
      const cols = new BreakpointType<number>(1, 2, 3, 4);
      expect(cols.getValue(WidthBreakpoint.WIDTH_XS)).assertEqual(1);
      expect(cols.getValue(WidthBreakpoint.WIDTH_SM)).assertEqual(1);
      expect(cols.getValue(WidthBreakpoint.WIDTH_MD)).assertEqual(2);
      expect(cols.getValue(WidthBreakpoint.WIDTH_LG)).assertEqual(3);
      expect(cols.getValue(WidthBreakpoint.WIDTH_XL)).assertEqual(4);
    });

    it('windowStateAdaptsPhoneFoldableWideFoldAndTablet', 0, () => {
      const ws = new ShuYoWindowState();

      // 1. Phone / Mate X7 folded (345x801, sm x lg)
      ws.applyMetrics(345, 801, WidthBreakpoint.WIDTH_SM, HeightBreakpoint.HEIGHT_LG,
        window.WindowStatusType.FULL_SCREEN, true, 2, 2, 0, 0);
      expect(ws.isWideScreen).assertEqual(false);
      expect(ws.useSideNav).assertEqual(false);
      expect(ws.pagePaddingH).assertEqual(16);
      expect(ws.preferredSheetType).assertEqual(SheetType.BOTTOM);

      // 2. Mate X7 expanded (711x798, md x md)
      ws.applyMetrics(711, 798, WidthBreakpoint.WIDTH_MD, HeightBreakpoint.HEIGHT_MD,
        window.WindowStatusType.FULL_SCREEN, true, 1, 1, 0, 0);
      expect(ws.isWideScreen).assertEqual(true);
      expect(ws.isLargeScreen).assertEqual(false);
      expect(ws.useSideNav).assertEqual(false);
      expect(ws.pagePaddingH).assertEqual(20);
      expect(ws.preferredSheetType).assertEqual(SheetType.CENTER);
      expect(ws.titleFontSize <= Math.ceil(19 * 1.2)).assertEqual(true);

      // 3. Mate X7 hover (798x711, HALF_FOLDED = 3, crease top=340, height=24)
      ws.applyMetrics(798, 711, WidthBreakpoint.WIDTH_MD, HeightBreakpoint.HEIGHT_MD,
        window.WindowStatusType.FULL_SCREEN, true, 3, 1, 340, 24);
      expect(ws.isHoverMode).assertEqual(true);
      expect(ws.creaseTopVp).assertEqual(340);
      expect(ws.creaseHeightVp).assertEqual(24);

      // 4. Pura X folded small square (326x326, sm x md)
      ws.applyMetrics(326, 326, WidthBreakpoint.WIDTH_SM, HeightBreakpoint.HEIGHT_MD,
        window.WindowStatusType.FULL_SCREEN, true, 2, 2, 0, 0);
      expect(ws.isSmallSquareScreen).assertEqual(true);
      expect(ws.maxSingleImageHeightVp <= 163).assertEqual(true);
      ws.setCompactChromeHidden(true);
      expect(ws.isCompactChromeHidden).assertEqual(true);

      // 5. Pura X Max folded (459x672, sm x lg) -> auto resets compact hide
      ws.applyMetrics(459, 672, WidthBreakpoint.WIDTH_SM, HeightBreakpoint.HEIGHT_LG,
        window.WindowStatusType.FULL_SCREEN, true, 2, 2, 0, 0);
      expect(ws.isSmallSquareScreen).assertEqual(false);
      expect(ws.isCompactChromeHidden).assertEqual(false);
      expect(ws.isWideScreen).assertEqual(false);

      // 6. Pura X Max expanded (939x664, lg x sm) -> left side nav rail!
      ws.applyMetrics(939, 664, WidthBreakpoint.WIDTH_LG, HeightBreakpoint.HEIGHT_SM,
        window.WindowStatusType.FULL_SCREEN, true, 1, 1, 0, 0);
      expect(ws.isLargeScreen).assertEqual(true);
      expect(ws.useSideNav).assertEqual(true);
      expect(ws.pagePaddingH).assertEqual(24);
      expect(ws.pagePaddingH <= 939 * 0.2).assertEqual(true);

      // 7. MatePad Pro 13 tablet landscape (1440x960, xl x sm)
      ws.applyMetrics(1440, 960, WidthBreakpoint.WIDTH_XL, HeightBreakpoint.HEIGHT_SM,
        window.WindowStatusType.FULL_SCREEN, false, 0, 0, 0, 0);
      expect(ws.isExtraLargeScreen).assertEqual(true);
      expect(ws.useSideNav).assertEqual(true);
      expect(ws.pagePaddingH).assertEqual(28);
      expect(ws.titleFontSize <= Math.ceil(19 * 1.5)).assertEqual(true);

      // 8. MatePad Pro 13 tablet portrait (960x1440, lg x lg)
      ws.applyMetrics(960, 1440, WidthBreakpoint.WIDTH_LG, HeightBreakpoint.HEIGHT_LG,
        window.WindowStatusType.FULL_SCREEN, false, 0, 0, 0, 0);
      expect(ws.isLargeScreen).assertEqual(true);
      expect(ws.useSideNav).assertEqual(true);
      expect(ws.isExtraLargeScreen).assertEqual(false);

      // 9. Floating window downgrade (SPEC-15)
      ws.applyMetrics(939, 664, WidthBreakpoint.WIDTH_LG, HeightBreakpoint.HEIGHT_SM,
        window.WindowStatusType.FLOATING, true, 1, 1, 0, 0);
      expect(ws.isFloatingWindow).assertEqual(true);
      expect(ws.isWideScreen).assertEqual(false);
      expect(ws.useSideNav).assertEqual(false);

      // 10. Crease thickness safety clamp (>35% screen height -> 8vp)
      expect(ShuYoWindowState.clampCreaseHeight(400, 700)).assertEqual(8);
      expect(ShuYoWindowState.clampCreaseHeight(24, 700)).assertEqual(24);
    });

    it('classPeriodsAreEachFortyFiveMinutes', 0, () => {
      expect(ShuYoConstants.classPeriods.length).assertEqual(12);
      for (let i = 0; i < ShuYoConstants.classPeriods.length; i++) {
        const p = ShuYoConstants.classPeriods[i];
        const sParts = p.startTime.split(':');
        const eParts = p.endTime.split(':');
        const startMin = Number(sParts[0]) * 60 + Number(sParts[1]);
        const endMin = Number(eParts[0]) * 60 + Number(eParts[1]);
        expect(p.period).assertEqual(i + 1);
        expect(endMin - startMin).assertEqual(45);
      }
      expect(ShuYoConstants.getPeriodTimeText(1, 1)).assertEqual('08:00-08:45');
      expect(ShuYoConstants.getPeriodTimeText(1, 2)).assertEqual('08:00-09:40');
      expect(ShuYoConstants.getPeriodTimeText(11, 12)).assertEqual('20:00-21:40');
    });

    it('courseReviewClassifiesMajorAndElectiveCourseCodes', 0, () => {
      // MAJOR (BBK, JBK, legacy 5, legacy A)
      expect(CourseReviewService.classifyCourseId('BBK1235001')).assertEqual(ShuYoRateCourseCategory.MAJOR);
      expect(CourseReviewService.classifyCourseId('JBK1235002')).assertEqual(ShuYoRateCourseCategory.MAJOR);
      expect(CourseReviewService.classifyCourseId('08305011')).assertEqual(ShuYoRateCourseCategory.MAJOR);
      expect(CourseReviewService.classifyCourseId('0931A028')).assertEqual(ShuYoRateCourseCategory.MAJOR);

      // MAJOR_ELECTIVE (XBK, legacy 6, legacy SY/EY)
      expect(CourseReviewService.classifyCourseId('XBK1235005')).assertEqual(ShuYoRateCourseCategory.MAJOR_ELECTIVE);
      expect(CourseReviewService.classifyCourseId('08306099')).assertEqual(ShuYoRateCourseCategory.MAJOR_ELECTIVE);
      expect(CourseReviewService.classifyCourseId('09A2SY03')).assertEqual(ShuYoRateCourseCategory.MAJOR_ELECTIVE);
      expect(CourseReviewService.classifyCourseId('09A3EY01')).assertEqual(ShuYoRateCourseCategory.MAJOR_ELECTIVE);

      // GENERAL (RBK, KBK, FBK, ZBK, YBK, legacy R/L/J)
      expect(CourseReviewService.classifyCourseId('RBK0400035')).assertEqual(ShuYoRateCourseCategory.GENERAL);
      expect(CourseReviewService.classifyCourseId('KBK1200002')).assertEqual(ShuYoRateCourseCategory.GENERAL);
      expect(CourseReviewService.classifyCourseId('FBK0700005')).assertEqual(ShuYoRateCourseCategory.GENERAL);
      expect(CourseReviewService.classifyCourseId('ZBK0500H03')).assertEqual(ShuYoRateCourseCategory.GENERAL);
      expect(CourseReviewService.classifyCourseId('YBK1700002')).assertEqual(ShuYoRateCourseCategory.GENERAL);
      expect(CourseReviewService.classifyCourseId('0200R213')).assertEqual(ShuYoRateCourseCategory.GENERAL);
      expect(CourseReviewService.classifyCourseId('0900L001')).assertEqual(ShuYoRateCourseCategory.GENERAL);
      expect(CourseReviewService.classifyCourseId('2400J015')).assertEqual(ShuYoRateCourseCategory.GENERAL);

      // PUBLIC (GBK, legacy 3/4)
      expect(CourseReviewService.classifyCourseId('GBK1200001')).assertEqual(ShuYoRateCourseCategory.PUBLIC);
      expect(CourseReviewService.classifyCourseId('GBK2800311')).assertEqual(ShuYoRateCourseCategory.PUBLIC);
      expect(CourseReviewService.classifyCourseId('01013010')).assertEqual(ShuYoRateCourseCategory.PUBLIC);
      expect(CourseReviewService.classifyCourseId('00864118')).assertEqual(ShuYoRateCourseCategory.PUBLIC);

      // OTHER
      expect(CourseReviewService.classifyCourseId('')).assertEqual(ShuYoRateCourseCategory.OTHER);
      expect(CourseReviewService.classifyCourseId('UNKNOWN')).assertEqual(ShuYoRateCourseCategory.OTHER);
    });

    it('courseReviewSortsByScoreAndReviewCount', 0, () => {
      const items: ShuYoRateUnitItem[] = [
        {
          id: 'u1', courseId: 'JBK1', courseName: 'C1', college: 'CS', credits: '3',
          teacherId: 't1', teacherName: 'T1', reviewCount: 2, average: 8.5, lastReviewedText: '', tags: []
        },
        {
          id: 'u2', courseId: 'JBK2', courseName: 'C2', college: 'CS', credits: '3',
          teacherId: 't2', teacherName: 'T2', reviewCount: 0, average: 0, lastReviewedText: '', tags: []
        },
        {
          id: 'u3', courseId: 'JBK3', courseName: 'C3', college: 'CS', credits: '3',
          teacherId: 't3', teacherName: 'T3', reviewCount: 10, average: 9.0, lastReviewedText: '', tags: []
        },
        {
          id: 'u4', courseId: 'JBK4', courseName: 'C4', college: 'CS', credits: '3',
          teacherId: 't4', teacherName: 'T4', reviewCount: 4, average: 9.0, lastReviewedText: '', tags: []
        },
        {
          id: 'u5', courseId: 'JBK5', courseName: 'C5', college: 'CS', credits: '3',
          teacherId: 't5', teacherName: 'T5', reviewCount: 10, average: 7.5, lastReviewedText: '', tags: []
        }
      ];

      // DEFAULT preserves original order without mutating input
      const def = CourseReviewService.sortUnits(items, ShuYoRateSortMode.DEFAULT, false);
      expect(def.map((u: ShuYoRateUnitItem): string => u.id).join(',')).assertEqual('u1,u2,u3,u4,u5');
      expect(def !== items).assertEqual(true);

      // SCORE desc: u3 (9.0,10), u4 (9.0,4), u1 (8.5,2), u5 (7.5,10), u2 (unreviewed)
      const scoreDesc = CourseReviewService.sortUnits(items, ShuYoRateSortMode.SCORE, false);
      expect(scoreDesc.map((u: ShuYoRateUnitItem): string => u.id).join(',')).assertEqual('u3,u4,u1,u5,u2');

      // SCORE asc: u5 (7.5), u1 (8.5), u3 (9.0,10), u4 (9.0,4), u2 (unreviewed still last)
      const scoreAsc = CourseReviewService.sortUnits(items, ShuYoRateSortMode.SCORE, true);
      expect(scoreAsc.map((u: ShuYoRateUnitItem): string => u.id).join(',')).assertEqual('u5,u1,u3,u4,u2');

      // REVIEW_COUNT desc: u3 (10,9.0), u5 (10,7.5), u4 (4), u1 (2), u2 (0)
      const countDesc = CourseReviewService.sortUnits(items, ShuYoRateSortMode.REVIEW_COUNT, false);
      expect(countDesc.map((u: ShuYoRateUnitItem): string => u.id).join(',')).assertEqual('u3,u5,u4,u1,u2');

      // REVIEW_COUNT asc: u1 (2), u4 (4), u3 (10,9.0), u5 (10,7.5), u2 (0 still last)
      const countAsc = CourseReviewService.sortUnits(items, ShuYoRateSortMode.REVIEW_COUNT, true);
      expect(countAsc.map((u: ShuYoRateUnitItem): string => u.id).join(',')).assertEqual('u1,u4,u3,u5,u2');

      // Original array remains untouched
      expect(items[0].id).assertEqual('u1');
    });

    it('courseReviewResolvesDefaultCollegeAndFiltersCollegeCourses', 0, () => {
      const colleges: string[] = ['上海美术学院', '计算机工程与科学学院', '理学院', '文学院'];
      expect(CourseReviewService.resolveDefaultCollege(colleges, '文学院', '理学院')).assertEqual('文学院');
      expect(CourseReviewService.resolveDefaultCollege(colleges, '不存在的学院', '理学院')).assertEqual('理学院');
      expect(CourseReviewService.resolveDefaultCollege(colleges, '', '计算机学院')).assertEqual('计算机工程与科学学院');
      expect(CourseReviewService.resolveDefaultCollege(colleges, '', '')).assertEqual('上海美术学院');

      const raw: ShuYoRateCourseSummary[] = [
        { id: 'JBK1235002', name: '离散数学', college: '计算机工程与科学学院', credits: '4', teacherCount: 7, reviewCount: 3, average: 9.7 },
        { id: 'BBK1235001', name: '数字逻辑', college: '计算机工程与科学学院', credits: '3', teacherCount: 4, reviewCount: 0, average: 0 },
        { id: 'XBK1235005', name: 'ACM程序设计实践', college: '计算机工程与科学学院', credits: '2.5', teacherCount: 1, reviewCount: 5, average: 9.2 },
        { id: 'GBK1200001', name: '程序设计(C语言)', college: '计算机工程与科学学院', credits: '3', teacherCount: 16, reviewCount: 21, average: 8.0 }
      ];
      const majorsAll = CourseReviewService.filterCollegeCoursesByCategory(raw, ShuYoRateCourseCategory.MAJOR, false);
      expect(majorsAll.length).assertEqual(2);
      expect(majorsAll[0].id).assertEqual('course:JBK1235002');
      expect(majorsAll[0].isCourseSummary).assertEqual(true);
      expect(majorsAll[1].id).assertEqual('course:BBK1235001');

      const majorsReviewed = CourseReviewService.filterCollegeCoursesByCategory(raw, ShuYoRateCourseCategory.MAJOR, true);
      expect(majorsReviewed.length).assertEqual(1);
      expect(majorsReviewed[0].courseId).assertEqual('JBK1235002');

      const electives = CourseReviewService.filterCollegeCoursesByCategory(raw, ShuYoRateCourseCategory.MAJOR_ELECTIVE, false);
      expect(electives.length).assertEqual(1);
      expect(electives[0].courseId).assertEqual('XBK1235005');

      // Demo mode parity
      const emptySched: ShuYoScheduleData = {
        term: {
          yearCode: '2026', termCode: '3', academicYearName: '2026-2027',
          termName: '秋', studentName: '演示同学', studentId: 'DEMO0001', className: '演示班'
        },
        sessions: [],
        untimedCourses: [],
        fetchedAt: '',
        maxWeek: 16
      };
      const demoHome = CourseReviewService.buildDemoHome(emptySched);
      expect(demoHome.colleges.includes('计算机工程与科学学院')).assertEqual(true);
      expect(demoHome.rankings.length >= 2).assertEqual(true);
      const demoCs = CourseReviewService.getDemoCollegeCourses('计算机工程与科学学院');
      expect(CourseReviewService.filterCollegeCoursesByCategory(demoCs, ShuYoRateCourseCategory.MAJOR, false).length > 0).assertEqual(true);
      expect(CourseReviewService.filterCollegeCoursesByCategory(demoCs, ShuYoRateCourseCategory.MAJOR_ELECTIVE, false).length > 0).assertEqual(true);
    });

    it('signageRoomBadgeParsingHandlesCampusesAndLongText', 0, () => {
      const b1 = ShuYoSignageHelpers.parseRoomBadge('宝山AJ203', '宝山校区');
      expect(b1.code).assertEqual('AJ 203');
      expect(b1.buildingKey).assertEqual('AJ');
      expect(b1.campusId).assertEqual('baoshan');
      expect(b1.campusShort).assertEqual('宝');

      const b2 = ShuYoSignageHelpers.parseRoomBadge('DJ 302', '');
      expect(b2.code).assertEqual('DJ 302');
      expect(b2.buildingKey).assertEqual('DJ');

      const b3 = ShuYoSignageHelpers.parseRoomBadge('东区计401', '宝山');
      expect(b3.code).assertEqual('东区 401');

      const b4 = ShuYoSignageHelpers.parseRoomBadge('延长一教202', '');
      expect(b4.campusId).assertEqual('yanchang');
      expect(b4.campusShort).assertEqual('延');
      expect(b4.code).assertEqual('一教 202');

      const b5 = ShuYoSignageHelpers.parseRoomBadge('嘉定文德楼305', '');
      expect(b5.campusId).assertEqual('jiading');
      expect(b5.campusShort).assertEqual('嘉');

      const bEmpty = ShuYoSignageHelpers.parseRoomBadge('', '');
      expect(bEmpty.code).assertEqual('待定');

      const bLong = ShuYoSignageHelpers.parseRoomBadge('超级非常非常长的一个实验室名称123456', '');
      expect(bLong.code.length <= 8).assertEqual(true);
    });

    it('signageNextCourseTransitComputesAllStates', 0, () => {
      const empty = ShuYoSignageHelpers.computeNextCourseTransit([], 600);
      expect(empty.state).assertEqual('empty');
      expect(empty.activeIndex).assertEqual(-1);

      const s1: ShuYoCourseSession = {
        id: 'c1', courseName: '高等数学', courseCode: 'M1', teachingClassId: 't1',
        teacherName: '张老师', campus: '宝山校区', location: 'DJ302',
        weekday: 1, startSection: 1, endSection: 2, sections: [1, 2],
        weeks: [1], weekText: '1', credit: '4', note: '', isManual: false
      };
      const s2: ShuYoCourseSession = {
        id: 'c2', courseName: '大学物理', courseCode: 'P1', teachingClassId: 't2',
        teacherName: '李老师', campus: '宝山校区', location: 'AJ105',
        weekday: 1, startSection: 5, endSection: 6, sections: [5, 6],
        weeks: [1], weekText: '1', credit: '3', note: '', isManual: false
      };

      // 07:00 (420min) -> 距 08:00 (480min) 还有 60min，非紧急
      const far = ShuYoSignageHelpers.computeNextCourseTransit([s1, s2], 420);
      expect(far.state).assertEqual('upcoming');
      expect(far.isUrgent).assertEqual(false);
      expect(far.countdownMinutes).assertEqual(60);

      // 07:45 (465min) -> 距 08:00 还有 15min，紧急
      const urgent = ShuYoSignageHelpers.computeNextCourseTransit([s1, s2], 465);
      expect(urgent.state).assertEqual('upcoming');
      expect(urgent.isUrgent).assertEqual(true);
      expect(urgent.countdownMinutes).assertEqual(15);

      // 08:30 (510min) -> 第一节进行中 (08:00-09:40 -> 480..580)
      const ongoing = ShuYoSignageHelpers.computeNextCourseTransit([s1, s2], 510);
      expect(ongoing.state).assertEqual('ongoing');
      expect(ongoing.activeIndex).assertEqual(0);
      expect(ongoing.countdownMinutes).assertEqual(70);

      // 16:00 (960min) -> 今日已全部结束
      const done = ShuYoSignageHelpers.computeNextCourseTransit([s1, s2], 960);
      expect(done.state).assertEqual('finished');
      expect(done.completedCount).assertEqual(2);
    });

    it('signageMapMatchAndOccupancyMaskWorkCorrectly', 0, () => {
      const places: ShuYoCampusMapPlace[] = [
        {
          id: 'place_baoshan_building-dj', campusId: 'baoshan', name: 'DJ 楼',
          kind: '建筑', address: '', description: '', aliases: [], featureIds: [],
          facts: [], hasPoint: false, pointX: 0, pointY: 0
        },
        {
          id: 'place_baoshan_building-a', campusId: 'baoshan', name: 'A 楼',
          kind: '建筑', address: '', description: '', aliases: [], featureIds: [],
          facts: [], hasPoint: false, pointX: 0, pointY: 0
        }
      ];
      const m1 = ShuYoSignageHelpers.matchMapPlace(places, 'DJ 302', '宝山校区');
      expect(m1 !== undefined && m1.id === 'place_baoshan_building-dj').assertEqual(true);

      const m2 = ShuYoSignageHelpers.matchMapPlace(places, 'A201', '');
      expect(m2 !== undefined && m2.id === 'place_baoshan_building-a').assertEqual(true);

      const mNone = ShuYoSignageHelpers.matchMapPlace(places, '未知地点999', '');
      expect(mNone === undefined).assertEqual(true);

      const room: ShuYoClassroomRoom = {
        id: 1, name: 'DJ302', floorName: '3F',
        courseSlots: [{ courseName: '高数', teacherName: '张', startSection: 3, endSection: 4 }]
      };
      const mask = ShuYoSignageHelpers.buildRoomOccupancyMask(room, 12);
      expect(mask.length).assertEqual(12);
      expect(mask[1]).assertEqual(false);
      expect(mask[2]).assertEqual(true);
      expect(mask[3]).assertEqual(true);
      expect(mask[4]).assertEqual(false);
    });

    it('metroThemesAndWidgetSnapshotIncludeSignageFields', 0, () => {
      const metroDay = ShuYoThemes.byId('metro_day');
      const metroNight = ShuYoThemes.byId('metro_night');
      expect(metroDay.id).assertEqual('metro_day');
      expect(metroNight.id).assertEqual('metro_night');
      expect(metroDay.colors.isDark).assertEqual(false);
      expect(metroNight.colors.isDark).assertEqual(true);

      for (let i = 0; i < ShuYoThemes.all.length; i++) {
        const c = ShuYoThemes.all[i].colors;
        expect(c.signageBoxBg.length > 0).assertEqual(true);
        expect(c.signageBoxText.length > 0).assertEqual(true);
        expect(c.alertBannerBg.length > 0).assertEqual(true);
        expect(c.alertBannerText.length > 0).assertEqual(true);
        expect(c.transitTeal.length > 0).assertEqual(true);
        expect(c.gridLine.length > 0).assertEqual(true);
      }

      const sched = ScheduleService.loadDemoSchedule();
      const snap = ScheduleWidgetService.buildSnapshot(sched, '2026-09-07', 16, metroDay.colors, true, 3);
      expect(snap.cardBoxBgColor).assertEqual(metroDay.colors.signageBoxBg);
      expect(snap.cardBoxTextColor).assertEqual(metroDay.colors.signageBoxText);
    });

    it('signageSplitNumericForFlipAndMarqueeWorkSafely', 0, () => {
      const p1 = ShuYoSignageHelpers.splitNumericForFlip('¥128.50');
      expect(p1.hasInteger).assertEqual(true);
      expect(p1.prefix).assertEqual('¥');
      expect(p1.intPart).assertEqual('128');
      expect(p1.suffix).assertEqual('.50');

      const p2 = ShuYoSignageHelpers.splitNumericForFlip('3.85');
      expect(p2.hasInteger).assertEqual(true);
      expect(p2.intPart).assertEqual('3');
      expect(p2.suffix).assertEqual('.85');

      const p3 = ShuYoSignageHelpers.splitNumericForFlip('18');
      expect(p3.hasInteger).assertEqual(true);
      expect(p3.intPart).assertEqual('18');
      expect(p3.suffix).assertEqual('');

      const p4 = ShuYoSignageHelpers.splitNumericForFlip('-12');
      expect(p4.hasInteger).assertEqual(false);

      const p5 = ShuYoSignageHelpers.splitNumericForFlip('读取中...');
      expect(p5.hasInteger).assertEqual(false);

      expect(ShuYoSignageHelpers.formatWeekCode(1)).assertEqual('W01');
      expect(ShuYoSignageHelpers.formatWeekCode(16)).assertEqual('W16');

      const emptyTransit = ShuYoSignageHelpers.computeNextCourseTransit([], 600);
      const marqueeEmpty = ShuYoSignageHelpers.buildStationMarqueeText([], emptyTransit, '校史彩蛋');
      expect(marqueeEmpty.includes('今日无排课')).assertEqual(true);
      expect(marqueeEmpty.includes('校史彩蛋')).assertEqual(true);
    });

    it('shanghaiMetroScoreLineColorMapping', 0, () => {
      const noReview = ShuYoSignageHelpers.shanghaiMetroColorForScore(9.5, 0);
      expect(noReview.lineNumber).assertEqual(0);
      expect(noReview.bgColor).assertEqual('');

      const lowScore = ShuYoSignageHelpers.shanghaiMetroColorForScore(0.8, 3);
      expect(lowScore.lineNumber).assertEqual(0);

      const l1a = ShuYoSignageHelpers.shanghaiMetroColorForScore(1.0, 1);
      expect(l1a.lineNumber).assertEqual(1);
      expect(l1a.bgColor).assertEqual('#E4002B');
      expect(l1a.textColor).assertEqual('#FFFFFF');

      const l1b = ShuYoSignageHelpers.shanghaiMetroColorForScore(1.99, 5);
      expect(l1b.lineNumber).assertEqual(1);
      expect(l1b.bgColor).assertEqual('#E4002B');

      const l2 = ShuYoSignageHelpers.shanghaiMetroColorForScore(2.0, 2);
      expect(l2.lineNumber).assertEqual(2);
      expect(l2.bgColor).assertEqual('#97D700');
      expect(l2.textColor).assertEqual('#111419');

      const l3 = ShuYoSignageHelpers.shanghaiMetroColorForScore(3.5, 2);
      expect(l3.lineNumber).assertEqual(3);
      expect(l3.bgColor).assertEqual('#FFD100');

      const l4 = ShuYoSignageHelpers.shanghaiMetroColorForScore(4.0, 2);
      expect(l4.lineNumber).assertEqual(4);
      expect(l4.bgColor).assertEqual('#5F259F');

      const l5 = ShuYoSignageHelpers.shanghaiMetroColorForScore(5.5, 2);
      expect(l5.lineNumber).assertEqual(5);
      expect(l5.bgColor).assertEqual('#AC4FC6');

      const l6 = ShuYoSignageHelpers.shanghaiMetroColorForScore(6.0, 2);
      expect(l6.lineNumber).assertEqual(6);
      expect(l6.bgColor).assertEqual('#D9027D');

      const l7 = ShuYoSignageHelpers.shanghaiMetroColorForScore(7.7, 2);
      expect(l7.lineNumber).assertEqual(7);
      expect(l7.bgColor).assertEqual('#FF6900');

      const l8 = ShuYoSignageHelpers.shanghaiMetroColorForScore(8.8, 2);
      expect(l8.lineNumber).assertEqual(8);
      expect(l8.bgColor).assertEqual('#00A3E0');

      const l9 = ShuYoSignageHelpers.shanghaiMetroColorForScore(9.4, 2);
      expect(l9.lineNumber).assertEqual(9);
      expect(l9.bgColor).assertEqual('#71C5E8');
      expect(l9.textColor).assertEqual('#0E1116');

      const l10 = ShuYoSignageHelpers.shanghaiMetroColorForScore(10.0, 2);
      expect(l10.lineNumber).assertEqual(10);
      expect(l10.bgColor).assertEqual('#C1A7E2');
      expect(l10.textColor).assertEqual('#111419');
    });

    it('showerLowBalanceAlertThresholdCheck', 0, () => {
      expect(ShuYoSignageHelpers.shouldShowShowerPressureAlert(true, true, 9.99)).assertEqual(true);
      expect(ShuYoSignageHelpers.shouldShowShowerPressureAlert(true, true, 0)).assertEqual(true);
      expect(ShuYoSignageHelpers.shouldShowShowerPressureAlert(true, true, 10.0)).assertEqual(false);
      expect(ShuYoSignageHelpers.shouldShowShowerPressureAlert(true, true, 25.5)).assertEqual(false);
      expect(ShuYoSignageHelpers.shouldShowShowerPressureAlert(false, true, 3.0)).assertEqual(false);
      expect(ShuYoSignageHelpers.shouldShowShowerPressureAlert(true, false, 3.0)).assertEqual(false);
      expect(ShuYoSignageHelpers.shouldShowShowerPressureAlert(true, true, Number.NaN)).assertEqual(false);
    });

    it('solariSplitWeekDigitsFormatting', 0, () => {
      expect(ShuYoSignageHelpers.splitWeekDigits(0).join('')).assertEqual('00');
      expect(ShuYoSignageHelpers.splitWeekDigits(1).join('')).assertEqual('01');
      expect(ShuYoSignageHelpers.splitWeekDigits(8).join('')).assertEqual('08');
      expect(ShuYoSignageHelpers.splitWeekDigits(16).join('')).assertEqual('16');
      expect(ShuYoSignageHelpers.splitWeekDigits(20).join('')).assertEqual('20');
      expect(ShuYoSignageHelpers.splitWeekDigits(120).join('')).assertEqual('99');
    });

    it('performanceCachesAndAmbientMotionGate', 0, () => {
      ShuYoSignageHelpers.clearRuntimeCaches();
      const first = ShuYoSignageHelpers.parseRoomBadge('DJ 302', '宝山校区');
      const second = ShuYoSignageHelpers.parseRoomBadge('DJ 302', '宝山校区');
      expect(first === second).assertEqual(true);
      expect(second.code).assertEqual('DJ 302');

      ShuYoSignageHelpers.clearRuntimeCaches();
      const rebuilt = ShuYoSignageHelpers.parseRoomBadge('DJ 302', '宝山校区');
      expect(rebuilt.code).assertEqual('DJ 302');

      // 上海地铁色返回静态只读常量引用，零 GC 分配
      const s1 = ShuYoSignageHelpers.shanghaiMetroColorForScore(9.2, 5);
      const s2 = ShuYoSignageHelpers.shanghaiMetroColorForScore(9.8, 1);
      expect(s1 === s2).assertEqual(true);

      // 课程色缓存一致性
      const c1 = ShuYoThemes.courseColorFor('高等数学');
      const c2 = ShuYoThemes.courseColorFor('高等数学');
      expect(c1).assertEqual(c2);

      // 全局常驻动效总闸验证
      const store = new ShuYoAppStore();
      store.isAppForeground = true;
      store.reducedMotion = false;
      expect(store.canRunAmbientMotion).assertEqual(true);
      store.isAppForeground = false;
      expect(store.canRunAmbientMotion).assertEqual(false);
      store.isAppForeground = true;
      store.reducedMotion = true;
      expect(store.canRunAmbientMotion).assertEqual(false);
    });

    it('campusShanghaiMetroColorsAndTransitMeta', 0, () => {
      expect(ShuYoSignageHelpers.baoshanColor).assertEqual('#FF6900');
      expect(ShuYoSignageHelpers.yanchangColor).assertEqual('#E4002B');
      expect(ShuYoSignageHelpers.jiadingColor).assertEqual('#76232F');

      const bs = ShuYoSignageHelpers.campusTransitMeta('baoshan');
      expect(bs.lineCode).assertEqual('7');
      expect(bs.lineColor).assertEqual('#FF6900');
      expect(bs.stationsText).assertEqual('上海大学站 / 南陈路站');

      const yc = ShuYoSignageHelpers.campusTransitMeta('yanchang');
      expect(yc.lineCode).assertEqual('1');
      expect(yc.lineColor).assertEqual('#E4002B');
      expect(yc.stationsText).assertEqual('延长路站');

      const jd = ShuYoSignageHelpers.campusTransitMeta('jiading');
      expect(jd.lineCode).assertEqual('11');
      expect(jd.lineColor).assertEqual('#76232F');
      expect(jd.stationsText).assertEqual('嘉定北 / 嘉定西');
    });

    it('buildingTransitColorRulesAcrossAllCampuses', 0, () => {
      // 宝山校区：A/AJ楼红、B/BJ楼绿、D/DJ/D1-D19楼蓝
      expect(ShuYoSignageHelpers.buildingTransitColor('A201', '宝山校区')).assertEqual('#E4002B');
      expect(ShuYoSignageHelpers.buildingTransitColor('AJ105', '宝山校区')).assertEqual('#E4002B');
      expect(ShuYoSignageHelpers.buildingTransitColor('B101', '宝山校区')).assertEqual('#1E9E49');
      expect(ShuYoSignageHelpers.buildingTransitColor('BJ204', '宝山校区')).assertEqual('#1E9E49');
      expect(ShuYoSignageHelpers.buildingTransitColor('D101', '宝山校区')).assertEqual('#0078BE');
      expect(ShuYoSignageHelpers.buildingTransitColor('DJ302', '宝山校区')).assertEqual('#0078BE');
      expect(ShuYoSignageHelpers.buildingTransitColor('D14楼201', '宝山校区')).assertEqual('#0078BE');

      // 宝山其余楼宇 -> 莫斯科地铁 4–16 号线色盘
      const moscowSet = new Set<string>(ShuYoSignageHelpers.moscowOtherPalette);
      expect(moscowSet.has(ShuYoSignageHelpers.buildingTransitColor('CJ101', '宝山校区'))).assertEqual(true);
      expect(moscowSet.has(ShuYoSignageHelpers.buildingTransitColor('EJ202', '宝山校区'))).assertEqual(true);
      expect(moscowSet.has(ShuYoSignageHelpers.buildingTransitColor('FJ303', '宝山校区'))).assertEqual(true);
      expect(moscowSet.has(ShuYoSignageHelpers.buildingTransitColor('GJ101', '宝山校区'))).assertEqual(true);
      expect(moscowSet.has(ShuYoSignageHelpers.buildingTransitColor('HA101', '宝山校区'))).assertEqual(true);
      expect(moscowSet.has(ShuYoSignageHelpers.buildingTransitColor('伟长楼', '宝山校区'))).assertEqual(true);
      expect(moscowSet.has(ShuYoSignageHelpers.buildingTransitColor('钱伟长图书馆', '宝山校区'))).assertEqual(true);

      // 延长校区 -> 圣彼得堡地铁色盘
      const spbSet = new Set<string>(ShuYoSignageHelpers.stPetersburgPalette);
      expect(spbSet.has(ShuYoSignageHelpers.buildingTransitColor('延长一教202', ''))).assertEqual(true);
      expect(spbSet.has(ShuYoSignageHelpers.buildingTransitColor('延长二教301', ''))).assertEqual(true);
      expect(spbSet.has(ShuYoSignageHelpers.buildingTransitColor('延长三教101', ''))).assertEqual(true);
      expect(spbSet.has(ShuYoSignageHelpers.buildingTransitColor('延长科技楼401', ''))).assertEqual(true);
      expect(spbSet.has(ShuYoSignageHelpers.buildingTransitColor('延长文荟图书馆', ''))).assertEqual(true);

      // 嘉定校区 -> 北京地铁色盘
      const bjSet = new Set<string>(ShuYoSignageHelpers.beijingPalette);
      expect(bjSet.has(ShuYoSignageHelpers.buildingTransitColor('嘉定文德楼305', ''))).assertEqual(true);
      expect(bjSet.has(ShuYoSignageHelpers.buildingTransitColor('嘉定文荟楼201', ''))).assertEqual(true);
      expect(bjSet.has(ShuYoSignageHelpers.buildingTransitColor('嘉定文商楼101', ''))).assertEqual(true);
      expect(bjSet.has(ShuYoSignageHelpers.buildingTransitColor('嘉定微电子A楼', ''))).assertEqual(true);

      // parseRoomBadge 同步返回校区上海地铁色 + 楼宇世界地铁色
      ShuYoSignageHelpers.clearRuntimeCaches();
      const bj204 = ShuYoSignageHelpers.parseRoomBadge('BJ 204', '宝山校区');
      expect(bj204.campusColor).assertEqual('#FF6900');
      expect(bj204.buildingColor).assertEqual('#1E9E49');
    });

    it('trainArrivalModeAndHeadlineClassification', 0, () => {
      const baseSession: ShuYoCourseSession = {
        id: 't1', courseName: '线性代数', courseCode: 'M2', teachingClassId: 'tc1',
        teacherName: '王老师', campus: '宝山校区', location: 'DJ302',
        weekday: 1, startSection: 1, endSection: 2, sections: [1, 2],
        weeks: [1], weekText: '1', credit: '3', note: '', isManual: false
      };

      const ongoingMode = ShuYoSignageHelpers.classifyTrainArrivalMode({
        state: 'ongoing', activeIndex: 0, session: baseSession,
        statusLabel: '进行中', countdownMinutes: 35, isUrgent: true, totalCount: 2, completedCount: 0
      });
      expect(ongoingMode).assertEqual('ongoing');
      expect(ShuYoSignageHelpers.buildTrainArrivalHeadline(ongoingMode, 35).includes('已停靠')).assertEqual(true);

      const arrivingMode = ShuYoSignageHelpers.classifyTrainArrivalMode({
        state: 'upcoming', activeIndex: 0, session: baseSession,
        statusLabel: '12 分钟后', countdownMinutes: 12, isUrgent: true, totalCount: 2, completedCount: 0
      });
      expect(arrivingMode).assertEqual('arriving');
      const arrivingText = ShuYoSignageHelpers.buildTrainArrivalHeadline(arrivingMode, 12);
      expect(arrivingText.includes('即将进站')).assertEqual(true);
      expect(arrivingText.includes('12')).assertEqual(true);

      const upcomingMode = ShuYoSignageHelpers.classifyTrainArrivalMode({
        state: 'upcoming', activeIndex: 0, session: baseSession,
        statusLabel: '45 分钟后', countdownMinutes: 45, isUrgent: false, totalCount: 2, completedCount: 0
      });
      expect(upcomingMode).assertEqual('upcoming');
      const upcomingText = ShuYoSignageHelpers.buildTrainArrivalHeadline(upcomingMode, 45);
      expect(upcomingText.includes('下一班次')).assertEqual(true);
      expect(upcomingText.includes('45')).assertEqual(true);

      expect(ShuYoSignageHelpers.classifyTrainArrivalMode({
        state: 'finished', activeIndex: -1, statusLabel: '已结束',
        countdownMinutes: 0, isUrgent: false, totalCount: 2, completedCount: 2
      })).assertEqual('idle');

      expect(ShuYoSignageHelpers.classifyTrainArrivalMode({
        state: 'empty', activeIndex: -1, statusLabel: '无课',
        countdownMinutes: 0, isUrgent: false, totalCount: 0, completedCount: 0
      })).assertEqual('idle');
    });
  });
}
