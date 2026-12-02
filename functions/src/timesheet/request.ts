import { HttpsError } from 'firebase-functions/v2/https';

export interface GenerateTimesheetRequest {
  /** 4-digit year. */
  year: number;
  /** 1-12. */
  month: number;
  /** `yyyy-MM`, as `timesheetFiles.month` stores it. */
  monthKey: string;
  assignmentId: string;
}

/** Validates `{ month: 'yyyy-MM', assignmentId }`. */
export function parseGenerateRequest(data: unknown): GenerateTimesheetRequest {
  const input = (data ?? {}) as Record<string, unknown>;
  const monthKey = typeof input.month === 'string' ? input.month.trim() : '';
  const match = /^(\d{4})-(\d{2})$/.exec(monthKey);
  const year = match ? Number(match[1]) : NaN;
  const month = match ? Number(match[2]) : NaN;
  if (!match || year < 2000 || year > 2100 || month < 1 || month > 12) {
    throw new HttpsError('invalid-argument', 'month must be yyyy-MM.');
  }
  const assignmentId =
    typeof input.assignmentId === 'string' ? input.assignmentId.trim() : '';
  if (!assignmentId || assignmentId.includes('/')) {
    throw new HttpsError('invalid-argument', 'assignmentId is required.');
  }
  return { year, month, monthKey, assignmentId };
}

/** `Urenverantwoording 2026-08 Acme.xlsx`, safe for storage paths. */
export function exportFileName(monthKey: string, clientName?: string | null) {
  const client = (clientName ?? '')
    .normalize('NFKD')
    .replace(/[^\w .-]+/g, '')
    .trim()
    .replace(/\s+/g, ' ')
    .slice(0, 60);
  return `Urenverantwoording ${monthKey}${client ? ` ${client}` : ''}.xlsx`;
}

/** `yyyyMMddTHHmmss` in UTC, to keep every export's object unique. */
export function timestampSlug(now: Date): string {
  return now.toISOString().replace(/[-:]/g, '').slice(0, 15);
}
