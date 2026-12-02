import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';

import { strFromU8, unzipSync } from 'fflate';
import { describe, expect, it } from 'vitest';

import { fillOpenValueTemplate } from './openvalue';
import { XlsxWorkbook, excelSerial } from './xlsx';

/**
 * The app's anonymised OpenValue fixture (August 2026, filled in) has the
 * template's layout, so it doubles as the template here: everything it
 * already contains must be replaced.
 */
const template = readFileSync(
  resolve(__dirname, '../../../test/fixtures/timesheets/openvalue_2026_08.xlsx'),
);

const september = {
  year: 2026,
  month: 9,
  daysInMonth: 30,
  entryCount: 3,
  days: [
    { day: 1, hours: { worked: 8 }, description: 'Kick-off' },
    { day: 2, hours: { worked: 6.5, overtime: 2 } },
    { day: 3, hours: { pto: 8 } },
  ],
};

describe('fillOpenValueTemplate', () => {
  const filled = fillOpenValueTemplate(template, september, {
    clientName: 'Globex',
    projectName: 'Portal',
    professionalName: 'Sam Example',
  });
  const sheet = XlsxWorkbook.open(filled);

  it('fills the header fields next to their labels', () => {
    expect(sheet.value('O7')).toBe(9);
    expect(sheet.value('O8')).toBe(2026);
    expect(sheet.value('O10')).toBe('Globex');
    expect(sheet.value('O11')).toBe('Portal');
    expect(sheet.value('E14')).toBe('Sam Example');
  });

  it('starts the days at the first of the month and keeps the formulas', () => {
    expect(sheet.value('B20')).toBe(excelSerial(2026, 9, 1));
    expect(sheet.hasFormula('B20')).toBe(false);
    expect(sheet.hasFormula('B21')).toBe(true);
    expect(sheet.value('B21')).toBe(excelSerial(2026, 9, 2));
    expect(sheet.value('B47')).toBe(excelSerial(2026, 9, 28));
    // Rows without a formula get the day number.
    expect(sheet.value('B48')).toBe(29);
    expect(sheet.value('B49')).toBe(30);
    // September has 30 days.
    expect(sheet.value('B50')).toBeUndefined();
  });

  it('writes the hours and replaces what was there', () => {
    expect(sheet.value('C20')).toBe(8);
    expect(sheet.value('M20')).toBe('Kick-off');
    expect(sheet.value('C21')).toBe(6.5);
    expect(sheet.value('D21')).toBe(2);
    expect(sheet.value('F22')).toBe(8);
    // The fixture had leave on rows 22/23 and "Overig" on row 30.
    expect(sheet.value('F23')).toBeUndefined();
    expect(sheet.value('C24')).toBeUndefined();
    expect(sheet.value('J30')).toBeUndefined();
    expect(sheet.value('M30')).toBeUndefined();
    expect(sheet.value('C50')).toBeUndefined();
  });

  it('refreshes the totals', () => {
    expect(sheet.value('C52')).toBe(14.5);
    expect(sheet.value('D52')).toBe(2);
    expect(sheet.value('F52')).toBe(8);
    expect(sheet.value('J52')).toBe(0);
    expect(sheet.value('B52')).toBe(24.5);
  });

  it('keeps images and comments, and recalculates on open', () => {
    const before = unzipSync(template);
    const after = unzipSync(filled);
    for (const path of Object.keys(before)) {
      if (path.startsWith('xl/media/') || path.includes('comments') || path.includes('drawing')) {
        expect(after[path], path).toEqual(before[path]);
      }
    }
    expect(strFromU8(after['xl/workbook.xml'])).toContain('fullCalcOnLoad="1"');
  });

  it('leaves the name alone when there is none', () => {
    const unnamed = XlsxWorkbook.open(fillOpenValueTemplate(template, september));
    expect(unnamed.value('E14')).toBe('Jane Doe');
  });

  it('rejects files without the hours table', () => {
    expect(() =>
      fillOpenValueTemplate(new Uint8Array([1, 2, 3]), september),
    ).toThrow(/xlsx/);
  });
});
