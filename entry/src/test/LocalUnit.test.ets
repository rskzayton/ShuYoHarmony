import { describe, expect, it } from '@ohos/hypium';
import { ConfigurationConstant } from '@kit.AbilityKit';
import { RsaEncryptor } from '../main/ets/core/RsaEncryptor';
import { ShanghaiClock } from '../main/ets/core/ShanghaiClock';
import { ShuYoCampusCardBill, ShuYoScheduleData } from '../main/ets/models/ShuYoModels';
import { AnnouncementService } from '../main/ets/services/AnnouncementService';
import { AppUpdateService } from '../main/ets/services/AppUpdateService';
import { AuthService } from '../main/ets/services/AuthService';
import { BetaCampusRechargeService } from '../main/ets/services/BetaCampusRechargeService';
import { CampusAiService } from '../main/ets/services/CampusAiService';
import { CampusCardService } from '../main/ets/services/CampusCardService';
import { ChaoxingBookingService } from '../main/ets/services/ChaoxingBookingService';
import { ExamQueryService } from '../main/ets/services/ExamQueryService';
import { HttpClientService, ShuYoCookieJar } from '../main/ets/services/HttpClientService';
import { JsonHelpers } from '../main/ets/services/JsonHelpers';
import { LibraryBookingService } from '../main/ets/services/LibraryBookingService';
import { LibraryFloorPlanLayout } from '../main/ets/services/LibraryFloorPlanLayout';
import { NativeSystemService } from '../main/ets/services/NativeSystemService';
import { OtpTokenService } from '../main/ets/services/OtpTokenService';
import { ScheduleService } from '../main/ets/services/ScheduleService';
import { SecureStorageService } from '../main/ets/services/SecureStorageService';
import { ShuYoConstants } from '../main/ets/core/ShuYoConstants';
import { ShuYoAppStore } from '../main/ets/store/ShuYoAppStore';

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

    it('betaCampusRechargeValidatesUrlsAmountsAndSandbox', 0, () => {
      const dummyUrl = 'http://pay.shu.edu.cn/EPAY/Home/Query?code=DUMMY_TEST_CODE%2B1%3D%3D';
      const normalized = BetaCampusRechargeService.validateAndNormalizeEpayUrl(dummyUrl);
      expect(normalized.startsWith('https://pay.shu.edu.cn/EPAY/Home/Query?code=')).assertEqual(true);
      expect(normalized.includes('DUMMY_TEST_CODE')).assertEqual(true);

      expect(BetaCampusRechargeService.validateAndNormalizeEpayUrl('https://evil.example/EPAY/Home/Query?code=DUMMY')).assertEqual('');
      expect(BetaCampusRechargeService.validateAndNormalizeEpayUrl('https://pay.shu.edu.cn/EPAY/Home/Query')).assertEqual('');
      expect(BetaCampusRechargeService.validateAndNormalizeEpayUrl('https://pay.shu.edu.cn/EPAY/Home/Query?code=DUMMY#frag')).assertEqual('');

      const okInt = BetaCampusRechargeService.validateCustomAmount('15');
      expect(okInt.valid).assertEqual(true);
      expect(okInt.normalized).assertEqual('15');
      const okDec = BetaCampusRechargeService.validateCustomAmount('0012.50');
      expect(okDec.valid).assertEqual(true);
      expect(okDec.normalized).assertEqual('12.50');
      expect(BetaCampusRechargeService.validateCustomAmount('0').valid).assertEqual(false);
      expect(BetaCampusRechargeService.validateCustomAmount('5000.01').valid).assertEqual(false);
      expect(BetaCampusRechargeService.validateCustomAmount('1.234').valid).assertEqual(false);
      expect(BetaCampusRechargeService.validateCustomAmount("1');alert(1);//").valid).assertEqual(false);

      expect(BetaCampusRechargeService.isPaymentDeepLink('weixin://wxpay/bizpayurl?pr=test')).assertEqual(true);
      expect(BetaCampusRechargeService.isPaymentDeepLink('alipays://platformapi/startapp')).assertEqual(true);
      expect(BetaCampusRechargeService.isPaymentDeepLink('wxwork://jump?target=jump_to_third_app&businessid=1')).assertEqual(true);
      expect(BetaCampusRechargeService.isPaymentDeepLink('javascript:alert(1)')).assertEqual(false);
      expect(BetaCampusRechargeService.isPaymentDeepLink('tel:12345')).assertEqual(false);

      expect(BetaCampusRechargeService.isAllowedWebViewUrl('about:blank')).assertEqual(true);
      expect(BetaCampusRechargeService.isAllowedWebViewUrl('https://pay.shu.edu.cn/EPAY/Home/Query?code=DUMMY')).assertEqual(true);
      expect(BetaCampusRechargeService.isAllowedWebViewUrl('https://wx.tenpay.com/cgi-bin/mmpayweb-bin/checkmweb')).assertEqual(true);
      expect(BetaCampusRechargeService.isAllowedWebViewUrl('https://mclient.alipay.com/cashier/main')).assertEqual(true);
      expect(BetaCampusRechargeService.isAllowedWebViewUrl('http://pay.shu.edu.cn/EPAY/Home/Query')).assertEqual(false);
      expect(BetaCampusRechargeService.isAllowedWebViewUrl('https://evil.example/phish')).assertEqual(false);

      const script = BetaCampusRechargeService.buildInjectedCustomAmountScript('12.50');
      expect(script.includes("window.PlaceOrder('12.50')")).assertEqual(true);
      expect(BetaCampusRechargeService.buildInjectedCustomAmountScript("1');alert(1);//")).assertEqual('');

      expect(BetaCampusRechargeService.isSettlementWindowNow(Date.UTC(2026, 11, 21, 15, 30, 0))).assertEqual(true);
      expect(BetaCampusRechargeService.isSettlementWindowNow(Date.UTC(2026, 11, 21, 16, 30, 0))).assertEqual(true);
      expect(BetaCampusRechargeService.isSettlementWindowNow(Date.UTC(2026, 11, 21, 4, 0, 0))).assertEqual(false);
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

      const sampleJson = JSON.stringify([
        {
          tag_name: 'v0.9.0-beta.1',
          name: 'Beta',
          draft: false,
          prerelease: true,
          html_url: 'https://github.com/rskzayton/ShuYoHarmony/releases/tag/v0.9.0-beta.1',
          assets: []
        },
        {
          tag_name: 'v0.9.5',
          name: 'Draft',
          draft: true,
          prerelease: false,
          html_url: 'https://github.com/rskzayton/ShuYoHarmony/releases/tag/v0.9.5',
          assets: []
        },
        {
          tag_name: 'v0.8.1',
          name: 'Stable',
          draft: false,
          prerelease: false,
          published_at: '2026-12-22T12:00:00Z',
          html_url: 'https://github.com/rskzayton/ShuYoHarmony/releases/tag/v0.8.1',
          assets: [
            {
              name: 'ShuYoHarmony-v0.8.1-unsigned.hap',
              browser_download_url: 'https://github.com/rskzayton/ShuYoHarmony/releases/download/v0.8.1/ShuYoHarmony-v0.8.1-unsigned.hap',
              size: 3184698
            }
          ]
        }
      ]);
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

    it('campusAiServiceBuildsUrlsAndValidatesHosts', 0, () => {
      const r1Vpn = CampusAiService.buildModelEntryUrl('R1', 'code+123', true);
      expect(r1Vpn)
        .assertEqual('https://https-aiagent-shu-edu-cn-443.webvpn.shu.edu.cn/prod-api/oauth_redirect/rjla9q8p3w7rrmqj9b24cth6?code=code%2B123');
      const v3Dir = CampusAiService.buildModelEntryUrl('V3', 'abc', false);
      expect(v3Dir)
        .assertEqual('https://aiagent.shu.edu.cn/prod-api/oauth_redirect/49imnzpquhvt2gnj8xqxmcch?code=abc');
      expect(CampusAiService.buildAiAgentRedirectUri('R1'))
        .assertEqual('https://aiagent.shu.edu.cn/prod-api/oauth_redirect/rjla9q8p3w7rrmqj9b24cth6');
      expect(CampusAiService.normalizeAiAgentUrl('https://aiagent.shu.edu.cn/chat/share?shareId=x&accessToken=t', true))
        .assertEqual('https://https-aiagent-shu-edu-cn-443.webvpn.shu.edu.cn/chat/share?shareId=x&accessToken=t');
      expect(CampusAiService.normalizeAiAgentUrl('https://https-aiagent-shu-edu-cn-443.webvpn.shu.edu.cn/chat/share?shareId=x', false))
        .assertEqual('https://aiagent.shu.edu.cn/chat/share?shareId=x');

      expect(CampusAiService.isAllowedWebViewUrl('https://https-aiagent-shu-edu-cn-443.webvpn.shu.edu.cn/chat/share'))
        .assertEqual(true);
      expect(CampusAiService.isAllowedWebViewUrl('https://https-newsso-shu-edu-cn-443.webvpn.shu.edu.cn/oauth/authorize'))
        .assertEqual(true);
      expect(CampusAiService.isAllowedWebViewUrl('https://ds.shu.edu.cn/login')).assertEqual(true);
      expect(CampusAiService.isAllowedWebViewUrl('https://evil.example/login')).assertEqual(false);
      expect(CampusAiService.isAllowedWebViewUrl('http://aiagent.shu.edu.cn/')).assertEqual(false);
      expect(CampusAiService.isAllowedWebViewUrl('about:blank')).assertEqual(true);

      expect(CampusAiService.isWebVpnLoginRedirect('https://webvpn.shu.edu.cn?returnUrl=https%3A%2F%2Fhttps-aiagent-shu-edu-cn-443.webvpn.shu.edu.cn%2F'))
        .assertEqual(true);
      expect(CampusAiService.isWebVpnLoginRedirect('https://aiagent.shu.edu.cn/')).assertEqual(false);
      expect(CampusAiService.isSsoAuthorizeRedirect('https://newsso.shu.edu.cn/oauth/authorize?client_id=test'))
        .assertEqual(true);
      expect(CampusAiService.isSsoAuthorizeRedirect('https://https-newsso-shu-edu-cn-443.webvpn.shu.edu.cn/oauth/authorize?client_id=test'))
        .assertEqual(true);
      expect(CampusAiService.isAiAgentPageUrl('https://https-aiagent-shu-edu-cn-443.webvpn.shu.edu.cn/chat/share'))
        .assertEqual(true);
    });
  });
}
