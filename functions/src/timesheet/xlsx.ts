/**
 * A minimal `.xlsx` patcher: opens a workbook, edits cells of its first
 * sheet in place and writes it back. Every other part of the package
 * (images such as the logo and signature, drawings, comments, styles) is
 * copied byte for byte, which general-purpose spreadsheet libraries do not
 * guarantee.
 */
import { DOMParser, XMLSerializer } from '@xmldom/xmldom';
import type { Document, Element } from '@xmldom/xmldom';
import { strFromU8, strToU8, unzipSync, zipSync } from 'fflate';

const MAIN_NS = 'http://schemas.openxmlformats.org/spreadsheetml/2006/main';
const REL_NS =
  'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
const CALC_CHAIN_TYPE =
  'http://schemas.openxmlformats.org/officeDocument/2006/relationships/calcChain';

export class XlsxError extends Error {}

/** `A1` → `{ column: 1, row: 1 }` (1-based). */
export function parseRef(ref: string): { column: number; row: number } {
  const match = /^([A-Z]+)(\d+)$/.exec(ref);
  if (!match) throw new XlsxError(`Invalid cell reference ${ref}.`);
  let column = 0;
  for (const char of match[1]) column = column * 26 + char.charCodeAt(0) - 64;
  return { column, row: Number(match[2]) };
}

export function columnName(column: number): string {
  let name = '';
  for (let n = column; n > 0; n = Math.floor((n - 1) / 26)) {
    name = String.fromCharCode(65 + ((n - 1) % 26)) + name;
  }
  return name;
}

export const cellRef = (column: number, row: number) =>
  `${columnName(column)}${row}`;

/** Excel's serial number for a calendar date (1900 date system). */
export function excelSerial(year: number, month: number, day: number): number {
  return Date.UTC(year, month - 1, day) / 86_400_000 + 25_569;
}

const parse = (xml: string, name: string): Document => {
  const doc = new DOMParser({
    onError: (level, message) => {
      if (level !== 'warning') throw new XlsxError(`${name}: ${message}`);
    },
  }).parseFromString(xml, 'text/xml');
  return doc;
};

const serialize = (doc: Document) => {
  const xml = new XMLSerializer().serializeToString(doc);
  return xml.startsWith('<?xml')
    ? xml
    : `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n${xml}`;
};

const children = (parent: Element, localName: string): Element[] => {
  const result: Element[] = [];
  for (let node = parent.firstChild; node; node = node.nextSibling) {
    if (node.nodeType === 1 && (node as Element).localName === localName) {
      result.push(node as Element);
    }
  }
  return result;
};

const child = (parent: Element, localName: string): Element | undefined =>
  children(parent, localName)[0];

const textOf = (element: Element): string => {
  let text = '';
  const walk = (node: Element) => {
    for (let n = node.firstChild; n; n = n.nextSibling) {
      if (n.nodeType === 1) {
        const el = n as Element;
        // Phonetic runs are not part of the displayed text.
        if (el.localName === 't') text += el.textContent ?? '';
        else if (el.localName !== 'rPh') walk(el);
      }
    }
  };
  walk(element);
  return text;
};

/** Resolves a relationship target relative to the part that owns it. */
const resolvePart = (owner: string, target: string) => {
  if (target.startsWith('/')) return target.slice(1);
  const parts = owner.split('/').slice(0, -1);
  for (const segment of target.split('/')) {
    if (segment === '..') parts.pop();
    else if (segment !== '.') parts.push(segment);
  }
  return parts.join('/');
};

const relsPathFor = (part: string) => {
  const slash = part.lastIndexOf('/');
  return `${part.slice(0, slash + 1)}_rels/${part.slice(slash + 1)}.rels`;
};

/** A cell value as read: a number, text, or nothing. */
export type CellValue = number | string | undefined;

export class XlsxWorkbook {
  private constructor(
    private readonly files: Record<string, Uint8Array>,
    private readonly sheetPath: string,
    private readonly sheetDoc: Document,
    private readonly sharedStrings: string[],
  ) {}

  static open(bytes: Uint8Array): XlsxWorkbook {
    let files: Record<string, Uint8Array>;
    try {
      files = unzipSync(bytes);
    } catch {
      throw new XlsxError('Not an xlsx file (could not unzip it).');
    }
    const read = (path: string) => {
      const file = files[path];
      if (!file) throw new XlsxError(`Missing ${path} in the workbook.`);
      return parse(strFromU8(file), path);
    };

    const workbookPath = 'xl/workbook.xml';
    const workbook = read(workbookPath).documentElement!;
    const sheets = child(workbook, 'sheets');
    const firstSheet = sheets && child(sheets, 'sheet');
    const relId = firstSheet?.getAttributeNS(REL_NS, 'id');
    if (!relId) throw new XlsxError('The workbook has no sheets.');
    const rels = read(relsPathFor(workbookPath)).documentElement!;
    const rel = children(rels, 'Relationship').find(
      (r) => r.getAttribute('Id') === relId,
    );
    if (!rel) throw new XlsxError('Could not find the first sheet.');
    const sheetPath = resolvePart(workbookPath, rel.getAttribute('Target')!);

    const sharedStrings: string[] = [];
    const stringsRel = children(rels, 'Relationship').find((r) =>
      r.getAttribute('Type')?.endsWith('/sharedStrings'),
    );
    if (stringsRel) {
      const path = resolvePart(workbookPath, stringsRel.getAttribute('Target')!);
      if (files[path]) {
        for (const si of children(read(path).documentElement!, 'si')) {
          sharedStrings.push(textOf(si));
        }
      }
    }
    return new XlsxWorkbook(files, sheetPath, read(sheetPath), sharedStrings);
  }

  private get sheetData(): Element {
    const data = child(this.sheetDoc.documentElement!, 'sheetData');
    if (!data) throw new XlsxError('The sheet has no data.');
    return data;
  }

  /** All existing cells, in document order. */
  private *cellElements(): Generator<Element> {
    for (const row of children(this.sheetData, 'row')) {
      yield* children(row, 'c');
    }
  }

  private findCell(ref: string): Element | undefined {
    const { row } = parseRef(ref);
    const rowElement = children(this.sheetData, 'row').find(
      (r) => Number(r.getAttribute('r')) === row,
    );
    return rowElement
      ? children(rowElement, 'c').find((c) => c.getAttribute('r') === ref)
      : undefined;
  }

  /** The cell, created (in order, without a style) if missing. */
  private ensureCell(ref: string): Element {
    const existing = this.findCell(ref);
    if (existing) return existing;
    const { row, column } = parseRef(ref);
    const data = this.sheetData;
    const rows = children(data, 'row');
    let rowElement = rows.find((r) => Number(r.getAttribute('r')) === row);
    if (!rowElement) {
      rowElement = this.sheetDoc.createElementNS(MAIN_NS, 'row');
      rowElement.setAttribute('r', String(row));
      const next = rows.find((r) => Number(r.getAttribute('r')) > row);
      data.insertBefore(rowElement, next ?? null);
    }
    const cell = this.sheetDoc.createElementNS(MAIN_NS, 'c');
    cell.setAttribute('r', ref);
    const next = children(rowElement, 'c').find(
      (c) => parseRef(c.getAttribute('r')!).column > column,
    );
    rowElement.insertBefore(cell, next ?? null);
    return cell;
  }

  private static valueOf(cell: Element, strings: string[]): CellValue {
    const type = cell.getAttribute('t');
    if (type === 'inlineStr') {
      const is = child(cell, 'is');
      return is ? textOf(is) : undefined;
    }
    const v = child(cell, 'v')?.textContent ?? undefined;
    if (v === undefined) return undefined;
    if (type === 's') return strings[Number(v)];
    if (type === 'str' || type === 'e') return v;
    if (type === 'b') return v === '1' ? 1 : 0;
    const number = Number(v);
    return Number.isNaN(number) ? v : number;
  }

  /** The cell's value (cached value for formulas). */
  value(ref: string): CellValue {
    const cell = this.findCell(ref);
    return cell ? XlsxWorkbook.valueOf(cell, this.sharedStrings) : undefined;
  }

  hasFormula(ref: string): boolean {
    const cell = this.findCell(ref);
    return !!cell && !!child(cell, 'f');
  }

  /** Every cell that has a value, as `[ref, value]`. */
  *values(): Generator<[string, CellValue]> {
    for (const cell of this.cellElements()) {
      const value = XlsxWorkbook.valueOf(cell, this.sharedStrings);
      if (value !== undefined && value !== '') {
        yield [cell.getAttribute('r')!, value];
      }
    }
  }

  /** Merged ranges as `[topLeft, bottomRight]` positions. */
  merges(): { from: { column: number; row: number }; to: { column: number; row: number } }[] {
    const mergeCells = child(this.sheetDoc.documentElement!, 'mergeCells');
    if (!mergeCells) return [];
    return children(mergeCells, 'mergeCell').map((m) => {
      const [from, to = from] = m.getAttribute('ref')!.split(':');
      return { from: parseRef(from), to: parseRef(to) };
    });
  }

  private static removeChildren(cell: Element, ...names: string[]) {
    for (const name of names) {
      for (const element of children(cell, name)) cell.removeChild(element);
    }
  }

  /**
   * Sets a number. With `keepFormula` an existing formula stays and the
   * number becomes its cached value (Excel recalculates on open).
   */
  setNumber(ref: string, value: number, { keepFormula = false } = {}) {
    const cell = this.ensureCell(ref);
    const formula = keepFormula ? child(cell, 'f') : undefined;
    XlsxWorkbook.removeChildren(cell, 'v', 'is', ...(formula ? [] : ['f']));
    if (!formula) cell.removeAttribute('cm');
    cell.removeAttribute('t');
    const v = this.sheetDoc.createElementNS(MAIN_NS, 'v');
    v.appendChild(this.sheetDoc.createTextNode(String(value)));
    cell.appendChild(v);
  }

  /** Sets text as an inline string (the shared string table is untouched). */
  setText(ref: string, value: string) {
    const cell = this.ensureCell(ref);
    XlsxWorkbook.removeChildren(cell, 'v', 'is', 'f');
    cell.removeAttribute('cm');
    cell.setAttribute('t', 'inlineStr');
    const is = this.sheetDoc.createElementNS(MAIN_NS, 'is');
    const t = this.sheetDoc.createElementNS(MAIN_NS, 't');
    t.setAttribute('xml:space', 'preserve');
    t.appendChild(this.sheetDoc.createTextNode(value));
    is.appendChild(t);
    cell.appendChild(is);
  }

  /** Empties a cell (value and formula), keeping its style. */
  clear(ref: string) {
    const cell = this.findCell(ref);
    if (!cell) return;
    XlsxWorkbook.removeChildren(cell, 'v', 'is', 'f');
    cell.removeAttribute('t');
    cell.removeAttribute('cm');
  }

  /**
   * Refreshes the cached values of `SUM(A1:B2)` formulas, so viewers that
   * show cached values (previews) agree with what Excel will calculate.
   */
  refreshSums() {
    const pattern = /^SUM\(([A-Z]+\d+):([A-Z]+\d+)\)$/i;
    const sums: { ref: string; from: string; to: string }[] = [];
    for (const cell of this.cellElements()) {
      const formula = child(cell, 'f')?.textContent?.replace(/\$/g, '').trim();
      const match = formula && pattern.exec(formula);
      if (match) {
        sums.push({
          ref: cell.getAttribute('r')!,
          from: match[1].toUpperCase(),
          to: match[2].toUpperCase(),
        });
      }
    }
    // Totals can depend on other totals (a row of column sums); a few
    // passes settle them.
    for (let pass = 0; pass < 3; pass++) {
      for (const sum of sums) {
        const from = parseRef(sum.from);
        const to = parseRef(sum.to);
        let total = 0;
        for (let row = from.row; row <= to.row; row++) {
          for (let column = from.column; column <= to.column; column++) {
            const value = this.value(cellRef(column, row));
            if (typeof value === 'number') total += value;
          }
        }
        this.setNumber(sum.ref, Math.round(total * 1e6) / 1e6, {
          keepFormula: true,
        });
      }
    }
  }

  /**
   * Writes the workbook. Excel is told to recalculate every formula when
   * the file is opened, and the calculation chain (a cache Excel rebuilds)
   * is dropped so removed formulas can't make it report a damaged file.
   */
  toBytes(): Uint8Array {
    const files = { ...this.files };
    files[this.sheetPath] = strToU8(serialize(this.sheetDoc));

    const workbookPath = 'xl/workbook.xml';
    const workbookDoc = parse(strFromU8(files[workbookPath]), workbookPath);
    const workbook = workbookDoc.documentElement!;
    let calcPr = child(workbook, 'calcPr');
    if (!calcPr) {
      calcPr = workbookDoc.createElementNS(MAIN_NS, 'calcPr');
      // calcPr follows these elements (CT_Workbook sequence).
      const before = [
        'definedNames',
        'externalReferences',
        'functionGroups',
        'sheets',
      ]
        .map((name) => child(workbook, name))
        .find((element) => element);
      workbook.insertBefore(calcPr, before?.nextSibling ?? null);
    }
    calcPr.setAttribute('fullCalcOnLoad', '1');
    files[workbookPath] = strToU8(serialize(workbookDoc));

    const relsPath = relsPathFor(workbookPath);
    const relsDoc = parse(strFromU8(files[relsPath]), relsPath);
    for (const rel of children(relsDoc.documentElement!, 'Relationship')) {
      if (rel.getAttribute('Type') === CALC_CHAIN_TYPE) {
        delete files[resolvePart(workbookPath, rel.getAttribute('Target')!)];
        relsDoc.documentElement!.removeChild(rel);
        files[relsPath] = strToU8(serialize(relsDoc));
      }
    }
    const typesPath = '[Content_Types].xml';
    if (files[typesPath]) {
      const typesDoc = parse(strFromU8(files[typesPath]), typesPath);
      for (const override of children(typesDoc.documentElement!, 'Override')) {
        const part = override.getAttribute('PartName')?.slice(1);
        if (part && !files[part]) {
          typesDoc.documentElement!.removeChild(override);
        }
      }
      files[typesPath] = strToU8(serialize(typesDoc));
    }
    return zipSync(files, { level: 6 });
  }
}
