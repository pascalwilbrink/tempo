import '../../time_tracking/domain/time_entry.dart';

/// A timesheet read from an external file, independent of its source format.
class ImportedTimesheet {
  const ImportedTimesheet({
    required this.importerId,
    required this.year,
    required this.month,
    required this.days,
    this.clientName,
    this.projectName,
    this.professionalName,
    this.warnings = const [],
  });

  /// [TimesheetImporter.id] of the importer that produced this timesheet.
  final String importerId;
  final int year;
  final int month;

  /// Days that have hours, kilometers or a description, in date order.
  final List<ImportedTimesheetDay> days;
  final String? clientName;
  final String? projectName;
  final String? professionalName;

  /// Non-fatal problems found while reading (e.g. totals that don't add up).
  final List<String> warnings;

  double get totalHours => days.fold(0, (sum, day) => sum + day.totalHours);

  double get totalKilometers =>
      days.fold(0, (sum, day) => sum + (day.kilometers ?? 0));

  Map<TimeEntryType, double> get hoursByType {
    final totals = <TimeEntryType, double>{};
    for (final day in days) {
      day.hours.forEach((type, hours) {
        totals[type] = (totals[type] ?? 0) + hours;
      });
    }
    return totals;
  }
}

class ImportedTimesheetDay {
  const ImportedTimesheetDay({
    required this.date,
    required this.hours,
    this.kilometers,
    this.description,
  });

  /// Local calendar date (midnight).
  final DateTime date;

  /// Hours per entry type. Only types with hours > 0 are present.
  final Map<TimeEntryType, double> hours;
  final double? kilometers;
  final String? description;

  double get totalHours => hours.values.fold(0, (sum, value) => sum + value);
}
