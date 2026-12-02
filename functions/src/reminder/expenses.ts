/**
 * Decides the weekly push about expenses that have a receipt but weren't
 * emailed yet. Pure: no Firebase, so it is unit-tested directly.
 */
import type { LocalClock, ReminderMessage } from './daily';

export interface ExpenseReminderInput {
  today: LocalClock;
  /** ISO weekdays (1 = Monday … 7 = Sunday). */
  workingDays: number[];
  /** Public holidays (`yyyy-MM-dd`). */
  holidays: ReadonlySet<string>;
  /** ISO week (`2026-W49`) the last expense reminder was sent in. */
  lastSentWeek?: string | null;
  /** Amounts (euro cents) of expenses with a receipt, not emailed yet. */
  unsentCents: number[];
  /** Whether an address to send expenses to is set. */
  expenseEmailSet: boolean;
}

export type ExpenseReminderDecision =
  | { send: ReminderMessage }
  | { skip: string };

/** ISO 8601 week of a calendar date, e.g. `2026-W49`. */
export function isoWeekKey(year: number, month: number, day: number): string {
  const date = new Date(Date.UTC(year, month - 1, day));
  const weekday = date.getUTCDay() || 7;
  // The Thursday of this week decides the week's year.
  date.setUTCDate(date.getUTCDate() + 4 - weekday);
  const weekYear = date.getUTCFullYear();
  const firstDay = Date.UTC(weekYear, 0, 1);
  const week = Math.ceil(((date.getTime() - firstDay) / 86_400_000 + 1) / 7);
  return `${weekYear}-W${String(week).padStart(2, '0')}`;
}

const euros = (cents: number) =>
  new Intl.NumberFormat('en-IE', { style: 'currency', currency: 'EUR' }).format(
    cents / 100,
  );

/**
 * At most once a week, on a working day that isn't a public holiday: "N
 * expenses ready to send" when any expense has a receipt but wasn't
 * emailed. Without an address it points to Settings instead.
 */
export function decideExpenseReminder(
  input: ExpenseReminderInput,
): ExpenseReminderDecision {
  const { today } = input;
  if (input.unsentCents.length === 0) {
    return { skip: 'no expenses waiting to be sent' };
  }
  if (!input.workingDays.includes(today.weekday)) {
    return { skip: 'not one of your working days' };
  }
  if (input.holidays.has(today.dateKey)) return { skip: 'a public holiday' };
  const week = isoWeekKey(today.year, today.month, today.day);
  if (input.lastSentWeek === week) return { skip: 'already sent this week' };

  const count = input.unsentCents.length;
  const total = input.unsentCents.reduce((sum, cents) => sum + cents, 0);
  return {
    send: {
      title: `${count} expense${count === 1 ? '' : 's'} ready to send`,
      body: input.expenseEmailSet
        ? `${euros(total)} with receipts, not emailed yet.`
        : 'Add the address to send them to in Settings → Budgets.',
      route: input.expenseEmailSet ? '/budgets' : '/settings',
    },
  };
}
