import 'dart:typed_data';

import '../../time_tracking/domain/time_entry.dart';
import '../domain/imported_timesheet.dart';
import '../domain/timesheet_importer.dart';
import 'xlsx_sheet_reader.dart';

/// Imports OpenValue "Urenverantwoording" monthly timesheets (`.xlsx`).
///
/// The sheet has `Maand` / `Jaar` / `Klant` / `Project` fields (value two
/// cells to the right of the label, after a `:`), a `Naam Professional:`
/// field, and a table whose header row starts with `Dag` followed by one
/// column per hour type, `Kilometers` and `Toelichting`. The table ends at
/// the `Uren totaal` row, which is followed by a row of column totals.
///
/// Cells are located by their labels rather than fixed positions, so small
/// layout changes to the template keep working.
class OpenValueTimesheetImporter implements TimesheetImporter {
  const OpenValueTimesheetImporter();

  static const _typeColumns = {
    'gewerkt': TimeEntryType.worked,
    'overwerk': TimeEntryType.overtime,
    'ziekte': TimeEntryType.sickLeave,
    'verlof': TimeEntryType.pto,
    'feestdag': TimeEntryType.publicHoliday,
    'beschikbaar': TimeEntryType.available,
    'opleiding': TimeEntryType.training,
    'overig': TimeEntryType.other,
    'stand-by': TimeEntryType.standby,
    'standby': TimeEntryType.standby,
  };

  static const _dutchMonths = [
    'januari',
    'februari',
    'maart',
    'april',
    'mei',
    'juni',
    'juli',
    'augustus',
    'september',
    'oktober',
    'november',
    'december',
  ];

  @override
  String get id => 'openvalue';

  @override
  String get displayName => 'OpenValue (Urenverantwoording)';

  @override
  List<String> get fileExtensions => const ['xlsx'];

  @override
  bool canImport(Uint8List bytes) {
    try {
      final sheet = XlsxSheet.firstSheet(bytes);
      return _findHeader(sheet) != null &&
          _labelValue(sheet, 'maand') != null &&
          _labelValue(sheet, 'jaar') != null;
    } catch (_) {
      return false;
    }
  }

  @override
  ImportedTimesheet import(Uint8List bytes) {
    final XlsxSheet sheet;
    try {
      sheet = XlsxSheet.firstSheet(bytes);
    } on FormatException catch (error) {
      throw TimesheetImportException(
        'Could not read the file: ${error.message}',
      );
    }

    final month = _parseMonth(_labelValue(sheet, 'maand'));
    if (month == null) {
      throw const TimesheetImportException(
        'Could not find a valid month ("Maand") in the timesheet.',
      );
    }
    final year = _parseInt(_labelValue(sheet, 'jaar'));
    if (year == null || year < 2000 || year > 2100) {
      throw const TimesheetImportException(
        'Could not find a valid year ("Jaar") in the timesheet.',
      );
    }

    final header = _findHeader(sheet);
    if (header == null) {
      throw const TimesheetImportException(
        'Could not find the hours table (a row starting with "Dag" and '
        '"Gewerkt").',
      );
    }

    final warnings = <String>[];
    final daysInMonth = DateTime(year, month + 1, 0).day;
    final days = <int, ImportedTimesheetDay>{};
    int? totalsLabelRow;
    final lastRow = sheet.cells.fold(0, (max, c) => c.$1 > max ? c.$1 : max);

    for (var row = header.row + 1; row <= lastRow; row++) {
      final dayCell = sheet.valueAt(row, header.dayColumn);
      if (dayCell is String && _normalize(dayCell).contains('totaal')) {
        totalsLabelRow = row;
        break;
      }

      final hours = <TimeEntryType, double>{};
      header.typeColumns.forEach((column, type) {
        final value = _parseNumber(sheet.valueAt(row, column));
        if (value == null || value == 0) return;
        if (value < 0) {
          warnings.add('Row $row: ignored negative hours ($value).');
          return;
        }
        hours[type] = (hours[type] ?? 0) + value;
      });
      final kilometers = header.kilometersColumn == null
          ? null
          : _parseNumber(sheet.valueAt(row, header.kilometersColumn!));
      final description = header.descriptionColumn == null
          ? null
          : _parseText(sheet.valueAt(row, header.descriptionColumn!));
      final hasData =
          hours.isNotEmpty ||
          (kilometers != null && kilometers != 0) ||
          description != null;
      if (!hasData) continue;

      final day = _parseDay(dayCell);
      if (day == null) {
        warnings.add('Row $row: has hours but no valid day; skipped.');
        continue;
      }
      if (day > daysInMonth) {
        warnings.add(
          'Row $row: day $day does not exist in $month/$year; skipped.',
        );
        continue;
      }
      if (days.containsKey(day)) {
        warnings.add('Row $row: day $day appears more than once; skipped.');
        continue;
      }
      days[day] = ImportedTimesheetDay(
        date: DateTime(year, month, day),
        hours: hours,
        kilometers: kilometers == 0 ? null : kilometers,
        description: description,
      );
    }

    final sortedDays = days.values.toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    final timesheet = ImportedTimesheet(
      importerId: id,
      year: year,
      month: month,
      days: sortedDays,
      clientName: _parseText(_labelValue(sheet, 'klant')),
      projectName: _parseText(_labelValue(sheet, 'project')),
      professionalName: _parseText(_labelValue(sheet, 'naam professional')),
      warnings: warnings,
    );

    if (totalsLabelRow != null) {
      _checkTotals(sheet, header, totalsLabelRow + 1, timesheet, warnings);
    }
    return timesheet;
  }

  /// Compares the sheet's own column totals with what was imported.
  void _checkTotals(
    XlsxSheet sheet,
    _Header header,
    int totalsRow,
    ImportedTimesheet timesheet,
    List<String> warnings,
  ) {
    final imported = timesheet.hoursByType;
    header.typeColumns.forEach((column, type) {
      final expected = _parseNumber(sheet.valueAt(totalsRow, column));
      if (expected == null) return;
      final actual = imported[type] ?? 0;
      if ((expected - actual).abs() > 0.001) {
        warnings.add(
          '${type.label}: sheet total is $expected h but imported '
          '$actual h.',
        );
      }
    });
  }

  _Header? _findHeader(XlsxSheet sheet) {
    for (final (row, column, value) in sheet.cells) {
      if (value is! String || _normalize(value) != 'dag') continue;
      final typeColumns = <int, TimeEntryType>{};
      int? kilometersColumn;
      int? descriptionColumn;
      for (final (cellRow, cellColumn, cellValue) in sheet.cells) {
        if (cellRow != row || cellColumn <= column || cellValue is! String) {
          continue;
        }
        final label = _normalize(cellValue);
        final type = _typeColumns[label];
        if (type != null) {
          typeColumns[cellColumn] = type;
        } else if (label == 'kilometers') {
          kilometersColumn = cellColumn;
        } else if (label == 'toelichting') {
          descriptionColumn = cellColumn;
        }
      }
      if (typeColumns.containsValue(TimeEntryType.worked)) {
        return _Header(
          row: row,
          dayColumn: column,
          typeColumns: typeColumns,
          kilometersColumn: kilometersColumn,
          descriptionColumn: descriptionColumn,
        );
      }
    }
    return null;
  }

  /// Value to the right of a label cell such as `Maand` (skipping `:`).
  Object? _labelValue(XlsxSheet sheet, String label) {
    for (final (row, column, value) in sheet.cells) {
      if (value is! String || _normalize(value) != label) continue;
      for (var offset = 1; offset <= 6; offset++) {
        final candidate = sheet.valueAt(row, column + offset);
        if (candidate == null) continue;
        if (candidate is String && candidate.trim() == ':') continue;
        return candidate;
      }
    }
    return null;
  }

  static String _normalize(String value) {
    var text = value.trim().toLowerCase();
    if (text.endsWith(':')) text = text.substring(0, text.length - 1).trim();
    return text;
  }

  static int? _parseMonth(Object? value) {
    if (value is String) {
      final name = value.trim().toLowerCase();
      final index = _dutchMonths.indexWhere(
        (month) => name.length >= 3 && month.startsWith(name),
      );
      if (index >= 0) return index + 1;
    }
    final month = _parseInt(value);
    return month != null && month >= 1 && month <= 12 ? month : null;
  }

  static int? _parseInt(Object? value) {
    final number = _parseNumber(value);
    if (number == null || number != number.roundToDouble()) return null;
    return number.toInt();
  }

  static double? _parseNumber(Object? value) => switch (value) {
    num() => value.toDouble(),
    String() => double.tryParse(value.trim().replaceAll(',', '.')),
    _ => null,
  };

  static String? _parseText(Object? value) {
    if (value == null) return null;
    final text = value.toString().trim();
    return text.isEmpty ? null : text;
  }

  /// The `Dag` column holds either a day number or an Excel date serial
  /// (formatted to show only the day). Only the day of month is used; month
  /// and year always come from the `Maand` / `Jaar` fields.
  static int? _parseDay(Object? value) {
    final number = _parseNumber(value);
    if (number == null) return null;
    if (number >= 1 && number <= 31 && number == number.roundToDouble()) {
      return number.toInt();
    }
    if (number > 59) {
      return DateTime.utc(1899, 12, 30).add(Duration(days: number.floor())).day;
    }
    return null;
  }
}

class _Header {
  const _Header({
    required this.row,
    required this.dayColumn,
    required this.typeColumns,
    this.kilometersColumn,
    this.descriptionColumn,
  });

  final int row;
  final int dayColumn;
  final Map<int, TimeEntryType> typeColumns;
  final int? kilometersColumn;
  final int? descriptionColumn;
}
