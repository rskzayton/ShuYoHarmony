import { describe, expect, it } from '@ohos/hypium';
import { ShanghaiClock } from '../main/ets/core/ShanghaiClock';
import { ShuYoCampusCardBill } from '../main/ets/models/ShuYoModels';
import { AnnouncementService } from '../main/ets/services/AnnouncementService';
import { CampusCardService } from '../main/ets/services/CampusCardService';
import { ExamQueryService } from '../main/ets/services/ExamQueryService';
import { HttpClientService } from '../main/ets/services/HttpClientService';
import { JsonHelpers } from '../main/ets/services/JsonHelpers';
import { LibraryFloorPlanLayout } from '../main/ets/services/LibraryFloorPlanLayout';
import { ScheduleService } from '../main/ets/services/ScheduleService';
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

      const sampleJson: Record<string, Object> = {
        'items': [
          {
            'kch': 'A101',
            'kcmc': '高等数学',
            'ksmc': '期末考试',
            'kssj': '2026-12-10(08:30-10:30)',
            'cdmc': 'AJ101',
            'cdxqmc': '宝山校区',
            'zwh': '12',
            'jsxx': '1001/张三;1002/李四'
          },
          {
            'kch': 'B202',
            'kcmc': '数据结构',
            'ksmc': '期末考试',
            'kssj': '2026-12-29(13:30-15:30)',
            'cdmc': 'BJ202',
            'cdxqmc': '宝山校区',
            'zwh': '28',
            'jsxx': '2003/王五'
          }
        ]
      };
      const parsed = ExamQueryService.parseExamItems(sampleJson);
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
}
