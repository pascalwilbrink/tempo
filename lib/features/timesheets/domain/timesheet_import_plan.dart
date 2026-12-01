import '../../time_tracking/domain/time_entry.dart';
import '../../time_tracking/domain/time_entry_repository.dart';
import 'imported_timesheet.dart';

/// What importing an [ImportedTimesheet] will create.
class TimesheetImportPlan {
  const TimesheetImportPlan({
    required this.entries,
    required this.skippedDates,
    required this.leaveDates,
  });

  /// Builds a plan that logs each day's hours on [assignmentId].
  ///
  /// Every type with hours becomes one entry. Entries on the same day are
  /// placed back to back from [startMinute] (minutes after midnight), in
  /// [TimeEntryType] order. Days that already have entries in
  /// [existingEntries] are skipped when [skipDaysWithEntries] is set, so
  /// re-importing a file does not duplicate hours.
  factory TimesheetImportPlan.build({
    required ImportedTimesheet timesheet,
    required String assignmentId,
    required List<TimeEntry> existingEntries,
    int startMinute = 9 * 60,
    bool skipDaysWithEntries = true,
  }) {
    final daysWithEntries = {
      for (final entry in existingEntries) _dateOnly(entry.startedAt),
    };
    final entries = <NewTimeEntry>[];
    final skipped = <DateTime>[];
    final leave = <DateTime>[];

    for (final day in timesheet.days) {
      if (day.totalHours <= 0) continue;
      if (skipDaysWithEntries && daysWithEntries.contains(day.date)) {
        skipped.add(day.date);
        continue;
      }
      var cursor = day.date.add(Duration(minutes: startMinute));
      for (final type in TimeEntryType.values) {
        final hours = day.hours[type];
        if (hours == null || hours <= 0) continue;
        final end = cursor.add(Duration(minutes: (hours * 60).round()));
        entries.add(
          NewTimeEntry(
            assignmentId: assignmentId,
            startedAt: cursor,
            endedAt: end,
            description: day.description,
            type: type,
          ),
        );
        cursor = end;
      }
      if ((day.hours[TimeEntryType.pto] ?? 0) > 0) leave.add(day.date);
    }

    return TimesheetImportPlan(
      entries: entries,
      skippedDates: skipped,
      leaveDates: leave,
    );
  }

  final List<NewTimeEntry> entries;

  /// Days left out because they already had time entries.
  final List<DateTime> skippedDates;

  /// Days with PTO ("Verlof") hours that will be imported.
  final List<DateTime> leaveDates;

  double get totalHours => entries.fold(
    0,
    (sum, entry) =>
        sum + entry.endedAt.difference(entry.startedAt).inMinutes / 60,
  );

  static DateTime _dateOnly(DateTime value) =>
      DateTime(value.year, value.month, value.day);
}
