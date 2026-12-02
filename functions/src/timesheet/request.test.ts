import { describe, expect, it } from 'vitest';

import { exportFileName, parseGenerateRequest, timestampSlug } from './request';

const invalid = expect.objectContaining({ code: 'invalid-argument' });

describe('parseGenerateRequest', () => {
  it('parses the month and assignment', () => {
    expect(parseGenerateRequest({ month: '2026-08', assignmentId: ' a1 ' })).toEqual({
      year: 2026,
      month: 8,
      monthKey: '2026-08',
      assignmentId: 'a1',
    });
  });

  it('rejects bad input', () => {
    for (const data of [
      undefined,
      { month: '2026-13', assignmentId: 'a1' },
      { month: '2026-8', assignmentId: 'a1' },
      { month: '2026-08' },
      { month: '2026-08', assignmentId: '../x/y' },
    ]) {
      expect(() => parseGenerateRequest(data)).toThrow(invalid);
    }
  });
});

describe('export file names', () => {
  it('names the file after the month and client', () => {
    expect(exportFileName('2026-08', 'Acmé / B.V.')).toBe(
      'Urenverantwoording 2026-08 Acme B.V..xlsx',
    );
    expect(exportFileName('2026-08', null)).toBe('Urenverantwoording 2026-08.xlsx');
  });

  it('builds a sortable timestamp', () => {
    expect(timestampSlug(new Date(Date.UTC(2026, 8, 1, 14, 5, 9)))).toBe(
      '20260901T140509',
    );
  });
});
