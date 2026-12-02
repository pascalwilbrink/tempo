/**
 * Decides whether, and what, to push at the end of a working day.
 * Pure: no Firebase, so it is unit-tested directly.
 */
import { dateKey, daysInMonth } from '../timesheet/days';

/** The reminder fields of `preferences/settings` (`UserSettings`). */
export interface ReminderSettings {
  enabled: boolean;
  /** Minutes after midnight, local time. */
  minute: number;
  /** ISO weekdays (1 = Monday … 7 = Sunday). */
  workingDays: number[];
  hoursPerDay: number;
}

/** Mirrors `UserSettings.fromMap` defaults in the app. */
export function parseReminderSettings(
  data: Record<string, unknown> | undefined,
): ReminderSettings {
  const days = Array.isArray(data?.workingDays)
    ? data.workingDays.filter(
        (day): day is number =>
          typeof day === 'number' && Number.isInteger(day) && day >= 1 && day <= 7,
      )
    : undefined;
  const minute = data?.reminderMinute;
  const hoursPerDay = data?.hoursPerDay;
  return {
    enabled: data?.reminderEnabled === true,
    minute:
      typeof minute === 'number' && minute >= 0 && minute < 24 * 60
        ? Math.floor(minute)
        : 17 * 60,
    workingDays: days ?? [1, 2, 3, 4, 5],
    hoursPerDay:
      typeof hoursPerDay === 'number' && hoursPerDay > 0 ? hoursPerDay : 8,
  };
}

/** Date, time of day and weekday of an instant in a time zone. */
export interface LocalClock {
  year: number;
  month: number;
  day: number;
  /** `yyyy-MM-dd`. */
  dateKey: string;
  /** Minutes after midnight. */
  minute: number;
  /** ISO weekday (1 = Monday … 7 = Sunday). */
  weekday: number;
}

export function localClock(now: Date, timeZone: string): LocalClock {
  const parts = Object.fromEntries(
    new Intl.DateTimeFormat('en-US', {
      timeZone,
      year: 'numeric',
      month: 'numeric',
      day: 'numeric',
      hour: 'numeric',
      minute: 'numeric',
      hourCycle: 'h23',
    })
      .formatToParts(now)
      .map((part) => [part.type, part.value]),
  );
  const year = Number(parts.year);
  const month = Number(parts.month);
  const day = Number(parts.day);
  return {
    year,
    month,
    day,
    dateKey: dateKey(year, month, day),
    minute: Number(parts.hour) * 60 + Number(parts.minute),
    weekday: isoWeekday(year, month, day),
  };
}

function isoWeekday(year: number, month: number, day: number): number {
  const weekday = new Date(Date.UTC(year, month - 1, day)).getUTCDay();
  return weekday === 0 ? 7 : weekday;
}

const MONTHS = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

export interface ReminderInput {
  today: LocalClock;
  workingDays: number[];
  /** Public holidays (`yyyy-MM-dd`), at least those of today's month. */
  holidays: ReadonlySet<string>;
  /** Today is booked off in full (a half day still gets the reminder). */
  onLeave: boolean;
  /** Anything (including a running timer) starts today. */
  loggedToday: boolean;
  /** A timesheet was already generated for today's month. */
  timesheetGenerated: boolean;
}

export interface ReminderMessage {
  title: string;
  body: string;
  /** App route the notification opens. */
  route: string;
  /** Offer "Default hours" (log the weekday's default template). */
  defaultHours?: boolean;
}

const isWorkday = (
  year: number,
  month: number,
  day: number,
  workingDays: number[],
  holidays: ReadonlySet<string>,
) =>
  workingDays.includes(isoWeekday(year, month, day)) &&
  !holidays.has(dateKey(year, month, day));

/** Whether no workday follows today in its month. */
export function isLastWorkdayOfMonth(
  today: LocalClock,
  workingDays: number[],
  holidays: ReadonlySet<string>,
): boolean {
  for (let day = today.day + 1; day <= daysInMonth(today.year, today.month); day++) {
    if (isWorkday(today.year, today.month, day, workingDays, holidays)) {
      return false;
    }
  }
  return true;
}

/** The push to send, or why there is none (for the logs). */
export type ReminderDecision =
  | { send: ReminderMessage }
  | { skip: string };

/**
 * Decides the end-of-day push. Only on working days that are not public
 * holidays:
 * - nothing logged yet (and not booked off in full) → log today's hours;
 * - on the month's last workday without a generated timesheet → generate it.
 * Otherwise says why nothing is sent.
 */
export function decideDailyReminder(input: ReminderInput): ReminderDecision {
  const { today, workingDays, holidays } = input;
  if (!workingDays.includes(today.weekday)) {
    return { skip: 'not one of your working days' };
  }
  if (holidays.has(today.dateKey)) return { skip: 'a public holiday' };
  const needsHours = !input.loggedToday && !input.onLeave;
  const lastWorkday = isLastWorkdayOfMonth(today, workingDays, holidays);
  const needsTimesheet = !input.timesheetGenerated && lastWorkday;
  const month = MONTHS[today.month - 1];

  if (needsHours) {
    return {
      send: {
        title: 'Log today’s hours',
        body: needsTimesheet
          ? `Nothing is logged for today yet. It’s the last workday of ${month}, ` +
            'so generate your timesheet afterwards.'
          : 'Nothing is logged for today yet.',
        route: '/time-tracking',
        defaultHours: true,
      },
    };
  }
  if (needsTimesheet) {
    return {
      send: {
        title: `Generate your ${month} timesheet`,
        body: `It’s the last workday of ${month}. Generate the timesheet once ` +
          'today’s hours are in.',
        route: `/timesheets?month=${today.dateKey.slice(0, 7)}`,
      },
    };
  }
  const why = input.loggedToday ? 'time is already logged today' : 'today is booked off';
  return {
    skip: lastWorkday ? `${why} and ${month}'s timesheet is generated` : why,
  };
}

/** The end-of-day push, or `null` when there is nothing to say. */
export function buildDailyReminder(input: ReminderInput): ReminderMessage | null {
  const decision = decideDailyReminder(input);
  return 'send' in decision ? decision.send : null;
}

/** `17:05` for minutes after midnight. */
export function formatMinute(minute: number): string {
  const pad = (n: number) => String(n).padStart(2, '0');
  return `${pad(Math.floor(minute / 60))}:${pad(minute % 60)}`;
}
