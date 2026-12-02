/**
 * Turns a month of Tempo data into the per-day hours a timesheet shows.
 * Pure: no Firebase, so it is unit-tested directly.
 */

/** `TimeEntryType.storageValue` in the app. */
export const ENTRY_TYPES = [
  'worked',
  'overtime',
  'sick_leave',
  'pto',
  'public_holiday',
  'available',
  'training',
  'other',
  'standby',
] as const;

export type EntryType = (typeof ENTRY_TYPES)[number];

/**
 * Absence is personal, not tied to the work for one client, so it is
 * included whichever assignment it was logged on. Everything else only
 * counts for the exported assignment.
 */
export const ABSENCE_TYPES: ReadonlySet<EntryType> = new Set([
  'sick_leave',
  'pto',
  'public_holiday',
]);

/** Mirrors `TimeEntryType.fromStorageValue`: unknown values are `worked`. */
export function entryType(value: unknown): EntryType {
  return (ENTRY_TYPES as readonly unknown[]).includes(value)
    ? (value as EntryType)
    : 'worked';
}

export interface ExportEntry {
  assignmentId: string;
  startedAt: Date;
  /** `null` while the timer is running; such entries are left out. */
  endedAt: Date | null;
  type: EntryType;
  description?: string | null;
}

export interface ExportLeaveDay {
  /** `yyyy-MM-dd` (the leave day's document id). */
  date: string;
  type: 'vacation' | 'rnd';
  /** Hours of leave that day (bookings without hours: hours per day). */
  hours: number;
  /** The note written when booking; goes in the day's description. */
  note?: string | null;
}

export interface ExportHoliday {
  /** `yyyy-MM-dd` (the holiday's document id). */
  date: string;
  name?: string | null;
}

export interface TimesheetInput {
  year: number;
  /** 1-12. */
  month: number;
  assignmentId: string;
  entries: ExportEntry[];
  leaveDays: ExportLeaveDay[];
  holidays: ExportHoliday[];
  /** ISO weekdays (1 = Monday … 7 = Sunday). */
  workingDays: number[];
  hoursPerDay: number;
  /** The user's time zone; entries count on their local start date. */
  timeZone: string;
}

export interface TimesheetDay {
  /** Day of month, 1-31. */
  day: number;
  hours: Partial<Record<EntryType, number>>;
  description?: string;
}

export interface TimesheetMonth {
  year: number;
  month: number;
  daysInMonth: number;
  /** Only days with hours or a description, in date order. */
  days: TimesheetDay[];
  /** Number of time entries that went into the sheet. */
  entryCount: number;
}

export function daysInMonth(year: number, month: number): number {
  return new Date(Date.UTC(year, month, 0)).getUTCDate();
}

/** `yyyy-MM-dd` of an instant in a time zone. */
export function localDateKey(instant: Date, timeZone: string): string {
  // en-CA formats dates as yyyy-MM-dd.
  return new Intl.DateTimeFormat('en-CA', {
    timeZone,
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  }).format(instant);
}

export function dateKey(year: number, month: number, day: number): string {
  return `${year}-${String(month).padStart(2, '0')}-${String(day).padStart(2, '0')}`;
}

/** ISO weekday (1 = Monday … 7 = Sunday) of a calendar date. */
function isoWeekday(year: number, month: number, day: number): number {
  const weekday = new Date(Date.UTC(year, month - 1, day)).getUTCDay();
  return weekday === 0 ? 7 : weekday;
}

const round2 = (value: number) => Math.round(value * 100) / 100;

/**
 * Builds the month's days:
 * - finished entries on the assignment (absence types from any assignment),
 *   summed per type on their local start date, with their descriptions;
 * - booked leave with its hours (vacation as PTO, R&D as training), minus
 *   hours already logged as that type that day (e.g. imported PTO), so a
 *   half day of leave next to worked hours shows both; its note is added
 *   to the description either way;
 * - public holidays on working days without entries or leave, at hours per
 *   day.
 */
export function buildTimesheetMonth(input: TimesheetInput): TimesheetMonth {
  const { year, month } = input;
  const length = daysInMonth(year, month);
  const prefix = dateKey(year, month, 1).slice(0, 8);
  const days = new Map<number, { hours: Map<EntryType, number>; notes: string[] }>();
  const dayFor = (day: number) => {
    let value = days.get(day);
    if (!value) {
      value = { hours: new Map(), notes: [] };
      days.set(day, value);
    }
    return value;
  };
  const addNote = (notes: string[], note: string | null | undefined) => {
    const text = note?.trim();
    if (text && !notes.includes(text)) notes.push(text);
  };

  let entryCount = 0;
  for (const entry of input.entries) {
    if (!entry.endedAt) continue;
    if (
      entry.assignmentId !== input.assignmentId &&
      !ABSENCE_TYPES.has(entry.type)
    ) {
      continue;
    }
    const key = localDateKey(entry.startedAt, input.timeZone);
    if (!key.startsWith(prefix)) continue;
    const hours =
      (entry.endedAt.getTime() - entry.startedAt.getTime()) / 3_600_000;
    if (!(hours > 0)) continue;
    const day = dayFor(Number(key.slice(8)));
    day.hours.set(entry.type, (day.hours.get(entry.type) ?? 0) + hours);
    addNote(day.notes, entry.description);
    entryCount++;
  }

  const hasHours = (day: number) => (days.get(day)?.hours.size ?? 0) > 0;
  const hoursPerDay = input.hoursPerDay > 0 ? input.hoursPerDay : 8;

  const leaveDates = new Set<number>();
  for (const leave of input.leaveDays) {
    if (!leave.date.startsWith(prefix)) continue;
    const dayNumber = Number(leave.date.slice(8));
    leaveDates.add(dayNumber);
    const day = dayFor(dayNumber);
    addNote(day.notes, leave.note);
    const type: EntryType = leave.type === 'rnd' ? 'training' : 'pto';
    const logged = day.hours.get(type) ?? 0;
    const extra = (leave.hours > 0 ? leave.hours : hoursPerDay) - logged;
    if (extra <= 0) continue;
    day.hours.set(type, logged + extra);
    if (leave.type === 'rnd') addNote(day.notes, 'R&D');
  }

  const workingDays = new Set(input.workingDays);
  for (const holiday of input.holidays) {
    if (!holiday.date.startsWith(prefix)) continue;
    const dayNumber = Number(holiday.date.slice(8));
    if (
      !workingDays.has(isoWeekday(year, month, dayNumber)) ||
      hasHours(dayNumber) ||
      leaveDates.has(dayNumber)
    ) {
      continue;
    }
    const day = dayFor(dayNumber);
    day.hours.set('public_holiday', hoursPerDay);
    addNote(day.notes, holiday.name);
  }

  const result: TimesheetDay[] = [...days.entries()]
    .filter(([day]) => day >= 1 && day <= length)
    .sort(([a], [b]) => a - b)
    .map(([day, value]) => {
      const hours: Partial<Record<EntryType, number>> = {};
      for (const type of ENTRY_TYPES) {
        const total = value.hours.get(type);
        if (total) hours[type] = round2(total);
      }
      return {
        day,
        hours,
        ...(value.notes.length ? { description: value.notes.join('; ') } : {}),
      };
    });

  return { year, month, daysInMonth: length, days: result, entryCount };
}
