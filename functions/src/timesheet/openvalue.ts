/**
 * Fills OpenValue's "Urenverantwoording" template with a month of hours.
 *
 * Like the app's importer (`OpenValueTimesheetImporter`), cells are found
 * by their Dutch labels, not fixed positions:
 * - `Maand`, `Jaar`, `Klant`, `Project`, `Naam Professional:` with their
 *   value to the right (after a `:` cell and past merged label cells);
 * - a header row starting with `Dag` and one column per hour type, plus
 *   `Kilometers` and `Toelichting`; one row per day below it, up to the
 *   `Uren totaal` row.
 *
 * The first `Dag` cell gets the month's first date; the following rows
 * keep their formulas (`=previous + 1`) with fresh cached values. Rows past
 * the month's end are emptied. Excel recalculates everything on open.
 */
import type { EntryType, TimesheetMonth } from './days';
import {
  XlsxError,
  XlsxWorkbook,
  cellRef,
  excelSerial,
  parseRef,
} from './xlsx';

export const OPENVALUE_TYPE_COLUMNS: Record<string, EntryType> = {
  gewerkt: 'worked',
  overwerk: 'overtime',
  ziekte: 'sick_leave',
  verlof: 'pto',
  feestdag: 'public_holiday',
  beschikbaar: 'available',
  opleiding: 'training',
  overig: 'other',
  'stand-by': 'standby',
  standby: 'standby',
};

export interface OpenValueDetails {
  clientName?: string | null;
  projectName?: string | null;
  /** Left as in the template when empty. */
  professionalName?: string | null;
}

const normalize = (value: unknown) => {
  let text = String(value ?? '').trim().toLowerCase();
  if (text.endsWith(':')) text = text.slice(0, -1).trim();
  return text;
};

interface Layout {
  headerRow: number;
  dayColumn: number;
  typeColumns: Map<number, EntryType>;
  kilometersColumn?: number;
  descriptionColumn?: number;
  firstDayRow: number;
  totalsRow: number;
}

function findLabel(sheet: XlsxWorkbook, label: string) {
  for (const [ref, value] of sheet.values()) {
    if (typeof value === 'string' && normalize(value) === label) {
      return parseRef(ref);
    }
  }
  return undefined;
}

/**
 * The cell a label's value goes in: right of the label (and of any merged
 * range it is part of), skipping a `:` cell.
 */
function valueCellFor(sheet: XlsxWorkbook, label: string): string | undefined {
  const position = findLabel(sheet, label);
  if (!position) return undefined;
  const merges = sheet.merges();
  const endOf = (column: number) =>
    merges.find(
      (m) =>
        m.from.row <= position.row &&
        position.row <= m.to.row &&
        m.from.column <= column &&
        column <= m.to.column,
    )?.to.column ?? column;
  let column = endOf(position.column) + 1;
  if (String(sheet.value(cellRef(column, position.row)) ?? '').trim() === ':') {
    column = endOf(column) + 1;
  }
  return cellRef(column, position.row);
}

function findLayout(sheet: XlsxWorkbook): Layout {
  const all = [...sheet.values()].map(([ref, value]) => ({
    ...parseRef(ref),
    value,
  }));
  for (const header of all) {
    if (typeof header.value !== 'string' || normalize(header.value) !== 'dag') {
      continue;
    }
    const typeColumns = new Map<number, EntryType>();
    let kilometersColumn: number | undefined;
    let descriptionColumn: number | undefined;
    for (const cell of all) {
      if (cell.row !== header.row || cell.column <= header.column) continue;
      const label = normalize(cell.value);
      const type = OPENVALUE_TYPE_COLUMNS[label];
      if (type) typeColumns.set(cell.column, type);
      else if (label === 'kilometers') kilometersColumn = cell.column;
      else if (label === 'toelichting') descriptionColumn = cell.column;
    }
    if (![...typeColumns.values()].includes('worked')) continue;

    const below = all
      .filter((c) => c.column === header.column && c.row > header.row)
      .sort((a, b) => a.row - b.row);
    const totals = below.find(
      (c) => typeof c.value === 'string' && normalize(c.value).includes('totaal'),
    );
    if (!totals) {
      throw new XlsxError('Could not find the "Uren totaal" row.');
    }
    let firstDayRow = header.row + 1;
    for (let row = header.row + 1; row < totals.row; row++) {
      const ref = cellRef(header.column, row);
      if (sheet.value(ref) !== undefined || sheet.hasFormula(ref)) {
        firstDayRow = row;
        break;
      }
    }
    return {
      headerRow: header.row,
      dayColumn: header.column,
      typeColumns,
      kilometersColumn,
      descriptionColumn,
      firstDayRow,
      totalsRow: totals.row,
    };
  }
  throw new XlsxError(
    'Could not find the hours table (a row starting with "Dag" and "Gewerkt").',
  );
}

export function fillOpenValueTemplate(
  template: Uint8Array,
  month: TimesheetMonth,
  details: OpenValueDetails = {},
): Uint8Array {
  const sheet = XlsxWorkbook.open(template);
  const layout = findLayout(sheet);
  const rowsAvailable = layout.totalsRow - layout.firstDayRow;
  if (rowsAvailable < month.daysInMonth) {
    throw new XlsxError(
      `The template has rows for ${rowsAvailable} days; ` +
        `${month.daysInMonth} are needed.`,
    );
  }

  const setField = (label: string, value: string | number | null | undefined) => {
    if (value === null || value === undefined || value === '') return;
    const ref = valueCellFor(sheet, label);
    if (!ref) throw new XlsxError(`Could not find the "${label}" field.`);
    if (typeof value === 'number') sheet.setNumber(ref, value);
    else sheet.setText(ref, value);
  };
  setField('maand', month.month);
  setField('jaar', month.year);
  setField('klant', details.clientName?.trim());
  setField('project', details.projectName?.trim());
  setField('naam professional', details.professionalName?.trim());

  const byDay = new Map(month.days.map((day) => [day.day, day]));
  const dataColumns = [
    ...layout.typeColumns.keys(),
    ...(layout.kilometersColumn ? [layout.kilometersColumn] : []),
    ...(layout.descriptionColumn ? [layout.descriptionColumn] : []),
  ];

  for (let offset = 0; offset < rowsAvailable; offset++) {
    const row = layout.firstDayRow + offset;
    const dayNumber = offset + 1;
    const dayRef = cellRef(layout.dayColumn, row);
    for (const column of dataColumns) sheet.clear(cellRef(column, row));

    if (dayNumber > month.daysInMonth) {
      sheet.clear(dayRef);
      continue;
    }
    if (offset === 0) {
      sheet.setNumber(dayRef, excelSerial(month.year, month.month, 1));
    } else if (sheet.hasFormula(dayRef)) {
      sheet.setNumber(dayRef, excelSerial(month.year, month.month, dayNumber), {
        keepFormula: true,
      });
    } else {
      // A plain day number, as in templates whose last rows have no
      // formula; the importer reads both.
      sheet.setNumber(dayRef, dayNumber);
    }

    const day = byDay.get(dayNumber);
    if (!day) continue;
    for (const [column, type] of layout.typeColumns) {
      const hours = day.hours[type];
      if (hours) sheet.setNumber(cellRef(column, row), hours);
    }
    if (day.description && layout.descriptionColumn) {
      sheet.setText(cellRef(layout.descriptionColumn, row), day.description);
    }
  }

  sheet.refreshSums();
  return sheet.toBytes();
}
