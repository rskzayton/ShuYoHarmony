import { ShanghaiClock } from '../../core/ShanghaiClock';
import {
  ShuYoLibraryArea,
  ShuYoLibraryBookingRecord,
  ShuYoLibrarySeat,
  ShuYoLibraryVenue
} from '../../models/ShuYoModels';
import { LibraryFloorPlanLayout } from '../LibraryFloorPlanLayout';

interface ShuYoAreaSeatBuildSpec {
  prefix: string;
  count: number;
  digits: number;
}

/**
 * 图书馆预约演示态/离线座位模拟生成与宝山 24H 学习空间全馆总览合并器。
 */
export class LibraryBookingDemoGenerator {
  static hasTimeOverlap(beginA: string, endA: string, beginB: string, endB: string): boolean {
    return beginA < endB && endA > beginB;
  }

  private static getAreaSeatSpec(venueId: string, areaIdx: number): ShuYoAreaSeatBuildSpec {
    if (venueId === 'studySpace') {
      if (areaIdx === 0) {
        return { prefix: 'A', count: 18, digits: 3 };
      }
      if (areaIdx === 1) {
        return { prefix: 'B', count: 171, digits: 3 };
      }
      return { prefix: 'C', count: 109, digits: 3 };
    }
    if (venueId === 'qianweichang') {
      if (areaIdx === 0) {
        return { prefix: '', count: 248, digits: 3 };
      }
      if (areaIdx === 1) {
        return { prefix: '', count: 56, digits: 3 };
      }
      if (areaIdx === 2) {
        return { prefix: '', count: 123, digits: 3 };
      }
      return { prefix: '', count: 58, digits: 3 };
    }
    return { prefix: '', count: 40, digits: 3 };
  }

  private static formatSeatCode(prefix: string, num: number, digits: number): string {
    let nStr = `${num}`;
    while (nStr.length < digits) {
      nStr = `0${nStr}`;
    }
    return `${prefix}${nStr}`;
  }

  private static hashString(input: string): number {
    let h = 2166136261;
    for (let i = 0; i < input.length; i++) {
      h ^= input.charCodeAt(i);
      h = Math.imul(h, 16777619);
    }
    return h >>> 0;
  }

  private static computeSimulatedOccupied(
    venueId: string,
    areaIdx: number,
    seatNum: number,
    day: string,
    startTime: string,
    endTime: string
  ): boolean {
    const startHour = parseInt(startTime.substring(0, 2), 10);
    const peakPercent = (!Number.isNaN(startHour) && startHour >= 13 && startHour <= 17)
      ? 55
      : ((!Number.isNaN(startHour) && startHour >= 9 && startHour <= 12) ? 42 : 28);
    const key = `${venueId}|${areaIdx}|${seatNum}|${day}|${startTime}-${endTime}`;
    const bucket = LibraryBookingDemoGenerator.hashString(key) % 100;
    return bucket < peakPercent;
  }

  static buildAreasForVenue(
    venue: ShuYoLibraryVenue,
    bookings: ShuYoLibraryBookingRecord[]
  ): ShuYoLibraryArea[] {
    return LibraryBookingDemoGenerator.buildAreasForSlot(
      venue,
      ShanghaiClock.dateStrWithOffset(0),
      '09:00',
      '12:00',
      bookings
    );
  }

  static buildAreasForSlot(
    venue: ShuYoLibraryVenue,
    day: string,
    startTime: string,
    endTime: string,
    bookings: ShuYoLibraryBookingRecord[]
  ): ShuYoLibraryArea[] {
    const slotBegin = `${day} ${startTime}`;
    const slotEnd = `${day} ${endTime}`;
    const areas: ShuYoLibraryArea[] = [];

    for (let i = 0; i < venue.areaNames.length; i++) {
      const areaId = `${venue.id}-${i}`;
      const spec = LibraryBookingDemoGenerator.getAreaSeatSpec(venue.id, i);
      const seats: ShuYoLibrarySeat[] = [];
      let freeCount = 0;

      for (let s = 1; s <= spec.count; s++) {
        const label = LibraryBookingDemoGenerator.formatSeatCode(spec.prefix, s, spec.digits);
        const seatId = `${areaId}-${label}`;
        const isDisabled = venue.id === 'studySpace'
          ? (s % 47 === 0)
          : (s === 5 || s === 24);

        let isBooked = false;
        for (let b = 0; b < bookings.length; b++) {
          const rec = bookings[b];
          if (rec.status !== 'BOOKING' && rec.status !== 'IN_USE') {
            continue;
          }
          const matchesSeat = rec.seatId === seatId ||
            (rec.areaId === areaId && rec.seatLabel === label);
          if (matchesSeat &&
            rec.day === day &&
            LibraryBookingDemoGenerator.hasTimeOverlap(rec.beginTime, rec.endTime, slotBegin, slotEnd)) {
            isBooked = true;
            break;
          }
        }

        const isBusy = isDisabled
          ? true
          : LibraryBookingDemoGenerator.computeSimulatedOccupied(venue.id, i, s, day, startTime, endTime);

        if (!isDisabled && !isBusy && !isBooked) {
          freeCount++;
        }

        seats.push({
          id: seatId,
          seatLabel: label,
          areaId: areaId,
          isBusy: isBusy,
          isDisabled: isDisabled,
          isBooked: isBooked
        });
      }

      areas.push({
        id: areaId,
        name: venue.areaNames[i],
        totalCount: seats.length,
        freeCount: freeCount,
        seats: seats
      });
    }
    return areas;
  }

  static mergeStudySpaceOverviewArea(zoneAreas: ShuYoLibraryArea[]): ShuYoLibraryArea {
    const mergedSeats: ShuYoLibrarySeat[] = [];
    let totalFree = 0;
    for (let i = 0; i < zoneAreas.length; i++) {
      const area = zoneAreas[i];
      for (let s = 0; s < area.seats.length; s++) {
        const seat = area.seats[s];
        const parsed = LibraryFloorPlanLayout.normalizeSeatCode(seat.seatLabel, area.name);
        const normalizedLabel = parsed !== undefined
          ? LibraryFloorPlanLayout.formatNormalizedCode(parsed.prefix, parsed.num)
          : seat.seatLabel;
        if (!seat.isDisabled && !seat.isBusy && !seat.isBooked) {
          totalFree++;
        }
        mergedSeats.push({
          id: seat.id,
          seatLabel: normalizedLabel,
          areaId: seat.areaId,
          isBusy: seat.isBusy,
          isDisabled: seat.isDisabled,
          isBooked: seat.isBooked
        });
      }
    }
    return {
      id: 'studySpace-all',
      name: '全馆总览 (A+B+C)',
      totalCount: mergedSeats.length,
      freeCount: totalFree,
      seats: mergedSeats
    };
  }
}
