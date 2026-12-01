import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tempo/features/time_tracking/domain/time_entry.dart';
import 'package:tempo/features/timesheets/application/timesheet_import_providers.dart';
import 'package:tempo/features/timesheets/data/openvalue_timesheet_importer.dart';
import 'package:tempo/features/timesheets/domain/timesheet_importer.dart';

const _importer = OpenValueTimesheetImporter();

/// Builds a minimal single-sheet .xlsx using inline strings.
/// [cells] maps A1 references to `String` or `num` values.
Uint8List _xlsx(Map<String, Object> cells) {
  String escape(String value) => const HtmlEscape().convert(value);
  final rows = <int, List<String>>{};
  cells.forEach((ref, value) {
    final row = int.parse(RegExp(r'\d+').firstMatch(ref)!.group(0)!);
    rows
        .putIfAbsent(row, () => [])
        .add(
          value is num
              ? '<c r="$ref"><v>$value</v></c>'
              : '<c r="$ref" t="inlineStr"><is><t>${escape('$value')}</t></is></c>',
        );
  });
  final sortedRows = rows.keys.toList()..sort();
  final xml = StringBuffer(
    '<?xml version="1.0" encoding="UTF-8"?>'
    '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
    '<sheetData>',
  );
  for (final row in sortedRows) {
    xml.write('<row r="$row">${rows[row]!.join()}</row>');
  }
  xml.write('</sheetData></worksheet>');
  final archive = Archive()
    ..add(
      ArchiveFile.bytes(
        'xl/worksheets/sheet1.xml',
        utf8.encode(xml.toString()),
      ),
    );
  return ZipEncoder().encodeBytes(archive);
}

/// Header block and table header in the OpenValue layout.
Map<String, Object> _template({Object month = 9, Object year = 2026}) => {
  'M5': 'Urenverantwoording',
  'M7': 'Maand',
  'N7': ':',
  'O7': month,
  'M8': 'Jaar',
  'N8': ':',
  'O8': year,
  'B18': 'Dag',
  'C18': 'Gewerkt',
  'D18': 'Overwerk',
  'F18': 'Verlof',
  'J18': 'Overig',
  'L18': 'Kilometers',
  'M18': 'Toelichting',
};

void main() {
  group('OpenValueTimesheetImporter with a real export', () {
    final bytes = File(
      'test/fixtures/timesheets/openvalue_2026_08.xlsx',
    ).readAsBytesSync();

    test('is recognised', () {
      expect(_importer.canImport(bytes), isTrue);
      expect(
        detectTimesheetImporter(const [_importer], bytes),
        same(_importer),
      );
    });

    test('reads the header fields', () {
      final sheet = _importer.import(bytes);

      expect(sheet.importerId, 'openvalue');
      expect(sheet.year, 2026);
      expect(sheet.month, 8);
      expect(sheet.clientName, 'Acme');
      expect(sheet.projectName, 'Gateway');
      expect(sheet.professionalName, 'Jane Doe');
      expect(sheet.warnings, isEmpty);
    });

    test('reads every day with hours, using Maand/Jaar for the date', () {
      final sheet = _importer.import(bytes);

      expect(sheet.days, hasLength(21));
      expect(sheet.totalHours, 168);
      expect(sheet.hoursByType, {
        TimeEntryType.worked: 128,
        TimeEntryType.pto: 16,
        TimeEntryType.other: 24,
      });

      final first = sheet.days.first;
      expect(first.date, DateTime(2026, 8, 3));
      expect(first.hours, {TimeEntryType.pto: 8});

      final paternity = sheet.days.firstWhere(
        (day) => day.date == DateTime(2026, 8, 11),
      );
      expect(paternity.hours, {TimeEntryType.other: 8});
      expect(paternity.description, 'Vaderschapsverlof');

      expect(sheet.days.last.date, DateTime(2026, 8, 31));
      expect(sheet.days.last.hours, {TimeEntryType.worked: 8});
      // No weekend days in this export.
      expect(
        sheet.days.where((day) => day.date.weekday >= DateTime.saturday),
        isEmpty,
      );
    });
  });

  group('OpenValueTimesheetImporter edge cases', () {
    test('parses month names, decimal commas, kilometers and notes', () {
      final sheet = _importer.import(
        _xlsx({
          ..._template(month: 'September'),
          'B20': 1,
          'C20': '7,5',
          'D20': 1.5,
          'L20': 42,
          'B21': 2,
          'M21': 'Only a note',
        }),
      );

      expect(sheet.month, 9);
      expect(sheet.days, hasLength(2));
      expect(sheet.days[0].hours, {
        TimeEntryType.worked: 7.5,
        TimeEntryType.overtime: 1.5,
      });
      expect(sheet.days[0].kilometers, 42);
      expect(sheet.days[1].hours, isEmpty);
      expect(sheet.days[1].description, 'Only a note');
      expect(sheet.totalKilometers, 42);
    });

    test('reads Excel date serials in the Dag column as day of month', () {
      // 44835 = 2022-10-01; only the day (1) is used.
      final sheet = _importer.import(
        _xlsx({..._template(), 'B20': 44835, 'C20': 8}),
      );

      expect(sheet.days.single.date, DateTime(2026, 9, 1));
    });

    test('warns about days that do not exist in the month', () {
      final sheet = _importer.import(
        _xlsx({..._template(month: 9), 'B20': 31, 'C20': 8}),
      );

      expect(sheet.days, isEmpty);
      expect(sheet.warnings.single, contains('day 31'));
    });

    test('warns when the sheet totals do not match', () {
      final sheet = _importer.import(
        _xlsx({
          ..._template(),
          'B20': 1,
          'C20': 8,
          'B21': 'Uren totaal',
          'C22': 16,
          'F22': 0,
        }),
      );

      expect(sheet.warnings.single, contains('Worked'));
    });

    test('stops reading at the totals row', () {
      final sheet = _importer.import(
        _xlsx({
          ..._template(),
          'B20': 1,
          'C20': 8,
          'B21': 'Uren totaal',
          'B22': 8,
          'C22': 8,
        }),
      );

      expect(sheet.days, hasLength(1));
      expect(sheet.warnings, isEmpty);
    });

    test('rejects files that are not OpenValue timesheets', () {
      final other = _xlsx({'A1': 'Hello'});
      final notZip = Uint8List.fromList(utf8.encode('not a spreadsheet'));

      expect(_importer.canImport(other), isFalse);
      expect(_importer.canImport(notZip), isFalse);
      expect(
        () => _importer.import(other),
        throwsA(isA<TimesheetImportException>()),
      );
      expect(
        () => _importer.import(notZip),
        throwsA(isA<TimesheetImportException>()),
      );
    });

    test('rejects an invalid month', () {
      expect(
        () => _importer.import(_xlsx(_template(month: 13))),
        throwsA(
          isA<TimesheetImportException>().having(
            (e) => e.message,
            'message',
            contains('Maand'),
          ),
        ),
      );
    });
  });
}
