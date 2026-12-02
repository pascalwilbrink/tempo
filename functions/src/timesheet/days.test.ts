import { describe, expect, it } from 'vitest';

import { buildTimesheetMonth, localDateKey, type TimesheetInput } from './days';

const base: TimesheetInput = {
  year: 2026,
  month: 8,
  assignmentId: 'a1',
  entries: [],
  leaveDays: [],
  holidays: [],
  workingDays: [1, 2, 3, 4, 5],
  hoursPerDay: 8,
  timeZone: 'Europe/Amsterdam',
};

/** An Amsterdam (CEST, UTC+2) time in August 2026. */
const at = (day: number, hour: number, minute = 0) =>
  new Date(Date.UTC(2026, 7, day, hour - 2, minute));

describe('buildTimesheetMonth', () => {
  it('sums finished entries per local day and type', () => {
    const month = buildTimesheetMonth({
      ...base,
      entries: [
        { assignmentId: 'a1', startedAt: at(3, 9), endedAt: at(3, 12, 30), type: 'worked', description: 'Release' },
        { assignmentId: 'a1', startedAt: at(3, 13), endedAt: at(3, 17), type: 'worked', description: 'Release' },
        { assignmentId: 'a1', startedAt: at(3, 17), endedAt: at(3, 18, 15), type: 'overtime', description: 'Hotfix' },
        // Running: left out.
        { assignmentId: 'a1', startedAt: at(4, 9), endedAt: null, type: 'worked' },
      ],
    });

    expect(month.daysInMonth).toBe(31);
    expect(month.entryCount).toBe(3);
    expect(month.days).toEqual([
      { day: 3, hours: { worked: 7.5, overtime: 1.25 }, description: 'Release; Hotfix' },
    ]);
  });

  it('uses the local start date, not UTC', () => {
    // 00:30 in Amsterdam on Sept 1 is still Aug 31 in UTC.
    const lateNight = new Date(Date.UTC(2026, 7, 31, 22, 30));
    expect(localDateKey(lateNight, 'Europe/Amsterdam')).toBe('2026-09-01');
    const month = buildTimesheetMonth({
      ...base,
      entries: [
        { assignmentId: 'a1', startedAt: lateNight, endedAt: new Date(lateNight.getTime() + 3_600_000), type: 'worked' },
        { assignmentId: 'a1', startedAt: at(1, 0, 30), endedAt: at(1, 1, 30), type: 'worked' },
      ],
    });
    expect(month.days.map((d) => d.day)).toEqual([1]);
  });

  it('only counts other assignments for absence', () => {
    const month = buildTimesheetMonth({
      ...base,
      entries: [
        { assignmentId: 'other', startedAt: at(5, 9), endedAt: at(5, 17), type: 'worked' },
        { assignmentId: 'other', startedAt: at(6, 9), endedAt: at(6, 17), type: 'sick_leave' },
      ],
    });
    expect(month.days).toEqual([{ day: 6, hours: { sick_leave: 8 } }]);
    expect(month.entryCount).toBe(1);
  });

  it('fills booked leave with its hours, and public holidays', () => {
    const month = buildTimesheetMonth({
      ...base,
      hoursPerDay: 7.5,
      entries: [
        { assignmentId: 'a1', startedAt: at(12, 9), endedAt: at(12, 13), type: 'worked' },
        // Imported PTO: its leave booking doesn't add hours again.
        { assignmentId: 'a1', startedAt: at(14, 9), endedAt: at(14, 17), type: 'pto' },
      ],
      leaveDays: [
        { date: '2026-08-10', type: 'vacation', hours: 7.5, note: 'Vaderschapsverlof' },
        { date: '2026-08-11', type: 'rnd', hours: 7.5, note: 'Conference' },
        // Half a day off next to 4h worked.
        { date: '2026-08-12', type: 'vacation', hours: 4, note: 'Half day' },
        { date: '2026-08-14', type: 'vacation', hours: 8 },
        { date: '2026-09-01', type: 'vacation', hours: 7.5 }, // other month
      ],
      holidays: [
        { date: '2026-08-13', name: 'Company day' },
        { date: '2026-08-15', name: 'Saturday holiday' }, // not a working day
        { date: '2026-08-10', name: 'Also leave' }, // leave wins
      ],
    });

    expect(month.days).toEqual([
      { day: 10, hours: { pto: 7.5 }, description: 'Vaderschapsverlof' },
      { day: 11, hours: { training: 7.5 }, description: 'Conference; R&D' },
      { day: 12, hours: { worked: 4, pto: 4 }, description: 'Half day' },
      { day: 13, hours: { public_holiday: 7.5 }, description: 'Company day' },
      { day: 14, hours: { pto: 8 } },
    ]);
  });

  it('knows the length of the month', () => {
    expect(buildTimesheetMonth({ ...base, year: 2028, month: 2 }).daysInMonth).toBe(29);
    expect(buildTimesheetMonth({ ...base, month: 9 }).daysInMonth).toBe(30);
  });
});
