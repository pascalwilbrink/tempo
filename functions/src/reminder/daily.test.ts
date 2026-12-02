import { describe, expect, it } from 'vitest';

import {
  buildDailyReminder,
  localClock,
  parseReminderSettings,
  type ReminderInput,
} from './daily';

const amsterdam = (iso: string) => localClock(new Date(iso), 'Europe/Amsterdam');

// Wednesday 2 December 2026, 17:30 in Amsterdam (CET, UTC+1).
const wednesday = amsterdam('2026-12-02T16:30:00Z');

const input = (overrides: Partial<ReminderInput> = {}): ReminderInput => ({
  today: wednesday,
  workingDays: [1, 2, 3, 4, 5],
  holidays: new Set(),
  onLeave: false,
  loggedToday: false,
  timesheetGenerated: false,
  ...overrides,
});

describe('localClock', () => {
  it('uses the local date, time and weekday', () => {
    expect(wednesday).toMatchObject({
      dateKey: '2026-12-02',
      minute: 17 * 60 + 30,
      weekday: 3,
    });
    // 23:30 UTC on Dec 31 is already New Year in Amsterdam.
    expect(amsterdam('2026-12-31T23:30:00Z')).toMatchObject({
      dateKey: '2027-01-01',
      minute: 30,
      weekday: 5,
    });
  });
});

describe('parseReminderSettings', () => {
  it('falls back to the app defaults', () => {
    expect(parseReminderSettings(undefined)).toEqual({
      enabled: false,
      minute: 17 * 60,
      workingDays: [1, 2, 3, 4, 5],
      hoursPerDay: 8,
    });
    expect(
      parseReminderSettings({
        reminderEnabled: true,
        reminderMinute: 16 * 60 + 45,
        workingDays: [1, 2, 3, 4, 9],
        hoursPerDay: 7.5,
      }),
    ).toEqual({
      enabled: true,
      minute: 16 * 60 + 45,
      workingDays: [1, 2, 3, 4],
      hoursPerDay: 7.5,
    });
  });
});

describe('buildDailyReminder', () => {
  it('reminds on a workday with nothing logged', () => {
    expect(buildDailyReminder(input())).toEqual({
      title: 'Log today’s hours',
      body: 'Nothing is logged for today yet.',
      route: '/time-tracking',
    });
  });

  it('stays quiet when logged, on leave, on a holiday or a day off', () => {
    expect(buildDailyReminder(input({ loggedToday: true }))).toBeNull();
    expect(buildDailyReminder(input({ onLeave: true }))).toBeNull();
    expect(
      buildDailyReminder(input({ holidays: new Set(['2026-12-02']) })),
    ).toBeNull();
    expect(
      buildDailyReminder(input({ today: amsterdam('2026-12-05T16:30:00Z') })),
    ).toBeNull();
    expect(buildDailyReminder(input({ workingDays: [1, 2] }))).toBeNull();
  });

  describe('on the last workday of the month', () => {
    // Thursday 31 December.
    const thursday = amsterdam('2026-12-31T16:30:00Z');

    it('also asks for the timesheet', () => {
      expect(buildDailyReminder(input({ today: thursday }))).toMatchObject({
        title: 'Log today’s hours',
        body: expect.stringContaining('last workday of December'),
      });
    });

    it('asks only for the timesheet once the day is logged', () => {
      expect(
        buildDailyReminder(input({ today: thursday, loggedToday: true })),
      ).toEqual({
        title: 'Generate your December timesheet',
        body: expect.stringContaining('last workday of December'),
        route: '/timesheets?month=2026-12',
      });
      expect(
        buildDailyReminder(
          input({ today: thursday, loggedToday: true, timesheetGenerated: true }),
        ),
      ).toBeNull();
    });

    it('skips holidays and days off when finding the last workday', () => {
      const tuesday = amsterdam('2026-12-29T16:30:00Z');
      expect(
        buildDailyReminder(
          input({
            today: tuesday,
            loggedToday: true,
            holidays: new Set(['2026-12-30', '2026-12-31']),
          }),
        )?.title,
      ).toBe('Generate your December timesheet');
      expect(
        buildDailyReminder(input({ today: tuesday, loggedToday: true })),
      ).toBeNull();
    });
  });
});
