import { describe, expect, it } from 'vitest';

import { localClock } from './daily';
import {
  decideExpenseReminder,
  isoWeekKey,
  type ExpenseReminderInput,
} from './expenses';

// Wednesday 2 December 2026, 17:30 in Amsterdam.
const wednesday = localClock(new Date('2026-12-02T16:30:00Z'), 'Europe/Amsterdam');

const input = (
  overrides: Partial<ExpenseReminderInput> = {},
): ExpenseReminderInput => ({
  today: wednesday,
  workingDays: [1, 2, 3, 4, 5],
  holidays: new Set(),
  lastSentWeek: null,
  unsentCents: [24950, 4550],
  expenseEmailSet: true,
  ...overrides,
});

describe('isoWeekKey', () => {
  it('numbers weeks the ISO way, across year ends', () => {
    expect(isoWeekKey(2026, 12, 2)).toBe('2026-W49');
    expect(isoWeekKey(2026, 1, 1)).toBe('2026-W01');
    // Friday 1 January 2027 belongs to the last week of 2026.
    expect(isoWeekKey(2027, 1, 1)).toBe('2026-W53');
    expect(isoWeekKey(2024, 12, 30)).toBe('2025-W01');
  });
});

describe('decideExpenseReminder', () => {
  it('nudges about unsent expenses with their total', () => {
    expect(decideExpenseReminder(input())).toEqual({
      send: {
        title: '2 expenses ready to send',
        body: '€295.00 with receipts, not emailed yet.',
        route: '/budgets',
      },
    });
  });

  it('points to Settings without an address', () => {
    const decision = decideExpenseReminder(input({ expenseEmailSet: false }));
    expect(decision).toMatchObject({
      send: { route: '/settings', title: '2 expenses ready to send' },
    });
  });

  it('sends at most once a week, on working days', () => {
    expect(decideExpenseReminder(input({ lastSentWeek: '2026-W49' }))).toEqual({
      skip: 'already sent this week',
    });
    expect(
      decideExpenseReminder(input({ lastSentWeek: '2026-W48' })),
    ).toHaveProperty('send');
    expect(
      decideExpenseReminder(
        input({
          today: localClock(new Date('2026-12-05T16:30:00Z'), 'Europe/Amsterdam'),
        }),
      ),
    ).toEqual({ skip: 'not one of your working days' });
    expect(
      decideExpenseReminder(input({ holidays: new Set(['2026-12-02']) })),
    ).toEqual({ skip: 'a public holiday' });
  });

  it('stays quiet when nothing is waiting', () => {
    expect(decideExpenseReminder(input({ unsentCents: [] }))).toEqual({
      skip: 'no expenses waiting to be sent',
    });
  });
});
