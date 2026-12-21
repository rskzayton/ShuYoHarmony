import { describe, expect, it } from '@ohos/hypium';
import { ShanghaiClock } from '../main/ets/core/ShanghaiClock';
import { ShuYoCampusCardBill } from '../main/ets/models/ShuYoModels';
import { AnnouncementService } from '../main/ets/services/AnnouncementService';
import { CampusCardService } from '../main/ets/services/CampusCardService';
import { HttpClientService } from '../main/ets/services/HttpClientService';
import { JsonHelpers } from '../main/ets/services/JsonHelpers';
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
  });
}
